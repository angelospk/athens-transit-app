import 'athens_time.dart';
import 'board.dart';
import 'eta.dart';
import 'geo.dart';
import 'models.dart';
import 'plan.dart';
import 'route_steps.dart';

/// The step's boarding and alighting stop ids on its variant; null without them (a planner step not matched to
/// a variant, a train).
({String board, String? alight})? stepStops(RouteStep s, LineStatic? st) {
  final v = s.variant == null ? null : st?.variants[s.variant];
  final i = s.i, j = s.j;
  if (v == null || i == null || i < 0 || i >= v.stops.length) return null;
  return (
    board: v.stops[i],
    alight: j != null && j >= 0 && j < v.stops.length ? v.stops[j] : null,
  );
}

/// Seconds since the Athens midnight of [nowS].
int athensWallS(int nowS) {
  final w = athensWall(
    DateTime.fromMillisecondsSinceEpoch(nowS * 1000, isUtc: true),
  );
  return w.hour * 3600 + w.minute * 60 + w.second;
}

/// The next bus of the ride step [s] at its stop, in seconds: the live one first ([live]), else the stored
/// timetable ([schedule], offline); null when neither knows. A missed bus asks for the one after it: the live
/// buses still before the stop, the timetable's runs not yet there.
int? stepBusEta(
  RouteStep s, {
  required int nowS,
  LineStatic? st,
  LineLive? live,
  Map<String, dynamic>? schedule,
}) {
  final at = stepStops(s, st);
  if (at == null) return null;
  final arrival = _stepArrivals(
    s,
    st,
    _tripVehicles(s, live, nowS),
    nowS,
  ).firstOrNull;
  if (arrival != null) return arrival.etaS;
  final today = athensDay(
    DateTime.fromMillisecondsSinceEpoch(nowS * 1000, isUtc: true),
  );
  if (schedule == null ||
      schedule['expired'] == true ||
      (schedule['date'] != null && schedule['date'] != today)) {
    return null;
  }
  final deps = departuresFor(schedule, st!.variants[s.variant]!);
  if (deps == null) return null;
  final etas = plannedEtas(
    deps,
    st,
    s.variant!,
    s.i!,
    athensWallS(nowS),
    horizonS: 3 * 3600,
  )..sort();
  return etas.where((e) => e >= 0).firstOrNull;
}

/// The stops left to the get-off stop on the bus [vehicleId] rides; null when it is not known.
int? stepStopsLeft(
  RouteStep s,
  String vehicleId, {
  required int nowS,
  LineStatic? st,
  LineLive? live,
}) {
  final at = stepStops(s, st);
  final current = freshTripLive(live, nowS);
  if (at?.alight == null || current == null) return null;
  return arrivalsAt(
    at!.alight!,
    {s.line!: st!},
    {s.line!: current},
    nowS,
  ).where((a) => a.vehicleId == vehicleId).firstOrNull?.stopsLeft;
}

/// The bus [id] is still with the phone: its moved-on place within reach of [me].
bool stillOnBus(String id, Pt me, LineLive? live, int nowS) {
  final v = freshTripLive(live, nowS)?.vehicles
      .where(
        (v) =>
            v.id == id &&
            v.positionAt <= nowS &&
            nowS - v.positionAt <= maxFixAgeS,
      )
      .firstOrNull;
  return v != null && distM(predictAt(v, nowS), me) <= 150;
}

const _trackS = 90;
const _nearStopS = 180;
const _recentVehicleS = 60;
const _riderFreshS = 30;
const _serverSkewS = 2;
const _coMotionM = 80.0;

class _BusTrack {
  final shown = <Fix>[];
  final raw = <Fix>[];
}

/// Trip mode shares the same wait observations in the map and the service.
class TripBusWatch {
  final _fixes = <Fix>[];
  final _tracks = <String, _BusTrack>{};
  bool _sawFix = false;
  int? _lastNearStop;
  ({String id, int positionAt, int? passedAt})? _approaching;

