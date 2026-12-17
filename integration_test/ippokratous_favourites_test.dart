// Same-name physical platforms keep their own lines and favourite state.
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Ippokratous search and map platforms save independently', (t) async {
    final net = athens()
      ..on(r'trips\.json$', (_) => json({
        'v': 'ippokratous-feedback',
        's': [
          ['ΙΠΠΟΚΡΑΤΟΥΣ', 37.98832, 23.74753, '10179'],
          ['ΙΠΠΟΚΡΑΤΟΥΣ', 37.98932, 23.74744, '60617'],
          ['ΙΠΠΟΚΡΑΤΟΥΣ', 37.98885, 23.74825, '60071'],
        ],
        'l': {
          '025': {'a': [0]},
          'Α7': {'a': [1], 'b': [2]},
          '230': {'a': [2]},
        },
      }));
    await startApp(t, net, () async {
      await waitFor(t, find.byType(HomeBar));
      final d = Deps.of(t.element(find.byType(MapScreen)));
      final search = find.byType(TextField).first;
      await t.tap(search);
      await t.enterText(search, 'Ιπποκράτους');
      final row = find.ancestor(of: find.text('025'), matching: find.byWidgetPredicate(
        (w) => w is ListTile && w.title is Text && (w.title as Text).data == 'Ιπποκράτους',
      ));
      await waitFor(t, row);
      await t.tap(row);
      await waitFor(t, find.byType(StopPanel));
      expect((mapSel.value as StopSel).stop.lines, ['025']);
      await t.tap(find.byIcon(Icons.star_outline).last);
      await waitFor(t, find.widgetWithText(FilledButton, 'Αποθήκευση'));
      await t.tap(find.widgetWithText(FilledButton, 'Αποθήκευση'));
      await waitFor(t, find.byIcon(Icons.star));
      expect(d.store.favs, hasLength(1));

      mapSel.value = const StopSel(StopRef(name: 'ΙΠΠΟΚΡΑΤΟΥΣ', lat: 37.98932, lon: 23.74744, lines: ['Α7']));
      await idle(t, const Duration(seconds: 1));
      expect(find.descendant(of: find.byType(StopPanel), matching: find.byIcon(Icons.star)), findsNothing);
      await t.tap(find.descendant(of: find.byType(StopPanel), matching: find.byIcon(Icons.star_outline)));
      await waitFor(t, find.widgetWithText(FilledButton, 'Αποθήκευση'));
      await t.tap(find.widgetWithText(FilledButton, 'Αποθήκευση'));
      await idle(t, const Duration(seconds: 1));
      expect(d.store.favs, hasLength(2));
      final restored = AppStore(d.store.prefs);
      expect(restored.favs, hasLength(2));
      expect(restored.isFav('ΙΠΠΟΚΡΑΤΟΥΣ', 37.98885, 23.74825), isFalse);

      // Two platforms at the same rounded point render together in «Αγαπημένα».
      d.store.addFav(const FavStop(name: 'ΙΠΠΟΚΡΑΤΟΥΣ', lat: 37.98832, lon: 23.74753, lines: ['230'], stopId: '60071'));
      d.store.addFav(const FavStop(name: 'ΙΠΠΟΚΡΑΤΟΥΣ', lat: 37.98832, lon: 23.74753, lines: ['Α7'], stopId: '60617'));
      mapSel.value = null;
      await idle(t, const Duration(seconds: 1));
      await t.tap(find.byKey(const ValueKey('homeTab|Αγαπημένα')));
      await idle(t, const Duration(seconds: 1));
      expect(t.takeException(), isNull);
      await beat(t);
    });
  });
}
