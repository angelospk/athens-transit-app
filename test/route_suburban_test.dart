// A suburban rail ride (Προαστιακός) is not labelled as metro on the route screen (phone test 2026-12-04).
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/ui/route_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'plan_test.dart' show body, leg;

const _ix = TripIndex(v: '', s: [], l: {}, ids: []);

Future<void> _pump(WidgetTester t, List<RouteStep> steps) async {
  debugLocale = greek;
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(Brightness.light),
    locale: greek,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    home: RouteScreen(ix: _ix, steps: steps, from: (label: 'Α', pts: const []), to: (label: 'Β', pts: const []), live: false),
  ));
}

void main() {
  tearDown(() => debugLocale = null);

  test('the plan marks a suburban or rail ride; metro and tram stay what they were', () {
    final b = body();
    (b['lines'] as Map)['stasy:A1'] = {'id': 'stasy:A1', 'label': 'Α1', 'mode': 'suburban'};
    ((b['itineraries'] as List).first['legs'] as List)[3] = leg('ride', 'stasy:a', 'stasy:b', 2400, 3600, line: 'stasy:A1', mode: 'suburban', head: 'Αεροδρόμιο', hops: 10);
    final p = parsePlan(b)!;
    final steps = planSteps(p.itineraries.first, p, null);
    final ride = steps.where((s) => s.kind == StepKind.metro).single;
    expect(ride.suburban, isTrue);
    final plain = parsePlan(body())!;
    final m = planSteps(plain.itineraries.first, plain, null).where((s) => s.kind == StepKind.metro).single;
    expect(m.suburban, isFalse);
  });

  testWidgets('route screen: Προαστιακός with the train icon; metro keeps Μετρό and its icon', (t) async {
    const rail = RouteStep(kind: StepKind.metro, line: 'Α1', from: 'Άνοιξη', to: 'Αεροδρόμιο', min: 30, suburban: true);
    await _pump(t, [rail]);
    expect(find.text('Προαστιακός Α1: Άνοιξη → Αεροδρόμιο'), findsOneWidget);
    expect(find.byIcon(Icons.train_outlined), findsOneWidget);
    expect(find.byIcon(Icons.subway_outlined), findsNothing);
    expect(find.textContaining('Μετρό'), findsNothing);

    const metro = RouteStep(kind: StepKind.metro, line: 'M2', from: 'Σύνταγμα', to: 'Ελληνικό', min: 20);
    await _pump(t, [metro]);
    expect(find.text('Μετρό M2: Σύνταγμα → Ελληνικό'), findsOneWidget);
    expect(find.byIcon(Icons.subway_outlined), findsOneWidget);
  });
}