  ({bool boarded, String? vehicle, bool passed, bool holdWait}) observe(
    RouteStep step,
    PlanLeg leg, {
    required int now,
    required Fix? fix,
    LineStatic? st,
    LineLive? live,
  }) {
    final current = _freshVehicles(live, now);
    final buses = _forStep(step, current);
    final arrivals = _stepArrivals(step, st, buses, now);
    final approaching = _approaching;
    if (approaching != null &&
        (approaching.passedAt == null
            ? now - approaching.positionAt > _trackS
            : now - approaching.passedAt! > _recentVehicleS)) {
      _approaching = null;
    }

    final previous = _fixes.lastOrNull;
    final nearBefore = _lastNearStop;
    final usable =
        fix != null &&
        freshTripSample(fix, now) &&
        (previous == null || fix.t >= previous.t);
    if (!usable) {
      _observePassage(
        step,
        leg,
        st,
        buses,
        arrivals,
        now: now,
        nearBefore: nearBefore,
      );
      return (
        boarded: false,
        vehicle: null,
        passed: false,
        holdWait: _sawFix || arrivals.isNotEmpty || fix != null,
      );
    }

    _sawFix = true;
    final distance = distM(fix.at, leg.fromAt);
    final newFix = previous == null || fix.t > previous.t;
    if (newFix) {
      if (previous != null && fix.t - previous.t > 40) {
        _fixes.clear();
        _tracks.clear();
      }
      _fixes
        ..add(fix)
        ..removeWhere((f) => fix.t - f.t > _trackS);
      if (distance <= 55) _lastNearStop = fix.t;
    }

    _recordVehicles(fix, buses);
    if (distance > 60) {
      final vehicle = _matchingVehicle(step, leg, buses, now);
      final near = _lastNearStop;
      if (vehicle != null ||
          (buses.isEmpty &&
              near != null &&
              fix.t - near <= _nearStopS &&
              distance <= 350 &&
              _movingAlong(step, leg, st, current, now))) {
        return (boarded: true, vehicle: vehicle, passed: false, holdWait: true);
      }
    }

    final passed = _observePassage(
      step,
      leg,
      st,
      buses,
      arrivals,
      now: now,
      nearBefore: nearBefore,
      nearNow: distance <= 60 ? fix.t : null,
    );
    return (boarded: false, vehicle: null, passed: passed, holdWait: true);
  }

  void _recordVehicles(Fix fix, List<Vehicle> buses) {
    final start = _fixes.first.t;
    for (final v in buses) {
      final p = predictAt(v, fix.t);
      if (distM(p, fix.at) > _coMotionM) continue;
      final track = _tracks.putIfAbsent(v.id, _BusTrack.new);
      if (track.shown.lastOrNull?.t != fix.t) {
        track.shown.add((t: fix.t, at: p));
      }
      if (v.positionAt > (track.raw.lastOrNull?.t ?? start - 1)) {
        track.raw.add((t: v.positionAt, at: (v.lat, v.lon)));
      }
    }
    for (final track in _tracks.values) {
      track.shown.removeWhere((f) => f.t < start);
      track.raw.removeWhere((f) => f.t < start);
    }
    _tracks.removeWhere((_, track) => track.shown.isEmpty);
  }

  String? _matchingVehicle(
    RouteStep step,
    PlanLeg leg,
    List<Vehicle> buses,
    int now,
  ) {
    final end = _fixes.last;
    if (_fixes.length < 2 || end.t - _fixes.first.t < 55) return null;
    for (var i = 0; i < _fixes.length && end.t - _fixes[i].t >= 55; i++) {
      final start = _fixes[i];
      if (step.variant == null &&
          distM(start.at, leg.toAt) - distM(end.at, leg.toAt) <= 60) {
        continue;
      }
      final positions = <String, List<Fix>>{};
      for (final v in buses) {
        final track = _tracks[v.id];
        if (track == null || now - v.positionAt > _recentVehicleS) continue;
        // A forecast may move even when the real bus has stopped reporting.
        // Look for raw movement while the rider was moving in this window.
        final aligned = <({Fix bus, Pt rider})>[];
        for (final raw in track.raw) {
          if (raw.t < start.t || raw.t > end.t) continue;
          final rider = _riderAt(raw.t);
          if (distM(raw.at, rider) <= _coMotionM) {
            aligned.add((bus: raw, rider: rider));
          }
        }
        if (aligned.length < 2) continue;
        final first = aligned.first, last = aligned.last;
        final moved = distM(first.bus.at, last.bus.at);
        if (moved >= 75 &&
            moved <= 35 * (last.bus.t - first.bus.t) &&
            distM(first.rider, last.rider) >= 60 &&
            now - last.bus.t <= _recentVehicleS) {
          positions[v.id] = track.shown;
        }
      }
      final match = boardedOn(
        _fixes.sublist(i),
        positions,
        withinM: _coMotionM,
      );
      if (match != null) return match;
    }
    return null;
  }

