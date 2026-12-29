// A planned trip as the steps to follow: walk to the stop, which bus and where to get off, the
// change, the metro, the walk to the end. For the route screen; the minutes are the planner's
// estimates (walking 4.5 km/h on streets, the bus 15 km/h with its stops, the metro 30 km/h).

import 'dart:math';

import 'eta.dart' show Arrival;
import 'geo.dart';
import 'leave.dart' show walkMinutes;
import 'models.dart';
import 'rail.dart' show suburbanCorridorName;
import 'trip.dart';

enum StepKind { walk, bus, metro }

const _stepWalkM = 40.0; // closer is the same place: no walk step
const metroWaitMin = 5; // the planner's wait for a train
const suburbanWaitMin = 15; // the offline planner's wait for a suburban train (one every 15 to 60 minutes)
const suburbanMpm = 750.0; // a suburban train, stops included: 45 km/h

class RouteStep {
  final StepKind kind;
  final String? line, variant; // bus or metro line; the bus's variant
  final String? lineName; // the line as a rider reads it, when not [line]: a Προαστιακός corridor («Πειραιάς – Αεροδρόμιο»)
  final List<String> altLines; // co-serving alternative line labels for the same corridor (e.g. ['Α2', 'Β2'])
  final String from,
      to; // stop or station names; '' for the trip's own start or end
  final String? toward; // the bus's last stop (where it goes)
  final Pt? fromAt, toAt; // null: the trip's own start or end
  final List<Pt> shape; // routed corridor, when the timed planner supplied one
  final int? i, j; // board and get-off index in the variant's stops
  final int stops, min; // stops on the bus; estimated minutes on the way
  final int wait; // minutes waiting before this step (a change, the metro)
  final int? distanceM; // routed street distance in metres for a walking step when provided by the planner
  final bool suburban; // a metro-kind step on the Προαστιακός (suburban rail), not the metro or the tram
  final int? arriveAt; // Exact end of a timed step, before display rounding.
  final int? departAt; // a ride of a timed trip: its planned departure (unix s)
  final String? fromStop, toStop; // a ride of a timed trip: the plan's stop ids ("proastiakos:<id>", "stasy:<id>")
  final String? run; // a ride of a timed trip: the plan's run ("proastiakos:run:<train>:<day>")
  final bool liveDeparture, missedDeparture;
  final int late; // a followed ride: seconds its train runs late now (live board); [departAt] stays the plan's
  final bool cancelled; // a followed ride: the live board cancelled its train
  final bool exit; // a walk step: the way out of station [from] (a timed trip's planner counts it, #38)
  final bool entry; // a walk step: the way into station [from], down to the platform (UX v2 7A)
  final bool change; // a walk step: a change inside station [from] to the metro line [line] (UX v2 7A)
  const RouteStep({
    required this.kind,
    this.line,
    this.lineName,
    this.altLines = const [],
    this.variant,
    required this.from,
    required this.to,
    this.toward,
    this.fromAt,
    this.toAt,
    this.shape = const [],
    this.i,
    this.j,
    this.stops = 0,
    required this.min,
    this.wait = 0,
    this.distanceM,
    this.suburban = false,
    this.exit = false,
    this.entry = false,
    this.change = false,
    this.departAt,
    this.arriveAt,
    this.fromStop,
    this.toStop,
    this.run,
    this.liveDeparture = false,
    this.missedDeparture = false,
    this.late = 0,
    this.cancelled = false,
  });

  /// This step as its train runs now: [late] seconds late, or [cancelled].
  RouteStep live({required int late, required bool cancelled}) => RouteStep(
    kind: kind,
    line: line,
    lineName: lineName,
    altLines: altLines,
    variant: variant,
    from: from,
    to: to,
    toward: toward,
    fromAt: fromAt,
    toAt: toAt,
    i: i,
    j: j,
    stops: stops,
    min: min,
    wait: wait,
    distanceM: distanceM,
    suburban: suburban,
    shape: shape,
    exit: exit,
    entry: entry,
    change: change,
    departAt: departAt,
    arriveAt: arriveAt,
    fromStop: fromStop,
    toStop: toStop,
    run: run,
    liveDeparture: liveDeparture,
    missedDeparture: missedDeparture,
    late: late,
    cancelled: cancelled,
  );
}

/// The steps whose train the live board cancelled (TripTick.cancelled).
Set<int> cancelledSteps(List<RouteStep> steps) => {
  for (var i = 0; i < steps.length; i++)
    if (steps[i].cancelled) i,
};

