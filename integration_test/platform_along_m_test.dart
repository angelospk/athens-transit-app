// Two same-name platforms on an out-and-back route: along_m keeps a bus that has passed the return
// platform off its live rows, even when its GPS fix is nearer the outbound pass.
import 'dart:math' show cos, log, pi, tan;

import 'package:athens_transit/ui/map_screen.dart' show HomeBar;
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

const _lat0 = 38.0, _lon0 = 23.70, _mSouth = 10.0;
const _mPerDeg = 6371008.8 * pi / 180;
final _mPerLat = _mPerDeg;
final _mPerLon = _mPerDeg * cos(_lat0 * pi / 180);
double _lonAt(double m) => _lon0 + m / _mPerLon;
final _latReturn = _lat0 - _mSouth / _mPerLat;

// A fix 8 m toward the outbound leg from the return pass at [x] metres from the start.
List<double> _returnFix(double x) => [_latReturn + 8.0 / _mPerLat, _lonAt(x)];

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('along_m keeps a passed bus off the return platform card', (t) async {
    final p1At = [_lat0, _lonAt(90)]; // outbound platform
    final p2At = [_latReturn, _lonAt(100)]; // return platform, same name ~15 m away
    final shape = [
      [_lat0, _lonAt(0)],
      [_lat0, _lonAt(400)],
      [_latReturn, _lonAt(400)],
      [_latReturn, _lonAt(0)],
    ];
    Map<String, dynamic> stop(String id, String name, List<double> at) =>
        {'name': name, 'lat': at[0], 'lon': at[1]};
    final staticLine = {
      'id': '040',
      'variants': {
        'v': {
          'headsign': 'ΔΟΚΙΜΗ - ΤΕΛΟΣ',
          'direction': 0,
          'shape': shape,
          'stops': ['p1', 'pMid', 'pTurn', 'p2', 'pEnd'],
        },
      },
      'stops': {
        'p1': stop('p1', 'ΔΟΚΙΜΗ ΣΤΑΣΗ', p1At),
        'pMid': stop('pMid', 'ΜΕΣΗ', [_lat0, _lonAt(300)]),
        'pTurn': stop('pTurn', 'ΣΤΡΟΦΗ', [_lat0, _lonAt(390)]),
        'p2': stop('p2', 'ΔΟΚΙΜΗ ΣΤΑΣΗ', p2At),
        'pEnd': stop('pEnd', 'ΤΕΛΟΣ', [_latReturn, _lonAt(20)]),
      },
    };
    final pastFix = _returnFix(40), beforeFix = _returnFix(160);
    final tileX = ((p2At[1] + 180) / 360 * (1 << 13)).floor();
    final latR = p2At[0] * pi / 180;
    final tileY = ((1 - log(tan(latR) + 1 / cos(latR)) / pi) / 2 * (1 << 13)).floor();
    final net = athens()
      ..on(r'trips\.json$', (_) => json({
            'v': 'platform-along',
            's': [
              ['ΔΟΚΙΜΗ ΣΤΑΣΗ', p1At[0], p1At[1], 'p1'],
              ['ΜΕΣΗ', _lat0, _lonAt(300), 'pMid'],
              ['ΣΤΡΟΦΗ', _lat0, _lonAt(390), 'pTurn'],
              ['ΔΟΚΙΜΗ ΣΤΑΣΗ', p2At[0], p2At[1], 'p2'],
              ['ΤΕΛΟΣ', _latReturn, _lonAt(20), 'pEnd'],
            ],
            'l': {
              '040': {
                'v': [0, 1, 2, 3, 4],
              },
            },
          }))
      ..on(r'/static/v1/lines/040\.json$', (_) => json(staticLine))
      ..on(r'/v1/vehicles/tiles/13/\d+/\d+$', (r) {
        final now = nowS();
        final parts = r.url.pathSegments;
        final x = int.parse(parts[parts.length - 2]), y = int.parse(parts.last);
        return json({
          'updated_at': now,
          'next_update_at': now + 30,
          'vehicles': x == tileX && y == tileY
              ? [
                  // Past p2 on the return pass (s = 770 vs p2 s = 710), no next_stop_id.
                  {'id': 'past', 'line': '040', 'lat': pastFix[0], 'lon': pastFix[1], 'bearing': 270, 'position_at': now - 10, 'variant': 'v', 'along_m': 770},
                  // Before p2 on the return pass (s = 650).
                  {'id': 'before', 'line': '040', 'lat': beforeFix[0], 'lon': beforeFix[1], 'bearing': 270, 'position_at': now - 10, 'variant': 'v', 'along_m': 650},
                ]
              : <Object>[],
        });
      })
      ..on(r'/v2/stops/', (_) => json({'stop': {'code': '000002'}}))
      ..on(r'/schedule$', (_) => json({'directions': []}));

    await startApp(t, net, () async {
      await waitFor(t, find.byType(HomeBar));
      Future<List<String>> rowsAt(String stopId, List<double> at) async {
        mapSel.value = StopSel(StopRef(name: 'ΔΟΚΙΜΗ ΣΤΑΣΗ', lat: at[0], lon: at[1], lines: const ['040'], stopId: stopId));
        await waitFor(t, find.byType(StopPanel));
        await idle(t, const Duration(seconds: 3));
        return [
          for (final w in t.widgetList<ArrivalRow>(
              find.descendant(of: find.byType(StopPanel), matching: find.byType(ArrivalRow))))
            ...[w.first.vehicleId, ...w.then.map((a) => a.vehicleId)],
        ];
      }

      expect(await rowsAt('p2', p2At), ['before']);
      expect(await rowsAt('p1', p1At), isEmpty);
      await beat(t);
    });
  });
}
