import 'geo.dart';
import 'models.dart';
import 'motion.dart';
import 'nearby.dart' show fold;

const maxFixAgeS =
    120; // an older position says nothing about where the bus is now
const freshGpsAgeS = 90; // GPS fixes up to this age count as fresh live data
const lateDelayThresholdS = 120; // >= 2 min late across arrival views
const earlyDelayThresholdS = -60; // <= -1 min early across arrival views

enum StopBoardState {
  offline,
  failed,
  loading,
  live,
  estimate,
  timetable,
  empty,
}

/// How fresh a stop board is, from its rows' GPS age and the screen's loading/error flags.
StopBoardState stopBoardState({
  required bool offline,
  required bool failed,
  required bool loading,
  required List<Arrival> first,
  required bool scheduled,
  required int nowS,
  bool gps = true,
  bool cached = false,
}) {
  if (offline) return StopBoardState.offline;
  if (failed) return StopBoardState.failed;
  if (loading) return StopBoardState.loading;
  bool aged(Arrival a) =>
      gps && a.positionAt > 0 && nowS - a.positionAt > freshGpsAgeS;
  if (cached && first.isNotEmpty) return StopBoardState.estimate;
  if (first.any((a) => !a.estimate && !aged(a))) return StopBoardState.live;
  if (first.isNotEmpty) return StopBoardState.estimate;
  return scheduled ? StopBoardState.timetable : StopBoardState.empty;
}

const _fallbackSpeed =
    3.5; // m/s, as driveSeconds (athens-transit-map/src/lib/eta.ts)
const _minSpeed = 1.0; // m/s: slower than this is a standstill, not a speed
const _maxSpeed = 15.0; // m/s
const _stepM = 200.0;
const _passedM = 30.0;
const _hereM = 50.0;

double _sane(double s) => s.clamp(_minSpeed, _maxSpeed).toDouble();

/// Stops left to the boarding stop stops[i], itself included (1 = the bus's next stop is yours), or
/// null: passed, unknown next stop, or an old fix. A next stop the variant passes twice (loops) says
/// nothing about which pass it is: null until the bus reaches another stop.
int? stopsLeft(List<String> stops, int i, Vehicle v, int nowS) {
  final next = v.nextStopId;
  if (next == null ||
      next.isEmpty ||
      !(nowS - v.positionAt <= maxFixAgeS) ||
      i < 0 ||
      i >= stops.length)
    return null;
  final k = stops.indexOf(next);
  if (k < 0 || k > i || stops.indexOf(next, k + 1) >= 0) return null;
  return i - k + 1;
}

final _shapeRoutes = Expando<ShapeRoute>();

double? _serverAlong(Variant variant, Vehicle v) {
  final along = v.alongM;
  if (along == null) return null;
  final route = _shapeRoutes[variant] ??= ShapeRoute(
    shape: variant.shape,
    cum: cumulative(variant.shape),
    lengthM: variant.lengthM,
  );
  return alongS(route, along, (v.lat, v.lon));
}

/// Projects [v] onto its variant shape once, returning its position `s` (metres along the shape), or null.
double? vehicleAlongM(LineStatic st, Vehicle v) {
  final vid = v.variant;
  final variant = vid == null ? null : st.variants[vid];
  if (vid == null || variant == null) return null;
  final along = _serverAlong(variant, v);
  if (along != null) return along;
  final offs = st.offsetsFor(vid);
  final cands = projectCandidates(variant.shape, (v.lat, v.lon));
  if (cands.isEmpty) return null;

  var pool = cands;
  final next = v.nextStopId;
  final nextK = next == null ? -1 : variant.stops.indexOf(next);
  if (nextK >= 0 && nextK < offs.length) {
    final limit = offs[nextK] + _passedM;
    final ok = cands.where((c) => c.s <= limit).toList();
    // The latest leg before the next stop: the pass of a loop the bus is on.
    if (ok.isNotEmpty) pool = [ok.last];
  }
  var best = pool.first;
  for (final c in pool) {
    if (c.offM < best.offM) best = c;
  }
  return best.s;
}

/// Metres along the shape from [v] to stops[stopIndex] of its variant (negative once past it), or
/// null: unknown variant, off the route.
double? metresToStop(LineStatic st, Vehicle v, int stopIndex) {
  final vid = v.variant;
  if (vid == null || !st.variants.containsKey(vid)) return null;
  final offs = st.offsetsFor(vid);
  if (stopIndex < 0 || stopIndex >= offs.length) return null;
  final s = vehicleAlongM(st, v);
  return s == null ? null : offs[stopIndex] - s;
}

