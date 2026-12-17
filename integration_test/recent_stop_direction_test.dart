// Both poles serve 040: only the current direction distinguishes the two recent rows.
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/search.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('recent picks point to opposite sides of the street', (t) async {
    final net = athens()
      ..on(r'trips\.json$', (_) => json({
            'v': 'recent-poles',
            's': [
              ['ΔΟΚΙΜΑΣΤΙΚΗ ΣΤΑΣΗ', 37.98, 23.73, 'west'],
              ['ΔΟΚΙΜΑΣΤΙΚΗ ΣΤΑΣΗ', 37.98, 23.7307, 'east'],
            ],
            'l': {
              '040': {'1': [0, 1]},
            },
            'd': {
              'n': ['ΜΟΥΣΕΙΟ', 'ΚΕΝΤΡΟ'],
              's': [[null, 0], [null, 1]],
            },
          }))
      ..on(r'metro\.json$', (_) => json({'stations': []}))
      ..on(r'geocode\.haroldpoi\.dev/api', (_) => json({'features': []}));

    await startApp(t, net, () async {
      final field = find.byType(SearchField);
      final input = find.descendant(of: field, matching: find.byType(TextField));
      Finder way(String label) => find.descendant(of: field, matching: find.text(label));
      await waitFor(t, input);
      for (final label in ['προς ΜΟΥΣΕΙΟ', 'προς ΚΕΝΤΡΟ']) {
        await t.tap(input);
        await t.enterText(input, 'δοκιμαστικη στ');
        await waitFor(t, way(label));
        await t.tap(way(label));
        await t.pump();
        expect(mapSel.value, isA<StopSel>());
        expect((mapSel.value as StopSel).stop.stopId, label == 'προς ΜΟΥΣΕΙΟ' ? 'west' : 'east');
        await t.tap(find.byTooltip('Καθαρισμός').first);
        await t.pump();
      }
      await t.tap(input);
      await waitFor(t, find.text('Πρόσφατα'));
      expect(way('προς ΚΕΝΤΡΟ'), findsOneWidget);
      expect(way('προς ΜΟΥΣΕΙΟ'), findsOneWidget);
      await t.tap(way('προς ΜΟΥΣΕΙΟ'));
      await t.pump();
      expect((mapSel.value as StopSel).stop.lon, 23.73);
      expect((mapSel.value as StopSel).stop.stopId, 'west');
    });
  });
}
