// #60, background trip mode: «Ακολούθησε τη διαδρομή» also follows the trip with the app closed. A planned trip
// (walk to Στ. Αργυρούπολη, the 154 to Τράπεζα, walk on) starts trip focus mode, and the trip is saved for the
// background service with the card it shows on the lock screen (minutes first, where the bus goes). «Επόμενο»
// moves both on and nudges the card; the trip runs to «Έφτασες!»; the card's tap opens the same trip; «Σταμάτα»
// clears it. The platform side (the foreground service, the Live Activity, the questions) is recorded, not run:
// the emulator cannot show the lock screen, and a system question would stop the scenario.
import 'package:athens_transit/background/trip_bg.dart';
import 'package:athens_transit/core/trip_run.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/plan_rows.dart' show PlanRow;
import 'package:athens_transit/ui/widgets.dart' show Deps;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

const _home = (37.9053, 23.7450), _argyroupoli = (37.90289, 23.74566);
const _trapeza = (37.89223, 23.75424), _end = (37.8910, 23.7553);

Map<String, dynamic> _leg(
  String kind,
  String? a,
  String? b,
  (double, double) p,
  (double, double) q,
  int dep,
  int arr, {
  String? line,
  String? mode,
  String? head,
  int? hops,
  int? dist,
}) => {
  'kind': kind,
  'from': {'stop': a, 'lat': p.$1, 'lon': p.$2},
  'to': {'stop': b, 'lat': q.$1, 'lon': q.$2},
  'depart_at': dep,
  'arrive_at': arr,
  'shape': [
    [p.$1, p.$2],
    [q.$1, q.$2],
  ],
  'line': ?line,
  'mode': ?mode,
  'headsign': ?head,
  'hops': ?hops,
  'distance_m': ?dist,
};

