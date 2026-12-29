// The stop card shows when the first bus comes as the server's range: «3–7′» near, «~12′» further away or
// while the bus is still at its first stop.
import 'dart:convert';

import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'fixtures.g.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a stop card with a near bus, a far one and one at its start', (
    t,
  ) async {
    final line = jsonDecode(fixtures['lines-040']!) as Map<String, dynamic>;
    final stops = line['stops'] as Map;
    final ids = stops.keys.toList();
    final stop = stops['60810'] as Map;
    // A little inside each minute, so the numbers hold while the test looks.
    Map<String, Object?> bus(
      String id,
      String to,
      int minutes, {
      int? low,
      int? high,
      bool waiting = false,
    }) {
      final now = nowS();
      return {
        'line': id,
        'headsign': 'ΠΕΙΡΑΙΑΣ - $to',
        'variant': 'v$id',
        'vehicle': 'bus-$id',
        'eta_s': minutes * 60 + 15,
        'at': now + minutes * 60 + 15,
        'position_at': now - 100, // a range stays live past 90 s
        'source': 'live',
        'stops_away': 5,
        'distance_m': 1500,
        if (low != null) 'at_low': now + low * 60 + 40,
        if (high != null) 'at_high': now + high * 60 - 10,
        if (waiting) 'waiting': true,
      };
    }

    final net = athens()
      ..on(
        r'trips\.json$',
        (_) => json({
          'v': 'range',
          's': [
            for (final id in ids)
              [stops[id]['name'], stops[id]['lat'], stops[id]['lon'], id],
          ],
          'l': {
            for (final l in ['550', '106', '126'])
              l: {
                'v$l': [ids.indexOf('60810')],
              },
          },
        }),
      )
      ..on(r'/schedule$', (_) => json({'directions': []}))
      ..on(
        r'/v1/stops/60810$',
        (_) => json({
          'stop': {'id': '60810', 'name': stop['name'], 'code': '060810'},
          'lines': ['550', '106', '126'],
          'updated_at': nowS(),
          'warming': false,
          'arrivals': [
            bus('550', 'ΚΗΦΙΣΙΑ', 5, low: 3, high: 7),
            bus('106', 'ΒΟΥΛΑ', 12, low: 9, high: 16),
            bus('126', 'ΓΛΥΦΑΔΑ', 14, waiting: true)..['position_at'] = nowS(),
          ],
        }),
      );
    await startApp(t, net, () async {
      await waitFor(t, find.byType(MapScreen));
      mapSel.value = StopSel(
        StopRef(
          name: stop['name'] as String,
          lat: (stop['lat'] as num).toDouble(),
          lon: (stop['lon'] as num).toDouble(),
          lines: const ['550', '106', '126'],
          stopId: '60810',
        ),
      );
      await waitFor(t, find.byType(StopPanel));
      Finder plate(String line, String text) => find.descendant(
        of: find.ancestor(
          of: find.text(line),
          matching: find.byType(ArrivalRow),
        ),
        matching: find.descendant(
          of: find.byType(BoardPlate),
          matching: find.text(text, findRichText: true),
        ),
      );
      await waitFor(t, plate('550', '3–7′'));
      expect(plate('106', '~12′'), findsOneWidget);
      expect(plate('126', '~14′'), findsOneWidget);
      expect(find.text('στην αφετηρία'), findsOneWidget);
    });
  });
}
