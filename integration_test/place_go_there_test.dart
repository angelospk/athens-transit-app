// Place search on the map: searching a place centres/loads the map there with nearby stops and a default
// «Διαδρομή προς εδώ» CTA that opens the trip planner with that place as the destination.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('searching a place opens it on the map with «Διαδρομή προς εδώ»', (t) async {
    final net = athens()
      ..on(r'trips\.json$', (_) => json({
            'v': 'e2e',
            's': [
              ['ΚΟΛΩΝΑΚΙ', 37.9776, 23.7418, '060101'],
              ['ΠΛ. ΚΟΛΩΝΑΚΙΟΥ', 37.9769, 23.7409, '060102'],
            ],
            'l': {
              '060': {'1': [0, 1]},
              '025': {'1': [0, 1]},
            },
          }))
      ..on(r'metro\.json$', (_) => json({'stations': []}))
      ..on(r'photon\.komoot\.io/api', (_) => json({
            'type': 'FeatureCollection',
            'features': [
              {
                'type': 'Feature',
                'geometry': {'type': 'Point', 'coordinates': [23.7414, 37.9773]},
                'properties': {'name': 'Πλατεία Κολωνακίου', 'city': 'Αθήνα'},
              },
            ],
          }));

    await startApp(t, net, () async {
      await beat(t);
      final search = find.byType(TextField).first;
      await waitFor(t, search);
      await t.tap(search);
      await t.enterText(search, 'Κολωνάκι');
      await t.pump();

      // Wait for Photon results (400 ms debounce) and tap the place.
      await waitFor(t, find.text('Πλατεία Κολωνακίου'));
      expect(find.byIcon(Icons.directions), findsWidgets);
      await t.tap(find.text('Πλατεία Κολωνακίου').first);

      // The map moves/loads at the place and shows the place sheet with «Διαδρομή προς εδώ» and nearby stops.
      await waitFor(t, find.byKey(const ValueKey('placePlanTo')));
      expect(find.text('Διαδρομή προς εδώ'), findsOneWidget);
      expect(find.text('Από εδώ'), findsOneWidget);
      expect(find.text('Στάσεις κοντά'), findsOneWidget);
      await waitFor(t, find.text('Κολωνάκι'));
      await idle(t, const Duration(seconds: 1));

      // Tapping the default CTA opens the planner with Πλατεία Κολωνακίου as destination.
      await t.tap(find.byKey(const ValueKey('placePlanTo')));
      await waitFor(t, find.text('Διαδρομή'));
      await waitFor(t, find.text('Πλατεία Κολωνακίου'));
    });
  });
}