// A 154 trip with a planned wait after the walk to Στ. Αργυρούπολη.
Map<String, dynamic> _plan() {
  final n = nowS() ~/ 60 * 60 + 120;
  return {
    'service_day': '2026-12-10',
    'after': n,
    'last': false,
    'walk_only': null,
    'sources': [],
    'lines': {
      'oasa:154': {'id': 'oasa:154', 'label': '154', 'mode': 'bus'},
    },
    'stops': {
      'oasa:1': {'id': 'oasa:1', 'name': 'ΣΤ. ΑΡΓΥΡΟΥΠΟΛΗ'},
      'oasa:2': {'id': 'oasa:2', 'name': 'ΤΡΑΠΕΖΑ'},
    },
    'itineraries': [
      {
        'depart_at': n,
        'arrive_at': n + 1680,
        'duration_s': 1680,
        'transfers': 0,
        'walk_m': 500,
        'legs': [
          _leg(
            'walk',
            null,
            'oasa:1',
            _home,
            _argyroupoli,
            n,
            n + 240,
            dist: 300,
          ),
          _leg(
            'ride',
            'oasa:1',
            'oasa:2',
            _argyroupoli,
            _trapeza,
            n + 900,
            n + 1500,
            line: 'oasa:154',
            mode: 'bus',
            head: 'ΠΑΝ/ΜΑ ΒΟΥΛΑΣ',
            hops: 6,
          ),
          _leg(
            'walk',
            'oasa:2',
            null,
            _trapeza,
            _end,
            n + 1500,
            n + 1680,
            dist: 200,
          ),
        ],
      },
    ],
  };
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'trip mode: the trip saved for the background, its card, «Επόμενο» to «Έφτασες!», then «Σταμάτα»',
    (t) async {
      final net = athens()
        ..on(r'trips\.json$', (_) => json({'v': 'e2e', 's': [], 'l': {}}))
        ..on(r'metro\.json$', (_) => json({'stations': []}))
        ..on(r'/v2/plan\?', (_) => json(_plan()));
      final ops = RecordingTripOps();
      await startApp(t, net, () async {
        TripBg.attach(ops, city: () => 'athens');
        final l = lookupAppLocalizations(greek);
        Future<SavedTrip> saved() async {
          await TripBg.pending;
          return (await readSavedTrip())!;
        }

        TripCardText card(SavedTrip s) =>
            tripCardText(l, s, s.run, TripTick(now: nowS()));

        Future<void> next() async {
          await openTripAllSteps(t);
          await t.pumpAndSettle();
          final advance = find.byKey(const ValueKey('tripAdvanceBtn'));
          await t.ensureVisible(advance);
          await t.tap(advance);
          await t.pump();
          await idle(
            t,
            const Duration(milliseconds: 600),
          ); // the run saved, the card nudged
          await beat(t);
        }

        Future<void> plan() async {
          await beat(t);
          showPlanner(
            from: (label: 'Σπίτι', pts: [_home]),
            to: (label: 'Τράπεζα', pts: [_end]),
          );
          await waitFor(t, find.text('Επόμενες διαδρομές'));
          await waitFor(t, find.byType(PlanRow));
          await t.tap(find.byType(PlanRow).first);
          await waitFor(t, find.byKey(const ValueKey('routeFollowTripBtn')));
          await idle(t, const Duration(seconds: 1));
        }

        final store = Deps.of(navKey.currentContext!).store;
        store.setLiveDefault(false);
        await plan();
        await t.tap(find.byKey(const ValueKey('routeFollowTripBtn')));
        await waitFor(t, find.byKey(const ValueKey('tripFocusCard')));
        await TripBg.resumed();
        expect(ops.calls, isEmpty);
        expect(await readSavedTrip(), isNull);
        await next();
        expect(activeTrip.value!.run.phase, TripPhase.wait);
        expect(ops.calls, isEmpty);
        await t.tap(find.byKey(const ValueKey('tripStopBtn')));
        await waitFor(t, find.text('Κοντά σου'));
        store.setLiveDefault(true);
        await plan();

        // «Ακολούθησε τη διαδρομή»: trip focus mode, and the trip saved for the background with its line offline.
        await t.tap(find.byKey(const ValueKey('routeFollowTripBtn')));
        await waitFor(t, find.byKey(const ValueKey('tripFocusCard')));
        var s = await saved();
        expect(s.id, activeTrip.value!.id);
        expect((s.city, s.run.leg, s.run.phase), ('athens', 0, TripPhase.walk));
        expect(ops.calls, [
          'ask',
          'prefetch',
          'ensure',
        ], reason: 'permissions asked, the 154 kept offline, the service on');
        expect(ops.lines, {'154'});
        // Preview leaves the rider on the current stage.
        await t.tap(find.byKey(const ValueKey('tripNextStep')));
        await beat(t);
        expect(activeTrip.value!.run.leg, 0);
        await waitFor(t, find.text('Βήμα 2 από 3'));
        await t.tap(find.byKey(const ValueKey('tripPreviewBack')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('tripMoreBtn')));
        await waitFor(
          t,
          find.byKey(const ValueKey('tripAlightAlerts')).hitTestable(),
        );
        await t.tap(find.byKey(const ValueKey('tripAlightAlerts')));
        await beat(t);
        await waitFor(t, find.byKey(const ValueKey('tripAlightAlerts')));
        await idle(t, const Duration(milliseconds: 300));
        expect((await saved()).alightMuted, isTrue);
        await t.tap(find.byKey(const ValueKey('tripAlightAlerts')));
        await beat(t);
        expect((await saved()).alightMuted, isFalse);
        navKey.currentState!.pop();
        await waitGone(t, find.byKey(const ValueKey('tripAlightAlerts')));
        var c = card(s);
        expect(
          c.title,
          startsWith(c.chip!),
          reason: 'minutes first: ${c.title}',
        );
        expect(c.title, contains('Περπάτα'));
        expect(c.text, contains('το 154 σε '));
        expect(s.payload, 'trip:${s.id}');
        await idle(t, const Duration(seconds: 2));

        await openTripAllSteps(t);
        await waitFor(t, find.text(l.tripFitTrip));
        await beat(t);
        await t.tap(find.text(l.tripFitTrip));
        await waitGone(t, find.text(l.tripFitTrip));
        expect(activeTrip.value!.id, s.id);

        // EXT-01: already on the 154 while the app still says to walk to its stop.
        final board = find.byKey(const ValueKey('tripBoardBtn'));
        final approach = await saved();
        expect(approach.plan.legs[1].departAt, greaterThan(nowS()));
        await waitFor(t, board.hitTestable());
        await t.tap(board);
        await waitFor(t, find.text('Κατέβα: Τράπεζα'));
        final riding = await saved();
        expect((riding.run.leg, riding.run.phase), (1, TripPhase.ride));
        expect(
          await commitTripTick(
            approach,
            approach.copyWith(run: approach.run.copyWith(missed: true)),
          ),
          isFalse,
        );
        net.offline = (_) => true;
        // Use the same entry point as a lock-screen tap after the foreground was killed.
        TripBg.detach();
        stopTripFocus();
        TripBg.attach(ops, city: () => 'athens');
        expect(await TripBg.open(riding.payload), isTrue);
        await waitFor(t, find.text('Κατέβα: Τράπεζα'));
        expect(activeTrip.value?.restored, isTrue);
        expect(card((await saved())).text, contains('Τράπεζα'));
        final undo = find.byKey(const ValueKey('tripUndoBoardBtn'));
        await waitFor(t, undo.hitTestable());
        await t.tap(undo);
        await waitFor(t, board.hitTestable());
        expect((await saved()).run.phase, TripPhase.walk);

        // «Επόμενο»: at the stop. The card waits for the 154 to Πειραιάς.
        await next();
        s = await saved();
        expect((s.run.leg, s.run.phase), (1, TripPhase.wait));
        expect(ops.calls.last, 'nudge');
        c = card(s);
        expect(c.title, endsWith('Περιμένεις το 154'));
        expect(c.text, startsWith('προς '));
        expect(
          find.text('Περιμένεις το 154'),
          findsOneWidget,
          reason: screenText(),
        );

        // The service saw the wait before this tap and finished computing its
        // timetable result afterwards. It cannot replace the rider's choice.
        final waiting = s;
        await next();
        s = await saved();
        expect((s.run.leg, s.run.phase), (1, TripPhase.ride));
        expect(
          await commitTripTick(
            waiting,
            waiting.copyWith(run: waiting.run.copyWith(missed: true)),
          ),
          isFalse,
        );
        expect((await saved()).run.phase, TripPhase.ride);
        c = card(s);
        expect(c.title, contains('Στο 154 → '));
        expect(c.text, startsWith('Κατεβαίνεις '));

        // The card's tap opens the same trip, where it is.
        expect(await TripBg.open(s.payload), isTrue);
        await t.pump();
        expect(activeTrip.value?.run.phase, TripPhase.ride);
        expect(find.byKey(const ValueKey('tripFocusCard')), findsOneWidget);

        // Off, the walk on, and there.
        await next();
        expect(
          board,
          findsNothing,
          reason: 'the destination walk cannot board a ride',
        );
        await next();
        await waitFor(t, find.text(l.tripArrived));
        s = await saved();
        expect(s.run.phase, TripPhase.arrived);
        expect(card(s).title, l.tripArrived);
        await idle(t, const Duration(seconds: 2));

        // «Σταμάτα»: the trip leaves the map and the background.
        await t.tap(find.byKey(const ValueKey('tripStopBtn')));
        await waitFor(t, find.text('Κοντά σου'));
        await TripBg.pending;
        expect(await readSavedTrip(), isNull);
        expect(ops.calls.last, 'ended');
        TripBg.detach();
      });
    },
  );
}
