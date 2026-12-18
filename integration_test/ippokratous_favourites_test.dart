// Same-name physical platforms keep their own lines and favourite state.
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/search.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Ippokratous search and map platforms save independently', (
    t,
  ) async {
    const name = 'ΙΠΠΟΚΡΑΤΟΥΣ';
    const indexVersion = 'ippokratous-feedback';
    final net = athens()
      ..on(r'geocode\.haroldpoi\.dev/api', (_) => json({'features': []}))
      ..on(
        r'trips\.json$',
        (_) => json({
          'v': indexVersion,
          's': [
            [name, 37.98832, 23.74753, '10179'],
            [name, 37.98932, 23.74744, '60617'],
            [name, 37.98885, 23.74825, '60071'],
          ],
          'l': {
            '025': {
              'a': [0],
            },
            'Α7': {
              'a': [1],
              'b': [2],
            },
            '230': {
              'a': [2],
            },
          },
        }),
      );
    await startApp(t, net, () async {
      await waitFor(t, find.byType(HomeBar));
      final d = Deps.of(t.element(find.byType(MapScreen)));
      // The stop index reaches SearchField after MapLibre finishes setting up.
      final indexedSearch = find.byWidgetPredicate(
        (w) => w is SearchField && w.ix?.v == indexVersion,
        description: 'SearchField with the Ippokratous stop index',
      );
      await waitFor(t, indexedSearch, timeout: const Duration(seconds: 60));
      final search = find.descendant(
        of: indexedSearch,
        matching: find.byType(TextField),
      );
      await waitFor(t, search.hitTestable());
      await t.tap(search);
      await t.enterText(search, 'Ιπποκράτους');
      final row = find.ancestor(
        of: find.descendant(of: indexedSearch, matching: find.text('025')),
        matching: find.widgetWithText(ListTile, titleCase(name)),
      );
      await waitFor(t, row);
      await t.ensureVisible(row);
      await waitFor(t, row.hitTestable());
      await t.tap(row);
      final panel = find.byType(StopPanel);
      await waitFor(t, panel);
      expect((mapSel.value as StopSel).stop.lines, ['025']);
      final unsaved = find.descendant(
        of: panel,
        matching: find.byIcon(Icons.star_outline),
      );
      final saved = find.descendant(
        of: panel,
        matching: find.byIcon(Icons.star),
      );
      final save = find.widgetWithText(FilledButton, 'Αποθήκευση');
      await waitFor(t, unsaved.hitTestable());
      await t.tap(unsaved);
      await waitFor(t, save.hitTestable());
      await t.tap(save);
      await waitFor(t, saved.hitTestable());
      expect(d.store.favs, hasLength(1));

      mapSel.value = const StopSel(
        StopRef(name: name, lat: 37.98932, lon: 23.74744, lines: ['Α7']),
      );
      await waitFor(t, unsaved.hitTestable());
      expect(saved, findsNothing);
      await t.tap(unsaved);
      await waitFor(t, save.hitTestable());
      await t.tap(save);
      await waitFor(t, saved.hitTestable());
      expect(d.store.favs, hasLength(2));
      final restored = AppStore(d.store.prefs);
      expect(restored.favs, hasLength(2));
      expect(restored.isFav(name, 37.98885, 23.74825), isFalse);

      // Two platforms at the same rounded point render together in «Αγαπημένα».
      const overlap = [
        FavStop(
          name: name,
          lat: 37.98832,
          lon: 23.74753,
          lines: ['230'],
          stopId: '60071',
        ),
        FavStop(
          name: name,
          lat: 37.98832,
          lon: 23.74753,
          lines: ['Α7'],
          stopId: '60617',
        ),
      ];
      for (final fav in overlap) {
        d.store.addFav(fav);
      }
      expect(
        AppStore(d.store.prefs).favs.map((fav) => fav.key),
        unorderedEquals([...restored.favs, ...overlap].map((fav) => fav.key)),
      );

      mapSel.value = null;
      final favourites = find.byKey(const ValueKey('homeTab|Αγαπημένα'));
      await waitFor(t, favourites.hitTestable());
      await t.tap(favourites);
      final list = find.descendant(
        of: find.byKey(const ValueKey('sheet')),
        matching: find.byType(Scrollable),
      );
      await waitFor(t, list.hitTestable());
      for (final fav in overlap) {
        final card = find.descendant(
          of: list,
          matching: find.byKey(ValueKey('fav|${fav.key}')),
        );
        final visible = card.hitTestable();
        await t.scrollUntilVisible(
          visible,
          120,
          scrollable: list,
          continuous: true,
        );
        await waitFor(t, visible);
        expect(card, findsOneWidget);
      }
      expect(t.takeException(), isNull);
      await beat(t);
    });
  });
}
