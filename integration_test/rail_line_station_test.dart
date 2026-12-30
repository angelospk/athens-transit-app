import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/station_panel.dart';
import 'package:athens_transit/ui/map_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('the M1 stop row opens the canonical Omonia station', (t) async {
    const station = {
      'name': 'ΟΜΟΝΟΙΑ',
      'lat': 37.98418,
      'lon': 23.72869,
      'lines': ['M1', 'M2'],
    };
    final net = athens()
      ..on(
        r'/metro\.json$',
        (_) => json({
          'lines': [],
          'stations': [station],
        }),
      )
      ..on(
        r'/static/v1/lines\.json$',
        (_) => json({
          'lines': [
            {'id': 'M1', 'name': 'ΓΡΑΜΜΗ 1', 'kind': 'metro'},
          ],
        }),
      )
      ..on(
        r'/static/v1/lines/M1\.json$',
        (_) => json({
          'id': 'M1',
          'variants': {
            'p1': {
              'headsign': 'ΚΗΦΙΣΙΑ',
              'direction': 0,
              'stops': ['a', 'b', 'c'],
              'shape': [
                [37.976, 23.725],
                [37.984, 23.729],
                [38.074, 23.808],
              ],
            },
          },
          'stops': {
            'a': {'name': 'ΜΟΝΑΣΤΗΡΑΚΙ', 'lat': 37.976, 'lon': 23.725},
            'b': {'name': 'Ομόνοια', 'lat': 37.984, 'lon': 23.729},
            'c': {'name': 'ΚΗΦΙΣΙΑ', 'lat': 38.074, 'lon': 23.808},
          },
        }),
      )
      ..on(
        r'/v1/lines/M1$',
        (_) => json({
          'line': 'M1',
          'updated_at': nowS(),
          'next_update_at': nowS() + 30,
          'vehicles': [],
        }),
      )
      ..on(r'/v1/rail/stasy/departures', (_) => json({'departures': []}));
    await startApp(t, net, () async {
      await waitFor(t, find.byType(HomeBar));
      mapSel.value = const LineSel('M1', variants: {'p1'});
      await beat(t);
      final row = find.textContaining('Ομόνοια');
      await waitFor(t, row);
      await t.tap(await inLineCard(t, row));
      await waitFor(t, find.byType(StationPanel));
      final sel = mapSel.value as StationSel;
      expect(sel.at, (37.98418, 23.72869));
      expect(sel.lines, ['M1', 'M2']);
    });
  });
}
