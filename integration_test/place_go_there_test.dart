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
      ..on(r'geocode\.haroldpoi\.dev/api', (_) => json({
            'type': 'FeatureCollection',
            'features': [
              {
                'type': 'Feature',
                'geometry': {'type': 'Point', 'coordinates': [23.74035, 37.97787]},
                'properties': {'type': 'house', 'osm_key': 'place', 'street': 'Σκουφά', 'housenumber': '10', 'locality': 'Κολωνάκι'},
              },
            ],
          }));

    await startApp(t, net, () async {
      await beat(t);
      final search = find.byType(TextField).first;
      await waitFor(t, search);
      await t.tap(search);
      await t.enterText(search, 'Σκουφα 10');
      await t.pump();

      // Select the accented address returned for an unaccented query.
      await waitFor(t, find.text('Σκουφά 10'));
      expect(find.byIcon(Icons.directions), findsWidgets);
      await t.tap(find.text('Σκουφά 10').first);

      // The map moves/loads at the place and shows the place sheet with «Διαδρομή προς εδώ» and nearby stops.
      await waitFor(t, find.byKey(const ValueKey('placePlanTo')));
      expect(find.text('Διαδρομή προς εδώ'), findsOneWidget);
      expect(find.text('Από εδώ'), findsOneWidget);
      expect(find.text('Στάσεις κοντά'), findsOneWidget);
      await waitFor(t, find.text('Κολωνάκι'));
      await idle(t, const Duration(seconds: 1));

      // Tapping the default CTA opens the planner with Σκουφά 10 as destination.
      await t.tap(find.byKey(const ValueKey('placePlanTo')));
      await waitFor(t, find.text('Διαδρομή'));
      await waitFor(t, find.text('Σκουφά 10'));
    });
  });
}
