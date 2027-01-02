// HTTP access to the athens-transit backend (contract: athens-transit-map/docs/CONTRACT.md).
// Live data comes from transit.haroldpoi.dev, static data from the backend's GitHub Pages, and the
// trip index (every stop with the lines that stop there) from the web app's trips.json.

import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpDate, SocketException;
import 'dart:isolate';
import 'dart:math' show Random, max, min;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueNotifier, visibleForTesting;

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;

import '../core/address_rules.dart';
import '../core/alerts.dart';
import '../core/evening_plan.dart';
import '../core/athens_time.dart';
import '../core/city.dart';
import '../core/clock.dart';
import '../core/eta.dart' show Arrival;
import '../core/geo.dart';
import '../core/models.dart';
import '../core/muni.dart';
import '../core/names.dart' show greeklishToGreekQuery, loadGreeklishDict;
import '../core/nearby.dart' show fold, nameMatches;
import '../core/plan.dart';
import '../core/plan_live.dart' show parsePlanArrivals;
import '../core/server_status.dart';
import '../core/train_marker.dart';
import '../core/plan_retry.dart' show PlanTry;
import '../core/rail.dart';
import '../core/eta_accuracy.dart';
import '../core/stats.dart';
import 'cache.dart';
import 'diag.dart';
import 'feedback.dart';
import 'releases.dart';

// The three URLs Athens uses stay where the other code imports them from: city.dart holds them.
export '../core/city.dart' show apiBase, staticBase, tripsUrl;

// Top-level so Isolate.run captures only the raw bytes or plain JSON.
Future<dynamic> _decodeBytesOff(Uint8List bytes) =>
    Isolate.run(() => jsonDecode(utf8.decode(bytes)));
Future<TripIndex> _parseTripIndexOff(Object? j) async {
  if (j is Map &&
      (((j['s'] as List?)?.length ?? 0) > 500 ||
          ((j['l'] as Map?)?.length ?? 0) > 20)) {
    return Isolate.run(() => TripIndex.fromJson(j as Map<String, dynamic>));
  }
  return TripIndex.fromJson(j as Map<String, dynamic>);
}

const _lineStaticOffloadShapePoints = 10;

LineStatic _parseLineStatic(Map<String, dynamic> j) =>
    LineStatic.fromJson(j)..precomputeOffsets();

bool _hasShapedVariant(Map<Object?, Object?> j) {
  final variants = j['variants'];
  if (variants is! Map) return false;
  for (final v in variants.values) {
    if (v is Map &&
        v['shape'] is List &&
        (v['shape'] as List).length >= _lineStaticOffloadShapePoints) {
      return true;
    }
  }
  return false;
}

@visibleForTesting
bool shouldOffloadLineStatic(Object? j) =>
    j is Map &&
    (_hasShapedVariant(j) ||
        ((j['stops'] as Map?)?.length ?? 0) > 80 ||
        ((j['variants'] as Map?)?.length ?? 0) > 10);

Future<LineStatic> _parseLineStaticOff(Object? j) async {
  if (shouldOffloadLineStatic(j)) {
    return Isolate.run(() => _parseLineStatic(j as Map<String, dynamic>));
  }
  return _parseLineStatic(j as Map<String, dynamic>);
}

Future<Suburban> _parseSuburbanOff(String raw) => raw.length > 100 * 1024
    ? Isolate.run(
        () => Suburban.fromJson(jsonDecode(raw) as Map<String, dynamic>),
      )
    : Future.value(Suburban.fromJson(jsonDecode(raw) as Map<String, dynamic>));

const _storedDayOffIsolateBytes = 4 * 1024;

typedef _LoadedDay = ({Map<String, dynamic>? raw, DayStats? stats});

_LoadedDay _parseDayFile(Object? j, String date, String? cityCode) {
  if (j is! Map<String, dynamic> || j['version'] != 1 || j['date'] != date) {
    return (raw: null, stats: null);
  }
  final owned = cityCode == null
      ? j
      : stripLinePrefix(j, '$cityCode:') as Map<String, dynamic>;
  DayStats? stats;
  if (validDay(owned, date)) {
    try {
      final d = DayStats.fromJson(owned);
      if (complete(d, citybus: cityCode != null)) stats = d;
    } on TypeError {
      stats = null; // a field validDay does not check has the wrong shape
    }
  }
  return (raw: owned, stats: stats);
}

Future<_LoadedDay> _parseDayFileOff(Object? j, String date, String? cityCode) {
  if (j is! Map<String, dynamic> || j['version'] != 1 || j['date'] != date) {
    return Future.value((raw: null, stats: null));
  }
  final byLine = j['by_line'];
  if (cityCode != null || (byLine is List && byLine.length > 5)) {
    return Isolate.run(() => _parseDayFile(j, date, cityCode));
  }
  return Future.value(_parseDayFile(j, date, cityCode));
}

const staticTtlMs = 6 * 3600 * 1000;
const statusPollEvery = Duration(seconds: 60); // the web's STATUS_EVERY_MS

// Shared with the web's BASE_URL assets on staseis.gr (the old bus.haroldpoi.dev alias only redirects there).
const sharedStaticBase = 'https://staseis.gr';
const metroUrl = '$sharedStaticBase/metro.json'; // metro, ISAP, tram: STASY GTFS + OSM tracks
const statsBase =
    'https://raw.githubusercontent.com/angelospk/staseis-rt/stats/v1';
// A folder per city on the stats branch (the web's STATS_DIRS): Athens in v1 itself, every other city in
// v1/<city id> (Thessaloniki, and the citybus.gr cities by slug: v1/patras).
String statsBaseOf(City c) =>
    c == City.athens ? statsBase : '$statsBase/${c.id}';
const railUrl = 'https://railway.gov.gr/api/public'; // suburban rail boards (docs/research/rail-data.md)
const municipalUrl = '$apiBase/v2/municipal'; // «Δημοτικά»: municipal routes and stops (OSM, ODbL)
const muniTimesUrl = '$sharedStaticBase/municipal-times.json'; // the timetables the web checked, built with it
typedef MuniData = ({Municipal data, List<MuniCard> cards});

const placesUrl = 'https://geocode.haroldpoi.dev/api'; // OSM geocoder: addresses, areas, shops, landmarks

const _ua = {
  'user-agent': 'athens-transit (github.com/angelospk/athens-transit-app)',
};

final _dateRe = RegExp(r'^\d{4}-\d{2}-\d{2}$'); // a day file name

/// A search result. [address] is null for an ordinary place, else what the numbered-address check found.
/// [number] is the requested house number for the warning; [requested] is the user's query when a street
/// fallback must keep the typed address after pin confirmation. [candidates] holds Cadastre declaration points.
typedef Place = ({
  String name,
  String detail,
  double lat,
  double lon,
  AddressCheck? address,
  String? number,
  String? requested,
  List<Pt>? candidates,
});

Place _place(
  String name,
  String detail,
  double lat,
  double lon, {
  AddressCheck? address,
  String? number,
  String? requested,
  List<Pt>? candidates,
}) => (
  name: name,
  detail: detail,
  lat: lat,
  lon: lon,
  address: address,
  number: number,
  requested: requested,
  candidates: candidates,
);

// Evidence must come from the address fields, never a POI title or the rank of the first hit.
final _addressQuery = RegExp(
  r'^(.+?)\s+(\d{1,4}(?:\s*[-–]\s*\d{1,4})?(?:\s*[α-ωa-z])?)(?:\s*,\s*([^,]+))?$',
  caseSensitive: false,
);
// Extra city/postal text (or the number first) is not safe to auto-select.
final _numberToken = RegExp(
  r'(?:^|\s)\d{1,4}(?:[-–]\d{1,4})?[α-ωa-z]?(?=\s|,|$)',
  caseSensitive: false,
);
final _letter = RegExp(r'[α-ωa-z]');
final _ordinalNumber = RegExp(
  r'^\d{1,4}(?:[-–]\d{1,4})?(?:ησ|οσ|ου|ων|εσ|οι|η|ο)$',
);
String _numberKey(Object? s) =>
    normStreet(s).replaceAll(' ', '').replaceAll('–', '-');
bool _isOrdinal(Object? s) => _ordinalNumber.hasMatch(_numberKey(s));
// Only a leading ordinal before a street name is a name/date («28η Οκτωβρίου»), never a suffix house number («Σταδίου 30Η»).
bool _leadingOrdinal(String text) {
  final m = RegExp(r'^(\S+)(?=\s+\S)').firstMatch(fold(text).trim());
  return m != null && _isOrdinal(m[1]);
}

bool _looksNumbered(String q) {
  final text = q.trim();
  if (_addressQuery.hasMatch(text)) return true;
  if (_leadingOrdinal(text) || !_letter.hasMatch(fold(text))) return false;
  return _numberToken.allMatches(fold(text)).any((m) => !_isOrdinal(m[0]));
}

String _numberIn(String text) {
  final folded = fold(text);
  for (final m in _numberToken.allMatches(folded)) {
    if (folded.substring(0, m.start).trim().isEmpty && _isOrdinal(m[0]))
      continue;
    return m[0]!.replaceAll(RegExp(r'\s+'), '');
  }
  return '';
}

