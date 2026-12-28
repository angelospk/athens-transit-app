// «Σχετικά» (#141): the app polls /v1/status; when the published GTFS feed is expired, the notice says so
// with the same meaning as the web (old timetable, live vehicles, approximate delays/trips).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('an expired GTFS feed shows the expiry notice on «Σχετικά»', (
    t,
  ) async {
    final net = athens()
      ..on(r'trips\.json$', (_) => json({'v': 'e2e', 's': [], 'l': {}}))
      ..on(r'/metro\.json$', (_) => json({'lines': [], 'stations': []}))
      ..on(r'/v2/municipal$', (_) => json({'routes': [], 'stops': {}}))
      ..on(
        r'municipal-times\.json$',
        (_) => json({'v': 1, 'tables': []}),
      )
      ..on(
        r'api\.github\.com/repos/angelospk/athens-transit-app/releases',
        (_) => json([]),
      )
      ..on(
        r'/v1/status$',
        (_) => json({
          'ok': true,
          'gtfs_version': '2026-11-18',
          'gtfs_expires': '2026-11-30',
        }),
      );

    await startApp(t, net, () async {
      await waitFor(t, find.byTooltip('Μενού'));
      await t.tap(find.byTooltip('Μενού'));
      await idle(t, const Duration(seconds: 1));
      await t.tap(find.text('Σχετικά'));
      await waitFor(t, find.text('Το πρόγραμμα του ΟΑΣΑ έληξε στις 30/11.'));
      await beat(t);
      expect(find.byKey(const ValueKey('gtfsExpiredNotice')), findsOneWidget);
      expect(
        find.textContaining('Οι θέσεις των οχημάτων είναι ζωντανές'),
        findsOneWidget,
      );
      expect(find.text('Το αρχείο στο data.gov.gr'), findsOneWidget);
      expect(net.asked.where((u) => u.endsWith('/v1/status')), isNotEmpty);
      expect(net.missing, isEmpty);
    });
  });
}
