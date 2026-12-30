// UX v2 7A: the station's own minutes are steps (in, the change, out: the planner counts 120 s for each metro
// end, staseis-rt plan.go stationExtra), and a result row says how its first ride leaves and whether its change
// is comfortable or tight.
import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/ui/plan_rows.dart';
import 'package:flutter_test/flutter_test.dart';

import 'plan_test.dart' show leg;

PlanResponse _plan(List<Map<String, dynamic>> legs) => parsePlan({
  'service_day': '2026-12-10',
  'planner': 'motis',
  'after': 1000,
  'last': false,
  'walk_only': null,
  'sources': [],
  'lines': {
    'stasy:M1': {'id': 'stasy:M1', 'label': 'M1', 'mode': 'metro'},
    'stasy:M2': {'id': 'stasy:M2', 'label': 'M2', 'mode': 'metro'},
    'oasa:550': {'id': 'oasa:550', 'label': '550', 'mode': 'bus'},
  },
  'stops': {
    'stasy:k': {'id': 'stasy:k', 'name': 'Κηφισιά'},
    'stasy:o': {'id': 'stasy:o', 'name': 'Ομόνοια'},
    'stasy:s': {'id': 'stasy:s', 'name': 'Σύνταγμα'},
    'oasa:1': {'id': 'oasa:1', 'name': 'ΠΛ. ΚΗΦΙΣΙΑΣ'},
    'oasa:2': {'id': 'oasa:2', 'name': 'ΠΑΝΟΡΜΟΥ'},
  },
  'itineraries': [
    {
      'depart_at': legs.first['depart_at'],
      'arrive_at': legs.last['arrive_at'],
      'transfers': 1,
      'legs': legs,
    },
  ],
})!;

// Κηφισιά → Σύνταγμα as the mockup: 400 m to the station (300 s walking + 120 s in), M1, the change at Ομόνοια
// inside the station (0 m, 120 s), M2, out (120 s) and 200 m on the street.
final _metro = [
  leg('walk', null, 'stasy:k', 1000, 1420, dist: 400),
  leg(
    'ride',
    'stasy:k',
    'stasy:o',
    1480,
    3460,
    line: 'stasy:M1',
    mode: 'metro',
    head: 'ΠΕΙΡΑΙΑΣ',
    hops: 15,
  ),
  leg('walk', 'stasy:o', 'stasy:o', 3460, 3580, dist: 0),
  leg(
    'ride',
    'stasy:o',
    'stasy:s',
    3760,
    3940,
    line: 'stasy:M2',
    mode: 'metro',
    head: 'ΕΛΛΗΝΙΚΟ',
    hops: 2,
  ),
  leg('walk', 'stasy:s', null, 3940, 4210, dist: 200),
];

void main() {
  test(
    'the way into the first station is a step of its own, as the way out',
    () {
      final p = _plan(_metro);
      final s = planSteps(p.itineraries.single, p, null);
      final entry = s.where((x) => x.entry).single;
      expect(
        (entry.from, entry.min),
        ('Κηφισιά', 2),
      ); // 420 s for 400 m: 300 s walking, 2′ into the station
      expect(s.indexOf(entry), 1); // after the walk to it, before the train
      expect(s.first.min, 5);
      expect(s.where((x) => x.exit).single.from, 'Σύνταγμα');
    },
  );

  test('a change inside a station is a step: the line to take and the minutes inside', () {
    final p = _plan(_metro);
    final s = planSteps(p.itineraries.single, p, null);
    final change = s.where((x) => x.change).single;
    expect((change.from, change.line, change.min), ('Ομόνοια', 'M2', 2));
    expect(s[s.indexOf(change) + 1].kind, StepKind.metro);
  });

  test(
    'a trip that starts in the station: its way down is a step, not a wait',
    () {
      final p = _plan([
        leg('walk', null, 'stasy:k', 1000, 1120, dist: 0),
        leg(
          'ride',
          'stasy:k',
          'stasy:o',
          1180,
          3160,
          line: 'stasy:M1',
          mode: 'metro',
          hops: 15,
        ),
      ]);
      final s = planSteps(p.itineraries.single, p, null);
      expect(
        [for (final x in s) (x.kind, x.entry, x.min)],
        [(StepKind.walk, true, 2), (StepKind.metro, false, 33)],
      );
      expect(s.last.wait, 1);
    },
  );

  test(
    'a row: the walk at each end in minutes, the change comfortable or tight',
    () {
      final p = _plan(_metro);
      final it = p.itineraries.single;
      expect(planWalkEnds(it), (
        first: 7,
        last: 5,
      )); // 420 s and 270 s, rounded up
      // M2 leaves 300 s after M1 arrives; 120 s of them inside the station: 180 s to spare.
      expect(planChangeSlacks(it), [180]);
      expect(changeTight(180), isFalse);
      expect(changeTight(120), isTrue);
      final tight = _plan([
        leg(
          'ride',
          'oasa:1',
          'oasa:2',
          1000,
          2000,
          line: 'oasa:550',
          mode: 'bus',
          hops: 9,
        ),
        leg('walk', 'oasa:2', 'stasy:o', 2000, 2200, dist: 100),
        leg(
          'ride',
          'stasy:o',
          'stasy:s',
          2290,
          2500,
          line: 'stasy:M2',
          mode: 'metro',
          hops: 2,
        ),
      ]).itineraries.single;
      expect(planChangeSlacks(tight), [90]);
      expect(planWalkEnds(tight), (first: 0, last: 0));
    },
  );

  // 7C: on a 360 px axis of an hour (15:00–16:00), M2's 3′ is 18 px, too narrow for «M2»: it grows to the width its
  // label needs, around its middle, and stays clear of the M1 bar before it.
  test('the timeline: a short ride grows to its label width, never over its neighbours or out of the row', () {
    double x(int s) => (s - 900) / 3600 * 360;
    final spans = fitRideSpans([
      (x(1480), x(3460), 28),
      (x(3760), x(3940), 28),
    ], 360);
    expect(spans[0], (x(1480), x(3460))); // long enough: as it is
    final (l, r) = spans[1];
    expect(r - l, closeTo(28, .001));
    expect((l + r) / 2, closeTo((x(3760) + x(3940)) / 2, .001));
    expect(l, greaterThan(spans[0].$2));

    // At the row's end: it grows to the left, inside the row.
    final end = fitRideSpans([(350.0, 358.0, 28.0)], 360);
    expect(end.single, (332.0, 360.0));
    // At its start: to the right.
    expect(fitRideSpans([(0.0, 6.0, 28.0)], 360).single, (0.0, 28.0));

    // Squeezed between two rides: what is left between them, no overlap.
    final tight = fitRideSpans([
      (0.0, 100.0, 28.0),
      (110.0, 114.0, 28.0),
      (120.0, 200.0, 28.0),
    ], 360);
    expect(tight[1].$1, greaterThan(tight[0].$2));
    expect(tight[1].$2, lessThan(tight[2].$1));
    expect(tight[1].$2 - tight[1].$1, greaterThan(4));
    expect(tight[2], (120.0, 200.0));
  });
}