/// The position alone puts [v] past stops[stopIndex]: every leg of the shape it could be on is past
/// the stop, so a shape that doubles back near the stop never counts (whatever next_stop_id says).
bool pastByPosition(LineStatic st, Vehicle v, int stopIndex) {
  final vid = v.variant;
  final variant = vid == null ? null : st.variants[vid];
  if (vid == null || variant == null) return false;
  final offs = st.offsetsFor(vid);
  if (stopIndex < 0 || stopIndex >= offs.length) return false;
  final along = _serverAlong(variant, v);
  if (along != null) return along - offs[stopIndex] > _passedM;
  final cands = projectCandidates(variant.shape, (v.lat, v.lon));
  return cands.isNotEmpty &&
      cands.every((c) => c.s - offs[stopIndex] > _passedM);
}

/// Seconds until [v] covers [metres] along its route (from a pre-projected [vehicleAlongM]), or null.
int? etaSecondsForMetres(double? m, Vehicle v, int nowS) {
  if (m == null || m < -_passedM) return null;
  var d = m < 0 ? 0.0 : m;

  final steps = v.pathSpeeds;
  final known = [
    for (final s in steps ?? const <double?>[])
      if (s != null && s.isFinite) s,
  ];
  final speed = v.speed;
  final base = known.isNotEmpty
      ? _sane(known.reduce((a, b) => a + b) / known.length)
      : speed != null && speed.isFinite && speed > 0
      ? _sane(speed)
      : _fallbackSpeed;
  var t = 0.0;
  var i = 0;
  while (d > 0) {
    final seg = d < _stepM ? d : _stepM;
    final step = steps != null && i < steps.length ? steps[i] : null;
    final sp = step != null && step.isFinite ? _sane(step) : base;
    t += seg / sp;
    d -= seg;
    i++;
  }
  final left = t - (nowS - v.positionAt);
  // Only an old fix (the offline estimate) can run out this far: the bus has gone by.
  if (left < -maxFixAgeS) return null;
  return (left < 0 ? 0 : left).round();
}

/// Seconds until [v] reaches stops[stopIndex] of its variant, or null (passed, unknown variant,
/// off the route).
int? etaSeconds(LineStatic st, Vehicle v, int stopIndex, int nowS) =>
    etaSecondsForMetres(metresToStop(st, v, stopIndex), v, nowS);

class Arrival {
  final String line, variant, headsign, vehicleId;
  final int etaS;
  final int? stopsLeft, delayS;
  final int positionAt;
  final bool estimate;
  final String?
  back; // on a loop, the place the bus heads back to once past the turn
  final int? stopIndex; // the index in the variant's stops this arrival is for (a loop lists its first stop twice)
  final int?
  distanceM; // server stop board: metres to the stop, for the «στη στάση» state
  /// Seconds from now that 8 in 10 such buses arrive within, from the server's stop board; both or neither.
  final int? lowS, highS;
  final bool waiting; // server stop board: still at its first stop
  bool get atStop =>
      stopsLeft == 1 && distanceM != null && distanceM! <= _hereM;
  const Arrival({
    required this.line,
    required this.variant,
    required this.headsign,
    required this.vehicleId,
    required this.etaS,
    required this.stopsLeft,
    required this.delayS,
    required this.positionAt,
    this.estimate = false,
    this.back,
    this.stopIndex,
    this.distanceM,
    this.lowS,
    this.highS,
    this.waiting = false,
  });
}

/// Live vehicles still before [stopId], soonest first.
List<Arrival> arrivalsAt(
  String stopId,
  Map<String, LineStatic> statics,
  Map<String, LineLive> lives,
  int nowS, {
  bool estimate = false,
}) {
  final out = <Arrival>[];
  for (final e in lives.entries) {
    final st = statics[e.key];
    if (st == null) continue;
    for (final v in e.value.vehicles) {
      final vid = v.variant;
      final variant = vid == null ? null : st.variants[vid];
      if (vid == null || variant == null) continue;
      final stops = variant.stops;
      final nextK = v.nextStopId == null ? 0 : stops.indexOf(v.nextStopId!);
      var i = stops.indexOf(stopId, nextK < 0 ? 0 : nextK);
      if (i < 0) continue;
      final hits = [
        for (var k = i; k < stops.length; k++)
          if (stops[k] == stopId) k,
      ];
      if (hits.length > 1) {
        // A loop can list a stop twice: take the upcoming occurrence from the server's along_m.
        final along = _serverAlong(variant, v);
        final offs = st.offsetsFor(vid);
        if (along != null && hits.every((k) => k < offs.length)) {
          i = hits.firstWhere(
            (k) => offs[k] >= along - _passedM,
            orElse: () => hits.last,
          );
        }
      }
      final eta = etaSeconds(st, v, i, nowS);
      if (eta == null) continue;
      out.add(
        Arrival(
          line: e.key,
          variant: vid,
          headsign: variant.headsign,
          vehicleId: v.id,
          etaS: eta,
          stopsLeft: stopsLeft(stops, i, v, nowS),
          delayS: v.delayS,
          positionAt: v.positionAt,
          estimate: estimate,
          back: st.returnsTo(vid, i),
          stopIndex: i,
        ),
      );
    }
  }
  out.sort((a, b) => a.etaS.compareTo(b.etaS));
  return out;
}

