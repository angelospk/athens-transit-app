// Trip planner: which lines go from one place to another, with no change or one. Pure Dart port of
// the web planner (athens-transit-map, src/lib/trip.ts). Times are estimates: walking on streets a
// third longer than the straight line, riding at 15 km/h with the stops included.

import 'dart:math';

import 'geo.dart';
import 'models.dart';
import 'nearby.dart' show fold, latinMatches;
import 'rail.dart';

/// Metres from the start to the first stop, and from the last stop to the end.
const double walkM = 500;

/// Metres on foot between the two lines of a change.
const double xferM = 250;

/// Minutes waiting for the second bus.
const double xferMin = 5;
const double _walkMpm = 75; // 4.5 km/h
const double _detour = 1.3; // streets are longer than the straight line
const double _rideMpm = 250; // 15 km/h, stops included
const double _clusterM = 800;

/// Ends closer than this are the same point; closer than [closeEndM] are walkable.
const double sameEndM = 30;
const double closeEndM = 300;

/// A place to start or end at: stops of one name close together, an area or street (geocoder), the
/// user's location, a metro station, or a suburban rail (Προαστιακός) station.
enum PlaceKind { stop, area, street, poi, me, metro, suburban }

class Place {
  final String label;
  final String? hint;
  final List<Pt> pts;
  final List<String> lines;
  final PlaceKind? kind;
  const Place({
    required this.label,
    this.hint,
    required this.pts,
    required this.lines,
    this.kind,
  });
}

/// A metro, ISAP or tram station as the planner receives it.
typedef MetroStation = ({
  String name,
  double lat,
  double lon,
  List<String> lines,
});

class TripVariant {
  final String id;
  final int i, j; // board at stops[i], get off at stops[j] of the variant
  final int from, to; // the same stops, as indexes into the index's stop table
  final double
  walk; // metres in a straight line, to the first stop and from the last
  final int stops; // stops travelled
  final double ride; // metres on the bus, stop to stop in straight lines
  final double min; // estimated minutes, walking and riding
  const TripVariant({
    required this.id,
    required this.i,
    required this.j,
    required this.from,
    required this.to,
    required this.walk,
    required this.stops,
    required this.ride,
    required this.min,
  });
}

class TripLine {
  final String line;
  final double walk;
  final int stops;
  final double min;
  final List<TripVariant> variants;
  const TripLine({
    required this.line,
    required this.walk,
    required this.stops,
    required this.min,
    required this.variants,
  });
}

/// One bus ride inside a trip with a change.
class TripLeg {
  final String line, id;
  final int i, j, from, to, stops;
  final double ride;
  const TripLeg({
    required this.line,
    required this.id,
    required this.i,
    required this.j,
    required this.from,
    required this.to,
    required this.stops,
    required this.ride,
  });
}

class TripTransfer {
  final List<TripLeg> legs; // the first ride, then the second
  final double
  walk; // metres in a straight line, to the first stop and from the last
  final double
  xfer; // metres between the first leg's end stop and the second leg's start
  final double min;
  const TripTransfer({
    required this.legs,
    required this.walk,
    required this.xfer,
    required this.min,
  });
}

// Distances come from geo.dart (haversine): within 0.1% of the web planner's flat estimate.

double _nearest(Pt p, List<Pt> pts) => pts.map((q) => distM(p, q)).reduce(min);

/// Centre of a set of points.
Pt centre(List<Pt> pts) {
  var lat = 0.0, lon = 0.0;
  for (final p in pts) {
    lat += p.$1;
    lon += p.$2;
  }
  return (lat / pts.length, lon / pts.length);
}

/// Metres between the nearest pair of points of two places.
double endsGapM(List<Pt> a, List<Pt> b) {
  var gap = double.infinity;
  for (final p in a) {
    for (final q in b) {
      final d = distM(p, q);
      if (d < gap) gap = d;
    }
  }
  return gap;
}

enum EndsRelation { same, close, far }

