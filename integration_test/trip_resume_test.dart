import 'package:athens_transit/background/trip_bg.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/core/trip_run.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/trip_focus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

const _origin = (37.9053, 23.7450);
const _destination = (37.8910, 23.7553);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'resuming a followed trip shows the arrival saved by the service',
    (tester) async {
      final net = athens()
        ..on(r'trips\.json$', (_) => json({'v': 'e2e', 's': [], 'l': {}}))
        ..on(r'metro\.json$', (_) => json({'stations': []}));
      await startApp(tester, net, () async {
        final l = lookupAppLocalizations(greek);
        TripBg.attach(RecordingTripOps(), city: () => 'athens');
        addTearDown(TripBg.detach);
        final trip = ActiveTrip(
          from: (label: 'Σπίτι', pts: [_origin]),
          to: (label: 'Προορισμός', pts: [_destination]),
          nowS: nowS(),
          steps: const [
            RouteStep(kind: StepKind.walk, from: '', to: '', min: 20),
          ],
        );
        startTripFocus(trip);
        final card = find.byKey(const ValueKey('tripFocusCard'));
        await waitFor(tester, card);
        await TripBg.pending;
        final arrived = find.descendant(
          of: card,
          matching: find.text(l.tripArrived),
        );
        expect(arrived, findsNothing);

        final saved = (await readSavedTrip())!;
        expect(saved.run.phase, TripPhase.walk);
        final result = saved.copyWith(
          run: saved.run.copyWith(phase: TripPhase.arrived),
          arrivedAt: nowS(),
        );
        expect(await commitTripTick(saved, result), isTrue);
        await TripBg.resumed();
        await tester.pump();

        expect(activeTrip.value, same(trip));
        expect(arrived, findsOneWidget);
        await waitForMap(tester);
        stopTripFocus();
        await TripBg.pending;
      });
    },
  );
}
