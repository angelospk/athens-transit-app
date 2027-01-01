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

Set<String> planBoardStops(PlanResponse plan, {bool refresh = false}) {
  final stops = <String>{}, later = <String>{};
  for (final it in plan.itineraries) {
    var needBoard = false;
    for (final leg in it.legs) {
      if (!isPlanBus(leg, plan)) continue;
      // A late bus can force a different boarding at a subsequent stop.
      if (!leg.live) needBoard = true;
      if (leg.fromStop != null) (needBoard ? stops : later).add(leg.fromStop!);
    }
  }
  // The initial stops must stay within the request cap on later polls.
  if (refresh) stops.addAll(later);
  return stops;
}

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

String _path(Itinerary it) => it.rides
    .map((leg) => '${leg.line}@${leg.fromStop}>${leg.toStop}')
    .join('|');

// The daily OASA plan adds @HHMM to the trip id, while the stop board omits it.
final _dailyTime = RegExp(r'@\d{4}(?=:\d{4}-\d{2}-\d{2}$)');

bool _sameRun(PlanLeg leg, PlanArrival row) =>
    leg.run != null &&
    row.run != null &&
    leg.line == row.line &&
    (leg.run == row.run || leg.run!.replaceFirst(_dailyTime, '') == row.run);

bool _sameDirection(PlanLeg leg, PlanArrival row) {
  final head = fold(row.headsign ?? '').trim();
  return head.isEmpty || fold(leg.headsign ?? '').trim() == head;
}

typedef _Confirmation = ({PlanLeg leg, int at, PlanArrival? row});

// A daily run id may represent several departures. Assign each reading to
// its closest departure, even if the option started on the timetable.
List<_Confirmation> _reservations(
  List<PlanLeg> legs,
  List<PlanArrival>? rows,
  bool refresh,
) {
  final best = <PlanLeg, PlanArrival>{};
  for (final row in rows ?? const <PlanArrival>[]) {
    PlanLeg? owner;
    for (final leg in legs) {
      if (!_sameRun(leg, row) ||
          !_sameDirection(leg, row) ||
          row.at > leg.departAt + _maxDelayS)
        continue;
      if (owner == null ||
          (row.at - leg.departAt).abs() < (row.at - owner.departAt).abs())
        owner = leg;
    }
    if (owner == null) continue;
    final prev = best[owner];
    if (prev == null ||
        (row.at - owner.departAt).abs() < (prev.at - owner.departAt).abs())
      best[owner] = row;
  }
  final out = <_Confirmation>[];
  for (final leg in legs) {
    final row = best[leg];
    // Outside the request cap there is no board. An empty board is a real refresh.
    if (leg.live && (!refresh || rows == null)) {
      out.add((leg: leg, at: leg.departAt, row: row));
    } else if (row != null) {
      out.add((leg: leg, at: row.at, row: row));
    }
  }
  return out;
}

