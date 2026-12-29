import 'dart:async';

import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/planner_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('clear drops the planner ends, departure and pending route', (
    t,
  ) async {
    final release = Completer<void>();
    final net = athens()
      ..on(r'trips\.json$', (_) => json({'v': 'e2e', 's': [], 'l': {}}))
      ..on(r'/v2/plan\?', (_) async {
        await release.future;
        return json({'itineraries': [], 'lines': {}, 'stops': {}});
      });
    addTearDown(() {
      if (!release.isCompleted) release.complete();
    });

    await startApp(t, net, () async {
      const from = (label: 'Αρχή διαδρομής', pts: [(37.9756, 23.7356)]);
      const to = (label: 'Τέλος διαδρομής', pts: [(37.9633, 23.7251)]);
      final clear = find.text('Καθαρισμός').hitTestable();
      final planner = find.byType(PlannerScreen);

      showPlanner(from: from);
      await waitFor(t, clear);
      await t.tap(clear);
      await waitGone(t, clear);
      expect(find.text(from.label), findsNothing);

      showPlanner(from: from, to: to);
      await waitFor(t, clear);
      await t.tap(find.text('Αργότερα').hitTestable());
      await waitFor(t, find.byType(AlertDialog));
      await t.tap(find.text('Αύριο').hitTestable());
      await t.pump();
      final ok = MaterialLocalizations.of(t.element(find.byType(AlertDialog)))
          .okButtonLabel;
      await t.tap(find.text(ok).hitTestable());
      await waitGone(t, find.byType(AlertDialog));
      await waitFor(t, find.textContaining('Αύριο '));
      await waitUntil(
        t,
        () => net.asked.any((url) => url.contains('&after=')),
        'the pending later plan',
      );
      tripDraw.value = const TripDraw({
        'type': 'FeatureCollection',
        'features': [],
      }, []);
      tripPreviewLeg.value = 0;
      await t.tap(clear);
      await waitGone(t, clear);
      release.complete();
      await t.pump(const Duration(milliseconds: 300));
      expect(tripDraw.value, isNull);
      expect(tripPreviewLeg.value, isNull);
      expect(find.text('Αργότερα'), findsOneWidget);
      expect(find.text(from.label), findsNothing);
      expect(find.text(to.label), findsNothing);

      navKey.currentState!.pop();
      await waitGone(t, planner);
      await t.tap(find.byKey(const ValueKey('homePlannerBtn')).hitTestable());
      await waitFor(t, planner);
      expect(find.text(from.label), findsNothing);
      expect(find.text(to.label), findsNothing);
      expect(clear, findsNothing);
    });
  });
}