/// "same": the same point (centres within [sameEndM], or points within [sameEndM] with the same
/// name); "close": walkable (under [closeEndM]); "far": the planner asks for transit.
EndsRelation endsRelation(
  String fromLabel,
  List<Pt> fromPts,
  String toLabel,
  List<Pt> toPts,
) {
  if (distM(centre(fromPts), centre(toPts)) < sameEndM)
    return EndsRelation.same;
  final gap = endsGapM(fromPts, toPts);
  if (gap < sameEndM && fold(fromLabel) == fold(toLabel))
    return EndsRelation.same;
  if (gap < closeEndM) return EndsRelation.close;
  return EndsRelation.far;
}

/// Walking distance on streets and minutes at 4.5 km/h.
({double m, int min}) walkEstimate(double metres) =>
    (m: metres * _detour, min: max(1, (metres * _detour / _walkMpm).round()));

/// Natural line order: digit runs by value, so "2" < "10" and "A1" < "A2".
int _byLine(String a, String b) {
  final x = _chunks(a), y = _chunks(b);
  for (var i = 0; i < x.length && i < y.length; i++) {
    final np = int.tryParse(x[i]), nq = int.tryParse(y[i]);
    final c = np != null && nq != null
        ? np.compareTo(nq)
        : x[i].compareTo(y[i]);
    if (c != 0) return c;
  }
  if (x.length != y.length) return x.length.compareTo(y.length);
  return a.compareTo(b);
}

final _chunksRe = RegExp(r'\d+|\D+');
List<String> _chunks(String s) => [
  for (final m in _chunksRe.allMatches(s)) m.group(0)!,
];

class _Group {
  final Pt seed;
  final String label;
  final List<Pt> pts = [];
  final Set<String> lines = {};
  _Group(this.seed, this.label);
}

final _placesCache = Expando<List<Place>>('places');

/// Stops grouped by name; one name far apart (ΕΚΚΛΗΣΙΑ) is several places. A stop joins a group only
/// near its first stop, so a chain of stops cannot stretch a place across a district. Stops are taken
/// south to north, so the result does not depend on their order in the index.
List<Place> places(TripIndex ix) {
  final cached = _placesCache[ix];
  if (cached != null) return cached;
  final lines = List.generate(ix.s.length, (_) => <String>{});
  for (final e in ix.l.entries) {
    for (final seq in e.value.values) {
      for (final k in seq) {
        if (k >= 0 && k < lines.length) lines[k].add(e.key);
      }
    }
  }
  final order = List.generate(ix.s.length, (k) => k)
    ..sort((a, b) {
      final c = ix.s[a].$2.compareTo(ix.s[b].$2);
      if (c != 0) return c;
      final d = ix.s[a].$3.compareTo(ix.s[b].$3);
      return d != 0 ? d : a.compareTo(b);
    });
  final groups = <String, List<_Group>>{};
  for (final k in order) {
    final (name, lat, lon) = ix.s[k];
    final p = (lat, lon);
    final list = groups.putIfAbsent(fold(name), () => []);
    _Group? g;
    for (final x in list) {
      if (distM(x.seed, p) <= _clusterM) {
        g = x;
        break;
      }
    }
    if (g == null) {
      g = _Group(p, name);
      list.add(g);
    }
    g.pts.add(p);
    g.lines.addAll(lines[k]);
  }
  return _placesCache[ix] = [
    for (final list in groups.values)
      for (final g in list)
        Place(
          label: g.label,
          pts: g.pts,
          lines: g.lines.toList()..sort(_byLine),
          kind: PlaceKind.stop,
        ),
  ];
}

final _folded = Expando<String>('folded');
final _wordChar = RegExp(r'[\p{L}\p{N}]', unicode: true);

bool _isWordChar(String c) => _wordChar.hasMatch(c);

