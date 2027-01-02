import 'geo.dart';
import 'nearby.dart' show fold;

double? _d(Object? x) => x is num ? x.toDouble() : null;
int? _i(Object? x) => x is num ? x.round() : null;
Pt _pt(Object? x) {
  final l = x as List;
  return ((l[0] as num).toDouble(), (l[1] as num).toDouble());
}

List<Pt> _pts(Object? x) => [for (final p in (x as List? ?? const [])) _pt(p)];

class LineInfo {
  final String id, name, nameEn, color, textColor, kind;
  const LineInfo({
    required this.id,
    required this.name,
    this.nameEn = '',
    this.color = '#1a73e8',
    this.textColor = '#ffffff',
    this.kind = 'bus',
  });

  factory LineInfo.fromJson(Map<String, dynamic> j) => LineInfo(
    id: j['id'] as String,
    name: (j['name'] as String?) ?? '',
    nameEn: (j['name_en'] as String?) ?? '',
    color: (j['color'] as String?) ?? '#1a73e8',
    textColor: (j['text_color'] as String?) ?? '#ffffff',
    kind: (j['kind'] as String?) ?? 'bus',
  );
}

/// Parses lines.json ({"lines": [...]}) or a bare list.
List<LineInfo> parseLines(dynamic json) {
  final list = json is Map ? json['lines'] as List? : json as List?;
  return [
    for (final l in list ?? const [])
      LineInfo.fromJson(l as Map<String, dynamic>),
  ];
}

class Variant {
  final String headsign;
  final int direction;
  final List<Pt> shape;
  final double?
  lengthM; // rev 20: the shape's length in the server's metres (along_m's unit)
  final List<String> stops;
  const Variant({
    required this.headsign,
    required this.direction,
    required this.shape,
    this.lengthM,
    required this.stops,
  });

  factory Variant.fromJson(Map<String, dynamic> j) => Variant(
    headsign: (j['headsign'] as String?) ?? '',
    direction: _i(j['direction']) ?? 0,
    shape: _pts(j['shape']),
    lengthM: _d(j['length_m']),
    stops: [for (final s in (j['stops'] as List? ?? const [])) s as String],
  );
}

class StopInfo {
  final String name;
  final double lat, lon;
  const StopInfo({required this.name, required this.lat, required this.lon});

  factory StopInfo.fromJson(Map<String, dynamic> j) => StopInfo(
    name: (j['name'] as String?) ?? '',
    lat: (j['lat'] as num).toDouble(),
    lon: (j['lon'] as num).toDouble(),
  );
}

class LineStatic {
  final String id;
  final Map<String, Variant> variants;
  final Map<String, StopInfo> stops;
  final Map<String, List<double>> _offsets = {};

  LineStatic({required this.id, required this.variants, required this.stops});

  factory LineStatic.fromJson(Map<String, dynamic> j) => LineStatic(
    id: j['id'] as String,
    variants: {
      for (final e in (j['variants'] as Map? ?? const {}).entries)
        e.key as String: Variant.fromJson(e.value as Map<String, dynamic>),
    },
    stops: {
      for (final e in (j['stops'] as Map? ?? const {}).entries)
        e.key as String: StopInfo.fromJson(e.value as Map<String, dynamic>),
    },
  );

  /// Returns previously computed stop offsets without running the DP algorithm.
  List<double>? cachedOffsetsFor(String variantId) => _offsets[variantId];

  /// Stores offsets computed off the UI isolate or asynchronously.
  void setOffsets(String variantId, List<double> offsets) {
    _offsets[variantId] = offsets;
  }

  /// Precomputes and caches stop offsets for every variant.
  void precomputeOffsets() {
    for (final vid in variants.keys) {
      offsetsFor(vid);
    }
  }