// Greek and Latin lookalikes on signs are interchangeable, not sounds (30Η = 30H, 30Ι ≠ 30Y).
const _suffix = {
  'α': 'a',
  'β': 'b',
  'ε': 'e',
  'ζ': 'z',
  'η': 'h',
  'ι': 'i',
  'κ': 'k',
  'μ': 'm',
  'ν': 'n',
  'ο': 'o',
  'ρ': 'p',
  'τ': 't',
  'υ': 'y',
  'χ': 'x',
};
String _houseKey(Object? s) =>
    _numberKey(s)
        .replaceFirstMapped(RegExp(r'[α-ω]$'), (m) => _suffix[m[0]] ?? m[0]!);

bool _matchesAddress(RegExpMatch a, Map p, String cityId) {
  final places = [
    for (final x in [p['city'], p['district'], p['locality']])
      if (x is String && x.trim().isNotEmpty) x,
  ];
  return p['type'] != 'street' &&
      p['interpolated'] != true &&
      !(p['match'] is Map && p['match']['interpolated'] == true) &&
      p['osm_key'] != 'boundary' &&
      p['osm_value'] != 'bus_stop' &&
      matchStreet(
            a[1],
            p['street'],
            locality: a[3],
            candidatePlaces: places,
            city: cityId,
          ) !=
          null &&
      _houseKey(p['housenumber']) == _houseKey(a[2]) &&
      (a[3] == null || places.any((x) => sameLocality(cityId, x, a[3])));
}

({int count, List<Pt> candidates})? _declarationOf(Object? raw) {
  if (raw is! Map || raw['source'] != 'cadastre') return null;
  final count = raw['count'];
  if (count is! num || !count.isFinite || count != count.round() || count < 1)
    return null;
  final rawCandidates = raw['candidates'];
  if (rawCandidates is! List) return null;
  final candidates = <Pt>[];
  for (final c in rawCandidates) {
    if (c is! List || c.length != 2 || c[0] is! num || c[1] is! num) continue;
    final lat = (c[0] as num).toDouble(), lon = (c[1] as num).toDouble();
    if (!lat.isFinite || !lon.isFinite || lat.abs() > 90 || lon.abs() > 180)
      continue;
    candidates.add((lat, lon));
  }
  return candidates.isEmpty
      ? null
      : (count: count.toInt(), candidates: candidates);
}

typedef _Geocoded = ({List<Place> hits, Set<Place>? numbered});

// Words too common to tell two places apart («Πλατεία Ομονοίας» and «Πλατεία Κολωνακίου» are two places).
const _commonWords = {
  'πλατεια',
  'οδος',
  'λεωφορος',
  'αγιος',
  'αγια',
  'αγιοι',
  'αγιου',
  'αγιας',
  'νοσοκομειο',
  'γενικο',
  'πανεπιστημιο',
  'μουσειο',
  'παρκο',
  'σταση',
  'σταθμος',
  'δημος',
  'κεντρο',
  'παραλια',
  'λιμανι',
  'ανω',
  'κατω',
  'νεα',
  'νεο',
  'νεος',
  'παλαια',
  'square',
  'street',
  'avenue',
  'park',
  'museum',
  'hospital',
  'university',
  'station',
  'the',
};
final _wordSplit = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

Set<String> _tokens(String name) => {
  for (final w in fold(name).split(_wordSplit))
    if (w.length >= 4 && !_commonWords.contains(w)) w,
};

const _areaDetails = {'περιοχη', 'γειτονια', 'δημος'};

// One place in two lists: the same name within a distance fitted to the kind (an area's centre in the gazetteer
// and Tachyon can be up to ~1 km apart, while distinct campuses or branches of a POI > 500 m apart stay two),
// or a word of the name in common within 120 m.
bool _samePlace(Place a, Place b, {bool withinLocal = false}) {
  final d = distM((a.lat, a.lon), (b.lat, b.lon));
  if (fold(a.name) == fold(b.name)) {
    if (withinLocal) return d < 300;
    final area =
        _areaDetails.contains(fold(a.detail)) ||
        _areaDetails.contains(fold(b.detail));
    return d < (area ? 1000 : 500);
  }
  return d < 120 && _tokens(a.name).intersection(_tokens(b.name)).isNotEmpty;
}

/// The places of the app's gazetteer ([local], found in 0 ms) and Tachyon's ([remote], addresses and shops) in one
/// list of at most [max]: local first, then each remote place that is not one of them. Tachyon's own list is
/// already one row per place, so two remote rows are never merged (two shops of a chain stay two).
List<Place> mergePlaces(List<Place> local, List<Place> remote, {int max = 6}) {
  final out = <Place>[];
  for (final p in local) {
    if (out.length >= max) return out;
    if (!out.any((o) => _samePlace(o, p, withinLocal: true))) out.add(p);
  }
  final nLocal = out.length;
  for (final p in remote) {
    if (out.length >= max) break;
    if (!out.take(nLocal).any((o) => _samePlace(o, p))) out.add(p);
  }
  return out;
}

class ApiError implements Exception {
  ApiError(this.status, this.url, {this.errorCode});
  final int status;
  final String url;
  final String? errorCode;
  bool get rateLimited => status == 429;
  bool get warmingUp => status == 503 && errorCode == 'warming_up';
  @override
  String toString() => 'HTTP $status $url';
}

/// One row of `/v1/stops/{id}`: a live bus, or a timetable run (`source: "schedule"`).
class ServerArrival {
  const ServerArrival({
    required this.line,
    required this.variant,
    required this.headsign,
    required this.vehicle,
    required this.etaS,
    required this.at,
    required this.source,
    this.delayS,
    this.positionAt = 0,
    this.stopsAway,
    this.distanceM,
    this.tripId,
    this.atLow,
    this.atHigh,
    this.waiting = false,
  });
  final String line, variant, headsign, vehicle, source;
  final int etaS, at, positionAt;
  final int? delayS, stopsAway, distanceM;
  final String? tripId;

  /// The Unix seconds between which 8 in 10 such buses arrive ([atLow] <= [at] <= [atHigh]); both or neither.
  final int? atLow, atHigh;
  final bool waiting; // the bus has not left its first stop yet

  /// The app's arrival at server time [nowS] (seconds until [at], never past 0), or null for a timetable run
  /// or an arrival more than 60 s past its time (matching the web's GONE_MS). An [estimate] (a saved board)
  /// has no range and does not say the bus is still at its start.
  Arrival? toArrival(int nowS, {bool estimate = false}) {
    if (source == 'schedule') return null;
    final left = at - nowS;
    if (left < -60) return null;
    return Arrival(
      line: line,
      variant: variant,
      headsign: headsign,
      vehicleId: vehicle,
      etaS: left < 0 ? 0 : left,
      stopsLeft: stopsAway,
      delayS: delayS,
      positionAt: positionAt,
      estimate: estimate,
      distanceM: distanceM,
      lowS: estimate || atLow == null ? null : atLow! - nowS,
      highS: estimate || atHigh == null ? null : atHigh! - nowS,
      waiting: waiting && !estimate,
    );
  }
}

/// How long a disk-cached stop board stays usable when offline (seconds).
const stopBoardMaxAgeS = 3 * 3600;

/// The backend's stop board (`GET /v1/stops/{id}`).
class ServerStopBoard {
  const ServerStopBoard({
    required this.arrivals,
    required this.usual,
    required this.warming,
    required this.refreshing,
    required this.updatedAt,
    this.code,
    this.fromCache = false,
  });
  final List<ServerArrival> arrivals;
  final List<Map<String, dynamic>> usual;
  final bool warming, refreshing;
  final int updatedAt;
  final String? code;
  final bool fromCache;
  bool get pending => warming || refreshing;

  ServerStopBoard asCached() => fromCache
      ? this
      : ServerStopBoard(
          arrivals: arrivals,
          usual: usual,
          warming: warming,
          refreshing: refreshing,
          updatedAt: updatedAt,
          code: code,
          fromCache: true,
        );
}

ServerStopBoard? parseServerStopBoard(Object? body) {
  if (body is! Map || body['arrivals'] is! List) return null;
  int? integer(Object? v) => v is int ? v : (v is num ? v.round() : null);
  final arrivals = <ServerArrival>[];
  for (final row in body['arrivals'] as List) {
    if (row is! Map) continue;
    final line = row['line'], at = integer(row['at']);
    if (line is! String || line.isEmpty || at == null) continue;
    final tripId = row['trip_id'];
    final live = row['source'] != 'schedule';
    final low = integer(row['at_low']), high = integer(row['at_high']);
    final range =
        live && low != null && high != null && low <= at && at <= high;
    arrivals.add(
      ServerArrival(
        line: line,
        variant: row['variant'] is String ? row['variant'] as String : '',
        headsign: row['headsign'] is String ? row['headsign'] as String : '',
        vehicle: row['vehicle'] is String ? row['vehicle'] as String : '',
        etaS: integer(row['eta_s']) ?? 0,
        at: at,
        delayS: integer(row['delay_s']),
        positionAt: integer(row['position_at']) ?? 0,
        stopsAway: integer(row['stops_away']),
        distanceM: integer(row['distance_m']),
        tripId: tripId is String && tripId.isNotEmpty ? tripId : null,
        source: live ? 'live' : 'schedule',
        atLow: range ? low : null,
        atHigh: range ? high : null,
        waiting: live && row['waiting'] == true,
      ),
    );
  }
  final rawCode = body['stop'] is Map ? body['stop']['code'] : null;
  final code = rawCode is String && rawCode.isNotEmpty ? rawCode : null;
  return ServerStopBoard(
    arrivals: arrivals,
    usual: [
      for (final u in body['usual'] is List ? body['usual'] as List : const [])
        if (u is Map) Map<String, dynamic>.from(u),
    ],
    warming: body['warming'] == true,
    refreshing: body['refreshing'] == true,
    updatedAt: integer(body['updated_at']) ?? 0,
    code: code,
  );
}