  Pt _riderAt(int t) {
    final i = _fixes.indexWhere((f) => f.t >= t);
    final after = _fixes[i];
    if (after.t == t || i == 0) return after.at;
    final before = _fixes[i - 1];
    final fraction = (t - before.t) / (after.t - before.t);
    return (
      before.at.$1 + fraction * (after.at.$1 - before.at.$1),
      before.at.$2 + fraction * (after.at.$2 - before.at.$2),
    );
  }

  bool _observePassage(
    RouteStep step,
    PlanLeg leg,
    LineStatic? st,
    List<Vehicle> buses,
    List<Arrival> arrivals, {
    required int now,
    required int? nearBefore,
    int? nearNow,
  }) {
    if (now < leg.departAt - 60) return false;
    final run = step.run;
    final approaching = _approaching;
    if (approaching != null) {
      final bus = buses.where((v) => v.id == approaching.id).firstOrNull;
      final sameRun = bus == null ? null : _matchesRun(run, bus);
      if (sameRun == false) {
        _approaching = null;
      } else {
        var passedAt = approaching.passedAt;
        // A rider fix may predate this poll. Keep the vehicle evidence until
        // another near-stop fix confirms the rider was still there.
        final lastNear =
            nearNow != null && bus != null && nearNow <= bus.positionAt
            ? nearNow
            : nearBefore;
        if (passedAt == null &&
            bus != null &&
            bus.positionAt > approaching.positionAt &&
            now - bus.positionAt <= _recentVehicleS &&
            lastNear != null &&
            (bus.positionAt - lastNear).abs() <= _riderFreshS &&
            (bus.positionAt >= leg.departAt || sameRun == true) &&
            _pastBoardingStop(step, st, bus)) {
          passedAt = bus.positionAt;
          _approaching = (
            id: approaching.id,
            positionAt: approaching.positionAt,
            passedAt: passedAt,
          );
        }
        if (passedAt != null) {
          if (nearNow == null || nearNow < passedAt) return false;
          _approaching = null;
          return true;
        }
      }
    }

    if (nearNow == null) return false;
    final runMatches = {for (final bus in buses) bus.id: _matchesRun(run, bus)};
    final relevant = arrivals.where((a) => runMatches[a.vehicleId] != false);
    final candidate =
        relevant.where((a) => runMatches[a.vehicleId] == true).firstOrNull ??
        relevant.where((a) => a.vehicleId == _approaching?.id).firstOrNull ??
        (_approaching == null
            ? relevant.where((a) => a.etaS <= 90).firstOrNull
            : null);
    if (candidate != null) {
      _approaching = (
        id: candidate.vehicleId,
        positionAt: candidate.positionAt,
        passedAt: null,
      );
    }
    return false;
  }

  bool _movingAlong(
    RouteStep step,
    PlanLeg leg,
    LineStatic? st,
    List<Vehicle> otherBuses,
    int now,
  ) {
    if (_fixes.length < 3 || now < leg.departAt - 60) return false;
    final variant = st?.variants[step.variant];
    final offsets = variant == null ? null : st!.offsetsFor(step.variant!);
    final i = step.i, j = step.j;
    final hasShape =
        variant != null &&
        variant.shape.length >= 2 &&
        offsets != null &&
        i != null &&
        j != null &&
        i >= 0 &&
        j > i &&
        j < offsets.length;
    final shape = hasShape ? variant.shape : [leg.fromAt, leg.toAt];
    final from = hasShape ? offsets[i] : 0.0;
    final to = hasShape ? offsets[j] : shapeLength(shape);
    final recent = _fixes.sublist(_fixes.length - 3);
    if (!_routeMotion(recent, shape, from, to, startWithinM: 150)) return false;
    // On a shared street, motion along two advertised variants cannot
    // determine which one the rider took.
    return !otherBuses.map((v) => v.variant).toSet().any((id) {
      final other = st?.variants[id]?.shape;
      return other != null &&
          _routeMotion(recent, other, 0, shapeLength(other));
    });
  }
}

