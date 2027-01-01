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
    var servedGhost = false;
    final net = athens()
      ..on(r'trips\.json$', (_) => json({'v': 'e2e', 's': [], 'l': {}}))
      ..on(r'metro\.json$', (_) => json({'stations': []}))
      ..on(r'/v2/municipal$', (_) => json({'routes': [], 'stops': {}}))
      ..on(
        r'geocode\.haroldpoi\.dev/api\?q=040&',
        (_) => json({'features': []}),
      )
      ..on(r'/v2/lines/oasa%3A040/vehicles$', (_) => json({'vehicles': []}))
      ..on(r'/stats/v1/index\.json$', (_) => json({'version': 1, 'days': []}))
      ..on(
        r'/stats/v1/(reliability|days/\d{4}-\d{2}-\d{2})\.json$',
        (_) => json({}, 404),
      )
      ..on(r'transit\.haroldpoi\.dev/v1/lines/040$', (_) {
        servedGhost = true;
        return json({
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
        });
      });

    await startApp(t, net, () async {
      await openLine(t, '040');
      final direction = find.text('Πειραιάς - Σύνταγμα').first;
      await waitFor(t, direction);
      await t.tap(direction);
      await waitFor(t, find.text('→ Σύνταγμα'));
      await waitFor(t, find.text('Στάσεις και λεωφορεία τώρα'));
      expect(servedGhost, isTrue);
      expect(find.text('όχημα ghost'), findsNothing);
      expect(screenText(), contains('040'));
      expect(net.missing, isEmpty);
    });
  });
}
