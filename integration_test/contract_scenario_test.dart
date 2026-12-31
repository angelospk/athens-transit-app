// A live payload may contain a vehicle from a newer GTFS or an old GPS fix. The
// line must remain usable, omit the unmatchable vehicle, and keep the direction.
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('stale and unmapped RT vehicles do not break a line card', (
    t,
  ) async {
    final net = athens()
      ..on(
        r'transit\.haroldpoi\.dev/v1/lines/040$',
        (_) => json({
          'line': '040',
          'updated_at': nowS() - 180,
          'next_update_at': nowS() - 150,
          'vehicles': [
            {
              'id': 'ghost',
              'lat': 37.97,
              'lon': 23.73,
              'position_at': nowS() - 600,
              'variant': 'missing-gtfs-variant',
              'next_stop_id': 'missing-stop',
              'delay_s': 900,
            },
          ],
        }),
      );

    await startApp(t, net, () async {
      await openLine(t, '040');
      final direction = find.text('Πειραιάς - Σύνταγμα').first;
      await waitFor(t, direction);
      await t.tap(direction);
      await waitFor(t, find.text('→ Σύνταγμα'));
      expect(find.text('όχημα ghost'), findsNothing);
      expect(screenText(), contains('040'));
      expect(net.missing, isEmpty);
    });
  });
}