/// Places whose name has the text at a word start ("ταυρ" is not in ΔΙΑΣΤΑΥΡΩΣΗ); whole name first,
/// then name start, then busier places.
List<Place> searchPlaces(List<Place> list, String query, [int max = 6]) {
  final q = fold(query.trim());
  if (q.isEmpty) return [];
  int rank(Place p) {
    var f = _folded[p];
    if (f == null) {
      f = fold(p.label);
      _folded[p] = f;
    }
    if (f == q) return 0;
    for (var at = f.indexOf(q); at >= 0; at = f.indexOf(q, at + 1)) {
      if (at == 0) return 1;
      if (!_isWordChar(f[at - 1])) return 2;
    }
    return latinMatches(p.label, query)
        ? 3
        : -1; // «syntagma»: Latin letters, after the Greek hits
  }

  final ranked = <(int, Place)>[];
  for (final p in list) {
    final r = rank(p);
    if (r >= 0) ranked.add((r, p));
  }
  ranked.sort((a, b) {
    final c = a.$1.compareTo(b.$1);
    if (c != 0) return c;
    final d = _metroScore(b.$2) - _metroScore(a.$2);
    if (d != 0) return d;
    final e = b.$2.lines.length.compareTo(a.$2.lines.length);
    if (e != 0) return e;
    return a.$2.label.compareTo(b.$2.label);
  });
  return [for (final r in ranked.take(max)) r.$2];
}

int _metroScore(Place p) =>
    p.kind == PlaceKind.metro || p.kind == PlaceKind.suburban ? 1 : 0;

double _walkMin(double m) => m * _detour / _walkMpm;

/// Minutes on the bus for [metres] stop to stop in straight lines, stops included.
double rideMinutes(double metres) => metres / _rideMpm;

final _rides = Expando<Map<String, List<double>>>('rides');

/// Metres on the bus up to each stop of a variant (straight lines between stops), cached per index.
List<double> _cumulative(TripIndex ix, String line, String id, List<int> seq) {
  final m = _rides[ix] ??= {};
  final had = m['$line/$id'];
  if (had != null) return had;
  final c = <double>[0];
  for (var k = 1; k < seq.length; k++) {
    c.add(c[k - 1] + distM(_pt(ix, seq[k - 1]), _pt(ix, seq[k])));
  }
  return m['$line/$id'] = c;
}

Pt _pt(TripIndex ix, int k) => (ix.s[k].$2, ix.s[k].$3);

/// True when a start point is closer than [radius] to an end point: close enough to walk.
bool _closeEnough(List<Pt> from, List<Pt> to, double radius) {
  if (from.isEmpty || to.isEmpty) return false;
  for (final p in from) {
    if (_nearest(p, to) < radius) return true;
  }
  return false;
}

/// Every line with a variant that stops within [radius] of the start and later within [radius] of the
/// end. Per variant, the pair of stops with the least estimated time (walking and riding), then the
/// fewest stops. Lines come best first; [known] (the current line list) leaves out lines the index
/// has but OASA dropped.
List<TripLine> findTrips(
  TripIndex ix,
  List<Pt> from,
  List<Pt> to, [
  double radius = walkM,
  Set<String>? known,
]) {
  if (from.isEmpty ||
      to.isEmpty ||
      !(radius >= 0) ||
      _closeEnough(from, to, radius)) {
    return [];
  }
  final dFrom = _stopsNear(ix, from, radius);
  if (dFrom.isEmpty) return [];
  final dTo = _stopsNear(ix, to, radius);
  if (dTo.isEmpty) return [];

  final byStop = _stopVariantsOf(ix);
  final fromVariants = <(String, String)>{};
  for (final k in dFrom.keys) {
    for (final lv in byStop[k]) {
      if (known == null || known.contains(lv.$1)) {
        fromVariants.add(lv);
      }
    }
  }
  if (fromVariants.isEmpty) return [];

  final candidatesByLine = <String, Set<String>>{};
  for (final k in dTo.keys) {
    for (final lv in byStop[k]) {
      if (fromVariants.contains(lv)) {
        candidatesByLine.putIfAbsent(lv.$1, () => <String>{}).add(lv.$2);
      }
    }
  }
  if (candidatesByLine.isEmpty) return [];

  final out = <TripLine>[];
  for (final e in candidatesByLine.entries) {
    final line = e.key;
    final lineVariants = ix.l[line];
    if (lineVariants == null) continue;
    final variants = <TripVariant>[];
    for (final id in e.value) {
      final seq = lineVariants[id];
      if (seq == null) continue;
      List<double>? cum;
      TripVariant? best;
      for (var i = 0; i < seq.length; i++) {
        final a = dFrom[seq[i]];
        if (a == null) continue;
        for (var j = i + 1; j < seq.length; j++) {
          final b = dTo[seq[j]];
          if (b == null) continue;
          cum ??= _cumulative(ix, line, id, seq);
          final ride = cum[j] - cum[i];
          final mn = _walkMin(a + b) + ride / _rideMpm;
          if (best == null ||
              mn < best.min ||
              (mn == best.min && j - i < best.stops)) {
            best = TripVariant(
              id: id,
              i: i,
              j: j,
              from: seq[i],
              to: seq[j],
              walk: a + b,
              stops: j - i,
              ride: ride,
              min: mn,
            );
          }
        }
      }
      if (best != null) variants.add(best);
    }
    if (variants.isEmpty) continue;
    variants.sort((a, b) {
      final c = a.min.compareTo(b.min);
      if (c != 0) return c;
      final s = a.stops.compareTo(b.stops);
      return s != 0 ? s : a.id.compareTo(b.id);
    });
    out.add(
      TripLine(
        line: line,
        walk: variants[0].walk,
        stops: variants[0].stops,
        min: variants[0].min,
        variants: variants,
      ),
    );
  }
  return out..sort((a, b) {
    final c = a.min.compareTo(b.min);
    if (c != 0) return c;
    final s = a.stops.compareTo(b.stops);
    return s != 0 ? s : _byLine(a.line, b.line);
  });
}

