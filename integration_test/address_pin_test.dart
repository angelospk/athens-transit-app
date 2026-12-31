// An unconfirmed street number opens preview-only, and only a map pin the user moves and confirms
// becomes the destination (app#90).
import 'package:athens_transit/ui/map_sel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'manual map pin confirms an unconfirmed number and routes with the requested address',
    (t) async {
      final requests = <(String, String?, String?)>[];
      final net = athens()
        ..on(r'trips\.json$', (_) => json({'v': 'e2e', 's': [], 'l': {}}))
        ..on(r'metro\.json$', (_) => json({'stations': []}))
        ..on(r'/v2/municipal$', (_) => json({'routes': [], 'stops': {}}))
        ..on(r'geocode\.haroldpoi\.dev/api', (r) {
          final q = r.url.queryParameters['q']!;
          final layer = r.url.queryParameters['layer'];
          requests.add((q, layer, r.url.queryParameters['hint']));
          if (layer == 'address')
            return json({'type': 'FeatureCollection', 'features': []});
          return json({
            'type': 'FeatureCollection',
            'features': [
              {
                'type': 'Feature',
                'geometry': {
                  'type': 'Point',
                  'coordinates': [23.72989, 37.98367],
                },
                'properties': {
                  'name': 'Πανεπιστημίου',
                  'osm_key': 'highway',
                  'type': 'street',
                  'city': 'Αθήνα',
                },
              },
            ],
          });
        });

      await startApp(t, net, () async {
        await beat(t);
        final search = find.byType(TextField).first;
        await waitFor(t, search);
        await t.tap(search);
        await t.enterText(search, 'Πανεπιστημίου 30');
        await t.pump();

        // The address layer misses once; the street fallback keeps the number preview-only.
        final warning = find.textContaining('Δεν επιβεβαιώθηκε ο αριθμός 30');
        await waitFor(t, warning);
        final result = find.ancestor(
          of: warning,
          matching: find.byType(ListTile),
        );
        expect(result, findsOneWidget);
        expect(
          find.descendant(of: result, matching: find.byIcon(Icons.directions)),
          findsNothing,
        );
        expect(requests, [
          ('Πανεπιστημίου 30', 'address', '1'),
          ('Πανεπιστημίου', null, null),
        ]);

        await t.tap(result);
        await waitFor(t, find.byKey(const ValueKey('placePickPin')));
        expect(
          find.textContaining('Δεν επιβεβαιώθηκε ο αριθμός 30'),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('placePlanTo')), findsNothing);
        expect(find.byKey(const ValueKey('placeSave')), findsNothing);
        await beat(t);

        // Start the pin at the result; the map closes in above the card and a tap moves the pin.
        await t.tap(find.byKey(const ValueKey('placePickPin')));
        await waitFor(t, find.byKey(const ValueKey('placePinHint')));
        expect(addressPin.value, isNotNull);
        final draft = addressPin.value!.place;
        expect(addressPin.value!.at, (37.98367, 23.72989));
        expect(find.byKey(const ValueKey('placePlanTo')), findsNothing);
        // A map tap moves the pin (widget tests cannot inject native map touches, so set the same state here).
        const moved = (37.98412, 23.73034);
        addressPin.value = (place: draft, at: moved);
        await t.pump();
        expect(addressPin.value!.at, moved);
        await beat(t);

        // Confirming uses the chosen point with the requested address and unlocks routing.
        await t.tap(find.byKey(const ValueKey('placeConfirmPin')));
        await waitFor(t, find.byKey(const ValueKey('placePlanTo')));
        expect(addressPin.value, isNull);
        expect(find.text('Δεν επιβεβαιώθηκε ο αριθμός 30'), findsNothing);
        expect(find.text('Πανεπιστημίου 30'), findsOneWidget);
        expect(find.textContaining('Επιλεγμένο σημείο'), findsOneWidget);
        final sel = mapSel.value as PlaceSel;
        expect(sel.name, 'Πανεπιστημίου 30');
        expect(sel.at, moved);
        expect(sel.needsPin, isFalse);
        await beat(t);

        await t.tap(find.byKey(const ValueKey('placePlanTo')));
        await waitFor(t, find.text('Διαδρομή'));
        await waitFor(t, find.text('Πανεπιστημίου 30'));
        expect(net.missing, isEmpty);
      });
    },
  );
}