  /// Metres along the variant's shape of each of its stops (cached). A variant with no shape: the straight
  /// lines from stop to stop, so a stop's planned time is when the bus passes it, never the start's departure.
  List<double> offsetsFor(String variantId) {
    final cached = _offsets[variantId];
    if (cached != null) return cached;
    final v = variants[variantId];
    if (v == null) return const [];
    final pts = <Pt>[];
    for (final id in v.stops) {
      final s = stops[id];
      pts.add(
        s != null
            ? (s.lat, s.lon)
            : (pts.isNotEmpty
                  ? pts.last
                  : (v.shape.isNotEmpty ? v.shape.first : (0.0, 0.0))),
      );
    }
    if (v.shape.length >= 2)
      return _offsets[variantId] = stopOffsets(v.shape, pts);
    final out = <double>[];
    Pt? last; // the last stop with a position: an unknown one adds no distance
    for (final id in v.stops) {
      final s = stops[id];
      final here = s == null ? null : (s.lat, s.lon);
      out.add(
        (out.isEmpty ? 0.0 : out.last) +
            (last != null && here != null ? distM(last, here) : 0.0),
      );
      last = here ?? last;
    }
    return _offsets[variantId] = out;
  }

  /// On a loop (a variant whose first and last stop are one stop, with one headsign for both ways), the
  /// place the bus heads back to once it is past the turn at stop [i], else null. The turn is the stop
  /// the headsign's last place names ("ΣΤ. ΚΟΡΩΠΙ - ΑΥΛΑΚΙ" turns at ΑΥΛΑΚΙ); a headsign that names no
  /// stop turns at the stop farthest from the first. The way back is the headsign's first place.
  String? returnsTo(String variantId, int i) {
    final v = variants[variantId];
    final seq = v?.stops;
    if (v == null || seq == null || i < 0 || i >= seq.length || seq.length < 3)
      return null;
    if (seq.first != seq.last)
      return null; // a loop starts and ends at one stop
    final hs = v.headsign;
    final parts = hs.split(' - ');
    final end = parts.last.trim();
    final key = fold(end.isEmpty ? hs : end);
    var turn = -1;
    for (var q = 1; q < seq.length - 1; q++) {
      // not the first (= last) stop: the start is no turn
      final s = stops[seq[q]];
      if (s != null && fold(s.name) == key) {
        turn = q;
        break;
      }
    }
    if (turn < 0) {
      final first = stops[seq.first];
      var far = -1.0;
      for (var q = 0; q < seq.length; q++) {
        final s = stops[seq[q]];
        final d = first == null || s == null
            ? 0.0
            : distM((first.lat, first.lon), (s.lat, s.lon));
        if (d > far) {
          far = d;
          turn = q;
        }
      }
    }
    if (i <= turn) return null;
    return parts.length > 1 ? parts.first.trim() : stops[seq.first]?.name;
  }
}

class Vehicle {
  final String id;
  final String? line;
  final double lat, lon;
  final double? bearing;
  final int positionAt;
  final String? routeCode, variant, tripId, tripLabel, nextStopId;
  final int? delayS;
  final double? speed;
  final List<Pt>? path, pathBeyond;
  final List<double>? pathStops;
  final List<double?>? pathSpeeds;
  final int?
  alongM; // rev 20: metres along the variant's static shape at position_at
  final bool tripGuess; // rev 27, citybus.gr: the trip is matched from the timetable (a device id), probable

  const Vehicle({
    required this.id,
    this.line,
    required this.lat,
    required this.lon,
    this.bearing,
    required this.positionAt,
    this.routeCode,
    this.variant,
    this.tripId,
    this.tripLabel,
    this.delayS,
    this.nextStopId,
    this.speed,
    this.path,
    this.pathBeyond,
    this.pathStops,
    this.pathSpeeds,
    this.alongM,
    this.tripGuess = false,
  });

  /// Shallow copy with [line] set (reuses existing geometry and speed lists without JSON round-tripping).
  Vehicle withLine(String line) => Vehicle(
    id: id,
    line: line,
    lat: lat,
    lon: lon,
    bearing: bearing,
    positionAt: positionAt,
    routeCode: routeCode,
    variant: variant,
    tripId: tripId,
    tripLabel: tripLabel,
    delayS: delayS,
    nextStopId: nextStopId,
    speed: speed,
    path: path,
    pathBeyond: pathBeyond,
    pathStops: pathStops,
    pathSpeeds: pathSpeeds,
    alongM: alongM,
    tripGuess: tripGuess,
  );

