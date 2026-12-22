// The favourite stops for the watch apps (Wear OS, Apple Watch). The watches fetch the arrivals
// themselves; the phone only tells them which stops: the stop id (from the stop index), its name and the
// lines chosen there. No places (home/work), no location. Android: the Wearable Data Layer
// (MainActivity.kt); iOS: WatchConnectivity (AppDelegate.swift). Contract: docs/WATCH.md.

import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';

import '../core/city.dart';
import '../core/geo.dart';
import '../core/models.dart';
import '../data/store.dart';

const watchChannel = MethodChannel('gr.staseis.app/watch');
const watchPayloadVersion = 1;
const watchTripPayloadVersion = 1;
const watchMaxFavs = 20;
const watchMaxPayloadBytes = 16000;
const watchTripSafeBytes = 15500;
const watchTripMaxPoints = 250;

// The watches' own checks (docs/WATCH.md): what fails them is left out here, not sent.
final _idRe = RegExp(r'^[A-Za-z0-9_-]{1,16}$');
final _lineRe = RegExp(r'^[A-Za-z0-9Α-Ωα-ωΆ-Ώά-ώ_-]{1,8}$');
final _control = RegExp(r'[\x00-\x1F\x7F]');

/// The stop id of a favourite: the stop of the index with its name within 200 m (the index is what the
/// backend's `/v1/stops/{id}` knows). null when none matches.
String? stopIdOf(FavStop f, TripIndex idx) {
  final explicit = f.stopId;
  if (explicit != null) return idx.ids.contains(explicit) ? explicit : null;
  String? best;
  var bestM = 200.0;
  for (var i = 0; i < idx.s.length && i < idx.ids.length; i++) {
    final (name, lat, lon) = idx.s[i];
    if (name != f.name || idx.ids[i].isEmpty) continue;
    final m = distM((f.lat, f.lon), (lat, lon));
    if (m <= bestM) (best, bestM) = (idx.ids[i], m);
  }
  return best;
}

/// The payload the watches validate (docs/WATCH.md): `{v, city, favs: [{id, name, lines}]}`.
String watchPayload(City city, List<FavStop> favs, TripIndex idx) {
  final out = <Map<String, Object>>[];
  for (final f in favs) {
    final id = stopIdOf(f, idx);
    if (id == null) continue;
    if (!_idRe.hasMatch(id)) continue;
    final name = f.name.replaceAll(_control, '').trim();
    if (name.isEmpty) continue;
    out.add({
      'id': id,
      'name': name.length > 80 ? name.substring(0, 80) : name,
      'lines': f.lines.where(_lineRe.hasMatch).take(12).toList(),
    });
    if (out.length == watchMaxFavs) break;
  }
  return jsonEncode({'v': watchPayloadVersion, 'city': city.id, 'favs': out});
}

String? _sent;
String? _sentTrip;

@visibleForTesting
void resetWatchSyncForTest() {
  _sent = null;
  _sentTrip = null;
}

List<List<double>> _cleanPolyline(List<(double lat, double lon)> polyline) => [
  for (final p in polyline)
    if (p.$1.isFinite && p.$2.isFinite) [p.$1, p.$2],
];

List<List<double>> _downsamplePolyline(List<List<double>> pts, int maxPoints) {
  if (pts.length <= maxPoints) return pts;
  if (maxPoints <= 0) return const [];
  if (maxPoints == 1) return [pts.first];
  return [
    for (var i = 0; i < maxPoints; i++)
      pts[(i * (pts.length - 1) / (maxPoints - 1)).round()],
  ];
}

