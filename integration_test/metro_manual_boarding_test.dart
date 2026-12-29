// The rider follows M2 from the approach walk through the final walk, with manual progress.
import 'package:athens_transit/background/trip_bg.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/core/trip_run.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/plan_rows.dart' show planClock;
import 'package:athens_transit/ui/trip_focus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

const _home = (37.9360, 23.7395), _start = (37.9403, 23.7405);
const _syntagma = (37.9755, 23.7356), _end = (37.9815, 23.7406);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'M2 manual progress, boarding undo, and the final walk estimate',
    (t) async {
      final net = athens()
        ..on(r'trips\.json$', (_) => json({'v': 'e2e', 's': [], 'l': {}}))
        ..on(r'metro\.json$', (_) => json({'stations': []}));
      await startApp(t, net, () async {
        final ops = RecordingTripOps();
        TripBg.attach(ops, city: () => 'athens');
        addTearDown(TripBg.detach);
        final trip = ActiveTrip(
          from: (label: 'Σπίτι', pts: [_home]),
          to: (label: 'Προορισμός', pts: [_end]),
          steps: const [
            RouteStep(
              kind: StepKind.walk,
              from: '',
              to: 'Άγιος Δημήτριος',
              toAt: _start,
              min: 5,
            ),
            RouteStep(
              kind: StepKind.walk,
              from: 'Άγιος Δημήτριος',
              to: 'Άγιος Δημήτριος',
              fromAt: _start,
              toAt: _start,
              min: 2,
              entry: true,
            ),
            RouteStep(
              kind: StepKind.metro,
              line: 'M2',
              from: 'Άγιος Δημήτριος',
              to: 'Σύνταγμα',
              fromAt: _start,
              toAt: _syntagma,
              min: 22,
              wait: 3,
            ),
            RouteStep(
              kind: StepKind.walk,
              from: 'Σύνταγμα',
              to: 'Σύνταγμα',
              fromAt: _syntagma,
              toAt: _syntagma,
              min: 2,
              exit: true,
            ),
            RouteStep(
              kind: StepKind.walk,
              from: 'Σύνταγμα',
              to: '',
              fromAt: _syntagma,
              min: 10,
            ),
          ],
        );
        startTripFocus(trip);
        final board = find.byKey(const ValueKey('tripBoardBtn'));
        final progress = find.byKey(const ValueKey('tripProgressBtn'));
        Future<void> tap(Finder finder) async {
          await waitFor(t, finder.hitTestable());
          await t.tap(finder);
        }

        await tap(find.byKey(const ValueKey('tripNextStep')));
        await waitFor(t, find.text('Βήμα 2 από 5'));
        expect(trip.run.leg, 0);
        expect(progress, findsNothing);
        await tap(find.byKey(const ValueKey('tripPreviewBack')));
        await tap(find.text('Έφτασα'));
        await waitFor(t, find.text('Είμαι στην αποβάθρα'));
        await openTripAllSteps(t);
        await tap(
          find.descendant(
            of: find.byKey(const ValueKey('tripStep1')),
            matching: find.text('Είμαι στην αποβάθρα'),
          ),
        );
        await waitFor(t, find.text('Περιμένεις το M2'));
        await TripBg.pending;
        final waiting = (await readSavedTrip())!;
        expect(waiting.plan.legs[2].departAt, trip.plan.legs[2].departAt);
        expect(waiting.plan.legs[2].departAt, greaterThan(nowS()));
        await tap(board);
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

        await tap(board);
        await waitFor(t, alighting);
        await tap(find.text('Κατέβηκα'));
        await tap(find.text('Βγήκα από τον σταθμό'));
        await waitFor(t, find.text('Περπάτα ως τον προορισμό'));
        final walking = (await readSavedTrip())!;
        expect((walking.run.leg, walking.run.phase), (4, TripPhase.walk));
        final start = walking.run.walkStartedAt!;
        final l = lookupAppLocalizations(greek);
        await waitFor(t, find.text(l.routeArrive(planClock(start + 600))));
        expect(find.text('~10′'), findsOneWidget);
        final card = tripCardText(
          l,
          walking,
          walking.run,
          TripTick(now: start + 60),
        );
        expect(card.chip, '9′');
        expect(walking.plan.legs[2].arriveAt, waiting.plan.legs[2].arriveAt);
      });
    },
  );
}
