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
    bool? seenLive,
  }) : seenLive = seenLive ?? (boarding?.live == true);

  final PlanResponse plan;
  final Itinerary trip;
  final PlanLeg first;
  final Boarding? boarding;
  final bool dropped;
  final bool seenLive;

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

// Boarding history belongs to the first stop + first run, not the whole itinerary: a fresh plan can
// change the onward legs while the first ride stays the same.
String _boardingKey(PlanLeg first) =>
    '${first.fromStop ?? ''}|${first.run ?? '${first.line ?? ''}@${first.departAt}'}';

List<EveningOption> eveningOptions(
  Iterable<PlanResponse> plans,
  Map<String, List<Boarding>?> boards, {
  List<EveningOption> previous = const [],
}) {
  final prior =
      <String, ({bool dropped, bool seenLive, Boarding? cancelled})>{};
  for (final option in previous) {
    final k = _boardingKey(option.first);
    final p = prior[k];
    final boarding = option.boarding;
    prior[k] = (
      dropped: (p?.dropped ?? false) || option.dropped,
      seenLive: (p?.seenLive ?? false) || option.seenLive,
      cancelled:
          p?.cancelled ?? (boarding?.cancelled == true ? boarding : null),
    );
  }
  final out = <Object, EveningOption>{};
  for (final plan in plans) {
    for (final trip in plan.itineraries) {
      final first = trip.rides.firstOrNull;
      if (first == null || trip.timeBreakdown() == null) continue;
      final rows = boards[first.fromStop];
      final old = prior[_boardingKey(first)];
      var arrival = first.run == null || rows == null
          ? null
          : rows.where((a) => a.run == first.run).firstOrNull;
      // A failed board request falls back to the timetable, but keeps a known cancellation and the
      // record of a run seen live before, so a later successful empty board still drops it.
      final kept = old?.cancelled;
      if (rows == null && kept != null) arrival = kept;
      final seenLive = old?.seenLive == true || arrival?.live == true;
      final dropped = rows == null
          ? old?.dropped == true
          : arrival == null &&
                (old?.dropped == true ||
                    old?.cancelled != null ||
                    old?.seenLive == true);
      final option = EveningOption(
        plan,
        trip,
        first,
        arrival,
        dropped: dropped,
        seenLive: seenLive,
      );
      out.putIfAbsent(option.key, () => option);
    }
  }
  return out.values.toList()..sort((a, b) {
    final departure = a.leaveAt.compareTo(b.leaveAt);
    return departure != 0
        ? departure
        : a.adjusted.arriveAt.compareTo(b.adjusted.arriveAt);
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
