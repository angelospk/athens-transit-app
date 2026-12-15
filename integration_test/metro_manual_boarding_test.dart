// EXT-01: already on M2, before the timetable leaves Άγιος Δημήτριος.
import 'package:athens_transit/background/trip_bg.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/core/trip_run.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/trip_focus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

const _start = (37.9403, 23.7405), _end = (37.9755, 23.7356);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'M2 boards from the wait and restores the ride after a fresh trip session',
    (t) async {
      final net = athens()
        ..on(r'trips\.json$', (_) => json({'v': 'e2e', 's': [], 'l': {}}))
        ..on(r'metro\.json$', (_) => json({'stations': []}));
      await startApp(t, net, () async {
        final ops = RecordingTripOps();
        TripBg.attach(ops, city: () => 'athens');
        addTearDown(TripBg.detach);
        final trip = ActiveTrip(
          from: (label: 'Άγιος Δημήτριος', pts: [_start]),
          to: (label: 'Σύνταγμα', pts: [_end]),
          steps: const [
            RouteStep(
              kind: StepKind.metro,
              line: 'M2',
              from: 'Άγιος Δημήτριος',
              to: 'Σύνταγμα',
              fromAt: _start,
              toAt: _end,
              min: 12,
              wait: 3,
            ),
            RouteStep(
              kind: StepKind.walk,
              from: 'Σύνταγμα',
              to: '',
              fromAt: _end,
              min: 2,
              exit: true,
            ),
          ],
        );
        startTripFocus(trip);
        final board = find.byKey(const ValueKey('tripBoardBtn'));
        await waitFor(t, find.text('Περιμένεις το M2'));
        await TripBg.pending;
        final waiting = (await readSavedTrip())!;
        expect(waiting.plan.legs.first.departAt, greaterThan(nowS()));
        await t.tap(board);
        final alighting = find.text('Κατέβα: Σύνταγμα');
        await waitFor(t, alighting);
        expect(
          await commitTripTick(
            waiting,
            waiting.copyWith(run: waiting.run.copyWith(missed: true)),
          ),
          isFalse,
        );
        expect((await readSavedTrip())!.run.phase, TripPhase.ride);

        net.offline = (_) => true;
        // Drop the foreground instance without ending the saved trip, then use
        // the same restore entry point the app uses when it starts again.
        TripBg.detach();
        stopTripFocus();
        await waitGone(t, alighting);
        TripBg.attach(ops, city: () => 'athens');
        await TripBg.resumed();
        await waitFor(t, alighting);
        expect(activeTrip.value?.restored, isTrue);
        expect(activeTrip.value?.run.phase, TripPhase.ride);
        expect(board, findsNothing);
        final undo = find.byKey(const ValueKey('tripUndoBoardBtn'));
        await waitFor(t, undo.hitTestable());
        await t.tap(undo);
        await waitFor(t, find.text('Περιμένεις το M2'));
        final corrected = (await readSavedTrip())!;
        expect(corrected.run.phase, TripPhase.wait);
        expect(await commitTripTick(waiting, waiting), isFalse);
      });
    },
  );
}