/// A step's line as a rider reads it: [RouteStep.lineName], else a Προαστιακός corridor's name by its code
/// («PIRAIR» → «Πειραιάς – Αεροδρόμιο»: a trip planned offline or saved before names), else [RouteStep.line]. Never
/// for matching: [RouteStep.line] stays the id (a station's focus line, a bus's live data).
String stepLineName(RouteStep s) =>
    s.lineName ?? suburbanCorridorName(s.line) ?? s.line ?? '';

/// A Προαστιακός ride, or a change to one.
bool stepSuburban(RouteStep s) =>
    s.suburban || suburbanCorridorName(s.line) != null;

/// The city's GTFS id of a bus step's boarding ([board]) or get-off stop, or null when unknown.
String? stopIdOfStep(TripIndex ix, RouteStep s, {bool board = true}) {
  final plan = board ? s.fromStop : s.toStop;
  if (plan != null) {
    final local = plan.substring(plan.indexOf(':') + 1);
    if (local.isNotEmpty && ix.ids.contains(local)) return local;
  }
  final seq = s.line == null || s.variant == null
      ? null
      : ix.l[s.line!]?[s.variant!];
  final at = board ? s.i : s.j;
  if (seq != null && at != null && at >= 0 && at < seq.length) {
    final k = seq[at];
    if (k >= 0 && k < ix.ids.length && ix.ids[k].isNotEmpty) return ix.ids[k];
  }
  return null;
}

/// The bus a step's live box follows, of [xs] (soonest first, eta in s from now): with no plan time the first
/// there is time to reach ([reachS]); with one ([plannedInS], s from now) the reachable bus nearest to it, at most
/// [_runSlackS] off, else none (no claim which bus is the planned one).
({Arrival a, int eta})? pickRun(
  List<({Arrival a, int eta})> xs, {
  required int reachS,
  required int? plannedInS,
}) {
  final ok = xs.where((x) => x.eta >= reachS);
  if (plannedInS == null) return ok.firstOrNull;
  ({Arrival a, int eta})? best;
  for (final x in ok) {
    final d = (x.eta - plannedInS).abs();
    if (d <= _runSlackS && (best == null || d < (best.eta - plannedInS).abs()))
      best = x;
  }
  return best;
}

const _runSlackS = 600;

/// The live bus that is closest to the walking deadline, but arrived just before it (within 3 min).
/// Useful feedback even when the bus cannot be selected as the planned run.
({Arrival a, int eta})? justMissedRun(
  List<({Arrival a, int eta})> xs, {
  required int reachS,
}) => xs
    .where((x) => x.eta >= 0 && x.eta >= reachS - 180 && x.eta < reachS)
    .fold<({Arrival a, int eta})?>(
      null,
      (best, x) => best == null || x.eta > best.eta ? x : best,
    );

int totalMinutes(List<RouteStep> steps) =>
    steps.fold(0, (a, s) => a + s.min + s.wait);

double _nearestM(Pt p, List<Pt> pts) => pts.map((q) => distM(p, q)).reduce(min);

RouteStep? _walk(String from, String to, Pt? fromAt, Pt? toAt, double m) =>
    m < _stepWalkM
    ? null
    : RouteStep(
        kind: StepKind.walk,
        from: from,
        to: to,
        fromAt: fromAt,
        toAt: toAt,
        min: walkMinutes(m),
      );

RouteStep _bus(
  TripIndex ix,
  String line,
  String variant,
  int i,
  int j,
  int from,
  int to,
  int stops,
  double ride, {
  int wait = 0,
}) {
  final a = ix.s[from], b = ix.s[to];
  final seq = ix.l[line]?[variant];
  return RouteStep(
    kind: StepKind.bus,
    line: line,
    variant: variant,
    from: a.$1,
    to: b.$1,
    toward: seq == null || seq.isEmpty ? null : ix.s[seq.last].$1,
    fromAt: (a.$2, a.$3),
    toAt: (b.$2, b.$3),
    i: i,
    j: j,
    stops: stops,
    min: max(1, rideMinutes(ride).round()),
    wait: wait,
  );
}

/// One bus: walk to its stop, ride, walk from the stop to the end.
List<RouteStep> directSteps(
  TripIndex ix,
  TripLine r, {
  required List<Pt> from,
  required List<Pt> to,
}) {
  final v = r.variants.first;
  final bus = _bus(ix, r.line, v.id, v.i, v.j, v.from, v.to, v.stops, v.ride);
  return [
    ?_walk('', bus.from, null, bus.fromAt, _nearestM(bus.fromAt!, from)),
    bus,
    ?_walk(bus.to, '', bus.toAt, null, _nearestM(bus.toAt!, to)),
  ];
}