class _Grid {
  final (int, int) Function(double lat, double lon) cell;
  final Map<(int, int), List<int>> at;
  final double dLat, dLon;
  _Grid(this.cell, this.at, this.dLat, this.dLon);
}

final _grids = Expando<_Grid>('grids');
final _stopVariants = Expando<List<List<(String, String)>>>('stopVariants');

/// Stops in a grid of [xferM] cells, cached per index: the stops near a stop without looking at all.
_Grid _gridOf(TripIndex ix) {
  final had = _grids[ix];
  if (had != null) return had;
  var lat0 = 38.0;
  if (ix.s.isNotEmpty) {
    var t = 0.0;
    for (final x in ix.s) {
      t += x.$2;
    }
    lat0 = t / ix.s.length;
  }
  final dLat = xferM / 111320, dLon = dLat / cos(lat0 * pi / 180);
  (int, int) cell(double lat, double lon) =>
      ((lat / dLat).floor(), (lon / dLon).floor());
  final at = <(int, int), List<int>>{};
  for (var k = 0; k < ix.s.length; k++) {
    at.putIfAbsent(cell(ix.s[k].$2, ix.s[k].$3), () => []).add(k);
  }
  return _grids[ix] = _Grid(cell, at, dLat, dLon);
}

/// Distinct `(line, variantId)` pairs passing through each stop index, cached per index.
List<List<(String, String)>> _stopVariantsOf(TripIndex ix) {
  final had = _stopVariants[ix];
  if (had != null) return had;
  final out = List.generate(ix.s.length, (_) => <(String, String)>[]);
  for (final e in ix.l.entries) {
    final line = e.key;
    for (final v in e.value.entries) {
      final pair = (line, v.key);
      final seen = <int>{};
      for (final k in v.value) {
        if (k >= 0 && k < out.length && seen.add(k)) {
          out[k].add(pair);
        }
      }
    }
  }
  return _stopVariants[ix] = out;
}

