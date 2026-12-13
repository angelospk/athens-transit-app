// Campaign capture only. Synthetic, time-relative traffic; never production data.
import 'dart:convert';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'backends.dart';
import 'campaign_capture.dart';
import 'fixtures.g.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('campaign: a stop and favourite with active arrivals', (t) async {
    final st = jsonDecode(fixtures['lines-040']!) as Map<String, dynamic>;
    final stops = st['stops'] as Map;
    final ids = stops.keys.toList();
    final stop = stops['60810'] as Map;
    final name = stop['name'] as String;
    final lat = (stop['lat'] as num).toDouble();
    final lon = (stop['lon'] as num).toDouble();
    final net = athens()
      ..on(r'trips\.json$', (_) => json({
        'v': 'campaign',
        's': [for (final id in ids) [stops[id]['name'], stops[id]['lat'], stops[id]['lon'], id]],
        'l': {'040': {for (final v in (st['variants'] as Map).entries) v.key: [for (final id in v.value['stops'] as List) ids.indexOf(id)]}},
      }))
      ..on(r'/v2/stops/', (_) => json({'stop': {'code': '060810'}}))
      ..on(r'/schedule$', (_) => json({'directions': []}));
    for (final line in ['550', '106', '126']) {
      final extra = jsonDecode(fixtures['campaign-$line']!) as Map<String, dynamic>;
      net.on('/static/v1/lines/$line\\.json' r'$', (_) => json(extra));
      final variant = (extra['variants'] as Map).entries.firstWhere(
        (e) => (e.value['stops'] as List).indexOf('60810') > 0);
      final route = variant.value['stops'] as List;
      final i = route.indexOf('60810');
      final previous = (extra['stops'] as Map)[route[i - 1]] as Map;
      final target = (extra['stops'] as Map)['60810'] as Map;
      final pLat = (previous['lat'] as num).toDouble();
      final pLon = (previous['lon'] as num).toDouble();
      net.on('/v1/lines/$line' r'$', (_) => json({
        'line': line, 'updated_at': nowS(), 'next_update_at': nowS() + 30,
        'vehicles': [{
          'id': 'demo-$line', 'line': line, 'variant': variant.key,
          'lat': pLat, 'lon': pLon, 'bearing': 0, 'position_at': nowS() - 10,
          'next_stop_id': '60810', 'speed': 3.0, 'delay_s': 90,
          'path': [[pLat, pLon], [target['lat'], target['lon']]],
          'path_stops': [0], 'path_speeds': [3.0],
        }],
      }));
    }
    await startApp(t, net, () async {
      await waitFor(t, find.byType(HomeBar));
      final d = Deps.of(t.element(find.byType(MapScreen)));
      d.store.addFav(FavStop(name: name, lat: lat, lon: lon, lines: ['040', '550', '106', '126']));
      mapSel.value = StopSel(StopRef(name: name, lat: lat, lon: lon, lines: ['040', '550', '106', '126']));
      await waitFor(t, find.byType(StopPanel));
      await idle(t, const Duration(seconds: 5));
      expect(find.byType(ArrivalRow).evaluate().length, greaterThanOrEqualTo(4));
      await campaignCapture(t, 'stop');
      mapSel.value = null;
      await idle(t, const Duration(seconds: 1));
      await t.tap(find.byKey(const ValueKey('homeTab|Αγαπημένα')));
      await idle(t, const Duration(seconds: 4));
      expect(find.byType(ArrivalRow).evaluate().length, greaterThanOrEqualTo(4));
      await campaignCapture(t, 'favourites');
    });
  });
}