/// Two buses: the first, the walk across to the second's stop, the wait, the second.
List<RouteStep> transferSteps(
  TripIndex ix,
  TripTransfer c, {
  required List<Pt> from,
  required List<Pt> to,
}) {
  final a = c.legs.first, b = c.legs.last;
  final first = _bus(ix, a.line, a.id, a.i, a.j, a.from, a.to, a.stops, a.ride);
  final second = _bus(
    ix,
    b.line,
    b.id,
    b.i,
    b.j,
    b.from,
    b.to,
    b.stops,
    b.ride,
    wait: xferMin.round(),
  );
  return [
    ?_walk('', first.from, null, first.fromAt, _nearestM(first.fromAt!, from)),
    first,
    ?_walk(first.to, second.from, first.toAt, second.fromAt, c.xfer),
    second,
    ?_walk(second.to, '', second.toAt, null, _nearestM(second.toAt!, to)),
  ];
}

RouteStep _metro(
  String line,
  MetroStation a,
  MetroStation b, {
  bool suburban = false,
}) => RouteStep(
  kind: StepKind.metro,
  line: line,
  from: a.name,
  to: b.name,
  fromAt: (a.lat, a.lon),
  toAt: (b.lat, b.lon),
  min: max(
    1,
    (distM((a.lat, a.lon), (b.lat, b.lon)) / (suburban ? suburbanMpm : 500))
        .round(),
  ),
  wait: suburban ? suburbanWaitMin : metroWaitMin,
  suburban: suburban,
);

MetroStation? _station(List<MetroStation> stations, String name) =>
    stations.where((s) => s.name == name).firstOrNull;

/// The metro (or tram, or with [suburban] the Προαστιακός on its stations) alone: walk to the station, ride,
/// walk to the end. Empty when a station is unknown.
List<RouteStep> metroSteps(
  List<MetroStation> stations,
  ({String line, String from, String to, double walk}) m, {
  required List<Pt> from,
  required List<Pt> to,
  bool suburban = false,
}) {
  final a = _station(stations, m.from), b = _station(stations, m.to);
  if (a == null || b == null) return const [];
  return [
    ?_walk('', a.name, null, (a.lat, a.lon), _nearestM((a.lat, a.lon), from)),
    _metro(m.line, a, b, suburban: suburban),
    ?_walk(b.name, '', (b.lat, b.lon), null, _nearestM((b.lat, b.lon), to)),
  ];
}

/// A bus and the metro (or with [suburban] the Προαστιακός), in either order (trip.dart `busMetro`,
/// `busSuburban`). Empty when a station is unknown.
List<RouteStep> comboSteps(
  TripIndex ix,
  List<MetroStation> stations,
  ({
    TripLine bus,
    String station,
    String metroLine,
    String metroTo,
    bool busFirst,
    double min,
  })
  c, {
  required List<Pt> from,
  required List<Pt> to,
  bool suburban = false,
}) {
  final a = _station(stations, c.station), b = _station(stations, c.metroTo);
  if (a == null || b == null) return const [];
  final metro = _metro(c.metroLine, a, b, suburban: suburban);
  if (c.busFirst) {
    // The bus was planned to the station: its last walk ends there, then the train.
    final bus = directSteps(ix, c.bus, from: from, to: [(a.lat, a.lon)]);
    return [
      for (final s in bus)
        if (s.kind == StepKind.walk && s.toAt == null)
          RouteStep(
            kind: StepKind.walk,
            from: s.from,
            to: a.name,
            fromAt: s.fromAt,
            toAt: (a.lat, a.lon),
            min: s.min,
          )
        else
          s,
      metro,
      ?_walk(b.name, '', (b.lat, b.lon), null, _nearestM((b.lat, b.lon), to)),
    ];
  }
  final bus = directSteps(ix, c.bus, from: [(b.lat, b.lon)], to: to);
  return [
    ?_walk('', a.name, null, (a.lat, a.lon), _nearestM((a.lat, a.lon), from)),
    metro,
    for (final s in bus)
      if (s.kind == StepKind.walk && s.fromAt == null)
        RouteStep(
          kind: StepKind.walk,
          from: b.name,
          to: s.to,
          fromAt: (b.lat, b.lon),
          toAt: s.toAt,
          min: s.min,
        )
      else
        s,
  ];
}
