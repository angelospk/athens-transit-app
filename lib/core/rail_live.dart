// A planned train ride and what is known of it now. Suburban rail (Προαστιακός): its station in
// assets/suburban.json and the train on railway.gov.gr's live board (expected time, delay, cancelled). Metro and
// tram: the next departure of the STASY timetable (backend /v1/rail/stasy/departures), an estimate, never live.
// Pure Dart: no fetch, no Flutter.

import 'geo.dart';
import 'nearby.dart' show fold;
import 'plan.dart' show Itinerary;
import 'rail.dart';
import 'route_steps.dart';

const _nearStationM =
    400.0; // a plan's stop this close to a station is that station
const _runSlackS =
    600; // a train more than 10′ off the planned time is not the planned one
const _sameRunS = 4 * 3600; // the planned train by its number: at most 4 h off its planned time (else another day's)

/// The suburban station of a plan stop: by its id (`proastiakos:<railway.gov.gr id>`), else its name, else the
/// nearest station within 400 m of [at]. Null when none fits.
RailStation? railStationFor(
  Suburban sub, {
  String? stopId,
  String? name,
  Pt? at,
}) {
  if (stopId != null) {
    final hit = sub.stations[stopId.substring(stopId.indexOf(':') + 1)];
    if (hit != null) return hit;
  }
  if (name != null && name.isNotEmpty) {
    final hit = sub.byName(name);
    if (hit != null) return hit;
  }
  if (at == null) return null;
  RailStation? best;
  var bestD = _nearStationM;
  for (final s in sub.stations.values) {
    final d = distM(at, (s.lat, s.lon));
    if (d <= bestD) {
      best = s;
      bestD = d;
    }
  }
  return best;
}

/// The train number of a planned suburban run: "proastiakos:run:2539:2026-10-28" -> "2539"; null otherwise.
String? railTrainOf(String? run) {
  if (run == null) return null;
  final m = RegExp(r'(?:^|:)run:([^:]+):').firstMatch(run);
  final no = m?.group(1)?.trim();
  return no == null || no.isEmpty ? null : no;
}

/// Which way a ride from station [fromId] to [toId] goes, as a test on a departure of the board: the ends of
/// the corridors that run through both, from→to, against the ends the board's next stop gives
/// ([Suburban.towards]). Null (no test) when the corridors do not tell.
bool Function(RailDeparture)? railWay(
  Suburban sub,
  String fromId,
  String? toId,
) {
  if (toId == null || toId == fromId) return null;
  final ends = <String>{};
  for (final c in sub.corridors.values) {
    final i = c.stations.indexOf(fromId), k = c.stations.indexOf(toId);
    if (i < 0 || k < 0 || i == k) continue;
    final end = sub.stations[k > i ? c.stations.last : c.stations.first];
    if (end != null) ends.add(end.name);
  }
  if (ends.isEmpty) return null;
  return (d) {
    final to = sub.towards(fromId, d.next);
    // The board's next stop is the station the ride ends at: the right way, whatever the corridor.
    if (sub.byName(d.next)?.id == toId) return true;
    return to.isEmpty || to.any(ends.contains);
  };
}

