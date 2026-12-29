// #149 parity with web c74acc0: «Στάσεις κοντά» lists one row per GTFS platform, each with only its own
// lines, instead of merging same-name platforms into one row.
import 'package:athens_transit/ui/map_screen.dart' show NearPlaceTile;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

const _lat = 37.98, _lon = 23.73;

Map<String, dynamic> _place(String name, double lat, double lon) => {
  'type': 'Feature',
  'geometry': {
    'type': 'Point',
    'coordinates': [lon, lat],
  },
  'properties': {'name': name, 'city': 'Αθήνα'},
};

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('nearby stops list each same-name platform with its own lines', (
    t,
  ) async {
    final net = athens()
      ..on(
        r'trips\.json$',
        (_) => json({
          'v': 'e2e',
          's': [
            ['ΑΓΟΡΑ', 37.98036, 23.73, '100'], // ~40 m north
            [
              'ΑΓΟΡΑ',
              37.98036,
              23.73045,
              '101',
            ], // ~40 m north-east, same name and side
            ['ΣΥΝΤΑΓΜΑ', 37.9830, 23.7500, '900'],
          ],
          'l': {
            '040': {
              '040-out': [0, 2],
            },
            '550': {
              '550-out': [1, 2],
            },
          },
        }),
      )
      ..on(r'metro\.json$', (_) => json({'stations': <Object>[]}))
      ..on(
        r'geocode\.haroldpoi\.dev/api',
        (_) => json({
          'type': 'FeatureCollection',
          'features': [_place('Πλατεία Δοκιμής', _lat, _lon)],
        }),
      );

    await startApp(t, net, () async {
      final search = find.byType(TextField).first;
      await t.tap(search);
      await t.enterText(search, 'Δοκιμής');
      await t.pump();
      await waitFor(t, find.text('Πλατεία Δοκιμής'));
      await t.tap(find.text('Πλατεία Δοκιμής').first);
      await waitFor(t, find.text('Στάσεις κοντά'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('sheetGrip')));
      await t.pumpAndSettle();
      final rows = find.byType(NearPlaceTile);
      await waitFor(t, rows);
      await beat(t);

      final agores = t
          .widgetList<NearPlaceTile>(rows)
          .where((tile) => tile.place.name == 'ΑΓΟΡΑ')
          .toList();
      expect(agores.map((tile) => tile.place.stopId), ['100', '101']);
      expect(agores.map((tile) => tile.place.lines), [
        ['040'],
        ['550'],
      ]);
      expect(
        find.descendant(of: rows, matching: find.text('040')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: rows, matching: find.text('550')),
        findsOneWidget,
      );
      await idle(t, const Duration(seconds: 1));
    });
  });
}