/// Of the ETAs of a bus's next stops (in order), the first to show. An old fix makes the stops the bus
/// has passed since read 0 ("τώρα") or null: of those at the front only the last 0 stays, the stop the
/// bus is at.
int firstUpcoming(List<int?> etas) {
  var k = 0;
  while (k < etas.length && (etas[k] ?? 0) == 0) {
    k++;
  }
  // etas[0..k) are all 0 or null: keep the last of them if it is a 0.
  return k > 0 && etas[k - 1] == 0 ? k - 1 : k;
}

/// Of the same ETAs, the first stop a rider can still get off at: the stop the bus is at is too late.
int firstAlight(List<int?> etas) {
  final k = firstUpcoming(etas);
  return k < etas.length && etas[k] == 0 ? k + 1 : k;
}

/// The timetable direction (backend /v1/lines/{id}/schedule) that matches [v], or null when none fits
/// for sure. A GTFS headsign names both ends ("start - via - end"), and the timetable direction is named
/// after its end. Names are folded and lose notes in brackets ("(Προσωρινή λόγω έργων)"). The only
/// direction that matches that end (either contains the other), else the only one with its last word
/// ("Α. ΠΑΤΗΣΙΑ" = "ΑΝΩ ΠΑΤΗΣΙΑ"), else the only one with the same whole name. A direction that also
/// fits the start is never the end's (unless a loop starts where it ends). Never by direction number:
/// every GTFS variant has 0.
final _dirBracketRe = RegExp(r'\([^)]*\)?');
final _dirSpaceRe = RegExp(r'\s+');
final _dirWordRe = RegExp(r'[ .]');

Map<String, dynamic>? directionFor(Map<String, dynamic> schedule, Variant v) {
  final dirs = [
    for (final d in schedule['directions'] as List? ?? const [])
      d as Map<String, dynamic>,
  ];
  String plain(String s) =>
      fold(s)
          .replaceAll(_dirBracketRe, ' ')
          .replaceAll(_dirSpaceRe, ' ')
          .trim();
  String h(Map<String, dynamic> d) => plain('${d['headsign'] ?? ''}');
  Map<String, dynamic>? only(bool Function(String h) fits) {
    final hit = dirs.where((d) => h(d).isNotEmpty && fits(h(d))).toList();
    return hit.length == 1 ? hit.single : null;
  }

  final parts = v.headsign.split(' - ');
  final end = plain(parts.last), start = plain(parts.first);
  List<String> words(String s) => s.split(_dirWordRe);
  bool near(String x, String place) =>
      place.isNotEmpty &&
      (x.contains(place) ||
          place.contains(x) ||
          (words(place).last.length >= 4 &&
              words(x).contains(words(place).last)));
  final twoEnds =
      parts.length >= 2 && start != end; // a loop starts where it ends
  bool isStart(String x) => twoEnds && (x.contains(start) || start.contains(x));
  return (end.isEmpty
          ? null
          : only((x) => (x.contains(end) || end.contains(x)) && !isStart(x))) ??
      only(
        (x) => twoEnds && near(x, end) && !near(x, start),
      ) ?? // the start shares the word: not it
      only((x) => x == plain(v.headsign));
}

/// The departures ("HH:MM") of an already-resolved timetable direction map.
List<String> departuresOf(Map<String, dynamic> direction) => [
  for (final x in direction['departures'] as List? ?? const [])
    '${(x as Map)['t'] ?? ''}',
];

/// The departures ("HH:MM") of [directionFor].
List<String>? departuresFor(Map<String, dynamic> schedule, Variant v) {
  final d = directionFor(schedule, v);
  return d == null ? null : departuresOf(d);
}

