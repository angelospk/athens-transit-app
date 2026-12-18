// #99: open a confirmed miss from the lock-screen card, then explicitly replan.
import 'package:athens_transit/background/trip_bg.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/trip_focus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

const _origin = (37.9053, 23.7450);
const _stop = (37.9029, 23.7457);
const _destination = (37.8910, 23.7553);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'a missed trip waits for an explicit replan from its boarding stop',
    (t) async {
      final requests = <Uri>[];
      final net = athens()
        ..on(r'trips\.json$', (_) => json({'v': 'e2e', 's': [], 'l': {}}))
        ..on(r'metro\.json$', (_) => json({'stations': []}))
        ..on(r'/v2/plan\?', (request) {
          requests.add(request.url);
          return json({
            'after': nowS(),
            'itineraries': [],
            'lines': {},
            'stops': {},
          });
        });
      await startApp(t, net, () async {
        final l = lookupAppLocalizations(greek);
        TripBg.attach(RecordingTripOps(), city: () => 'athens');
        addTearDown(TripBg.detach);
        final trip = ActiveTrip(
          from: (label: 'Σπίτι', pts: [_origin]),
          to: (label: 'Προορισμός', pts: [_destination]),
          steps: [
            RouteStep(
              kind: StepKind.bus,
              line: '154',
              from: 'Στ. Αργυρούπολη',
              to: 'Τράπεζα',
              fromAt: _stop,
              toAt: (37.8922, 23.7542),
              min: 10,
              departAt: nowS() - 70,
            ),
          ],
        );
        // The service has committed its passage observation while the app was closed.
        final saved = SavedTrip.of(
          trip,
          city: 'athens',
        ).copyWith(run: trip.run.copyWith(missed: true, fired: {'0:missed'}));
        await editSavedTrip((_) => saved);
        expect(await TripBg.open(saved.payload), isTrue);
        await waitFor(t, find.text(l.tripCardMissed('154')));
        final replan = find.byKey(const ValueKey('tripReplanBtn'));
        await waitFor(t, replan.hitTestable());
        expect(requests, isEmpty);

        await t.tap(replan);
        await waitFor(t, find.text(l.plannerTitle));
        await waitUntil(
          t,
          () => requests.isNotEmpty,
          'planner query from the missed stop',
        );
        // The planner sends grid-cell centers rounded to four decimal places.
        final query = requests.first.queryParameters;
        expect(query['from'], '37.9038,23.7463');
        expect(query['to'], '37.8913,23.7563');
        expect(
          query['from'],
          isNot('37.9063,23.7463'),
          reason: 'original trip origin',
        );
        expect(activeTrip.value?.id, saved.id);
        expect((await readSavedTrip())?.run.missed, isTrue);

        navKey.currentState!.pop();
        await waitFor(t, replan.hitTestable());
        expect(activeTrip.value?.run.missed, isTrue);
        stopTripFocus();
        await TripBg.pending;
      });
    },
  );
}