/// The train of the board ([deps]) that stands for a ride: the planned train by its number ([train]) and only
/// that one (at most 4 h off [plannedAtS]); else with a planned time ([plannedAtS], unix s) the train of [way] nearest it by the timetable, at most 10′ off;
/// else the first train of [way] not cancelled that leaves after [reachS] from [now]. A completed train never;
/// a cancelled one only as the planned one (the rider must know).
RailDeparture? pickTrain(
  List<RailDeparture> deps, {
  required DateTime now,
  String? train,
  int? plannedAtS,
  int reachS = 0,
  bool Function(RailDeparture)? way,
}) {
  final open = [
    for (final d in deps)
      if (d.status != 'completed') d,
  ];
  if (train != null && train.isNotEmpty) {
    // The plan named its train: that one or none, never another near the time. With a planned time, only
    // within 4 h of it: the same number on another day (around midnight) is another run.
    return open
        .where(
          (d) =>
              d.train == train &&
              (plannedAtS == null ||
                  (d.scheduled.millisecondsSinceEpoch ~/ 1000 - plannedAtS)
                          .abs() <=
                      _sameRunS),
        )
        .firstOrNull;
  }
  final ok = [
    for (final d in open)
      if (way == null || way(d)) d,
  ];
  if (plannedAtS != null) {
    RailDeparture? best;
    var bestD = _runSlackS + 1;
    for (final d in ok) {
      final off = (d.scheduled.millisecondsSinceEpoch ~/ 1000 - plannedAtS)
          .abs();
      if (off < bestD) {
        best = d;
        bestD = off;
      }
    }
    return best;
  }
  final from = now.add(Duration(seconds: reachS));
  final next = [
    for (final d in ok)
      if (!d.cancelled && !d.expected.isBefore(from)) d,
  ]..sort((a, b) => a.expected.compareTo(b.expected));
  return next.firstOrNull;
}

/// The minutes a train is late: the board's own delay, else expected less scheduled.
int railDelayMin(RailDeparture d) =>
    d.delayMin ?? d.expected.difference(d.scheduled).inMinutes;

// STASY writes its lines as it likes ("T6", "Τ6", "ΓΡΑΜΜΗ 1"): Greek letters that look Latin read as Latin.
String _lineKey(String s) {
  final f = fold(s).replaceAll(RegExp(r'\s+'), '');
  const look = {
    'τ': 't',
    'μ': 'm',
    'α': 'a',
    'κ': 'k',
    'ε': 'e',
    'ο': 'o',
    'ρ': 'p',
    'ν': 'n',
    'β': 'b',
    'η': 'h',
    'ι': 'i',
    'χ': 'x',
    'υ': 'y',
    'ζ': 'z',
  };
  return [for (final c in f.split('')) look[c] ?? c].join();
}

/// The same metro or tram line, however STASY or the plan writes it ('T6', 'Τ6').
bool sameRailLine(String a, String b) => _lineKey(a) == _lineKey(b);

/// One departure of the STASY timetable picked for a ride: seconds from the fetch, its clock ("HH:MM", GTFS)
/// and whether the timetable is only indicative.
typedef StasyPick = ({int inS, String? t, bool indicative});

/// The departure of the STASY answer ([body], /v1/rail/stasy/departures) that stands for a metro or tram ride:
/// its line ([line], as the plan labels it), its way ([headsign], when the answer has it for that line: none of
/// that way is null, never the other way), and
/// with a planned time ([plannedInS], s from the fetch) the one nearest it, at most 10′ off; else the first
/// after [reachS]. Null when nothing fits: the plan's own time stays.
StasyPick? pickStasy(
  Map<String, dynamic>? body, {
  required String line,
  String? headsign,
  int? plannedInS,
  int reachS = 0,
}) {
  if (body == null) return null;
  final key = _lineKey(line);
  final all = [
    for (final d in body['departures'] as List? ?? const [])
      if (d is Map && _lineKey('${d['line'] ?? ''}') == key && d['in_s'] is num)
        d,
  ];
  var deps = all;
  if (headsign != null && headsign.isNotEmpty) {
    final way = [
      for (final d in all)
        if (fold('${d['headsign'] ?? ''}') == fold(headsign)) d,
    ];
    if (way.isNotEmpty) {
      deps = way;
    } else if (all.any((d) => '${d['headsign'] ?? ''}'.trim().isNotEmpty)) {
      return null; // the line runs only the other way here now: never its departures
    }
  }
  final indicative = body['indicative'] == true;
  StasyPick pick(Map<dynamic, dynamic> d) => (
    inS: (d['in_s'] as num).toInt(),
    t: d['t'] as String?,
    indicative: indicative,
  );
  if (plannedInS != null) {
    Map<dynamic, dynamic>? best;
    var bestD = _runSlackS + 1;
    for (final d in deps) {
      final off = ((d['in_s'] as num).toInt() - plannedInS).abs();
      if (off < bestD) {
        best = d;
        bestD = off;
      }
    }
    return best == null ? null : pick(best);
  }
  final next = [
    for (final d in deps)
      if ((d['in_s'] as num) >= reachS) d,
  ]..sort((a, b) => (a['in_s'] as num).compareTo(b['in_s'] as num));
  return next.isEmpty ? null : pick(next.first);
}