class Api {
  Api({
    http.Client? client,
    DiskCache? cache,
    this.city = City.athens,
    int? tileTtlMs,
    int Function()? clockMs,
    int Function()? monoMs,
  }) : _client = DiagClient(
         client ?? http.Client(),
       ), // every request in the feedback's log (diag.dart)
       _cache = cache ?? DiskCache(),
       tileTtlMs = tileTtlMs ?? 10000,
       _tileTtlExplicit = tileTtlMs != null,
       _clockMs = clockMs ?? (() => DateTime.now().millisecondsSinceEpoch),
       _monoOverride = monoMs ?? clockMs {
    net.addListener(() {
      if (net.value) _networkRecoveries++;
    });
  }

  final http.Client _client;
  final DiskCache _cache;
  final City city;

  /// How long a vehicle tile is served again without a request (the map and a stop's other lines ask
  /// for the same z 13 tiles seconds apart). 0: only a request in flight is shared.
  final int tileTtlMs;
  final bool _tileTtlExplicit;
  final int Function() _clockMs;
  final int Function()? _monoOverride;
  final _monoWatch = Stopwatch()..start();
  int _monoMs() => _monoOverride?.call() ?? _monoWatch.elapsedMilliseconds;
  final clock = ClockOffset();

  /// Server-corrected Unix ms/s (core/clock.dart).
  int get nowMs => _clockMs() + clock.ms;
  int get nowS => nowMs ~/ 1000;

  void _observe(
    http.Response r,
    int updatedAt,
    int nextUpdateAt,
    int wallMs,
    int monoMs,
  ) {
    final raw = r.headers['date'];
    int? dateMs;
    if (raw != null) {
      try {
        dateMs = HttpDate.parse(raw).millisecondsSinceEpoch;
      } catch (_) {
        /* not an HTTP date */
      }
    }
    clock.observe(nextUpdateAt, updatedAt, wallMs, monoMs, dateMs: dateMs);
  }

  // One disk cache for every city: Athens keeps the file names it had, the others get their own.
  String _key(String key) => city == City.athens ? key : '${city.id}_$key';

  Future<void> clearCache() {
    _tiles.clear();
    _schedules.clear();
    _storedDaysGen++;
    _storedDays.clear();
    _storedDayCache.clear();
    _qualityDayCache.clear();
    _dayFileFlights.clear();
    return _cache.clear();
  }

  // A citybus.gr day file names its lines with the city code in front («pat:101»); the app's line ids are
  // «101» (as Athens's «040»), so the prefix is cut once, where the file comes in.
  Object? _own(Object? j) =>
      city.code == null ? j : stripLinePrefix(j, '${city.code}:');

  /// A stop report to the web's Apps Script (feedback.dart): true only when it answered {ok: true}.
  Future<bool> sendFeedback({
    required String text,
    required String version,
    required String page,
    required String ua,
  }) async => (await sendReport(
    feedbackPayload(text: text, version: version, page: page, ua: ua),
  )).ok;

  /// Feedback from «Σχετικά» (feedback.dart).
  Future<FeedbackResult> sendReport(Map<String, Object?> payload) =>
      postFeedback(_client, payload, headers: _ua);