/// Stops within [radius] of any point in [pts], mapped to their minimum [distM].
Map<int, double> _stopsNear(TripIndex ix, List<Pt> pts, double radius) {
  final near = <int, double>{};
  if (pts.isEmpty || !(radius >= 0) || ix.s.isEmpty) return near;
  final grid = _gridOf(ix);
  // 111,000 m/deg is strictly below haversine's ~111,195 m/deg so the cell span never misses a stop.
  final spanLat = radius / 111000.0;
  for (final p in pts) {
    final (lat, lon) = p;
    final maxLat = lat.abs() + spanLat;
    var scanAll = maxLat >= 89.9;
    var rMin = 0, rMax = -1, cMin = 0, cMax = -1;
    if (!scanAll) {
      final spanLon = spanLat / cos(maxLat * pi / 180);
      if (lon - spanLon < -180 || lon + spanLon > 180) {
        scanAll = true;
      } else {
        rMin = ((lat - spanLat) / grid.dLat).floor();
        rMax = ((lat + spanLat) / grid.dLat).floor();
        cMin = ((lon - spanLon) / grid.dLon).floor();
        cMax = ((lon + spanLon) / grid.dLon).floor();
        final cells = (rMax - rMin + 1) * (cMax - cMin + 1);
        if (cells > ix.s.length) scanAll = true;
      }
    }
    if (scanAll) {
      for (var k = 0; k < ix.s.length; k++) {
        final d = distM(_pt(ix, k), p);
        if (d <= radius) {
          final prev = near[k];
          if (prev == null || d < prev) near[k] = d;
        }
      }
      continue;
    }
    for (var r = rMin; r <= rMax; r++) {
      for (var c = cMin; c <= cMax; c++) {
        final bucket = grid.at[(r, c)];
        if (bucket == null) continue;
        for (final k in bucket) {
          final d = distM(_pt(ix, k), p);
          if (d <= radius) {
            final prev = near[k];
            if (prev == null || d < prev) near[k] = d;
          }
        }
      }
    }
  }
  return near;
}

class _Arrival {
  final double cost, walk;
  final TripLeg leg;
  _Arrival(this.cost, this.walk, this.leg);
}

/// Trips with one change: a first line from near the start, then on foot (at most [xferM]) to a stop
/// of another line that gets off near the end. Per pair of lines the quickest; the first [max]
/// overall.
List<TripTransfer> findTransfers(
  TripIndex ix,
  List<Pt> from,
  List<Pt> to, [
  double radius = walkM,
  Set<String>? known,
  int max = 3,
]) {
  if (_closeEnough(from, to, radius)) return [];
  final dFrom = <int, double>{}, dTo = <int, double>{};
  double d(Map<int, double> cache, List<Pt> pts, int k) =>
      cache.putIfAbsent(k, () => _nearest(_pt(ix, k), pts));
  TripLeg leg(
    String line,
    String id,
    List<int> seq,
    List<double> cum,
    int i,
    int j,
  ) => TripLeg(
    line: line,
    id: id,
    i: i,
    j: j,
    from: seq[i],
    to: seq[j],
    stops: j - i,
    ride: cum[j] - cum[i],
  );

  // First leg: the quickest way to each stop, per line.
  final arrivals = <int, Map<String, _Arrival>>{};
  for (final e in ix.l.entries) {
    if (known != null && !known.contains(e.key)) continue;
    for (final v in e.value.entries) {
      final seq = v.value;
      final cum = _cumulative(ix, e.key, v.key, seq);
      var bestI = -1,
          bestV = double
              .infinity; // over boardings so far: walk minutes less the ride
      for (var j = 0; j < seq.length; j++) {
        if (bestI >= 0) {
          final cost = bestV + cum[j] / _rideMpm;
          final m = arrivals.putIfAbsent(seq[j], () => {});
          final had = m[e.key];
          if (had == null || cost < had.cost) {
            m[e.key] = _Arrival(
              cost,
              d(dFrom, from, seq[bestI]),
              leg(e.key, v.key, seq, cum, bestI, j),
            );
          }
        }
        final a = d(dFrom, from, seq[j]);
        if (a <= radius && _walkMin(a) - cum[j] / _rideMpm < bestV) {
          bestV = _walkMin(a) - cum[j] / _rideMpm;
          bestI = j;
        }
      }
    }
  }
  if (arrivals.isEmpty) return [];

  // Second leg: from each boarding stop, the quickest way to the end; joined to the first legs that
  // arrive within walking distance.
  final grid = _gridOf(ix);
  final best = <String, TripTransfer>{};
  for (final e in ix.l.entries) {
    if (known != null && !known.contains(e.key)) continue;
    for (final v in e.value.entries) {
      final seq = v.value;
      final cum = _cumulative(ix, e.key, v.key, seq);
      var g = double.infinity,
          gJ = -1; // over alightings after the stop: walk minutes plus the ride
      for (var i = seq.length - 2; i >= 0; i--) {
        final b = d(dTo, to, seq[i + 1]);
        if (b <= radius && _walkMin(b) + cum[i + 1] / _rideMpm < g) {
          g = _walkMin(b) + cum[i + 1] / _rideMpm;
          gJ = i + 1;
        }
        if (gJ < 0) continue;
        final (r, c) = grid.cell(ix.s[seq[i]].$2, ix.s[seq[i]].$3);
        for (var dr = -1; dr <= 1; dr++) {
          for (var dc = -1; dc <= 1; dc++) {
            for (final m in grid.at[(r + dr, c + dc)] ?? const <int>[]) {
              final arr = arrivals[m];
              if (arr == null) continue;
              final x = distM(_pt(ix, m), _pt(ix, seq[i]));
              if (x > xferM) continue;
              for (final a in arr.entries) {
                if (a.key == e.key) continue;
                final mn =
                    a.value.cost +
                    _walkMin(x) +
                    xferMin +
                    g -
                    cum[i] / _rideMpm;
                final key = '${a.key}\n${e.key}';
                final had = best[key];
                if (had == null || mn < had.min) {
                  best[key] = TripTransfer(
                    legs: [a.value.leg, leg(e.key, v.key, seq, cum, i, gJ)],
                    walk: a.value.walk + d(dTo, to, seq[gJ]),
                    xfer: x,
                    min: mn,
                  );
                }
              }
            }
          }
        }
      }
    }
  }
  final list = best.values.toList()
    ..sort((a, b) {
      final c = a.min.compareTo(b.min);
      if (c != 0) return c;
      final f = _byLine(a.legs[0].line, b.legs[0].line);
      return f != 0 ? f : _byLine(a.legs[1].line, b.legs[1].line);
    });
  return list.take(max).toList();
}

