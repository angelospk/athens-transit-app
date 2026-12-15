// A busy stop's line picker scrolls while Save remains reachable.
import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'harness.dart';

const _lines = ['01N', '01X', '02K', '10', '14A', '17', '1N', '24', '27', '28', '29', '29A', '31', '32', '32A', '34', '34A', '37', '38', '45', '45A', '45B', '52B', '58', '83', '83A', '83B', '83T', '83X'];

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Aristotelous saves after scrolling its 29 lines', (t) async {
    final net = FakeNet()
      ..on(r'trips-thessaloniki\.json$', (_) => json({
        'v': 'aristotelous-feedback',
        's': [['ΠΛΑΤΕΙΑ ΑΡΙΣΤΟΤΕΛΟΥΣ', 40.63624, 22.9432, '1043']],
        'l': {for (final l in _lines) l: {'a': [0]}},
      }));
    await startApp(t, net, () async {
      await waitFor(t, find.byType(HomeBar));
      final d = Deps.of(t.element(find.byType(MapScreen)));
      mapSel.value = const StopSel(StopRef(name: 'ΠΛΑΤΕΙΑ ΑΡΙΣΤΟΤΕΛΟΥΣ', lat: 40.63624, lon: 22.9432, lines: _lines));
      await waitFor(t, find.byType(StopPanel));
      await t.tap(find.descendant(of: find.byType(StopPanel), matching: find.byIcon(Icons.star_outline)));
      final save = find.widgetWithText(FilledButton, 'Αποθήκευση');
      await waitFor(t, save);
      expect(save.hitTestable(), findsOneWidget);
      final chips = find.ancestor(of: find.byType(FilterChip).first, matching: find.byType(SingleChildScrollView));
      await t.drag(chips, const Offset(0, -600));
      await idle(t, const Duration(seconds: 1));
      await t.ensureVisible(find.widgetWithText(FilterChip, '83X'));
      await t.tap(find.widgetWithText(FilterChip, '83X'));
      expect(save.hitTestable(), findsOneWidget);
      await beat(t);
      await t.tap(save);
      await idle(t, const Duration(seconds: 1));
      expect(d.store.favs.single.lines, ['83X']);
      expect(d.store.favs.single.name, 'ΠΛΑΤΕΙΑ ΑΡΙΣΤΟΤΕΛΟΥΣ');
      expect(t.takeException(), isNull);
    }, city: City.thessaloniki);
  });
}
