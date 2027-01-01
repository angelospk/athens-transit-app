// Follow the train through saving, restoring, the scheduled departure and the actual departure.
import 'package:athens_transit/background/trip_bg.dart';
import 'package:athens_transit/core/trip_run.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/plan_rows.dart' show planClock;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'harness.dart';
import 'rail_plan.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Follow keeps the delayed departure and the train after restore', (
    t,
  ) async {
    final n = nowS() ~/ 60 * 60 + 60;
    final net = railPlan(n);
    await startApp(t, net, () async {
      final ops = RecordingTripOps();
      TripBg.attach(ops, city: () => 'athens');
      addTearDown(TripBg.detach);
      await openRailPlan(t);
      final arrival = planClock(n + 3780);
      expect(find.textContaining('– $arrival'), findsOneWidget);
      debugPrint('TRACE rows ${screenText()}');
      // The train's steps: the planned train live from the board, when to leave for it.
      await t.tap(find.text('από Αθήνα'));
      await waitFor(t, find.textContaining('Το τρένο σε '));
      expect(find.textContaining('+3′ καθυστέρηση'), findsOneWidget);
      expect(find.textContaining('φύγε σε'), findsOneWidget);
      expect(find.text('live από railway.gov.gr'), findsOneWidget);
      await idle(t, const Duration(seconds: 2));

      expect(find.text(planClock(n + 780)), findsOneWidget);
      expect(find.text(planClock(n + 600)), findsNothing);
      expect(find.textContaining('όχι ζωντανά'), findsNothing);
      debugPrint('TRACE details ${screenText()}');
      await t.tap(find.byKey(const ValueKey('routeFollowTripBtn')));
      await waitFor(t, find.byKey(const ValueKey('tripFocusCard')));
      await idle(t, const Duration(seconds: 1));
      debugPrint('TRACE focus ${screenText()}');
      // Save while waiting so the timetable can drive the departure check.
      await openTripAllSteps(t);
      await t.pumpAndSettle();
      final advance = find.byKey(const ValueKey('tripAdvanceBtn'));
      await t.ensureVisible(advance);
      await t.tap(advance);
      await waitFor(t, find.textContaining('Περιμένεις'));
      await waitFor(t, find.textContaining(planClock(n + 780)));
      final shown = screenText();
      await idle(t, const Duration(seconds: 2));
      await TripBg.pending;
      final s = (await readSavedTrip())!;
      final a = activeTrip.value!;
      final restored = s.toActive();
      final idx = a.steps.indexWhere((step) => step.suburban);
      final liveAt = n + 780;
      final tick = TripTick(now: n + 601);
      final state = tripStep(s.plan, s.run, tick).run;
      final card = tripCardText(lookupAppLocalizations(greek), s, state, tick);
      debugPrint(
        'TRACE n=$n expected=$liveAt scheduled=${n + 600} '
        'index=$idx run=${a.steps[idx].run} active=${a.plan.legs[idx].departAt} '
        'saved=${s.plan.legs[idx].departAt} restored=${restored.plan.legs[idx].departAt} restoredRun=${restored.steps[idx].run}',
      );
      debugPrint('TRACE tick=${tick.now} phase=${state.phase} card=$card');
      final departure = tripStep(s.plan, s.run, TripTick(now: liveAt)).run;
      debugPrint('TRACE tick=$liveAt phase=${departure.phase}');
      for (final url in net.asked) {
        debugPrint('TRACE request $url');
      }
      debugPrint('TRACE missing=${net.missing}');
      // A manual boarding is a separate transition from the timetable tick.
      await openTripAllSteps(t);
      await t.pumpAndSettle();
      await t.ensureVisible(advance);
      await t.tap(advance);
      await waitFor(t, find.text('Κατέβα: Αεροδρόμιο'));
      await waitFor(t, find.text('Αναίρεση επιβίβασης'));
      await t.tap(find.byKey(const ValueKey('tripStopBtn')));
      await waitFor(t, find.text('Κοντά σου'));
      await TripBg.pending;
      expect(await readSavedTrip(), isNull);
      debugPrint('TRACE cleared ${ops.calls}');
      expect(net.missing, isEmpty);
      expect(shown, contains(arrival));
      expect(restored.plan.arriveAt, n + 3780);
      expect(restored.plan.legs[idx].arriveAt, n + 3580);
      expect(restored.steps[idx].fromStop, 'proastiakos:$athensRailId');
      expect(restored.plan.legs[idx].run, 'proastiakos:run:1520:2026-12-11');
      expect(card.title, contains('Περιμένεις'));
      expect(state.phase, TripPhase.wait);
      expect(shown, contains(planClock(liveAt)));
      expect(departure.phase, TripPhase.ride);
      expect(a.plan.legs[idx].departAt, liveAt);
      expect(s.plan.legs[idx].departAt, liveAt);
      expect(restored.plan.legs[idx].departAt, liveAt);
      expect(restored.steps[idx].run, 'proastiakos:run:1520:2026-12-11');
    });
  });
}
