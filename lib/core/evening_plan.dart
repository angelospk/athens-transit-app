import 'plan.dart';

typedef Boarding = ({
  String? run,
  int at,
  bool live,
  String? vehicle,
  bool cancelled,
});

List<Boarding>? parseBoardings(Object? body) {
  if (body is! Map || body['arrivals'] is! List) return null;
  String? string(Object? value) =>
      value is String && value.isNotEmpty ? value : null;
  return [
    for (final row in body['arrivals'])
      if (row is Map && row['at'] is int)
        (
          run: string(row['run']),
          at: row['at'] as int,
          live: row['source'] == 'live',
          vehicle: string(row['vehicle']),
          cancelled: row['status'] == 'cancelled',
        ),
  ];
}

class EveningOption {
  EveningOption(
    this.plan,
    this.trip,
    this.first,
    this.boarding, {
    this.dropped = false,
  });

  final PlanResponse plan;
  final Itinerary trip;
  final PlanLeg first;
  final Boarding? boarding;
  final bool dropped;

  // Several itineraries can start on the same vehicle. Those aren't backups for missing that vehicle.
  Object get firstKey =>
      first.run ?? (first.line, first.fromStop, first.departAt);
  Object get key => (
    firstKey,
    trip.rides.map((ride) => ride.run ?? (ride.line, ride.departAt)).join('|'),
    trip.legs.last.fromStop,
  );
  int get walkS => trip.legs
      .takeWhile((l) => l.kind == 'walk')
      .fold(0, (total, leg) => total + leg.arriveAt - leg.departAt);
  int get leaveAt => (boarding?.at ?? first.departAt) - walkS;
  bool get live => boarding?.live == true;

  Itinerary get adjusted {
    final delay = (boarding?.at ?? first.departAt) - first.departAt;
    if (delay == 0) return trip;
    var rides = 0;
    final legs = <PlanLeg>[];
    for (final l in trip.legs) {
      if (l.kind == 'ride') rides++;
      legs.add(
        rides >= 2
            ? l
            : PlanLeg(
                kind: l.kind,
                line: l.line,
                mode: l.mode,
                headsign: l.headsign,
                run: l.run,
                departAt: l.departAt + delay,
                arriveAt: l.arriveAt + delay,
                hops: l.hops,
                distanceM: l.distanceM,
                fromStop: l.fromStop,
                toStop: l.toStop,
                fromAt: l.fromAt,
                toAt: l.toAt,
                shape: l.shape,
              ),
      );
    }
    return Itinerary(
      departAt: legs.first.departAt,
      arriveAt: legs.last.arriveAt,
      durationS: legs.last.arriveAt - legs.first.departAt,
      transfers: trip.transfers,
      walkM: trip.walkM,
      legs: legs,
    );
  }

  bool canCatch(int now) {
    final connection = planChangeSlacks(trip).firstOrNull;
    final delay = (boarding?.at ?? first.departAt) - first.departAt;
    return !dropped &&
        boarding?.cancelled != true &&
        leaveAt >= now &&
        (connection == null || delay <= connection);
  }
}

List<EveningOption> eveningOptions(
  Iterable<PlanResponse> plans,
  Map<String, List<Boarding>?> boards, {
  List<EveningOption> previous = const [],
}) {
  final prior = {for (final option in previous) option.key: option};
  final out = <Object, EveningOption>{};
  for (final plan in plans) {
    for (final trip in plan.itineraries) {
      final first = trip.rides.firstOrNull;
      if (first == null || trip.timeBreakdown() == null) continue;
      final rows = boards[first.fromStop];
      final arrival = first.run == null
          ? null
          : rows?.where((a) => a.run == first.run).firstOrNull;
      final option = EveningOption(plan, trip, first, arrival);
      // A run previously seen live can disappear from a successful board. A failed board
      // request instead falls back to the timetable for runs that haven't disappeared.
      final old = prior[option.key];
      final dropped =
          arrival == null &&
          (old?.dropped == true ||
              old?.boarding?.cancelled == true ||
              (rows != null && old?.live == true));
      out.putIfAbsent(
        option.key,
        () => dropped
            ? EveningOption(plan, trip, first, null, dropped: true)
            : option,
      );
    }
  }
  return out.values.toList()..sort((a, b) {
    final departure = a.leaveAt.compareTo(b.leaveAt);
    return departure != 0
        ? departure
        : a.trip.arriveAt.compareTo(b.trip.arriveAt);
  });
}

EveningOption? eveningBackup(
  EveningOption chosen,
  Iterable<EveningOption> options,
) => options
    .where(
      (it) => it.firstKey != chosen.firstKey && it.leaveAt > chosen.leaveAt,
    )
    .firstOrNull;