bool _routeMotion(
  List<Fix> fixes,
  List<Pt> shape,
  double from,
  double to, {
  double? startWithinM,
}) {
  double? progress(Fix f) {
    final hits = projectCandidates(
      shape,
      f.at,
      maxOffM: 45,
    ).where((p) => p.s >= from - 55 && p.s <= to + 45);
    return hits.length == 1 ? hits.single.s - from : null;
  }

  final [start, mid, end] = fixes;
  final a = progress(start), b = progress(mid), c = progress(end);
  if (a == null ||
      b == null ||
      c == null ||
      c - a < 90 ||
      (startWithinM != null && a > startWithinM)) {
    return false;
  }
  bool drives(double distance, int seconds) =>
      seconds >= 4 && distance >= 3.5 * seconds && distance <= 35 * seconds;
  return drives(b - a, mid.t - start.t) && drives(c - b, end.t - mid.t);
}

final _oasaRun = RegExp(r'^oasa:run:(.+):\d{4}-\d{2}-\d{2}$');

/// True for a confirmed match, false for another known run, null without an ID.
bool? _matchesRun(String? planned, Vehicle bus) {
  final actual = bus.tripId;
  if (planned == null ||
      planned.isEmpty ||
      actual == null ||
      actual.isEmpty ||
      bus.tripGuess) {
    return null;
  }
  if (actual == planned) return true;
  return _oasaRun.firstMatch(planned)?.group(1) == actual ||
      _oasaRun.firstMatch(actual)?.group(1) == planned;
}

bool _pastBoardingStop(RouteStep step, LineStatic? st, Vehicle bus) {
  final stops = st?.variants[step.variant]?.stops;
  final board = step.i;
  if (stops == null || board == null || !pastByPosition(st!, bus, board)) {
    return false;
  }
  final next = bus.nextStopId;
  if (next == null) return true;
  final first = stops.indexOf(next), last = stops.lastIndexOf(next);
  if (first == last) return first > board;
  // A loop's repeated terminus can be next on the return. The position
  // check above must already place the bus beyond this boarding stop.
  return first == 0 &&
      last == stops.length - 1 &&
      last > board &&
      stops.indexOf(next, 1) == last;
}

bool freshTripSample(Fix fix, int now) =>
    fix.t <= now && now - fix.t <= _riderFreshS;

bool _freshServerTime(int t, int now) =>
    t <= now + _serverSkewS && now - t <= maxFixAgeS;

LineLive? freshTripLive(LineLive? live, int now) =>
    live != null && _freshServerTime(live.updatedAt, now) ? live : null;

List<Vehicle> _freshVehicles(LineLive? live, int now) =>
    freshTripLive(
      live,
      now,
    )?.vehicles.where((v) => _freshServerTime(v.positionAt, now)).toList() ??
    const [];

List<Vehicle> _forStep(RouteStep step, List<Vehicle> buses) =>
    step.variant == null
    ? buses
    : buses.where((v) => v.variant == step.variant).toList();

List<Vehicle> _tripVehicles(RouteStep step, LineLive? live, int now) =>
    _forStep(step, _freshVehicles(live, now));

List<Arrival> _stepArrivals(
  RouteStep step,
  LineStatic? st,
  List<Vehicle> buses,
  int now,
) {
  final at = stepStops(step, st);
  if (at == null || buses.isEmpty) return const [];
  final line = step.line!;
  return arrivalsAt(
    at.board,
    {line: st!},
    {
      line: LineLive(
        line: line,
        updatedAt: now,
        nextUpdateAt: now,
        vehicles: buses,
      ),
    },
    now,
  ).where((a) => a.variant == step.variant && a.stopIndex == step.i).toList();
}