/// The last run of the day of the variant's timetable direction: its departure ("HH:MM", "24:40"
/// after midnight) and when it passes stop [i] of [variantId], in seconds since today's Athens
/// midnight (past 24 h after it). Same run time as [plannedEtas].
({String t, int atStopS})? lastRun(
  Map<String, dynamic> schedule,
  LineStatic st,
  String variantId,
  int i, {
  double speedMps = 4.2,
}) {
  if (schedule['expired'] == true) return null; // not today's timetable
  final v = st.variants[variantId];
  final deps = v == null ? null : departuresFor(schedule, v);
  final offs = st.offsetsFor(variantId);
  if (deps == null || i < 0 || i >= offs.length) return null;
  ({String t, int s})? last;
  for (final t in deps) {
    final p = t.split(':');
    final h = p.length >= 2 ? int.tryParse(p[0]) : null,
        m = p.length >= 2 ? int.tryParse(p[1]) : null;
    if (h == null || m == null) continue;
    final s = h * 3600 + m * 60;
    if (last == null || s > last.s) last = (t: t, s: s);
  }
  if (last == null) return null;
  return (
    t: last.t,
    atStopS: (last.s + (offs[i] - offs.first) / speedMps).round(),
  );
}

/// Runs of the variant's timetable direction that did not start (the server saw no bus leave for
/// them: seen false) and would reach stop [i] of [variantId] from [pastS] ago to [horizonS] ahead of
/// [nowWallS] (seconds since Athens midnight): their departure ("HH:MM"), the seconds until they
/// would have been at the stop (negative: already) and that time at the stop ([atStop], "HH:MM", what the
/// stop shows). Same run time as [plannedEtas].
List<({String t, int etaS, String atStop})> missedRuns(
  Map<String, dynamic> schedule,
  LineStatic st,
  String variantId,
  int i,
  int nowWallS, {
  double speedMps = 4.2,
  int pastS = 900,
  int horizonS = 1800,
  Map<String, dynamic>? direction,
}) {
  final v = st.variants[variantId];
  final dir = direction ?? (v == null ? null : directionFor(schedule, v));
  final offs = st.offsetsFor(variantId);
  if (dir == null || i < 0 || i >= offs.length) return const [];
  final run = (offs[i] - offs.first) / speedMps;
  final out = <({String t, int etaS, String atStop})>[];
  for (final x in dir['departures'] as List? ?? const []) {
    final m = x as Map;
    if (m['seen'] != false) continue;
    final t = '${m['t'] ?? ''}';
    final p = t.split(':');
    final h = p.length >= 2 ? int.tryParse(p[0]) : null,
        mm = p.length >= 2 ? int.tryParse(p[1]) : null;
    if (h == null || mm == null) continue;
    final eta = (h * 3600 + mm * 60 + run - nowWallS).round();
    if (eta >= -pastS && eta <= horizonS)
      out.add((
        t: t,
        etaS: eta,
        atStop: wallClock(h * 3600 + mm * 60 + run.round()),
      ));
  }
  return out;
}

/// "HH:MM" of [s] seconds after an Athens midnight (past 24:00 too), to the nearest minute.
String wallClock(int s) {
  final m = (s / 60).round();
  return '${(m ~/ 60 % 24).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
}

/// Seconds until runs that have not started yet reach stop [i] of [variantId]: each departure from the
/// start ("HH:MM", GTFS style, "24:15" after midnight) not yet gone at [nowWallS] (seconds since Athens
/// midnight), plus the distance to the stop at [speedMps]. Within [horizonS]; with [afterS], only runs
/// more than 2′ after it (the last live bus of the direction covers its own run).
/// When nothing is within [horizonS], looks up to [fallbackHorizonS] (12 h by default) for the next
/// scheduled departures, so a late-night stop card is not empty after the last run of the hour.
List<int> plannedEtas(
  List<String> deps,
  LineStatic st,
  String variantId,
  int i,
  int nowWallS, {
  int? afterS,
  double speedMps = 4.2,
  int horizonS = 3600,
  int fallbackHorizonS = 12 * 3600,
  bool byStop = false,
}) {
  final offs = st.offsetsFor(variantId);
  if (i < 0 || i >= offs.length) return const [];
  final run = (offs[i] - offs.first) / speedMps;
  List<int> collect(int limit) {
    final out = <int>[];
    for (final t in deps) {
      final p = t.split(':');
      final h = p.length >= 2 ? int.tryParse(p[0]) : null,
          m = p.length >= 2 ? int.tryParse(p[1]) : null;
      if (h == null || m == null) continue;
      final dep = h * 3600 + m * 60;
      // Gone: a live bus or a run that did not start. [byStop] (a city whose buses send no position, app#61):
      // no live bus stands for a started run, so it shows until it is past the stop.
      if ((byStop ? dep + run : dep) < nowWallS - 60) continue;
      final eta = (dep + run - nowWallS).round();
      if (eta > limit || (afterS != null && eta <= afterS + 120)) continue;
      out.add(eta);
    }
    return out..sort();
  }

  final out = collect(horizonS);
  if (out.isNotEmpty || fallbackHorizonS <= horizonS) return out;
  return collect(fallbackHorizonS);
}
