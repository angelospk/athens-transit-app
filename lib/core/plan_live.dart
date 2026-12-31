import 'dart:math';

import 'nearby.dart' show fold;
import 'plan.dart';

const _boardingGraceS = 60;
const _maxDelayS = 30 * 60;

bool isPlanBus(PlanLeg leg, PlanResponse? plan) =>
    leg.kind == 'ride' &&
    !{
      'metro',
      'tram',
      'suburban',
      'rail',
    }.contains(leg.mode ?? plan?.lineMode(leg.line ?? ''));

Set<String> planBoardStops(PlanResponse plan) => {
  for (final it in plan.itineraries)
    for (final leg in it.legs)
      if (leg.fromStop case final stop? when isPlanBus(leg, plan)) stop,
};

List<PlanArrival> parsePlanArrivals(Object? body) {
  if (body is! Map || body['arrivals'] is! List) return const [];
  return [
    for (final row in body['arrivals'] as List)
      if (row is Map &&
          row['source'] == 'live' &&
          row['status'] != 'cancelled' &&
          row['line'] is String &&
          row['at'] is int)
        (
          line: row['line'] as String,
          at: row['at'] as int,
          run: row['run'] is String ? row['run'] as String : null,
          headsign: row['headsign'] is String
              ? row['headsign'] as String
              : null,
        ),
  ];
}

double livePlanPenalty(Itinerary it, PlanResponse? plan) =>
    12.0 * it.legs.where((leg) => isPlanBus(leg, plan) && !leg.live).length +
    (it.legs.any((leg) => leg.missed) ? 15 : 0);

/// Apply the boarding boards to the original timetable, in scheduled departure order.
/// Successive options on the same path use successive buses, even if the input is ranked differently.
PlanResponse adjustPlanToLive(
  PlanResponse plan,
  Map<String, List<PlanArrival>> boards,
  int nowS,
) {
  final order = plan.itineraries.indexed.toList()
    ..sort((a, b) {
      final time = a.$2.departAt.compareTo(b.$2.departAt);
      return time == 0 ? a.$1.compareTo(b.$1) : time;
    });
  final used = <(String, int), int>{};
  final adjusted = List<Itinerary>.of(plan.itineraries);
  for (final (index, it) in order) {
    adjusted[index] = _adjust(it, plan, boards, nowS, used);
  }
  return PlanResponse(
    itineraries: adjusted,
    lines: plan.lines,
    stops: plan.stops,
    walkOnlyS: plan.walkOnlyS,
    planner: plan.planner,
    after: plan.after,
    serviceNotices: plan.serviceNotices,
  );
}

Itinerary _adjust(
  Itinerary it,
  PlanResponse plan,
  Map<String, List<PlanArrival>> boards,
  int nowS,
  Map<(String, int), int> used,
) {
  final first = it.legs.indexWhere((leg) => leg.kind == 'ride');
  if (first < 0) return it;
  final accessS = it.legs
      .take(first)
      .fold(0, (s, leg) => s + leg.arriveAt - leg.departAt);
  final path = it.rides
      .map((leg) => '${leg.line}@${leg.fromStop}>${leg.toStop}')
      .join('|');
  var ready = nowS + accessS;
  final legs = List<PlanLeg>.of(it.legs);
  var changed = false;
  var rideIndex = 0;
  for (var n = first; n < legs.length; n++) {
    final leg = it.legs[n];
    final duration = leg.arriveAt - leg.departAt;
    final slot = (path, rideIndex);
    if (leg.kind == 'ride') rideIndex++;
    final planned = n == first ? leg.departAt : max(leg.departAt, ready);
    final boarding = isPlanBus(leg, plan)
        ? _nextBus(
            leg,
            boards[leg.fromStop] ?? const [],
            max(
              n == first ? ready - _boardingGraceS : ready,
              (used[slot] ?? -1) + 1,
            ),
            max(leg.departAt, ready) + _maxDelayS,
          )
        : null;
    if (boarding != null) used[slot] = boarding.at;
    final mode = leg.mode ?? plan.lineMode(leg.line ?? '');
    final missed =
        leg.missed ||
        (leg.kind == 'ride' &&
            n != first &&
            boarding == null &&
            mode != 'metro' &&
            mode != 'tram' &&
            ready > leg.departAt + _boardingGraceS);
    final gap = n == first ? 0 : max(0, leg.departAt - it.legs[n - 1].arriveAt);
    final depart = boarding?.at ?? (leg.kind == 'walk' ? ready + gap : planned);
    ready = depart + duration;
    if (depart != leg.departAt || boarding != null || missed != leg.missed) {
      legs[n] = leg.retimed(
        depart,
        ready,
        boarding: boarding,
        missed: boarding == null && missed,
      );
      changed = true;
    }
  }
  if (!changed) return it;

  var start = legs[first].departAt;
  if (legs[first].live) {
    if (start < nowS) {
      // A live first ride inside the boarding grace can be before now: move it
      // (and the legs after it) forward, leaving room for the access walk.
      final target = nowS + accessS;
      final delta = target - start;
      for (var n = first; n < legs.length; n++) {
        final leg = legs[n];
        legs[n] = leg.retimed(
          leg.departAt + delta,
          leg.arriveAt + delta,
          missed: leg.missed,
        );
      }
      start = target;
    }
    start = max(nowS, start);
    for (var n = first - 1; n >= 0; n--) {
      final leg = it.legs[n];
      final depart = max(nowS, start - (leg.arriveAt - leg.departAt));
      legs[n] = leg.retimed(depart, start);
      start = depart;
    }
  } else {
    start = max(nowS, it.departAt);
  }
  final arrive = legs.last.arriveAt;
  return Itinerary(
    departAt: start,
    arriveAt: arrive,
    durationS: arrive - start,
    legs: legs,
    transfers: it.transfers,
    walkM: it.walkM,
    scheduled: it.original,
  );
}

PlanArrival? _nextBus(
  PlanLeg leg,
  List<PlanArrival> arrivals,
  int from,
  int until,
) {
  final headsign = fold(leg.headsign ?? '');
  PlanArrival? next;
  for (final bus in arrivals) {
    if (bus.line != leg.line && !leg.altLines.contains(bus.line)) continue;
    if (bus.at < from || bus.at > until || (next != null && bus.at >= next.at))
      continue;
    final head = fold(bus.headsign ?? '');
    if (headsign.isNotEmpty && head.isNotEmpty && headsign != head) continue;
    next = bus;
  }
  return next;
}
