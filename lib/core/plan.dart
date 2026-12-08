// The backend planner (/v2/plan, CONTRACT §9 in athens-transit-map): the request URL, the defensive
// parse of its JSON, and an itinerary as the route screen's steps. Pure Dart: no fetch, no Flutter.

import 'dart:math';

import 'geo.dart';
import 'models.dart';
import 'route_steps.dart';

const _walkStepM = 40; // a walk under this is the same place: no step, its time joins the next wait
const _railModes = {'metro', 'tram', 'suburban', 'rail'};
const _walkMps = 1.33; // the planner's walking speed (staseis-rt #216)

double _r4(double x) => (x * 1e4).round() / 1e4;

String planUrl(String base, Pt from, Pt to, {int? afterS}) {
  String point(Pt p) => '${_r4(p.$1)},${_r4(p.$2)}';
  final after = afterS == null ? '' : '&after=${(afterS ~/ 60) * 60}';
  return '$base/v2/plan?from=${point(from)}&to=${point(to)}&n=3$after';
}

class PlanLeg {
  final String kind; // 'walk' or 'ride'
  final String? line, mode, headsign, run;
  final int departAt, arriveAt;
  final int? hops, distanceM;
  final String? fromStop, toStop; // null: the trip's own start or end
  final Pt fromAt, toAt;
  final List<Pt> shape; // lat, lon
  const PlanLeg({
    required this.kind,
    this.line,
    this.mode,
    this.headsign,
    this.run,
    required this.departAt,
    required this.arriveAt,
    this.hops,
    this.distanceM,
    this.fromStop,
    this.toStop,
    required this.fromAt,
    required this.toAt,
    this.shape = const [],
  });
}

class Itinerary {
  final int departAt, arriveAt, durationS, transfers, walkM;
  final List<PlanLeg> legs;
  const Itinerary({
    required this.departAt,
    required this.arriveAt,
    this.durationS = 0,
    this.transfers = 0,
    this.walkM = 0,
    required this.legs,
  });

  List<PlanLeg> get rides => [for (final l in legs) if (l.kind == 'ride') l];
}

class PlanResponse {
  final List<Itinerary> itineraries;
  final Map<String, Map<String, dynamic>> lines, stops; // by id, as the response sends them
  const PlanResponse({required this.itineraries, this.lines = const {}, this.stops = const {}});

  /// The line's label, else its id after the source prefix ("oasa:122" -> "122").
  String lineLabel(String id) {
    final label = lines[id]?['label'];
    return label is String && label.isNotEmpty ? label : id.substring(id.indexOf(':') + 1);
  }

  String? _lineString(String id, String key) {
    final v = lines[id]?[key];
    return v is String && v.isNotEmpty ? v : null;
  }

  String? lineColor(String id) => _lineString(id, 'color');
  String? lineTextColor(String id) => _lineString(id, 'text_color');
  String? lineMode(String id) => _lineString(id, 'mode');

  String stopName(String id) {
    final n = stops[id]?['name'];
    return n is String && n.isNotEmpty ? n : id;
  }
}

int? _int(Object? v) => v is num && v.isFinite ? v.toInt() : null;
String? _str(Object? v) => v is String ? v : null;

Pt? _point(Object? p) {
  if (p is! Map) return null;
  final lat = p['lat'], lon = p['lon'];
  return lat is num && lon is num && lat.isFinite && lon.isFinite ? (lat.toDouble(), lon.toDouble()) : null;
}

PlanLeg? _leg(Object? j) {
  if (j is! Map) return null;
  final kind = j['kind'];
  if (kind != 'walk' && kind != 'ride') return null;
  if (_int(j['depart_at']) == null || _int(j['arrive_at']) == null) return null;
  final from = j['from'], to = j['to'];
  final a = _point(from), b = _point(to);
  if (a == null || b == null) return null;
  final shape = <Pt>[
    for (final e in j['shape'] is List ? j['shape'] as List : const [])
      if (e is List && e.length >= 2 && e[0] is num && e[1] is num && (e[0] as num).isFinite && (e[1] as num).isFinite)
        ((e[0] as num).toDouble(), (e[1] as num).toDouble()),
  ];
  return PlanLeg(
    kind: kind as String,
    line: _str(j['line']),
    mode: _str(j['mode']),
    headsign: _str(j['headsign']),
    run: _str(j['run']),
    departAt: _int(j['depart_at']) ?? 0,
    arriveAt: _int(j['arrive_at']) ?? 0,
    hops: _int(j['hops']),
    distanceM: _int(j['distance_m']),
    fromStop: _str((from as Map)['stop']),
    toStop: _str((to as Map)['stop']),
    fromAt: a,
    toAt: b,
    shape: shape,
  );
}

