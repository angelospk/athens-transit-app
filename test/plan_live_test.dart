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
  String? headsign = 'Σύνταγμα',
  List<String> alternatives = const [],
}) => PlanLeg(
  kind: 'ride',
  line: line,
  mode: mode,
  headsign: headsign,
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
  test('a stop board must not supply a missing planned direction', () {
    final trip = _trip([_ride('040', 300, 600, headsign: null)]);
    final plan = PlanResponse(itineraries: [trip]);
    final result = adjustPlanToLive(plan, {
      'a': [_bus('040', 310, headsign: 'Πειραιάς')],
    }, _now);
    expect(result.itineraries.single, same(trip));
  });

  test('a single tracked bus can only serve one trip on the same path', () {
    final first = _trip([_ride('040', 300, 600)]);
    final later = _trip([_ride('040', 600, 900)]);
    final result = adjustPlanToLive(PlanResponse(itineraries: [later, first]), {
      'a': [_bus('040', 450, headsign: ' ΣΥΝΤΑΓΜΑ ')],
    }, _now);
    expect(result.itineraries.first, same(later));
    expect(result.itineraries.last.rides.single.live, isTrue);
  });

  test('keeping the access walk cannot move a live transfer into reach', () {
    final trip = _trip([
      const PlanLeg(
        kind: 'walk',
        departAt: _now,
        arriveAt: _now + 20,
        fromAt: _from,
        toAt: _from,
      ),
      _ride('040', 20, 320),
      _ride('550', 400, 700, from: 'b', to: 'c'),
    ]);
    final result = adjustPlanToLive(PlanResponse(itineraries: [trip]), {
      'a': [_bus('040', -10)],
      'b': [_bus('550', 300), _bus('550', 410)],
    }, _now);
    final rides = result.itineraries.single.rides;
    expect(rides.first.arriveAt, _now + 320);
    expect(rides.last.departAt, _now + 410);
    expect(rides.last.live, isTrue);
  });

  test('a 30-second miss after a live delay only affects bus transfers', () {
    PlanLeg transfer(String mode, List<PlanArrival> board) {
      final trip = _trip([
        _ride('040', 300, 600),
        _ride('550', 720, 1200, from: 'b', to: 'c', mode: mode),
      ]);
      return adjustPlanToLive(PlanResponse(itineraries: [trip]), {
        'a': [_bus('040', 450)],
        'b': board,
      }, _now).itineraries.single.rides.last;
    }

    final early = _bus('550', 720);
    final missed = transfer('bus', [early]);
    expect(missed.live, isFalse);
    expect(missed.missed, isTrue);
    expect(transfer('suburban', []).missed, isFalse);
    final next = transfer('trolley', [early, _bus('550', 750)]);
    expect(next.live, isTrue);
    expect(next.departAt, _now + 750);
    expect(next.missed, isFalse);
  });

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
