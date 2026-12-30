import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/core/plan_live.dart';
import 'package:flutter_test/flutter_test.dart';

const _now = 10000;
const _from = (37.97, 23.73);
const _to = (37.98, 23.74);

PlanLeg _ride(
  String line,
  int start,
  int end, {
  String from = 'a',
  String to = 'b',
  String? mode,
  List<String> alternatives = const [],
}) => PlanLeg(
  kind: 'ride',
  line: line,
  mode: mode,
  headsign: 'Σύνταγμα',
  run: 'scheduled-run',
  departAt: _now + start,
  arriveAt: _now + end,
  fromStop: from,
  toStop: to,
  fromAt: _from,
  toAt: _to,
  altLines: alternatives,
);

Itinerary _trip(List<PlanLeg> legs) => Itinerary(
  departAt: legs.first.departAt,
  arriveAt: legs.last.arriveAt,
  durationS: legs.last.arriveAt - legs.first.departAt,
  legs: legs,
);

PlanArrival _bus(
  String line,
  int at, {
  String headsign = 'ΣΥΝΤΑΓΜΑ',
  String? run,
}) => (line: line, headsign: headsign, at: _now + at, run: run);

void main() {
  test(
    'only live arrivals from the matching direction retime the corridor',
    () {
      final walk = PlanLeg(
        kind: 'walk',
        departAt: _now + 180,
        arriveAt: _now + 300,
        fromAt: _from,
        toAt: _from,
      );
      final trip = _trip([
        walk,
        _ride('oasa:040', 300, 900, alternatives: ['oasa:550']),
      ]);
      final later = _trip([
        _ride('oasa:040', 600, 1200, alternatives: ['oasa:550']),
      ]);
      final plan = PlanResponse(itineraries: [later, trip]);
      final arrivals = parsePlanArrivals({
        'arrivals': [
          {'line': 'oasa:040', 'at': _now + 90, 'source': 'schedule'},
          {
            'line': 'oasa:040',
            'at': _now + 120,
            'source': 'live',
            'status': 'cancelled',
          },
        ],
      });
      expect(arrivals, isEmpty);
      final updated = adjustPlanToLive(plan, {
        'a': [
          ...arrivals,
          _bus('oasa:040', 125, headsign: 'Πειραιάς'),
          _bus('oasa:040', 500),
          _bus('oasa:550', 200, run: 'tracked-run'),
        ],
      }, _now).itineraries;
      final first = updated.last;
      expect(first.original, same(trip));
      expect(first.departAt, _now + 80);
      expect(first.arriveAt, _now + 800);
      expect(first.timeBreakdown(), (walk: 120, wait: 0, ride: 600));
      expect(first.rides.single.line, 'oasa:550');
      expect(first.rides.single.altLines, ['oasa:040']);
      expect(first.rides.single.run, 'tracked-run');
      expect(first.rides.single.headsign, 'ΣΥΝΤΑΓΜΑ');
      expect(updated.first.rides.single.departAt, _now + 500);
    },
  );

  test('a live first bus before now keeps its access walk and starts no earlier than now', () {
    final walk = PlanLeg(
      kind: 'walk',
      departAt: _now + 90,
      arriveAt: _now + 110,
      fromAt: _from,
      toAt: _from,
    );
    final trip = _trip([walk, _ride('oasa:040', 110, 710)]);
    final plan = PlanResponse(itineraries: [trip]);
    final it = adjustPlanToLive(plan, {
      'a': [_bus('oasa:040', -10)],
    }, _now).itineraries.single;
    expect(it.departAt, _now);
    expect(it.legs.first.arriveAt - it.legs.first.departAt, 20);
    expect(it.rides.single.departAt, _now + 20);
    expect(it.timeBreakdown(), (walk: 20, wait: 0, ride: 600));
  });

  test(
    'a bus delay produces a likely missed connection, with coherent step times',
    () {
      final trip = _trip([
        _ride('oasa:040', 300, 600),
        const PlanLeg(
          kind: 'walk',
          departAt: _now + 600,
          arriveAt: _now + 720,
          fromAt: _to,
          toAt: _from,
        ),
        _ride('oasa:550', 800, 1400, from: 'c', to: 'd'),
      ]);
      final plan = PlanResponse(itineraries: [trip]);
      expect(planBoardStops(plan), {'a', 'c'});
      final it = adjustPlanToLive(plan, {
        'a': [_bus('oasa:040', 540)],
      }, _now).itineraries.single;
      expect(it.rides.last.departAt, _now + 960);
      expect(it.rides.last.missed, isTrue);
      expect(planSteps(it, plan, null).last.missedDeparture, isTrue);
      expect(planTightness(it, nowS: _now)?.reason, PlanTightReason.missed);
      expect(it.timeBreakdown(), (walk: 120, wait: 0, ride: 900));
      expect(livePlanPenalty(it, plan), 27);

      final next = adjustPlanToLive(plan, {
        'a': [_bus('oasa:040', 540)],
        'c': [_bus('oasa:550', 1000)],
      }, _now).itineraries.single;
      expect(next.rides.last.missed, isFalse);
      expect(next.rides.last.live, isTrue);
      expect(livePlanPenalty(next, plan), 0);
    },
  );

  test('trolley incurs a timetable cost but rail modes do not', () {
    final bus = _trip([_ride('oasa:040', 120, 600, mode: 'trolley')]);
    final live = _trip([_ride('oasa:550', 300, 720, from: 'c', to: 'd')]);
    final rail = _trip([_ride('rail', 120, 660)]);
    final plan = PlanResponse(
      itineraries: [bus, live, rail],
      lines: {
        'rail': {'mode': 'suburban'},
      },
    );
    final updated = adjustPlanToLive(plan, {
      'c': [_bus('oasa:550', 240)],
    }, _now);
    expect(livePlanPenalty(rail, plan), 0);
    expect(livePlanPenalty(bus, plan), 12);
    final ranked = rankPlans(
      updated.itineraries,
      response: updated,
      extraMinutes: (it) => livePlanPenalty(it, updated),
    );
    expect(ranked.last, same(bus));
    expect(ranked.first.rides.single.live, isTrue);
  });
}