Itinerary? _itinerary(Object? j) {
  if (j is! Map) return null;
  final dep = _int(j['depart_at']), arr = _int(j['arrive_at']);
  if (dep == null || arr == null) return null;
  final raw = j['legs'] is List ? j['legs'] as List : const [];
  final legs = <PlanLeg>[for (final l in raw) ?_leg(l)];
  // One broken leg breaks the trip: shown without it, the steps would not join up.
  if (legs.isEmpty || legs.length != raw.length) return null;
  return Itinerary(
    departAt: dep,
    arriveAt: arr,
    durationS: _int(j['duration_s']) ?? 0,
    transfers: _int(j['transfers']) ?? 0,
    walkM: _int(j['walk_m']) ?? 0,
    legs: legs,
  );
}

Map<String, Map<String, dynamic>> _byId(Object? m) => {
      if (m is Map)
        for (final e in m.entries)
          if (e.key is String && e.value is Map) e.key as String: Map<String, dynamic>.from(e.value as Map),
    };

/// Null unless [body] is a map with a list of itineraries. Broken itineraries (no legs, no times) are
/// dropped; the others are kept.
PlanResponse? parsePlan(Object? body) {
  if (body is! Map || body['itineraries'] is! List) return null;
  return PlanResponse(
    itineraries: [
      for (final it in body['itineraries'] as List)
        ?_itinerary(it),
    ],
    lines: _byId(body['lines']),
    stops: _byId(body['stops']),
  );
}

// The stop index of a plan stop id ("oasa:100" -> the stop whose GTFS id is "100").
List<int> _stopIndexes(TripIndex ix, String? planId) {
  if (planId == null) return const [];
  final local = planId.substring(planId.indexOf(':') + 1);
  return [
    for (var k = 0; k < ix.ids.length; k++)
      if (ix.ids[k] == local) k,
  ];
}

// The first variant of the line that runs from the boarding stop to a later get-off stop.
({String variant, int i, int j})? _variant(TripIndex ix, String label, String? fromStop, String? toStop) {
  final variants = ix.l[label];
  if (variants == null) return null;
  final from = _stopIndexes(ix, fromStop), to = _stopIndexes(ix, toStop);
  if (from.isEmpty || to.isEmpty) return null;
  for (final e in variants.entries) {
    final seq = e.value;
    for (var i = 0; i < seq.length; i++) {
      if (!from.contains(seq[i])) continue;
      for (var j = i + 1; j < seq.length; j++) {
        if (to.contains(seq[j])) return (variant: e.key, i: i, j: j);
      }
    }
  }
  return null;
}