/// Where the given variants of a line end (the stop names), once each: the way the line goes.
List<String> termini(TripIndex ix, String line, List<String> variantIds) {
  final out = <String>[];
  for (final id in variantIds) {
    final seq = ix.l[line]?[id];
    if (seq == null || seq.isEmpty) continue;
    final k = seq.last;
    if (k < 0 || k >= ix.s.length) continue;
    final name = ix.s[k].$1;
    if (name.isNotEmpty && !out.contains(name)) out.add(name);
  }
  return out;
}

/// Metro, ISAP and tram stations as places to start or end at, with their lines.
List<Place> metroPlaces(List<MetroStation> stations) => [
  for (final s in stations)
    Place(
      label: s.name,
      pts: [(s.lat, s.lon)],
      lines: s.lines,
      kind: PlaceKind.metro,
    ),
];

// The suburban stations the rider knows by another name: Αθήνα is «Σταθμός Λαρίσης».
const _railLabels = {'Αθήνα': 'Αθήνα (Σταθμός Λαρίσης)'};

/// The Προαστιακός stations as places to start or end at: a train icon, their lines by name.
List<Place> suburbanPlaces(Suburban sub) => [
  for (final s in sub.stations.values)
    Place(
      label: _railLabels[s.name] ?? s.name,
      hint: [for (final c in s.corridors.toSet()) sub.corridors[c]?.name ?? c]
          .join(', '),
      pts: [(s.lat, s.lon)],
      lines: s.corridors.toSet().toList(),
      kind: PlaceKind.suburban,
    ),
];

/// The Προαστιακός stations as the offline planner takes them (as the metro's): their lines are the corridors.
List<MetroStation> railStations(Suburban sub) => [
  for (final s in sub.stations.values)
    (name: s.name, lat: s.lat, lon: s.lon, lines: s.corridors.toSet().toList()),
];

/// A Προαστιακός corridor with a station near the start and another near the end (the least walking), offline.
({String line, String from, String to, double walk})? suburbanDirect(
  Suburban sub,
  List<Pt> from,
  List<Pt> to,
  double radius,
) => metroDirect(railStations(sub), from, to, radius);