/// The followed trip's steps with ride [k] as its train ([d], the planned train on its boarding station's live
/// board) runs now: late against the step's own times (they may hold the delay seen at «Ακολούθησε» already), or
/// cancelled. The step's times stay (the train is found by them); a second delay replaces the first. Null when
/// nothing changed (or no train was read).
List<RouteStep>? followTrain(List<RouteStep> steps, int k, RailDeparture? d) {
  if (d == null || k < 0 || k >= steps.length || steps[k].departAt == null)
    return null;
  final s = steps[k];
  final late = d.expected.millisecondsSinceEpoch ~/ 1000 - s.departAt!;
  if (s.late == late && s.cancelled == d.cancelled) return null;
  return [...steps]..[k] = s.live(late: late, cancelled: d.cancelled);
}

/// The first timed ride after step [k] that the trip ([it], from [steps]) now reaches after it leaves because of
/// a live delay before it (also from a train already left, on the walk of the change). Its line and the delay in
/// minutes, for «Δεν προλαβαίνεις το 040 · το τρένο αργεί 8′». Null when every timed ride is still reached, or no
/// train runs late (the plan's own rounding is no miss).
({int leg, String line, int lateMin})? missedLink(
  List<RouteStep> steps,
  Itinerary it,
  int k,
) {
  var late = 0;
  for (var i = 0; i < k && i < steps.length; i++) {
    if (steps[i].kind != StepKind.walk)
      late = steps[i].late; // the last ride before: its delay carries on
  }
  for (var i = k; i < steps.length && i < it.legs.length; i++) {
    final s = steps[i];
    if (i > k &&
        late > 0 &&
        s.kind != StepKind.walk &&
        s.departAt != null &&
        it.legs[i].departAt < it.legs[i - 1].arriveAt) {
      return (leg: i, line: s.line ?? '', lateMin: (late + 59) ~/ 60);
    }
    if (s.late > late) late = s.late;
  }
  return null;
}

/// One reading of the followed train, shared by the app and the service: the Προαστιακός ride the trip waits for
/// or walks to (none once on board: its boarding board no longer lists it), its train on the boarding station's
/// board, the steps moved to it. At most every 30 s by [liveAt], the last reading of either side. The steps (the
/// same when nothing changed: the reading still counts) or null when there is nothing to read, or it failed
/// (offline: the last reading stays).
Future<List<RouteStep>?> readTrain(
  List<RouteStep> steps,
  int leg,
  bool riding, {
  required int nowS,
  required int liveAt,
  required Future<Suburban> Function() suburban,
  required Future<List<RailDeparture>> Function(String stationId) board,
}) async {
  if (nowS - liveAt < 30) return null;
  final k = riding ? leg + 1 : leg;
  final i = steps.indexWhere((s) => s.kind != StepKind.walk, k);
  if (i < 0) return null;
  final s = steps[i];
  if (!s.suburban || s.departAt == null) return null;
  try {
    final sub = await suburban();
    final a = railStationFor(
      sub,
      stopId: s.fromStop,
      name: s.from,
      at: s.fromAt,
    );
    if (a == null) return null;
    final b = railStationFor(sub, stopId: s.toStop, name: s.to, at: s.toAt);
    final d = pickTrain(
      await board(a.id),
      now: DateTime.fromMillisecondsSinceEpoch(nowS * 1000, isUtc: true),
      train: railTrainOf(s.run),
      plannedAtS: s.departAt,
      way: railWay(sub, a.id, b?.id),
    );
    if (d == null) return null; // not on the board: no reading (a matched one of the other side stays)
    return followTrain(steps, i, d) ?? steps;
  } catch (_) {
    return null;
  }
}