/// An itinerary as the route screen's steps. A walk under 40 m is no step; its time joins the wait for the
/// next ride. Bus steps get the app's variant and indexes when [ix] knows the line and both stops.
List<RouteStep> planSteps(Itinerary it, PlanResponse r, TripIndex? ix) {
  final steps = <RouteStep>[];
  var prevEnd = it.departAt; // end of the last leg that made a step
  var afterRail = false; // the last ride was a train: a walk from its station starts with the way out
  for (final l in it.legs) {
    if (l.kind == 'walk') {
      if ((l.distanceM ?? 0) < _walkStepM) continue;
      final from = l.fromStop == null ? '' : r.stopName(l.fromStop!);
      var walkMin = max(0, (l.arriveAt - l.departAt + 59) ~/ 60);
      // After a train the planner counts the station's way out in this walk (staseis-rt #207): the time above
      // walking the distance is its own step, so the minutes on the street are the street's (#38).
      final out = afterRail && l.fromStop != null ? l.arriveAt - l.departAt - (l.distanceM ?? 0) / _walkMps : 0;
      if (out >= 60) {
        final outMin = min(walkMin, (out / 60).round());
        steps.add(RouteStep(kind: StepKind.walk, from: from, to: from, fromAt: l.fromAt, toAt: l.fromAt, min: outMin, exit: true));
        walkMin -= outMin;
      }
      steps.add(RouteStep(
        kind: StepKind.walk,
        from: from,
        to: l.toStop == null ? '' : r.stopName(l.toStop!),
        fromAt: l.fromStop == null ? null : l.fromAt,
        toAt: l.toStop == null ? null : l.toAt,
        min: walkMin,
      ));
    } else {
      final id = l.line ?? '';
      final label = r.lineLabel(id);
      final mode = l.mode ?? r.lineMode(id);
      final rail = _railModes.contains(mode);
      final v = !rail && ix != null ? _variant(ix, label, l.fromStop, l.toStop) : null;
      steps.add(RouteStep(
        kind: rail ? StepKind.metro : StepKind.bus,
        line: label,
        variant: v?.variant,
        from: l.fromStop == null ? '' : r.stopName(l.fromStop!),
        to: l.toStop == null ? '' : r.stopName(l.toStop!),
        toward: l.headsign,
        fromAt: l.fromAt,
        toAt: l.toAt,
        i: v?.i,
        j: v?.j,
        stops: l.hops ?? 0,
        min: ((l.arriveAt - l.departAt) / 60).round(),
        wait: max(0, ((l.departAt - prevEnd) / 60).round()),
        suburban: mode == 'suburban' || mode == 'rail',
        departAt: l.departAt,
      ));
      afterRail = rail;
    }
    prevEnd = l.arriveAt;
  }
  return steps;
}

const planWalkColor = '#5F6368';
const planRideFallback = '#1A73E8';

/// A planned trip ready for the map: GeoJSON (lon, lat) of its legs and pins, and every point to frame.
class TripDraw {
  final Map<String, Object> geo;
  final List<Pt> points;
  const TripDraw(this.geo, this.points);
}

String _rideColor(String? s) => s != null && RegExp(r'^#?[0-9a-fA-F]{6}$').hasMatch(s) ? '#${s.replaceFirst('#', '').toUpperCase()}' : planRideFallback;

/// An itinerary as map features: each leg a LineString (`kind` walk or ride, `color`), drawn through all its
/// shape points (straight from end to end when it has none); a walk of 0 m is left out. Then a Point (`kind`
/// pin) at each stop to get on, change at or get off (a change at one stop is one pin).
TripDraw planDraw(Itinerary it, PlanResponse r) {
  final features = <Map<String, Object>>[];
  final points = <Pt>[];
  List<double> lonLat(Pt p) => [p.$2, p.$1];
  for (final l in it.legs) {
    if (l.kind == 'walk' && l.distanceM == 0) continue;
    final shape = l.shape.length >= 2 ? l.shape : [l.fromAt, l.toAt];
    points.addAll(shape);
    features.add({
      'type': 'Feature',
      'properties': {'kind': l.kind, 'color': l.kind == 'ride' ? _rideColor(r.lineColor(l.line ?? '')) : planWalkColor},
      'geometry': {'type': 'LineString', 'coordinates': [for (final p in shape) lonLat(p)]},
    });
  }
  String? prev;
  for (final l in it.legs) {
    if (l.kind != 'ride') continue;
    for (final (id, at) in [(l.fromStop, l.fromAt), (l.toStop, l.toAt)]) {
      if (id == null || id == prev) continue;
      points.add(at);
      features.add({
        'type': 'Feature',
        'properties': {'kind': 'pin', 'color': _rideColor(r.lineColor(l.line ?? ''))},
        'geometry': {'type': 'Point', 'coordinates': lonLat(at)},
      });
      prev = id;
    }
  }
  return TripDraw({'type': 'FeatureCollection', 'features': features}, points);
}