  factory Vehicle.fromJson(Map<String, dynamic> j) => Vehicle(
    id: '${j['id']}',
    line: j['line'] as String?,
    lat: _d(j['lat']) ?? 0,
    lon: _d(j['lon']) ?? 0,
    bearing: _d(j['bearing']),
    positionAt: _i(j['position_at']) ?? 0,
    routeCode: j['route_code'] as String?,
    variant: j['variant'] as String?,
    tripId: j['trip_id'] as String?,
    tripLabel: j['trip_label'] as String?,
    delayS: _i(j['delay_s']),
    nextStopId: j['next_stop_id'] as String?,
    speed: _d(j['speed']),
    path: j['path'] == null ? null : _pts(j['path']),
    pathBeyond: j['path_beyond'] == null ? null : _pts(j['path_beyond']),
    pathStops: j['path_stops'] == null
        ? null
        : [for (final x in j['path_stops'] as List) (x as num).toDouble()],
    pathSpeeds: j['path_speeds'] == null
        ? null
        : [for (final x in j['path_speeds'] as List) _d(x)],
    alongM: _i(j['along_m']),
    tripGuess: j['trip_guess'] == true,
  );
}

class LineLive {
  final String line;
  final int updatedAt, nextUpdateAt;
  final List<Vehicle> vehicles;

  const LineLive({
    required this.line,
    required this.updatedAt,
    required this.nextUpdateAt,
    required this.vehicles,
  });

  factory LineLive.fromJson(Map<String, dynamic> j) => LineLive(
    line: (j['line'] as String?) ?? '',
    updatedAt: _i(j['updated_at']) ?? 0,
    nextUpdateAt: _i(j['next_update_at']) ?? 0,
    vehicles: [
      for (final v in (j['vehicles'] as List? ?? const []))
        Vehicle.fromJson(v as Map<String, dynamic>),
    ],
  );
}

/// The planner's stop index: stops [name, lat, lon], and per line, per variant, its stops as indexes into `s`.
class TripIndex {
  final String v;
  final List<(String, double, double)> s;
  final Map<String, Map<String, List<int>>> l;
  // Which way the buses leave each stop (web towards.ts, trips.json `d`): dn the terminus names; ds per stop
  // [] or [bearing or null, ...indexes into dn]. Empty in a file from before `d`.
  final List<String> dn;
  final List<List<int?>> ds;
  final List<String>
  ids; // per stop, its GTFS stop id (the 4th field of `s`), '' when missing

  const TripIndex({
    required this.v,
    required this.s,
    required this.l,
    this.dn = const [],
    this.ds = const [],
    this.ids = const [],
  });

  factory TripIndex.fromJson(Map<String, dynamic> j) => TripIndex(
    v: (j['v'] as String?) ?? '',
    s: [
      for (final e in (j['s'] as List? ?? const []))
        (
          (e as List)[0] as String,
          (e[1] as num).toDouble(),
          (e[2] as num).toDouble(),
        ),
    ],
    l: {
      for (final e in (j['l'] as Map? ?? const {}).entries)
        e.key as String: {
          for (final ve in (e.value as Map).entries)
            ve.key as String: [
              for (final k in ve.value as List) (k as num).toInt(),
            ],
        },
    },
    ids: [
      for (final e in (j['s'] as List? ?? const []))
        (e as List).length > 3 ? '${e[3]}' : '',
    ],
    dn: [
      for (final n in (j['d'] as Map?)?['n'] as List? ?? const []) n as String,
    ],
    ds: [
      for (final e in (j['d'] as Map?)?['s'] as List? ?? const [])
        [for (final x in e as List) (x as num?)?.toInt()],
    ],
  );
}
