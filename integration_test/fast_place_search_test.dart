// Fast place search: a short name («ΚΠΙΣΝ») finds its place at once from the app's own gazetteer, with Tachyon
// offline, and opens it on the map with «Διαδρομή προς εδώ». Then a slow Tachyon: the local place shows before
// Tachyon answers, stays while it is on its way, and Tachyon's places join it without a second row of it.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a short name finds its place at once; Tachyon joins later without flicker', (t) async {
    final net = athens()
      ..on(r'trips\.json$', (_) => json({
            'v': 'e2e',
            's': [
              ['ΣΤΑΘΜΟΣ ΚΑΛΛΙΘΕΑ', 37.9420, 23.6950, '220101'], // no stop named like the places typed below
            ],
            'l': {
              '550': {'1': [0]},
            },
          }))
      ..on(r'metro\.json$', (_) => json({'stations': []}))
      ..on(r'geocode\.haroldpoi\.dev/api', (_) async {
        await Future<void>.delayed(const Duration(seconds: 2)); // a slow Tachyon
        return json({
          'type': 'FeatureCollection',
          'features': [
            {
              'type': 'Feature',
              'geometry': {'type': 'Point', 'coordinates': [23.7353, 37.9866]},
              'properties': {'name': 'Εξάρχεια', 'city': 'Αθήνα'}, // the gazetteer has it: one row
            },
            {
              'type': 'Feature',
              'geometry': {'type': 'Point', 'coordinates': [23.7339, 37.9870]},
              'properties': {'name': 'Εξαρχείων Βιβλιοπωλείο', 'street': 'Θεμιστοκλέους', 'housenumber': '80', 'city': 'Αθήνα'},
            },
          ],
        });
      });
    net.offline = (u) => u.host == 'geocode.haroldpoi.dev';

    await startApp(t, net, () async {
      await beat(t);
      final search = find.byType(TextField).first;
      await waitFor(t, search);
      await t.tap(search);
      await t.enterText(search, 'ΚΠΙΣΝ');

      // Offline Tachyon: the gazetteer finds the Stavros Niarchos centre by its short name, in well under a second.
      final niarchos = find.textContaining('Σταύρος Νιάρχος');
      await waitFor(t, niarchos, timeout: const Duration(seconds: 1));
      expect(find.byIcon(Icons.directions), findsWidgets);
      expect(find.byIcon(Icons.north_west), findsWidgets);
      await t.tap(niarchos.first);

      await waitFor(t, find.byKey(const ValueKey('placePlanTo')));
      expect(find.text('Διαδρομή προς εδώ'), findsOneWidget);
      await idle(t, const Duration(seconds: 1));

      // Back to an empty search; Tachyon is back on line, but slow.
      await t.tap(find.byTooltip('Καθαρισμός').first);
      await waitGone(t, find.byKey(const ValueKey('placePlanTo')));
      net.offline = (_) => false;
      await t.tap(find.byType(TextField).first);
      await t.enterText(find.byType(TextField).first, 'Εξαρ');

      // The local place first, completed in bold (Εξαρ + χεια), before Tachyon answers.
      final exarcheia = find.text('Εξάρχεια', findRichText: true);
      await waitFor(t, exarcheia, timeout: const Duration(seconds: 1));
      expect(find.textContaining('Βιβλιοπωλείο'), findsNothing);

      // While Tachyon is on its way and after it answers, the row never goes away, and never doubles.
      final end = DateTime.now().add(const Duration(seconds: 6));
      var joined = false;
      while (DateTime.now().isBefore(end) && !joined) {
        await t.pump(const Duration(milliseconds: 100));
        expect(exarcheia, findsOneWidget, reason: 'the local row stays while Tachyon is on its way: ${screenText()}');
        joined = find.textContaining('Βιβλιοπωλείο').evaluate().isNotEmpty;
      }
      expect(joined, isTrue, reason: 'Tachyon\'s place joined the list: ${screenText()}');
      expect(exarcheia, findsOneWidget);
      await beat(t);

      // Tap-to-complete: the arrow puts the place's name in the field.
      await t.tap(find.byIcon(Icons.north_west).first);
      await t.pump();
      expect(t.widget<TextField>(find.byType(TextField).first).controller!.text, 'Εξάρχεια');
      await idle(t, const Duration(seconds: 3));
    });
  });
}
