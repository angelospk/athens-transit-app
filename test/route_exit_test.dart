// The way out of the last station is its own step (#38): the planner folds the station's exit time into the
// final walk (staseis-rt metro access, #207); the part above walking the distance at 1.33 m/s is the exit.
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/route_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'plan_test.dart' show leg;

Map<String, dynamic> _plan(List<Map<String, dynamic>> legs) => {
  'service_day': '2026-12-08',
  'planner': 'motis',
  'after': 1000,
  'last': false,
  'walk_only': null,
  'sources': [],
  'lines': {
    'stasy:M3': {'id': 'stasy:M3', 'label': 'M3', 'mode': 'metro'},
    'oasa:040': {'id': 'oasa:040', 'label': '040', 'mode': 'bus'},
  },
  'stops': {
    'stasy:a': {'id': 'stasy:a', 'name': 'Πειραιάς'},
    'stasy:b': {'id': 'stasy:b', 'name': 'Σύνταγμα'},
    'oasa:1': {'id': 'oasa:1', 'name': 'ΑΡΧΗ'},
    'oasa:2': {'id': 'oasa:2', 'name': 'ΤΕΛΟΣ'},
  },
  'itineraries': [
    {
      'depart_at': legs.first['depart_at'],
      'arrive_at': legs.last['arrive_at'],
      'legs': legs,
    },
  ],
};

List<RouteStep> _steps(List<Map<String, dynamic>> legs, {int? trainAt}) {
  final p = parsePlan(_plan(legs))!;
  return planSteps(p.itineraries.single, p, null, trainAt: trainAt);
}

void main() {
  test(
    'after the metro, the exit time of the final walk is a step of its own',
    () {
      // As live on 2026-12-08: 109 m in 255 s; walking 109 m takes 82 s, so about 3 min are the way out.
      final s = _steps([
        leg('walk', null, 'stasy:a', 1000, 1600, dist: 700),
        leg(
          'ride',
          'stasy:a',
          'stasy:b',
          1600,
          2900,
          line: 'stasy:M3',
          mode: 'metro',
          head: 'Δ. ΠΛΑΚΕΝΤΙΑΣ',
          hops: 10,
        ),
        leg('walk', 'stasy:b', null, 2900, 3155, dist: 109),
      ]);
      // UX v2 7A: the walk to the first station keeps its way in as a step too (600 s for 700 m: 1′ in).
      expect(s.map((x) => x.kind).toList(), [
        StepKind.walk,
        StepKind.walk,
        StepKind.metro,
        StepKind.walk,
        StepKind.walk,
      ]);
      expect((s[1].entry, s[1].min), (true, 1));
      final exit = s[3], walk = s[4];
      expect((exit.exit, exit.from, exit.to), (true, 'Σύνταγμα', 'Σύνταγμα'));
      expect(exit.fromAt, isNotNull); // a tap shows the station on the map
      expect((walk.exit, walk.from, walk.to), (false, 'Σύνταγμα', ''));
      // The two keep the final walk's minutes (255 s: 109 m / 1.33 m/s = 82 s -> 1′ street, 173 s -> 3′ out).
      expect((exit.min, walk.min), (3, 1));
    },
  );

  test('no exit step: a walk that only covers its distance, a walk after a bus, a walk that starts no ride', () {
    final quick = _steps([
      leg(
        'ride',
        'stasy:a',
        'stasy:b',
        1600,
        2900,
        line: 'stasy:M3',
        mode: 'metro',
        hops: 10,
      ),
      leg(
        'walk',
        'stasy:b',
        null,
        2900,
        3000,
        dist: 109,
      ), // 100 s for 109 m: under a minute extra
    ]);
    expect(quick.where((x) => x.exit), isEmpty);
    final bus = _steps([
      leg(
        'ride',
        'oasa:1',
        'oasa:2',
        1600,
        2900,
        line: 'oasa:040',
        mode: 'bus',
        hops: 10,
      ),
      leg('walk', 'oasa:2', null, 2900, 3155, dist: 109),
    ]);
    expect(bus.where((x) => x.exit), isEmpty);
    expect(bus.last.min, 4);
  });

  test('a short final walk keeps the station exit and its minutes', () {
    final ride = leg(
      'ride',
      'stasy:a',
      'stasy:b',
      1600,
      2900,
      line: 'stasy:M3',
      mode: 'metro',
    );
    final walk = leg('walk', 'stasy:b', null, 2900, 3040, dist: 20)
      ..['from'] = ride['to']; // 125 s of station time
    final steps = _steps([ride, walk]);
    expect(steps.map((s) => s.kind), [StepKind.metro, StepKind.walk]);
    final exit = steps.last;
    expect(
      (exit.exit, exit.from, exit.to, exit.min),
      (true, 'Σύνταγμα', 'Σύνταγμα', 2),
    );
    expect(exit.fromAt, steps.first.toAt);
    expect(exit.toAt, exit.fromAt);
    final shifted = _steps([ride, walk], trainAt: 1660);
    expect(shifted.last.arriveAt, 3100);
  });

  test(
    'short transfers keep the time in the exit, internal change, or next wait',
    () {
      final metro = leg(
        'ride',
        'stasy:a',
        'stasy:b',
        1600,
        2900,
        line: 'stasy:M3',
        mode: 'metro',
      );
      final bus = leg(
        'ride',
        'oasa:1',
        'oasa:2',
        3100,
        3400,
        line: 'oasa:040',
        mode: 'bus',
      );
      final afterExit = _steps([
        metro,
        leg('walk', 'stasy:b', 'oasa:1', 2900, 3040, dist: 20),
        bus,
      ]);
      expect(afterExit.map((s) => s.kind), [
        StepKind.metro,
        StepKind.walk,
        StepKind.bus,
      ]);
      expect(
        (afterExit[1].exit, afterExit[1].min, afterExit.last.wait),
        (true, 2, 1),
      );

      final justWalk = _steps([
        metro,
        leg('walk', 'stasy:b', 'oasa:1', 2900, 2960, dist: 20),
        bus,
      ]);
      expect(justWalk.map((s) => s.kind), [StepKind.metro, StepKind.bus]);
      expect(justWalk.last.wait, 3);

      final change = _steps([
        metro,
        leg('walk', 'stasy:b', 'stasy:b', 2900, 3040, dist: 20),
        leg(
          'ride',
          'stasy:b',
          'stasy:a',
          3100,
          3400,
          line: 'stasy:M3',
          mode: 'metro',
        ),
      ]);
      expect(change.map((s) => s.kind), [
        StepKind.metro,
        StepKind.walk,
        StepKind.metro,
      ]);
      expect(
        (change[1].change, change[1].exit, change[1].min, change.last.wait),
        (true, false, 2, 1),
      );
    },
  );

  testWidgets('the route screen names the way out', (t) async {
    debugLocale = greek;
    addTearDown(() => debugLocale = null);
    final steps = _steps([
      leg(
        'ride',
        'stasy:a',
        'stasy:b',
        1600,
        2900,
        line: 'stasy:M3',
        mode: 'metro',
        hops: 10,
      ),
      leg('walk', 'stasy:b', null, 2900, 3155, dist: 109),
    ]);
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        locale: greek,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: RouteScreen(
          ix: const TripIndex(v: '', s: [], l: {}, ids: []),
          steps: steps,
          from: (label: 'Α', pts: const []),
          to: (label: 'Β', pts: const []),
          live: false,
        ),
      ),
    );
    expect(find.text('Έξοδος από τον σταθμό Σύνταγμα'), findsOneWidget);
    expect(find.text('Περπάτα ως τον προορισμό'), findsOneWidget);
  });
}