/// A bus to a Προαστιακός station and the train on, or the train first and a bus after it (as [busMetro], the
/// train at 45 km/h with a 15′ wait).
({
  TripLine bus,
  String station,
  String metroLine,
  String metroTo,
  bool busFirst,
  double min,
})?
busSuburban(
  TripIndex ix,
  Suburban sub,
  List<Pt> from,
  List<Pt> to, {
  double radius = 900,
  Set<String>? known,
  int tries = 3,
}) => busMetro(
  ix,
  railStations(sub),
  from,
  to,
  radius: radius,
  known: known,
  tries: tries,
  mpm: 750,
  waitMin: 15,
);

/// A metro or tram line with a station near the start and another near the end (the least walking):
/// the planner says so before the buses, which may take far longer.
({String line, String from, String to, double walk})? metroDirect(
  List<MetroStation> stations,
  List<Pt> from,
  List<Pt> to,
  double radius,
) {
  List<({MetroStation s, double d})> near(List<Pt> pts) {
    final out = <({MetroStation s, double d})>[];
    for (final s in stations) {
      final d = _nearest((s.lat, s.lon), pts);
      if (d <= radius) out.add((s: s, d: d));
    }
    return out;
  }

  final a = near(from), b = near(to);
  ({String line, String from, String to, double walk})? best;
  for (final x in a) {
    for (final y in b) {
      if (x.s.name == y.s.name) continue;
      String? line;
      for (final l in x.s.lines) {
        if (y.s.lines.contains(l)) {
          line = l;
          break;
        }
      }
      if (line != null && (best == null || x.d + y.d < best.walk)) {
        best = (line: line, from: x.s.name, to: y.s.name, walk: x.d + y.d);
      }
    }
  }
  return best;
}

/// A bus to a metro (or tram) station and the metro on to a station near the end, or the metro
/// first and a bus after it. Only the [tries] stations of the shared line nearest the other end
/// are tried, so it stays cheap. The quickest of both orders, or null. The train runs [mpm] metres a minute
/// with its stops, after [waitMin] minutes of waiting.
({
  TripLine bus,
  String station,
  String metroLine,
  String metroTo,
  bool busFirst,
  double min,
})?
busMetro(
  TripIndex ix,
  List<MetroStation> stations,
  List<Pt> from,
  List<Pt> to, {
  double radius = 900,
  Set<String>? known,
  int tries = 3,
  double mpm = 500,
  double waitMin = 5,
}) {
  if (_closeEnough(from, to, radius)) return null;
  ({
    TripLine bus,
    String station,
    String metroLine,
    String metroTo,
    bool busFirst,
    double min,
  })?
  best;
  final legs = <String, TripLine?>{}; // one bus search per station and order
  for (final busFirst in [true, false]) {
    // The metro end: every station within reach of the end (bus first) or of the start (metro first).
    final ends = busFirst ? to : from, other = busFirst ? from : to;
    for (final s in stations) {
      final walk = _nearest((s.lat, s.lon), ends);
      if (walk > radius) continue;
      final rs =
          [
            for (final r in stations)
              if (r.name != s.name && r.lines.any(s.lines.contains)) r,
          ]..sort(
            (a, b) => _nearest((
              a.lat,
              a.lon,
            ), other).compareTo(_nearest((b.lat, b.lon), other)),
          );
      for (final r in rs.take(tries)) {
        final rPt = <Pt>[(r.lat, r.lon)];
        final bus = legs.putIfAbsent(
          '$busFirst|${r.lat},${r.lon}',
          () =>
              (busFirst
                      ? findTrips(ix, other, rPt, walkM, known)
                      : findTrips(ix, rPt, other, walkM, known))
                  .firstOrNull,
        );
        if (bus == null) continue;
        final line = r.lines.firstWhere(s.lines.contains);
        // Metro at 30 km/h with the stops, five minutes to wait, and the walk at the metro end.
        final min =
            bus.min +
            distM((r.lat, r.lon), (s.lat, s.lon)) / mpm +
            waitMin +
            _walkMin(walk);
        if (best == null || min < best.min) {
          best = busFirst
              ? (
                  bus: bus,
                  station: r.name,
                  metroLine: line,
                  metroTo: s.name,
                  busFirst: true,
                  min: min,
                )
              : (
                  bus: bus,
                  station: s.name,
                  metroLine: line,
                  metroTo: r.name,
                  busFirst: false,
                  min: min,
                );
        }
      }
    }
  }
  return best;
}
