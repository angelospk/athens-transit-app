// After «Ακολούθησε» the train runs later: the card moves to the new departure, and the saved trip with it.
import 'package:athens_transit/background/trip_bg.dart';
import 'package:athens_transit/ui/plan_rows.dart' show planClock;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'harness.dart';
import 'rail_plan.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a later delay moves the followed train', (t) async {
    final n = nowS() ~/ 60 * 60 + 60;
    var delay = 3;
    final net = railPlan(n, delayMinutes: () => delay);
    await startApp(t, net, () async {
      final ops = RecordingTripOps();
      TripBg.attach(ops, city: () => 'athens');
      addTearDown(TripBg.detach);
      await openRailPlan(t);
      await t.tap(find.text('από Αθήνα'));
      await waitFor(t, find.textContaining('+3′ καθυστέρηση'));
      await t.tap(find.byKey(const ValueKey('routeFollowTripBtn')));
      await waitFor(t, find.byKey(const ValueKey('tripFocusCard')));
      await t.tap(find.byKey(const ValueKey('tripAllStepsBtn')));
        await t.pumpAndSettle();
        final advance = find.byKey(const ValueKey('tripAdvanceBtn'));
        await t.ensureVisible(advance);
        await t.tap(advance); // at the platform: waiting for 1520
      await waitFor(t, find.textContaining(planClock(n + 780)));
      debugPrint('TRACE wait3 ${screenText()}');

      delay = 9; // the board now says 9′
      await waitFor(t, find.textContaining(planClock(n + 1140)), timeout: const Duration(seconds: 45));
      debugPrint('TRACE wait9 ${screenText()}');
      expect(find.textContaining(planClock(n + 780)), findsNothing);
      await idle(t, const Duration(seconds: 1));
      await TripBg.pending;
      final p = await SharedPreferences.getInstance();
      await p.reload();
      final s = loadTrip(p)!;
      final k = s.steps.indexWhere((x) => x.suburban);
      debugPrint('TRACE saved dep=${s.plan.legs[k].departAt} late=${s.steps[k].late} liveAt=${s.liveAt}');
      expect(s.plan.legs[k].departAt, n + 1140);
      expect(s.steps[k].departAt, n + 780, reason: 'the step keeps the time it was followed at');
      await t.tap(find.byKey(const ValueKey('tripStopBtn')));
      await waitFor(t, find.text('Κοντά σου'));
      await TripBg.pending;
      await idle(t, const Duration(seconds: 2)); // the map settles before the test ends
      expect(net.missing, isEmpty);
    });
  });
}