  /// «Τι νέο»: the app's GitHub Releases, newest first (releases.dart).
  Future<List<Release>> releases() async {
    final r = await _client
        .get(
          Uri.parse(releasesUrl),
          headers: {..._ua, 'accept': 'application/vnd.github+json'},
        )
        .timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) throw ApiError(r.statusCode, releasesUrl);
    return parseReleases(jsonDecode(utf8.decode(r.bodyBytes)));
  }

  /// The App Store lookup for the update prompt (app_update.dart): the first result for this bundle, or null.
  Future<Map<String, dynamic>?> appStoreLookup() async {
    final r = await _client
        .get(Uri.parse(appStoreLookupUrl), headers: _ua)
        .timeout(const Duration(seconds: 10));
    if (r.statusCode != 200) throw ApiError(r.statusCode, appStoreLookupUrl);
    final body = jsonDecode(utf8.decode(r.bodyBytes));
    if (body is! Map) return null;
    final results = body['results'];
    if (results is! List || results.isEmpty) return null;
    final first = results.first;
    if (first is! Map || first['bundleId'] != 'gr.staseis.app') return null;
    return Map<String, dynamic>.from(first);
  }

  /// false while the network is down: the last request could not connect. Any answer sets it back.
  final net = ValueNotifier<bool>(true);
  int _networkRecoveries = 0;
  int get networkRecoveries => _networkRecoveries;

  // The last good answer of /v1/status (null before the first good one).
  final serverStatus = ValueNotifier<ServerStatus?>(null);
  Timer? _statusTimer;

  Future<dynamic> _get(
    String url, {
    Duration timeout = const Duration(seconds: 15),
    void Function(http.Response r, int wallMs, int monoMs)? onResponse,
    int offIsolateBytes = bigJsonBytes,
  }) async {
    final http.Response r;
    try {
      r = await _client.get(Uri.parse(url), headers: _ua).timeout(timeout);
    } on SocketException {
      net.value = false;
      rethrow;
    } on TimeoutException {
      net.value = false;
      diag.error(
        'timeout ${diagWhere(Uri.parse(url))}',
      ); // the client never saw it end
      rethrow;
    } on http.ClientException {
      net.value = false;
      rethrow;
    }
    net.value = true;
    if (r.statusCode != 200) {
      String? errorCode;
      try {
        final body = jsonDecode(utf8.decode(r.bodyBytes));
        if (body is Map && body['error'] is String)
          errorCode = body['error'] as String;
      } catch (_) {
        /* not JSON */
      }
      throw ApiError(r.statusCode, url, errorCode: errorCode);
    }
    onResponse?.call(r, _clockMs(), _monoMs());
    final bytes = r.bodyBytes;
    if (bytes.length > offIsolateBytes) {
      return _decodeBytesOff(bytes);
    }
    return jsonDecode(utf8.decode(bytes));
  }

  // The disk copies, for the offline pack (offline_pack.dart). Keys are this city's own.
  Future<dynamic> readSaved(String key) => _cache.read(_key(key));
  Future<void> writeSaved(String key, Object? json) =>
      _cache.write(_key(key), json);
  Future<void> removeSaved(String key) => _cache.remove(_key(key));
  Future<List<String>> savedKeys(String prefix) async {
    final p = _key(prefix), cut = _key('').length;
    return [for (final k in await _cache.keys(p)) k.substring(cut)];
  }

  // Static files change only with a new GTFS. The current version comes from /v1/status (or from a fresh
  // lines.json / trips.json this session); a saved copy under another version is bypassed online and kept as
  // the offline fallback. Offline, or when the version cannot be read, the saved copy is served at once and
  // refreshed behind with ETag/If-None-Match once past [staticTtlMs].
  String? _gtfsVersion;
  int? _gtfsCheckedAt; // when _gtfsVersion was last confirmed by /v1/status
  int _gtfsGen = 0; // bumped by fresh payloads, which stay authoritative over a slower status reply
  Future<void>? _statusFlight;
  int _statusRetryAt =
      0; // static revalidation backs off after a failed status request

  static String? _payloadVersion(Object? j) {
    if (j is! Map) return null;
    final v = j['gtfs_version'] ?? j['v'];
    return v is String && v.trim().isNotEmpty ? v.trim() : null;
  }

  void _rememberGtfs(Object? j) {
    final v = _payloadVersion(j);
    if (v != null) {
      _gtfsVersion = v;
      _gtfsCheckedAt = _clockMs();
      _gtfsGen++;
    }
  }

  Future<String?> _currentGtfs({bool revalidate = false}) async {
    if (!net.value) return null; // offline: keep the saved copies
    if (_gtfsVersion case final v?) {
      if (!revalidate) return v;
      final at = _gtfsCheckedAt;
      if (at != null && _clockMs() - at < staticTtlMs) return v;
    }
    if (_clockMs() < _statusRetryAt) return _gtfsVersion;
    await _statusOnce().timeout(const Duration(seconds: 2), onTimeout: () {});
    return _gtfsVersion;
  }

  /// One /v1/status request at a time, shared by the 60 s poll and static GTFS revalidation.
  /// A good answer updates both the status surface and the static GTFS version/freshness; a failure
  /// keeps the last good status and briefly backs off static revalidation.
  Future<void> _statusOnce() async {
    final flight = _statusFlight ??= () async {
      final gen = _gtfsGen;
      try {
        final j = (await _get('${city.api}/v1/status')) as Map<String, dynamic>;
        _statusRetryAt = 0;
        serverStatus.value = ServerStatus.fromJson(j);
        final v = _payloadVersion(j);
        if (v != null && _gtfsGen == gen) {
          _gtfsVersion = v;
          _gtfsCheckedAt = _clockMs();
          _gtfsGen++;
        }
      } catch (_) {
        _statusRetryAt = _clockMs() + 30 * 1000;
      }
    }();
    try {
      await flight;
    } finally {
      if (identical(_statusFlight, flight)) _statusFlight = null;
    }
  }

  static String _staticVersionKey(String k) => 'gtfsver_$k';

  /// Saves [j] under its own GTFS version (or [version] for an unversioned payload). [saveLineStatic]
  /// awaits this for the offline pack; live fetches use [_fetchStatic], where a failed save is ignored.
  Future<void> _saveStatic(
    String k,
    Object? j, {
    String? version,
    http.Response? resp,
  }) async {
    final vk = _staticVersionKey(k);
    final v = _payloadVersion(j) ?? version;
    if (resp != null) {
      await _cache.writeBytes(k, resp.bodyBytes);
      final newEtag = resp.headers['etag'];
      _cache.writeMeta(k, {'etag': ?newEtag, 'fetchedAt': _clockMs()}).ignore();
    } else {
      await _cache.write(k, j);
    }
    try {
      if (v != null) {
        await _cache.write(vk, v);
      } else {
        _cache.remove(vk).ignore();
      }
    } catch (_) {
      /* marker is advisory: a missing marker refreshes the saved copy next session */
    }
  }

  Future<dynamic> _fetchStatic(String k, String url, {String? version}) async {
    http.Response? resp;
    final j = await _get(url, onResponse: (r, _, _) => resp = r);
    _rememberGtfs(j);
    try {
      await _saveStatic(k, j, version: version, resp: resp);
    } catch (_) {
      /* a cache write must not hide a fresh live answer */
    }
    return j;
  }

  Future<dynamic> _static(String key, String url) async {
    final k = _key(key), vk = _staticVersionKey(k);
    final saved = await _cache.read(k);
    if (saved != null) {
      final savedV = _payloadVersion(saved) ?? await _cache.read(vk);
      final meta = await _cache.readMeta(k);
      final fetchedAt = meta?['fetchedAt'];
      final hasFetchedAt = fetchedAt is num;
      final fresh =
          hasFetchedAt && _clockMs() - fetchedAt.toInt() < staticTtlMs;
      final stale = !fresh;
      final current = await _currentGtfs(revalidate: stale);
      if (current != null && savedV != current) {
        // A new GTFS: never use the previous deploy's copy online; offline still falls back to it.
        try {
          return await _fetchStatic(k, url, version: current);
        } catch (_) {
          return saved;
        }
      }
      if (stale && net.value) {
        _refreshStatic(
          key,
          k,
          url,
          etag: meta?['etag'] as String?,
          version: current ?? (savedV is String ? savedV : null),
        ).ignore();
      }
      return saved;
    }
    return _fetchStatic(k, url, version: _gtfsVersion);
  }

  Future<void> _refreshStatic(
    String key,
    String k,
    String url, {
    String? etag,
    String? version,
  }) async {
    final headers = <String, String>{
      ..._ua,
      if (etag != null && etag.isNotEmpty) 'if-none-match': etag,
    };
    final http.Response r;
    try {
      r = await _client
          .get(Uri.parse(url), headers: headers)
          .timeout(const Duration(seconds: 15));
    } on SocketException {
      net.value = false;
      return;
    } on TimeoutException {
      net.value = false;
      return;
    } on http.ClientException {
      net.value = false;
      return;
    }
    net.value = true;
    if (r.statusCode == 304) {
      await _cache
          .writeMeta(k, {
            'etag': r.headers['etag'] ?? etag,
            'fetchedAt': _clockMs(),
          })
          .catchError((_) {});
      return;
    }
    if (r.statusCode != 200) return;
    final bytes = r.bodyBytes;
    await _cache.writeBytes(k, bytes).catchError((_) {});
    final newEtag = r.headers['etag'];
    await _cache
        .writeMeta(k, {'etag': ?newEtag, 'fetchedAt': _clockMs()})
        .catchError((_) {});
    if (version != null) {
      await _cache.write(_staticVersionKey(k), version).catchError((_) {});
    }
    _memo.remove(key);
    _memoAt.remove(key);
    if (key == 'municipal' || key == 'muni_times') {
      _memo.remove('muni');
      _memoAt.remove('muni');
    }
    if (key.startsWith('stop_code_')) {
      _memo.remove('stopCode_${key.substring(10)}');
      _memoAt.remove('stopCode_${key.substring(10)}');
    }
  }

  // One request per key at a time; a failed one is forgotten so the next call tries again.
  final _memo = <String, Future<Object?>>{};
  final _memoAt = <String, int>{};
  Future<T> _once<T>(String key, Future<T> Function() make, {int? ttlMs}) {
    if (ttlMs != null && _memo.containsKey(key)) {
      final at = _memoAt[key];
      if (at != null && _clockMs() - at >= ttlMs) {
        _memo.remove(key);
        _memoAt.remove(key);
      }
    }
    final old = _memo[key];
    if (old != null) return old as Future<T>;
    final f = make();
    _memo[key] = f;
    f.then(
      (_) {
        if (identical(_memo[key], f)) _memoAt[key] = _clockMs();
      },
      onError: (_) {
        if (identical(_memo[key], f)) {
          _memo.remove(key);
          _memoAt.remove(key);
        }
      },
    );
    return f;
  }

  /// The exact code on a stop sign, from the public Stop. Internal GTFS ids are not codes.
  Future<String?> publicStopCode(String id) => _once('stopCode_$id', () async {
    final ownId = id.contains(':') ? id : '${city.ns}:$id';
    final j = await _static(
      'stop_code_$id',
      '${city.api}/v2/stops/${Uri.encodeComponent(ownId)}',
    );
    final code = (j as Map)['stop']?['code'];
    return code is String && code.isNotEmpty ? code : null;
  });

  Future<List<LineInfo>> lines() => _once(
    'lines',
    () => _static('lines', '${city.static}/lines.json').then(parseLines),
    ttlMs: staticTtlMs,
  );

  // A new day every day: the network first (each time the screen opens), the disk copy only without one.
  Future<DayStats> stats() async {
    Object? raw;
    try {
      raw = await _get('${statsBaseOf(city)}/latest.json');
      await _cache.write(_key('stats'), raw);
    } on ApiError catch (e) {
      if (e.status == 404) {
        await _cache.remove(_key('stats')).catchError((_) {});
        rethrow;
      }
      raw = await _cache.read(_key('stats'));
      if (raw == null) rethrow;
    } catch (_) {
      raw = await _cache.read(_key('stats'));
      if (raw == null) rethrow;
    }
    final j = _own(raw) as Map<String, dynamic>;
    if (j['version'] != 1 || (j['hours'] as List?)?.length != 24)
      throw const FormatException('stats: unknown format');
    return DayStats.fromJson(j);
  }

  /// Last week's arrival accuracy. Optional: any failure (404, no network, bad file) is null.
  Future<EtaAccuracy?> etaAccuracy() async {
    try {
      return parseAccuracy(
        await _get(etaAccuracyUrl, timeout: const Duration(seconds: 10)),
      );
    } catch (_) {
      return null;
    }
  }

  static const _storedDaysBatchSize = 6;
  static const _storedDaysTtlMs = 3600 * 1000;
  int _storedDaysGen = 0;
  final _storedDays = <int, ({int at, Future<List<DayStats>> load})>{};
  final _storedDayCache = <String, DayStats>{};
  final _qualityDayCache = <String, Map<String, dynamic>>{};
  final _dayFileFlights = <String, Future<_LoadedDay>>{};

  // The newest complete stored days, oldest first. A day file never changes, so a saved copy is not
  // fetched again. Fetch newest dates first in bounded batches and stop once [max] complete days
  // are collected, skipping missing, broken, or partial files without reducing the returned count.
  Future<List<DayStats>> storedDays({int max = longDays}) {
    if (max <= 0) return Future.value(const <DayStats>[]);
    final kept = _storedDays[max];
    if (kept != null && _monoMs() - kept.at < _storedDaysTtlMs) {
      return kept.load;
    }
    final gen = _storedDaysGen;
    final load = _loadStoredDays(max);
    _storedDays[max] = (at: _monoMs(), load: load);
    load.then(
      (_) {
        if (_storedDaysGen != gen && identical(_storedDays[max]?.load, load)) {
          _storedDays.remove(max);
        }
      },
      onError: (_) {
        if (identical(_storedDays[max]?.load, load)) _storedDays.remove(max);
      },
    );
    return load;
  }

  Future<List<DayStats>> _loadStoredDays(int limit) async {
    final index = await _get('${statsBaseOf(city)}/index.json');
    final listed = index is Map<String, dynamic> ? index['days'] : null;
    if (listed is! List) {
      throw const FormatException('stats: unknown index format');
    }
    final dates = {
      for (final d in listed)
        if (d is String && _dateRe.hasMatch(d)) d,
    }.toList()..sort((a, b) => b.compareTo(a));
    final collected = <DayStats>[];
    for (var start = 0; start < dates.length && collected.length < limit;) {
      final take = min(_storedDaysBatchSize, limit - collected.length);
      final batch = dates.skip(start).take(take);
      start += take;
      final days = await Future.wait(batch.map(_storedDay));
      for (final d in days) {
        if (d != null) {
          collected.add(d);
          if (collected.length >= limit) break;
        }
      }
    }
    return collected.reversed.toList();
  }

  // Shared raw day-file loader for both storedDays and qualityDay/qualityDayOn.
  // Deduplicates concurrent in-flight loads per date, reads/writes city-scoped DiskCache entries
  // under stats_day_$date (off-isolate via DiskCache._isBigKey), and only persists valid complete days.
  Future<_LoadedDay> _dayFile(String date) {
    final inflight = _dayFileFlights[date];
    if (inflight != null) return inflight;
    final gen = _storedDaysGen;
    final load = _loadDayFile(date, gen);
    _dayFileFlights[date] = load;
    load.then(
      (day) {
        if (identical(_dayFileFlights[date], load)) {
          _dayFileFlights.remove(date);
        }
        if (day.stats != null && _storedDaysGen == gen) {
          _storedDayCache[date] = day.stats!;
        }
      },
      onError: (_) {
        if (identical(_dayFileFlights[date], load)) {
          _dayFileFlights.remove(date);
        }
      },
    );
    return load;
  }

  Future<_LoadedDay> _loadDayFile(String date, int gen) async {
    final key = _key('stats_day_$date');
    Object? j = await _cache.read(key);
    http.Response? resp;
    if (j == null) {
      try {
        j = await _get(
          '${statsBaseOf(city)}/days/$date.json',
          onResponse: (r, _, _) => resp = r,
          offIsolateBytes: _storedDayOffIsolateBytes,
        );
      } on ApiError catch (e) {
        if (e.status == 404) return (raw: null, stats: null);
        rethrow;
      } on FormatException {
        return (
          raw: null,
          stats: null,
        ); // a malformed day file is skipped, not fatal
      }
    }
    final loaded = await _parseDayFileOff(j, date, city.code);
    if (loaded.stats != null && resp != null && _storedDaysGen == gen) {
      await _cache
          .writeBytes(key, resp!.bodyBytes)
          .catchError((_) {}); // a failed save must not fail the fetch
    }
    return loaded;
  }

  // A day file as docs/API.md describes it: null when it is missing, broken or partial.
  Future<DayStats?> _storedDay(String date) {
    final cached = _storedDayCache[date];
    if (cached != null) return Future.value(cached);
    return _loadStoredDay(date);
  }

  Future<DayStats?> _loadStoredDay(String date) async =>
      (await _dayFile(date)).stats;

  ({int at, Future<Map<String, LineReliabilityData>> load})? _reliability;

  /// Every Athens line's trips that were not seen, from the backend's central file (the web's
  /// centralReliability): kept for an hour. Throws when it cannot be read; a failure is not kept.
  Future<Map<String, LineReliabilityData>> reliability() {
    final kept = _reliability;
    if (kept != null && _monoMs() - kept.at < 3600 * 1000) return kept.load;
    final load = _get(
      '$statsBase/reliability.json',
      timeout: const Duration(seconds: 10),
    ).then(parseReliability);
    _reliability = (at: _monoMs(), load: load);
    load.then(
      (_) {},
      onError: (_) {
        if (identical(_reliability?.load, load)) _reliability = null;
      },
    );
    return load;
  }

  // The line card's quality pill (core/quality.dart): yesterday's day file, or the day before's while
  // yesterday's is not written yet (mornings, until about 13:00). Raw: the pill reads `headways` and
  // `origin_otp`, which DayStats leaves out. Only the cities with stats; null when neither day exists.
  Future<({Map<String, dynamic> day, bool yesterday})?> qualityDay() async {
    if (!city.stats) return null;
    final w = athensWall(DateTime.now().toUtc());
    String ago(int n) => DateTime.utc(
      w.year,
      w.month,
      w.day - n,
    ).toIso8601String().substring(0, 10);
    for (final n in const [1, 2]) {
      final day = await _qualityDay(ago(n));
      if (day != null) return (day: day, yesterday: n == 1);
    }
    return null;
  }

  /// The day file of [date] (the 7-day detail of the quality pill); null when it is not written. Shares
  /// the session cache of [qualityDay]; a failed fetch throws and is asked again next time.
  Future<Map<String, dynamic>?> qualityDayOn(String date) =>
      city.stats ? _qualityDay(date) : Future.value(null);

  // A written day file never changes: kept for the session and persisted to DiskCache when complete.
  // A missing one (yesterday's, in the morning) is not kept, so a card opened later finds it once it is written.
  Future<Map<String, dynamic>?> _qualityDay(String date) {
    final cached = _qualityDayCache[date];
    if (cached != null) return Future.value(cached);
    final gen = _storedDaysGen;
    return _dayFile(date).then((loaded) {
      final raw = loaded.raw;
      if (raw != null && _storedDaysGen == gen) {
        _qualityDayCache[date] = raw;
      }
      return raw;
    });
  }

  // One request for timed trips from the backend's planner (/v2/plan, CONTRACT §9): up to three, with
  // changes. No plan: its HTTP status (0: no answer) says whether asking again is worth it (planRetrying).
  Future<PlanTry> planTry(
    Pt from,
    Pt to, {
    int? afterS,
    bool last = false,
    Set<PlanMode> modes = PlanMode.all,
  }) async {
    if (!city.plan) return (plan: null, status: 404);
    try {
      return (
        plan: parsePlan(
          await _get(
            planUrl(
              city.api,
              from,
              to,
              afterS: afterS,
              last: last,
              modes: modes,
            ),
          ),
        ),
        status: 200,
      );
    } on ApiError catch (e) {
      return (plan: null, status: e.status);
    } on SocketException {
      return (plan: null, status: 0);
    } on TimeoutException {
      return (plan: null, status: 0);
    } on http.ClientException {
      return (plan: null, status: 0);
    }
  }

  /// Service disruptions and notices from `/v2/alerts` (CONTRACT rev 13).
  Future<AlertsData> alerts() async {
    final j = await _get(
      '${city.api}/v2/alerts',
      timeout: const Duration(seconds: 10),
    );
    return parseAlerts(j);
  }

  /// The current boarding predictions, without the static stop cache.
  Future<List<Boarding>?> boardings(String stop) async {
    try {
      return parseBoardings(
        await _get('${city.api}/v2/stops/${Uri.encodeComponent(stop)}'),
      );
    } catch (_) {
      return null;
    }
  }

  Future<List<PlanArrival>> plannerArrivals(String stop) async {
    try {
      return parsePlanArrivals(
        await _get(
          '${city.api}/v2/stops/${Uri.encodeComponent(stop)}',
          timeout: const Duration(milliseconds: 2500),
        ),
      );
    } on Exception {
      return const [];
    }
  }

  final _stopBoards = <String, ({ServerStopBoard board, int until})>{};
  final _stopBoardFlights = <String, Future<ServerStopBoard?>>{};

  ServerStopBoard? _freshCachedStopBoard(ServerStopBoard? b) {
    if (b == null || b.pending || b.updatedAt <= 0) return null;
    if (nowS - b.updatedAt > stopBoardMaxAgeS) return null;
    return b.asCached();
  }

  Future<ServerStopBoard?> _cachedStopBoard(String stopId) async {
    final mem = _freshCachedStopBoard(_stopBoards[stopId]?.board);
    if (mem != null) return mem;
    try {
      final raw = await _cache.read(_key('stop_$stopId'));
      return _freshCachedStopBoard(parseServerStopBoard(raw));
    } catch (_) {
      return null;
    }
  }

  /// The stop's board from `/v1/stops/{id}` (CONTRACT rev 22): cached for 15 s when settled, never when
  /// warming or refreshing (the caller retries those in 2 s). Settled boards are persisted to disk so
  /// offline visits keep counting down from the last snapshot for up to 3 hours.
  Future<ServerStopBoard?> stopBoard(String stopId) {
    final hit = _stopBoards[stopId];
    if (hit != null && _monoMs() < hit.until) return Future.value(hit.board);
    final flight = _stopBoardFlights[stopId];
    if (flight != null) return flight;
    final f = () async {
      try {
        final raw = await _get(
          '${city.api}/v1/stops/${Uri.encodeComponent(stopId)}',
          timeout: const Duration(seconds: 10),
        );
        final b = parseServerStopBoard(raw);
        if (b != null) {
          _stopBoards[stopId] = (
            board: b,
            until: b.pending ? 0 : _monoMs() + 15000,
          );
          if (!b.pending && b.updatedAt > 0) {
            await _cache.write(_key('stop_$stopId'), raw).catchError((_) {});
          }
          return b;
        }
        return null;
      } on ApiError catch (e) {
        if (e.warmingUp) {
          return const ServerStopBoard(
            arrivals: [],
            usual: [],
            warming: true,
            refreshing: false,
            updatedAt: 0,
          );
        }
        if (e.status == 0 || e.status >= 500)
          return await _cachedStopBoard(stopId);
        return null;
      } catch (_) {
        return await _cachedStopBoard(stopId);
      }
    }();
    _stopBoardFlights[stopId] = f;
    f.whenComplete(() {
      if (identical(_stopBoardFlights[stopId], f))
        _stopBoardFlights.remove(stopId);
    }).ignore();
    return f;
  }

  Future<TripIndex> trips() => _once(
    'trips',
    () => _static('trips', city.trips).then(_parseTripIndexOff),
    ttlMs: staticTtlMs,
  );

  /// Fetches the stop index straight from the network (bypassing stale-while-revalidate caches) and
  /// updates both caches, used when the push server answers 409 `old` (#66).
  Future<TripIndex> freshTrips() async {
    final j = await _fetchStatic(
      _key('trips'),
      city.trips,
      version: _gtfsVersion,
    );
    final ix = await _parseTripIndexOff(j);
    _memo['trips'] = Future<TripIndex>.value(ix);
    _memoAt['trips'] = _clockMs();
    return ix;
  }

  /// The offline pack: the line's static file fetched now (not the disk copy), saved and remembered.
  Future<void> saveLineStatic(String line) async {
    final version = _gtfsVersion;
    http.Response? resp;
    final j = await _get(
      '${city.static}/lines/${Uri.encodeComponent(line)}.json',
      onResponse: (r, _, _) => resp = r,
    );
    _rememberGtfs(j);
    await _saveStatic(_key('line_$line'), j, version: version, resp: resp);
    _memo['line_$line'] = Future<LineStatic>.value(
      await _parseLineStaticOff(j),
    ); // typed: lineStatic() casts it back
    _memoAt['line_$line'] = _clockMs();
  }

  Future<LineStatic> lineStatic(String line) => _once(
    'line_$line',
    () => _static(
      'line_$line',
      '${city.static}/lines/${Uri.encodeComponent(line)}.json',
    ).then(_parseLineStaticOff),
    ttlMs: staticTtlMs,
  );

  /// The municipal lines, one card each, with their timetables; null while the backend has no routes.
  /// A timetable file that fails to load leaves the lines without times, never without the lines.
  Future<MuniData?> muni() => _once('muni', () async {
    final d = parseMunicipal(
      await _static('municipal', '${city.api}/v2/municipal'),
    );
    if (d == null) return null;
    final t = await _static(
      'muni_times',
      muniTimesUrl,
    ).then(parseMuniTimes).catchError((_) => const <MuniTable>[]);
    return (data: d, cards: muniCards(d, t));
  }, ttlMs: staticTtlMs);

  // GeoJSON-ready raw data: {lines: [{id, name, color, paths: [[[lon, lat]...]...]}], stations: [...]}.
  Future<Map<String, dynamic>> metro() => _once(
    'metro',
    () async => (await _static('metro', metroUrl)) as Map<String, dynamic>,
    ttlMs: staticTtlMs,
  );

  Future<LineLive> live(String line, {Duration? timeout}) async {
    http.Response? resp;
    var wall = 0, mono = 0;
    final j = await _get(
      '${city.api}/v1/lines/${Uri.encodeComponent(line)}',
      timeout: timeout ?? const Duration(seconds: 15),
      onResponse: (r, w, m) {
        resp = r;
        wall = w;
        mono = m;
      },
    );
    if (resp != null) {
      unawaited(
        _cache
            .writeBytes(_key('live_$line'), resp!.bodyBytes)
            .catchError((_) {}),
      );
    } else {
      unawaited(_cache.write(_key('live_$line'), j).catchError((_) {}));
    }
    final l = LineLive.fromJson(j);
    if (resp != null) _observe(resp!, l.updatedAt, l.nextUpdateAt, wall, mono);
    return l;
  }

  // The last live copy of a line, for the offline estimate.
  Future<LineLive?> savedLive(String line) async {
    final j = await _cache.read(_key('live_$line'));
    return j == null ? null : LineLive.fromJson(j);
  }

  /// The line's vehicles with their live levels and its slow segments (contract rev 23):
  /// the HTTP status (0 for a network error or a timeout) and the decoded body. Never throws: the caller keeps its
  /// last good answer while this one fails (core/held.dart).
  Future<({int status, Object? body})> lineQualityRaw(String line) async {
    final url =
        '${city.api}/v2/lines/${Uri.encodeComponent('${city.ns}:$line')}/vehicles';
    try {
      final r = await _client
          .get(Uri.parse(url), headers: _ua)
          .timeout(const Duration(seconds: 10));
      Object? body;
      try {
        body = jsonDecode(utf8.decode(r.bodyBytes));
      } catch (_) {
        /* an HTML error page */
      }
      return (status: r.statusCode, body: body);
    } catch (_) {
      return (status: 0, body: null);
    }
  }

  /// Parses a vehicle from `/v2` (nested `position: { lat, lon, bearing, at, kind }`) or `/v1` (flat `lat`/`lon`).
  static Vehicle? parsePlannedVehicle(Object? raw, String line) {
    if (raw is! Map) return null;
    final v = Map<String, dynamic>.from(raw);
    final pos = v['position'] is Map ? v['position'] as Map : null;
    final lat = pos != null ? pos['lat'] : v['lat'];
    final lon = pos != null ? pos['lon'] : v['lon'];
    if (lat is! num || lon is! num || !lat.isFinite || !lon.isFinite)
      return null;
    final motion = v['motion'] is Map ? v['motion'] as Map : null;
    final normalized = <String, dynamic>{
      ...v,
      'lat': lat.toDouble(),
      'lon': lon.toDouble(),
      if (pos != null && pos['bearing'] is num) 'bearing': pos['bearing'],
      if (pos != null && pos['at'] is num) 'position_at': pos['at'],
      if (motion != null) ...{
        if (v['path'] == null && motion['path'] is List) 'path': motion['path'],
        if (v['path_beyond'] == null && motion['path_beyond'] is List)
          'path_beyond': motion['path_beyond'],
        if (v['path_stops'] == null && motion['path_stops'] is List)
          'path_stops': motion['path_stops'],
        if (v['path_speeds'] == null && motion['path_speeds'] is List)
          'path_speeds': motion['path_speeds'],
        if (v['along_m'] == null && motion['along_m'] is num)
          'along_m': motion['along_m'],
      },
    };
    final shortLine = line.contains(':')
        ? line.substring(line.indexOf(':') + 1)
        : line;
    return Vehicle.fromJson(normalized).withLine(shortLine);
  }

  /// The vehicle named by a v2 boarding prediction. Timetable-only runs may have no position.
  Future<Vehicle?> plannedVehicle(PlanVehicle tracked) async {
    var id = tracked.id;
    final (stop, run) = (tracked.stop, tracked.run);
    if (stop != null && run != null) {
      final rows = await boardings(stop);
      if (rows != null) {
        final match = rows.where((row) => row.run == run).firstOrNull;
        if (match?.cancelled == true) return null;
        if (match != null && match.live && match.vehicle != null) {
          id = match.vehicle;
        }
      }
    }
    if (id == null) return null;
    final nativeId = id.contains(':') ? id.substring(id.indexOf(':') + 1) : id;
    final shortLine = tracked.line.contains(':')
        ? tracked.line.substring(tracked.line.indexOf(':') + 1)
        : tracked.line;
    final endpoint = switch (tracked.mode) {
      'suburban' || 'rail' => '/v2/vehicles/suburban',
      'metro' || 'tram' => '/v2/vehicles/rail',
      _ => '/v2/lines/${Uri.encodeComponent(tracked.line)}/vehicles',
    };
    try {
      final data = await _get('${city.api}$endpoint');
      final vehicles = data is Map ? data['vehicles'] : null;
      if (vehicles is List) {
        final match =
            vehicles.whereType<Map>().where((v) => v['id'] == id).firstOrNull ??
            vehicles.whereType<Map>().where((v) {
              final vid = v['id'];
              return vid is String &&
                  (vid == nativeId || vid.endsWith(':$nativeId'));
            }).firstOrNull;
        final parsed = parsePlannedVehicle(match, tracked.line);
        if (parsed != null) return parsed;
      }
    } catch (_) {
      /* fall back to cached live position below */
    }
    // Seamless offline / GPS-lag fallback: keep last cached position for bus lines until the next fix arrives.
    if (tracked.mode != 'suburban' &&
        tracked.mode != 'rail' &&
        tracked.mode != 'metro' &&
        tracked.mode != 'tram') {
      try {
        final saved = await savedLive(shortLine);
        final cached = saved?.vehicles
            .where((v) => v.id == id || v.id == nativeId)
            .firstOrNull;
        if (cached != null) return cached.withLine(shortLine);
      } catch (_) {
        /* no cached vehicle */
      }
    }
    return null;
  }

  // z/x/y -> the answer and when it expires. A failed one is dropped at once, so the next call asks
  // again and an offline error is never served.
  final _tiles = <String, _CachedTile>{};
  final _rng = Random();
  static const _tileFloorMs = 5000;

  // tileTtlMs stays the flat fallback only when explicitly set by a caller/test.
  bool get _fixedTileTtl => _tileTtlExplicit;

  Future<VehicleTile> tile(int z, int x, int y) {
    final k = '$z/$x/$y', nowWall = _clockMs(), nowMono = _monoMs();
    final hit = _tiles[k];
    if (hit != null && !hit.expired(nowWall, nowMono, tileTtlMs)) return hit.f;
    _tiles.removeWhere(
      (_, e) => e.expired(nowWall, nowMono, tileTtlMs),
    ); // old tiles of a view left behind
    final f = _tile(z, x, y);
    _tiles[k] = _CachedTile.inFlight(f);
    f.then(
      (t) {
        if (!identical(_tiles[k]?.f, f)) return;
        final receiptWall = _clockMs(), receiptMono = _monoMs();
        final delay = _fixedTileTtl ? null : _tileDelayMs(t);
        _tiles[k] = _CachedTile.done(
          f,
          receiptWall,
          delay == null ? null : receiptMono + delay,
        );
      },
      onError: (_) {
        if (identical(_tiles[k]?.f, f)) _tiles.remove(k);
      },
    );
    return f;
  }

  // Server pace of a tile: until next_update_at (at most one interval) + 1-3 s jitter, never under 5 s.
  int? _tileDelayMs(VehicleTile t) {
    final interval = validInterval(t.nextUpdateAt, t.updatedAt);
    if (interval == null) return null;
    final untilNext = t.nextUpdateAt * 1000 - nowMs;
    final wait =
        min(max(untilNext, 0), interval * 1000) + 1000 + _rng.nextInt(2000);
    return max(wait, _tileFloorMs);
  }

  Future<VehicleTile> _tile(int z, int x, int y) async {
    http.Response? resp;
    var wall = 0, mono = 0;
    final j = await _get(
      '${city.api}/v1/vehicles/tiles/$z/$x/$y',
      onResponse: (r, w, m) {
        resp = r;
        wall = w;
        mono = m;
      },
    );
    final t = VehicleTile(
      updatedAt: j['updated_at'] as int,
      nextUpdateAt: j['next_update_at'] as int,
      vehicles: [
        for (final v in j['vehicles'] as List)
          Vehicle.fromJson(v as Map<String, dynamic>),
      ],
    );
    if (resp != null) _observe(resp!, t.updatedAt, t.nextUpdateAt, wall, mono);
    return t;
  }

  // Tachyon's answers per (city, folded query), the last used last: typing «Κολω» → «Κολωνάκι» and back asks once.
  static const placeCacheMax = 64;
  final _placeCache = <String, _Geocoded>{};
  final _placeFlight = <String, Future<List<Place>>>{};

  // The bias is the user's fix rounded to 2 decimals (as the web) when it is inside the city, else its centre.
  static String _coord2(double x) => num.parse(x.toStringAsFixed(2)).toString();

  /// The geocoding bias: [near] rounded to 2 decimals (as the web) when inside the city, else its centre.
  (String, String) placeBias(Pt? near) =>
      near != null && city.containsPlace(near)
      ? (_coord2(near.$1), _coord2(near.$2))
      : ('${city.centre.$1}', '${city.centre.$2}');
  String _placeKey(String folded, Pt? near) {
    final at = placeBias(near);
    return '${city.id}|${at.$1},${at.$2}|$folded';
  }

  /// Tachyon's places for [q] without a request, in 0 ms: the answer to the same query, else the places of the
  /// longest earlier query it goes on from that still match («κολω» was asked: «κολων» gets its Κολωνάκι). Null
  /// when nothing was asked yet.
  List<Place>? cachedPlaces(String q, {Pt? near}) {
    final query = q.trim(), f = fold(query);
    if (f.isEmpty) return null;
    final k = _placeKey(f, near);
    final hit = _placeCache.remove(k);
    if (hit != null) return (_placeCache[k] = hit).hits;
    for (var n = f.length - 1; n >= 1; n--) {
      final prev = _placeCache[_placeKey(f.substring(0, n), near)];
      if (prev != null)
        return [
          for (final p in prev.hits)
            if (nameMatches(p.name, query) || nameMatches(p.detail, query)) p,
        ];
    }
    return null;
  }

  /// Exact query only: a local place or a prefix from a previous query must not hide an address.
  List<Place>? numberedPlaces(String q, {Pt? near}) {
    final query = q.trim();
    if (!_looksNumbered(query)) return null;
    final hit = _placeCache[_placeKey(fold(query), near)];
    return hit != null && hit.hits.isNotEmpty ? hit.hits : null;
  }

  /// The requested house number for a warning when a local/prefix hit has no structured status yet.
  String? numberInQuery(String q) {
    final n = _numberIn(q.trim());
    return n.isEmpty ? null : n;
  }

  /// Prefix/local hits have no structured evidence yet. Multiple distinct pins also need a choice.
  bool checkAddress(String q, Place p, {Pt? near}) {
    final query = q.trim();
    if (!_looksNumbered(query)) return false;
    if (p.address == AddressCheck.ambiguous ||
        p.address == AddressCheck.unconfirmed)
      return true;
    if (p.address == AddressCheck.matched) {
      final matches = _placeCache[_placeKey(fold(query), near)]?.numbered;
      return matches == null ||
          !matches.contains(p) ||
          matches.map((x) => (x.lat, x.lon)).toSet().length != 1;
    }
    return true;
  }

  /// A share has no picker. Don't silently turn a typed house number into a different address.
  Future<Place?> sharedDestination(String q, {Pt? near}) async {
    final first = (await places(q, near: near)).firstOrNull;
    return first == null || checkAddress(q, first, near: near) ? null : first;
  }

  // Places and addresses in the city that match the text, nearest to the bias first. Kept per query and bias
  // (above); a second call while the first is in flight shares it.
  Future<List<Place>> places(String q, {Pt? near}) {
    final query = q.trim(), k = _placeKey(fold(query), near);
    final hit = _placeCache.remove(k);
    if (hit != null) return Future.value((_placeCache[k] = hit).hits);
    return _placeFlight[k] ??= _places(query, near)
        .then((ps) {
          _placeCache.remove(k);
          _placeCache[k] = ps;
          while (_placeCache.length > placeCacheMax) {
            _placeCache.remove(_placeCache.keys.first);
          }
          return ps.hits;
        })
        .whenComplete(() {
          _placeFlight.remove(k); // not `=> remove(k)`: that returns this future, and whenComplete would wait on itself
        });
  }

  String _observationKey(Place p) => [
    p.name,
    p.detail,
    p.address?.name ?? '',
    p.lat,
    p.lon,
    p.candidates?.map((x) => '${x.$1},${x.$2}').join(';') ?? '',
  ].join('|');

  List<Place> _dedupeExact(List<Place> list) {
    final seen = <String>{};
    return [
      for (final p in list)
        if (seen.add(_observationKey(p))) p,
    ];
  }

  List<Place> _combine(List<Place> a, List<Place> b) =>
      _dedupeExact([...a, ...b]);

  List<Place> _parseFeatures(
    Map<String, dynamic> j,
    String matchQuery, {
    required bool numbered,
  }) {
    final q = matchQuery.trim();
    final address = q.isEmpty ? null : _addressQuery.firstMatch(q);
    final out = <Place>[];
    for (final f in j['features'] as List? ?? const []) {
      if (f is! Map || f['properties'] is! Map || f['geometry'] is! Map)
        continue;
      final p = f['properties'] as Map;
      final c = f['geometry']['coordinates'];
      if (c is! List || c.length < 2 || c[0] is! num || c[1] is! num) continue;
      if (p['osm_value'] == 'bus_stop' || p['osm_key'] == 'boundary') continue;
      final lon = (c[0] as num).toDouble(), lat = (c[1] as num).toDouble();
      if (!lat.isFinite || !lon.isFinite || lat.abs() > 90 || lon.abs() > 180)
        continue;
      // A place=house without a name is an address. Named buildings keep the address as detail.
      final street = [
        p['street'],
        p['housenumber'],
      ].whereType<String>().join(' ');
      final name = p['name'] ?? street;
      if (name is! String || name.isEmpty) continue;
      final detail = [
        if (street != name) street,
        p['locality'] ?? p['district'] ?? p['city'],
      ].whereType<String>().where((x) => x.isNotEmpty).join(', ');
      final at = ((c[1] as num).toDouble(), (c[0] as num).toDouble());
      final declaration = p['type'] == 'street'
          ? _declarationOf(p['declaration'])
          : null;
      final candidates = declaration?.candidates;
      if (candidates != null
          ? !candidates.every(city.containsPlace)
          : !city.containsPlace(at))
        continue;
      final pin = candidates?.first ?? at;
      final matched = address != null && _matchesAddress(address, p, city.id);
      final place = _place(
        name,
        detail,
        pin.$1,
        pin.$2,
        address: matched ? AddressCheck.matched : null,
        candidates: candidates,
      );
      if (!numbered &&
          out.any(
            (o) =>
                o.name == name &&
                o.detail == detail &&
                distM((o.lat, o.lon), pin) < 50,
          ))
        continue;
      out.add(place);
    }
    return numbered ? _dedupeExact(out) : out;
  }

  Future<_Geocoded> _places(String q, Pt? near) async {
    final numbered = _looksNumbered(q), bias = placeBias(near);
    Future<List<Place>> ask(
      String qq,
      bool addressLayer,
      String matchQuery,
    ) async {
      final u = Uri.parse(placesUrl).replace(
        queryParameters: {
          'q': qq,
          'limit': '8',
          'lat': bias.$1,
          'lon': bias.$2,
          'bbox': city.placesBox,
          if (addressLayer) ...{
            'layer': 'address',
            if (!placesUrl.contains('photon.komoot.io')) 'hint': '1',
          },
        },
      );
      final j = await _get(u.toString()) as Map<String, dynamic>;
      return _parseFeatures(j, matchQuery, numbered: numbered);
    }

    if (!numbered) {
      var found = await ask(q, false, q);
      if (found.isEmpty && RegExp(r'[A-Za-z]').hasMatch(q)) {
        final alt = greeklishToGreekQuery(q, await loadGreeklishDict());
        if (alt != null) found = await ask(alt, false, q);
      }
      return (hits: found, numbered: null);
    }
    final address = _addressQuery.firstMatch(q);
    var found = await ask(q, true, q);
    List<Place> matchesOf(List<Place> list) => [
      for (final p in list)
        if (p.address == AddressCheck.matched) p,
    ];
    var matches = matchesOf(found);
    final retry = address == null
        ? null
        : retryForQuery(address[1]!, address[2]!, address[3], city.id);
    if (retry != null && (matches.isEmpty || retry.rule.retryAlways)) {
      // One targeted address-layer retry for an approved alias; combine before deciding.
      found = _combine(found, await ask(retry.query, true, q));
      matches = matchesOf(found);
    }
    if (found.isEmpty && RegExp(r'[A-Za-z]').hasMatch(q)) {
      final alt = greeklishToGreekQuery(q, await loadGreeklishDict());
      if (alt != null) {
        found = _combine(found, await ask(alt, true, q));
        matches = matchesOf(found);
      }
    }
    if (found.isEmpty) {
      // A miss in the address layer asks once more without a filter; keep that fallback preview-only.
      final fallbackQuery = address == null
          ? q
          : [address[1], address[3]].whereType<String>().join(', ');
      found = await ask(fallbackQuery, false, '');
      matches = matchesOf(found);
    }
    final ambiguous = matches.length > 1;
    final num = address != null
        ? address[2]!.replaceAll(RegExp(r'\s+'), '')
        : _numberIn(q);
    final hits = <Place>[];
    for (final p in (matches.isNotEmpty ? matches : found)) {
      final matched = p.address == AddressCheck.matched;
      if (matched && !ambiguous) {
        hits.add(p);
      } else if (matched) {
        hits.add(
          _place(
            p.name,
            p.detail,
            p.lat,
            p.lon,
            address: AddressCheck.ambiguous,
            candidates: p.candidates,
          ),
        );
      } else {
        hits.add(
          _place(
            p.name,
            p.detail,
            p.lat,
            p.lon,
            address: AddressCheck.unconfirmed,
            number: num.isEmpty ? null : num,
            requested: q,
            candidates: p.candidates,
          ),
        );
      }
    }
    return (hits: hits, numbered: matches.isEmpty ? null : matches.toSet());
  }

  /// A shared map short link (maps.app.goo.gl, goo.gl/maps, g.co/kgs) followed to the long Google Maps link that
  /// has the coordinates (core/shared_place.dart). One request per hop without following it, so no page is
  /// downloaded; only Google's hosts. Null when it does not lead to one (offline, a 404, another host).
  Future<Uri?> resolveRedirect(Uri url, {int maxHops = 5}) async {
    var u = url;
    for (var hop = 0; hop <= maxHops; hop++) {
      if (u.scheme != 'https' && u.scheme != 'http') return null;
      final host = u.host.toLowerCase();
      if (host == 'consent.google.com') {
        // The EU cookie wall: the link it guards is in ?continue=.
        final next = Uri.tryParse(u.queryParameters['continue'] ?? '');
        if (next == null || next.host.toLowerCase() == host) return null;
        u = next;
        continue;
      }
      if (!_redirectHosts.contains(host) && !_googleMapsHost.hasMatch(host))
        return null;
      if (!_shortHosts.contains(host))
        return u; // the long link: nothing more to ask
      if (hop == maxHops) return null;
      try {
        final req = http.Request('GET', u)
          ..followRedirects = false
          ..headers.addAll(_ua);
        final res = await _client.send(req).timeout(const Duration(seconds: 5));
        res.stream
            .listen(null, onError: (_) {})
            .cancel()
            .ignore(); // the body is not needed
        final loc = res.headers['location'];
        if (res.statusCode < 300 || res.statusCode >= 400 || loc == null)
          return null;
        u = u.resolve(loc);
      } catch (_) {
        return null; // offline, a timeout
      }
    }
    return null;
  }

  static const _shortHosts = {'maps.app.goo.gl', 'goo.gl', 'g.co'};
  static const _redirectHosts = {
    ..._shortHosts,
    'maps.google.com',
    'www.google.com',
    'google.com',
  };
  static final _googleMapsHost = RegExp(
    r'^(?:www\.|maps\.)?google\.(?:[a-z]{2,3}|co\.[a-z]{2}|com\.[a-z]{2})$',
  );

  // Suburban stations and lines, shipped with the app (assets/suburban.json).
  Future<Suburban> suburban() => _once(
    'suburban',
    () async =>
        _parseSuburbanOff(await rootBundle.loadString('assets/suburban.json')),
  );

  // The next trains at a suburban station, live from railway.gov.gr (scheduled time, expected time, delay).
  Future<List<RailDeparture>> railDepartures(
    String stationId, {
    int limit = 12,
  }) async => parseRailDepartures(
    await _get(
      '$railUrl/stations/${Uri.encodeComponent(stationId)}/departures?limit=$limit',
    ),
  );

  // Successful timetables are shared for 60 s. Failures get a shorter
  // backoff and one early retry after a recovery, even when disk supplied a copy.
  final _schedules = <String, _ScheduleEntry>{};
  Future<Map<String, dynamic>?> cachedSchedule(String line) {
    final now = _clockMs();
    final day = athensDay(
      DateTime.fromMillisecondsSinceEpoch(now, isUtc: true),
    );
    var entry = _schedules[line];
    if (entry == null || entry.day != day) {
      entry = _schedules[line] = _ScheduleEntry(day);
    }
    if (entry.pending case final pending?) return pending;
    final recovery = entry.retryAfterRecovery;
    final early = now < entry.retryAt;
    if (early &&
        !(net.value && recovery != null && networkRecoveries > recovery)) {
      return Future.value(entry.value);
    }
    if (!early) entry.retryAt = now + 30000;
    entry.retryAfterRecovery = early ? null : networkRecoveries;
    return entry.pending = _refreshSchedule(line, entry, now);
  }

  Future<Map<String, dynamic>?> _refreshSchedule(
    String line,
    _ScheduleEntry entry,
    int now,
  ) async {
    final key = 'sched_${line}_${entry.day}';
    try {
      final j = await _requestSchedule(line);
      if ((j['date'] != null && j['date'] != entry.day) ||
          (j['expired'] != true && j['directions'] is! List)) {
        throw const FormatException('Unexpected timetable');
      }
      entry.value = j;
      entry.retryAt = now + 60000;
      entry.retryAfterRecovery = null;
      if (identical(_schedules[line], entry)) {
        await writeSaved(key, j).catchError((_) {});
      }
    } catch (_) {
      entry.value ??= await _savedSchedule(key, entry.day);
    } finally {
      entry.pending = null;
    }
    return entry.value;
  }

  Future<Map<String, dynamic>?> _savedSchedule(String key, String day) async {
    final saved = await readSaved(key).catchError((_) => null);
    return saved is Map<String, dynamic> &&
            (saved['date'] == null || saved['date'] == day)
        ? saved
        : null;
  }

  Future<Map<String, dynamic>> _requestSchedule(
    String line, {
    String? date,
  }) async {
    final q = date == null ? '' : '?date=$date';
    return (await _get(
      '${city.api}/v1/lines/${Uri.encodeComponent(line)}/schedule$q',
    )) as Map<String, dynamic>;
  }

  /// A line's timetable for [date] (YYYY-MM-DD, today..+7; today by default). Saved on disk: without a
  /// network, today's saved copy (the offline pack keeps 8 days of the user's lines).
  Future<Map<String, dynamic>?> lineSchedule(
    String line, {
    String? date,
  }) async {
    final day =
        date ??
        athensDay(DateTime.fromMillisecondsSinceEpoch(_clockMs(), isUtc: true));
    try {
      final j = await _requestSchedule(line, date: date);
      await writeSaved(
        'sched_${line}_${j['date'] ?? day}',
        j,
      ).catchError((_) {});
      return j;
    } on ApiError catch (e) {
      // Warming up (503) on a dated call is retried by the offline pack: it must not count as saved.
      if (e.status == 404 || (e.status == 503 && date == null)) return null;
      rethrow;
    } catch (_) {
      final saved = await readSaved('sched_${line}_$day');
      if (saved is Map<String, dynamic>) return saved;
      if (date != null) rethrow;
      return null;
    }
  }

  Future<List<TrainMarker>> trains({required bool suburban}) async {
    final path = suburban ? '/v2/vehicles/suburban' : '/v2/vehicles/rail';
    return TrainMarker.parse(
      await _get('${city.api}$path'),
      suburban: suburban,
    );
  }

  // Metro and tram timetable at a station (backend, STASY GTFS): null until the backend serves it.
  Future<Map<String, dynamic>?> stasyDepartures(String stop) async {
    try {
      return (await _get(
        '${city.api}/v1/rail/stasy/departures?stop=${Uri.encodeQueryComponent(stop)}&n=4',
      )) as Map<String, dynamic>;
    } on ApiError catch (e) {
      if (e.status == 404 || e.status == 503) return null;
      rethrow;
    }
  }

  Future<Map<String, dynamic>> status() async =>
      (await _get('${city.api}/v1/status')) as Map<String, dynamic>;

  /// Polls /v1/status at a bounded interval (60 s, as the web) while the app is in the foreground.
  /// A failure keeps the last good status and never throws to the caller.
  void startStatusPolling({Duration every = statusPollEvery}) {
    _statusTimer?.cancel();
    unawaited(refreshStatus());
    _statusTimer = Timer.periodic(every, (_) => unawaited(refreshStatus()));
  }

  void stopStatusPolling() {
    _statusTimer?.cancel();
    _statusTimer = null;
  }

  Future<void> refreshStatus() async {
    await _statusOnce();
  }
}

class _ScheduleEntry {
  _ScheduleEntry(this.day);

  final String day;
  Map<String, dynamic>? value;
  Future<Map<String, dynamic>?>? pending;
  int retryAt = 0;
  int? retryAfterRecovery;
}

class VehicleTile {
  VehicleTile({
    required this.updatedAt,
    required this.nextUpdateAt,
    required this.vehicles,
  });
  final int updatedAt, nextUpdateAt;
  final List<Vehicle> vehicles;
}

class _CachedTile {
  _CachedTile.inFlight(this.f) : atWallMs = null, dueMonoMs = null;
  _CachedTile.done(this.f, this.atWallMs, this.dueMonoMs);
  final Future<VehicleTile> f;
  final int? atWallMs, dueMonoMs;

  bool expired(int nowWall, int nowMono, int ttlMs) {
    if (atWallMs == null) return false;
    if (dueMonoMs != null) return nowMono >= dueMonoMs!;
    return nowWall - atWallMs! >= ttlMs;
  }
}