/// Serializes the currently followed trip for both watch clients. The input is deliberately
/// plain data so the background isolate can use it without depending on a planner screen.
/// Coordinates are `[lat, lon]` pairs and timestamps are Unix seconds.
/// Keeps the encoded UTF-8 JSON under [watchTripSafeBytes] (within the unified 16,000-byte cap)
/// by downsampling the polyline (and trimming optional stops/legs only as a last resort).
String watchTripPayload({
  required String city,
  required List<Map<String, Object?>> legs,
  List<(double lat, double lon)> polyline = const [],
  List<Map<String, Object?>> stops = const [],
  String? vehicle,
  double? progress,
  int? now,
  bool estimated = false,
  bool offline = false,
  bool active = true,
}) {
  var cleanPoints = _downsamplePolyline(
    _cleanPolyline(polyline),
    watchTripMaxPoints,
  );
  var cleanStops = List<Map<String, Object?>>.of(stops);
  var cleanLegs = [
    for (final l in legs)
      <String, Object?>{
        'mode': l['mode'] ?? l['kind'] ?? 'ride',
        if (l['line'] != null) 'line': l['line'],
        if (l['from'] != null) 'from': l['from'],
        if (l['to'] != null) 'to': l['to'],
        if (l['departAt'] is num) 'departAt': (l['departAt'] as num).toInt(),
        if (l['arriveAt'] is num) 'arriveAt': (l['arriveAt'] as num).toInt(),
      },
  ];
  String encode() => jsonEncode({
    'v': watchTripPayloadVersion,
    'type': 'activeTrip',
    'active': active,
    'city': city,
    'legs': cleanLegs,
    'stops': cleanStops,
    'polyline': cleanPoints,
    'vehicle': ?vehicle,
    if (progress != null && progress.isFinite) 'progress': progress.clamp(0, 1),
    'now': ?now,
    'estimated': estimated,
    'offline': offline,
  });
  var encoded = encode();
  while (utf8.encode(encoded).length > watchTripSafeBytes) {
    if (cleanPoints.length > 2) {
      final next = (cleanPoints.length ~/ 2).clamp(2, cleanPoints.length - 1);
      cleanPoints = _downsamplePolyline(cleanPoints, next);
    } else if (cleanPoints.isNotEmpty) {
      cleanPoints = const [];
    } else if (cleanStops.isNotEmpty) {
      final keep = cleanStops.length ~/ 2;
      cleanStops = keep == 0 ? const [] : cleanStops.sublist(0, keep);
    } else if (cleanLegs.length > 1) {
      cleanLegs = cleanLegs.sublist(0, cleanLegs.length - 1);
    } else {
      break;
    }
    encoded = encode();
  }
  return encoded;
}

/// Explicit payload telling both watch clients to clear any stored active trip.
String watchTripClearPayload({String city = ''}) => watchTripPayload(
  city: city,
  legs: const [],
  active: false,
);

/// Sends an active trip only when its serialized state changes. A watch can continue its
/// local countdown from the timestamps when the phone becomes unreachable.
Future<void> syncWatchTrip({
  required String city,
  required List<Map<String, Object?>> legs,
  List<(double lat, double lon)> polyline = const [],
  List<Map<String, Object?>> stops = const [],
  String? vehicle,
  double? progress,
  int? now,
  bool estimated = false,
  bool offline = false,
  bool active = true,
}) async {
  final json = watchTripPayload(
    city: city,
    legs: legs,
    polyline: polyline,
    stops: stops,
    vehicle: vehicle,
    progress: progress,
    now: now,
    estimated: estimated,
    offline: offline,
    active: active,
  );
  if (json == _sentTrip) return;
  try {
    await watchChannel.invokeMethod<void>('syncTrip', json);
    _sentTrip = json;
  } catch (_) {
    /* no paired watch */
  }
}

/// Tells both watch clients that the active trip ended or was stopped.
Future<void> clearWatchTrip({String city = ''}) => syncWatchTrip(
  city: city,
  legs: const [],
  active: false,
);

/// Sends the favourites of [store]'s city when they changed since the last send. Quiet on a phone without
/// a watch side (no Google Play services, no paired watch, a platform without the channel).
Future<void> syncWatch(
  AppStore store,
  Future<TripIndex> Function() trips,
) async {
  try {
    final json = watchPayload(store.city, store.favs, await trips());
    if (json == _sent) return;
    await watchChannel.invokeMethod<void>('sync', json);
    _sent = json;
  } catch (_) {
    /* the watch gets it next time */
  }
}
