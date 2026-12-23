// A timed trip (the backend's planner) names its bus by time: the route screen's live «next bus» and
// «Φύγε εγκαίρως» follow that run, not the first bus there is time to catch (#38).
import 'package:athens_transit/core/eta.dart';
import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:flutter_test/flutter_test.dart';

import 'plan_test.dart' show body;

Arrival _a(String id, int eta) =>
    Arrival(line: '040', variant: 'v1', headsign: 'Τ', vehicleId: id, etaS: eta, stopsLeft: 3, delayS: null, positionAt: 0);

void main() {
  final buses = [(a: _a('early', 240), eta: 240), (a: _a('planned', 780), eta: 780), (a: _a('later', 1500), eta: 1500)];

  test('no plan time: the first bus there is time to reach', () {
    expect(pickRun(buses, reachS: 300, plannedInS: null)?.a.vehicleId, 'planned');
    expect(pickRun(buses, reachS: 0, plannedInS: null)?.a.vehicleId, 'early');
  });

  test('a plan time: the bus nearest to it, late or early by up to 10 min', () {
    expect(pickRun(buses, reachS: 0, plannedInS: 720)?.a.vehicleId, 'planned'); // due 12:00, live 13:00
    expect(pickRun(buses, reachS: 0, plannedInS: 1400)?.a.vehicleId, 'later');
    // Nothing within 10 min of the plan: no claim which bus it is.
    expect(pickRun(buses, reachS: 0, plannedInS: 3000), isNull);
    // A bus there is no time to reach is never the one; the next is 13 min off the plan: «you can't catch it».
    expect(pickRun(buses, reachS: 900, plannedInS: 720), isNull);
  });

  test('a live bus just before the walking deadline is reported separately', () {
    final xs = [(a: _a('missed', 180), eta: 180), (a: _a('caught', 300), eta: 300), (a: _a('too-early', 119), eta: 119)];
    expect(justMissedRun(xs, reachS: 300)?.a.vehicleId, 'missed');
    expect(justMissedRun(xs, reachS: 180)?.a.vehicleId, 'too-early');
    expect(justMissedRun([(a: _a('passed', -10), eta: -10)], reachS: 120), isNull);
  });

  test('a timed plan gives each bus step its planned departure', () {
    final p = parsePlan(body())!;
    final steps = planSteps(p.itineraries.single, p, null);
    expect(steps.firstWhere((s) => s.kind == StepKind.bus).departAt, 1500);
    expect(steps.first.departAt, isNull); // a walk has none
  });
}
