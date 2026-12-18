// The trip planner refuses an unconfirmed numbered address and sends the user to the map pin (app#90).
import 'package:athens_transit/ui/map_sel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the planner picker refuses an unconfirmed number and says to choose a map point', (t) async {
    final net = athens()
      ..on(r'trips\.json$', (_) => json({'v': 'e2e', 's': [], 'l': {}}))
      ..on(r'metro\.json$', (_) => json({'stations': []}))
      ..on(r'/v2/municipal$', (_) => json({'routes': [], 'stops': {}}))
      ..on(r'geocode\.haroldpoi\.dev/api', (r) {
        final layer = r.url.queryParameters['layer'];
        if (layer == 'address') return json({'type': 'FeatureCollection', 'features': []});
        return json({
          'type': 'FeatureCollection',
          'features': [
            {
              'type': 'Feature',
              'geometry': {'type': 'Point', 'coordinates': [23.72989, 37.98367]},
              'properties': {'name': 'Πανεπιστημίου', 'osm_key': 'highway', 'type': 'street', 'city': 'Αθήνα'},
            },
          ],
        });
      });

    await startApp(t, net, () async {
      await beat(t);
      showPlanner();
      await waitFor(t, find.text('Προς').hitTestable());
      await t.tap(find.text('Προς'));
      final search = find.byWidgetPredicate(
        (widget) => widget is TextField && widget.decoration?.hintText?.startsWith('Προς:') == true,
      );
      await waitFor(t, search.hitTestable());
      await t.enterText(search, 'Πανεπιστημίου 30');
      await t.pump();

      final row = find.ancestor(of: find.byIcon(Icons.place_outlined), matching: find.byType(ListTile));
      await waitFor(t, row.hitTestable());
      await t.tap(row);
      await waitFor(t, find.byKey(const ValueKey('plannerPickerError')));
      expect(
        find.text('Δεν επιβεβαιώθηκε ο αριθμός 30. Άνοιξε την αναζήτηση και επίλεξε σημείο στον χάρτη.'),
        findsOneWidget,
      );
      expect(find.byType(AlertDialog), findsNothing);
      expect(t.widget<TextField>(search).controller!.text, 'Πανεπιστημίου 30');
      expect(net.missing, isEmpty);
    });
  });
}
