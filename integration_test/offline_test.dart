// The network drops while a line is open: one line at the bottom says so with the data's clock (#59, UX v2 4A),
// the line keeps what it showed, its bus is an estimate («~ εκτίμηση · τελευταία θέση …») and is drawn faded on the
// map; when the network comes back the line says «Συνδέθηκε · ενημέρωση…» for a moment and goes.
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';
import 'vehicle_details.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'no network: the line at the bottom with the data clock, the bus an estimate, back again',
    (t) async {
      final net = athens();
      await startApp(t, net, () async {
        await openLine(t, '040');
        final result = find.text('Πειραιάς - Σύνταγμα').hitTestable();
        await waitFor(t, result);
        await t.tap(result.first);
        final bus = await busRow(t, '44548');
        final bar = find.textContaining('Χωρίς σύνδεση · δεδομένα ');
        expect(bar, findsNothing);

        net.offline = (_) => true;
        await waitFor(
          t,
          bar,
          timeout: const Duration(seconds: 60),
        ); // the next poll fails
        expect(bus, findsOneWidget); // the line keeps what it showed
        await idle(
          t,
          const Duration(seconds: 3),
        ); // the faded bus on the map, for the film

        // Its bus: an estimate, with the clock of its last real position.
        await t.tap(bus);
        await waitFor(t, find.textContaining('~ εκτίμηση · τελευταία θέση '));
        expect(find.textContaining('θέση πριν'), findsNothing);

        net.offline = (_) => false;
        await waitFor(
          t,
          find.text('Συνδέθηκε · ενημέρωση…'),
          timeout: const Duration(seconds: 60),
        );
        await waitGone(
          t,
          find.text('Συνδέθηκε · ενημέρωση…'),
          timeout: const Duration(seconds: 10),
        );
        expect(bar, findsNothing);
        await waitGone(t, find.textContaining('~ εκτίμηση · τελευταία θέση '));
        await openVehicleDetails(t, find.textContaining('θέση πριν'));
      });
    },
  );
}
