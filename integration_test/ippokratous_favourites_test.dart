// Same-name physical platforms keep their own lines and favourite state.
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/map_draggable_sheet.dart';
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
      // The stop index reaches SearchField after MapLibre finishes setting up.
      final indexedSearch = find.byWidgetPredicate(
        (w) => w is SearchField && w.ix?.v == indexVersion,
        description: 'SearchField with the Ippokratous stop index',
      );
      await waitFor(t, indexedSearch, timeout: const Duration(seconds: 60));
      final d = Deps.of(t.element(find.byType(MapScreen)));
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
      final grip = find.byKey(const ValueKey('sheetGrip'));
      await waitGone(t, grip);
      final favourites = find
          .byKey(const ValueKey('homeTab|Αγαπημένα'))
          .hitTestable();
      await waitFor(t, favourites);
      await t.tap(favourites);

      await waitFor(
        t,
        find.byKey(const ValueKey('homeCollapseBtn')).hitTestable(),
      );
      final sheet = t.state<MapDraggableSheetState>(
        find.byType(MapDraggableSheet),
      );
      await waitUntil(
        t,
        () => sheet.size == sheet.widget.restExtent,
        'the favourites sheet to finish opening',
      );
      // At full height, upward drags scroll the list instead of resizing it.
      sheet.moveTo(
        sheet.widget.maxExtent,
        duration: Duration.zero,
        curve: Curves.linear,
      );
      final list = find.descendant(
        of: find.byKey(const ValueKey('sheet')),
        matching: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          description: 'vertical favourites scrollable',
        ),
      );
      await waitFor(t, list);
      final position = t.state<ScrollableState>(list).position;
      for (final fav in overlap) {
        // Check each card from the top without depending on its sort order.
        position.jumpTo(position.minScrollExtent);
        await t.pump();
        final card = find.descendant(
          of: list,
          matching: find.byKey(ValueKey('fav|${fav.key}')),
        );
        await t.scrollUntilVisible(card, 120, scrollable: list);
        await waitFor(t, card.hitTestable());
        expect(card, findsOneWidget);
      }
      expect(t.takeException(), isNull);
      await beat(t);
    });
  });
}