/// Keep departures confirmed by the planner on the first pass, including dwell.
/// Successive options on the same path use successive buses, even if the input is ranked differently.
PlanResponse adjustPlanToLive(
  PlanResponse plan,
  Map<String, List<PlanArrival>> boards,
  int nowS, {
  bool refresh = false,
}) {
  final order = plan.itineraries.indexed.toList()
    ..sort((a, b) {
      final time = a.$2.departAt.compareTo(b.$2.departAt);
      return time == 0 ? a.$1.compareTo(b.$1) : time;
    });
  final used = <(String, int), int>{};
  final paths = plan.itineraries.map(_path).toList();
  final groups = <(String, int), List<PlanLeg>>{};
  for (final (index, it) in order) {
    for (final (n, leg) in it.rides.indexed) {
      if (!isPlanBus(leg, plan)) continue;
      (groups[(paths[index], n)] ??= []).add(leg);
    }
  }
  final confirmed = <(String, int), List<_Confirmation>>{};
  for (final entry in groups.entries) {
    final group = entry.value;
    if (group.any((leg) => leg.live)) {
      confirmed[entry.key] = _reservations(
        group,
        boards[group.first.fromStop],
        refresh,
      );
    }
  }
  final adjusted = List<Itinerary>.of(plan.itineraries);
  for (final (index, it) in order) {
    adjusted[index] = _adjust(
      it,
      plan,
      boards,
      nowS,
      paths[index],
      used,
      confirmed,
    );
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
  String path,
  Map<(String, int), int> used,
  Map<(String, int), List<_Confirmation>> confirmed,
) {
  final first = it.legs.indexWhere((leg) => leg.kind == 'ride');
  if (first < 0) return it;
  final accessS = it.legs
      .take(first)
      .fold(0, (s, leg) => s + leg.arriveAt - leg.departAt);
  var ready = nowS + accessS;
  final legs = List<PlanLeg>.of(it.legs);
  var changed = false;
  var liveBefore = false;
  var rideIndex = 0;
  for (var n = first; n < legs.length; n++) {
    final leg = it.legs[n];
    final duration = leg.arriveAt - leg.departAt;
    final slot = (path, rideIndex);
    if (leg.kind == 'ride') rideIndex++;
    final reserved = confirmed[slot] ?? const <_Confirmation>[];
    final own = reserved.where((r) => r.leg == leg).firstOrNull;
    final planned = n == first
        ? own?.at ?? leg.departAt
        : max(leg.departAt, ready);
    final bus = isPlanBus(leg, plan);
    final boarding = bus
        ? _nextBus(
            leg,
            boards[leg.fromStop] ?? const [],
            max(
              n == first ? ready - _boardingGraceS : ready,
              (used[slot] ?? -1) + 1,
            ),
            max(leg.departAt, ready) + _maxDelayS,
            reserved,
            own,
          )
        : null;
    if (boarding != null) used[slot] = boarding.at;
    final mode = leg.mode ?? plan.lineMode(leg.line ?? '');
    // A live delay can put a bus connection out of reach, even by seconds.
    final grace = bus && (liveBefore || own != null) ? 0 : _boardingGraceS;
    final missed =
        leg.missed ||
        (leg.kind == 'ride' &&
            n != first &&
            boarding == null &&
            mode != 'metro' &&
            mode != 'tram' &&
            ready > (own?.at ?? leg.departAt) + grace);
    if (boarding != null) liveBefore = true;
    final gap = n == first ? 0 : max(0, leg.departAt - it.legs[n - 1].arriveAt);
    // Keep the walk when a live first bus was just due. Do it before picking
    // connections so their tracked departures never move with this correction.
    final depart = n == first && boarding != null && boarding.at < nowS
        ? ready
        : boarding?.at ?? (leg.kind == 'walk' ? ready + gap : planned);
    ready = depart + duration;
    final lostLive = bus && leg.live && boarding == null;
    if (depart != leg.departAt ||
        boarding != null ||
        missed != leg.missed ||
        lostLive) {
      legs[n] = leg.retimed(
        depart,
        ready,
        boarding: boarding,
        source: lostLive ? 'timetable' : null,
        missed: boarding == null && missed,
      );
      changed = true;
    }
  }
  if (!changed) return it;

  var start = legs[first].departAt;
  if (legs[first].live || start != it.legs[first].departAt) {
    // When the refreshed bus is out of walking range, its walk must expire too.
    for (var n = first - 1; n >= 0; n--) {
      final leg = it.legs[n];
      final leave = start - (leg.arriveAt - leg.departAt);
      final depart = legs[first].live ? max(nowS, leave) : leave;
      legs[n] = leg.retimed(depart, start);
      start = depart;
    }
  } else if (nowS + accessS <= start + _boardingGraceS) {
    start = max(nowS, it.departAt);
  } else {
    start = it.departAt;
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
  List<_Confirmation> confirmed,
  _Confirmation? own,
) {
  if (own != null && own.at >= from && leg.line != null) {
    return (line: leg.line!, at: own.at, run: leg.run, headsign: leg.headsign);
  }
  PlanArrival? next;
  for (final bus in arrivals) {
    if (bus.line != leg.line && !leg.altLines.contains(bus.line)) continue;
    if (bus.at < from ||
        bus.at > until ||
        (next != null && bus.at >= next.at)) {
      continue;
    }
    if (confirmed.any(
      (r) =>
          r.leg != leg &&
          (r.row == bus || (r.leg.departAt > leg.departAt && bus.at >= r.at)),
    )) {
      continue;
    }
    if (!_sameDirection(leg, bus)) continue;
    next = bus;
  }
  return next;
}
