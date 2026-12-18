// #58: a stop pin and its arrival row are the two taps between the map and its bus.
import 'dart:convert';
import 'dart:math' show Point;

import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/vehicle_screen.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import 'backends.dart';
import 'fixtures.g.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a hit on a stop pin and one arrival row tap open the bus card', (
    t,
  ) async {
    final line = jsonDecode(fixtures['lines-040']!) as Map<String, dynamic>;
    final stops = line['stops'] as Map;
    final ids = stops.keys.toList();
    final stop = stops['60810'] as Map;
    final at = LatLng(
      (stop['lat'] as num).toDouble(),
      (stop['lon'] as num).toDouble(),
    );
    final stations = {
      'M2': LatLng(at.latitude, at.longitude - .0004),
      'T6': LatLng(at.latitude, at.longitude + .0004),
    };
    final net = athens()
      ..on(
        r'/metro\.json$',
        (_) => json({
          'lines': [
            for (final id in stations.keys)
              {'id': id, 'color': '#0072B2', 'paths': []},
          ],
          'stations': [
            for (final e in stations.entries)
              {
                'name': e.key,
                'lat': e.value.latitude,
                'lon': e.value.longitude,
                'lines': [e.key],
              },
          ],
        }),
      )
      ..on(
        r'trips\.json$',
        (_) => json({
          'v': 'two-taps',
          's': [
            for (final id in ids)
              [stops[id]['name'], stops[id]['lat'], stops[id]['lon'], id],
          ],
          'l': {
            '040': {
              for (final v in (line['variants'] as Map).entries)
                v.key: [
                  for (final id in v.value['stops'] as List) ids.indexOf(id),
                ],
            },
          },
        }),
      )
      ..on(r'/schedule$', (_) => json({'directions': []}))
      ..on(
        r'/v2/stops/',
        (_) => json({
          'stop': {'code': '060810'},
        }),
      );
    await startApp(t, net, () async {
      final mapScreen = find.byType(MapScreen);
      await waitFor(t, mapScreen);
      final map = t.state<MapScreenState>(mapScreen);
      await untilReady(
        t,
        () => map.controller != null,
        'native map controller',
      );
      await untilReady(
        t,
        () => map.visibleRail != null,
        'native map layer setup',
      );
      final controller = map.controller!;
      await controller.moveCamera(CameraUpdate.newLatLngZoom(at, 17));

      // The layer setup and camera callbacks can finish before the renderer
      // shows the source data. Give all layer queries a shared deadline.
      final renderWait = Stopwatch()..start();
      Future<List<dynamic>> renderedAt(Point<double> p, String layer) async {
        var features = await controller.queryRenderedFeatures(p, [layer], null);
        while (features.isEmpty && renderWait.elapsed < _nativeTimeout) {
          await t.pump(const Duration(milliseconds: 200));
          features = await controller.queryRenderedFeatures(p, [layer], null);
        }
        return features;
      }

      final screen = await controller.toScreenLocation(at);
      final point = Point(screen.x.toDouble(), screen.y.toDouble());
      expect(
        await renderedAt(point, 'stop-sign'),
        isNotEmpty,
        reason: 'stop-sign',
      );
      for (final entry in stations.entries) {
        final p = await controller.toScreenLocation(entry.value);
        final kind = entry.key == 'M2' ? 'metro' : 'tram';
        for (final layer in ['$kind-mark', '$kind-station']) {
          expect(
            await renderedAt(Point(p.x.toDouble(), p.y.toDouble()), layer),
            isNotEmpty,
            reason: layer,
          );
        }
      }
      final hits = await renderedAt(point, 'stop-hit');
      expect(
        hits,
        isNotEmpty,
        reason: 'the stop pin is drawn at the camera target',
      );

      // WidgetTester taps do not reach the native MapLibre single-tap
      // recognizer. Deliver the feature event for the pin the renderer hit.
      final id = hits.first['id'] as String;
      for (final onTap in controller.onFeatureTapped) {
        onTap(point, at, id, 'stop-hit', null);
      }
      await waitFor(t, find.byType(StopPanel));
      final rows = find.descendant(
        of: find.byType(StopPanel),
        matching: find.byType(ArrivalRow),
      );
      await waitFor(t, rows);
      final row = rows.first;
      await t.ensureVisible(row);
      await untilReady(
        t,
        () => rows.tryEvaluate() && row.hitTestable().tryEvaluate(),
        'first arrival row is tappable',
      );
      expect(t.widget<ArrivalRow>(row).minutesOnly, isTrue);
      await t.tap(row);
      final bus = find.byType(VehiclePanel);
      await waitFor(t, bus);
      expect(t.widget<VehiclePanel>(bus).line, '040');
      expect(t.widget<VehiclePanel>(bus).stop?.name, stop['name']);
      await waitFor(t, find.textContaining('εδώ τώρα'));
    });
  });
}

const _nativeTimeout = Duration(seconds: 60);

Future<void> untilReady(
  WidgetTester t,
  bool Function() ready,
  String what,
) async {
  final wait = Stopwatch()..start();
  while (!ready()) {
    if (wait.elapsed >= _nativeTimeout) {
      throw TestFailure('Not ready after ${_nativeTimeout.inSeconds}s: $what');
    }
    await t.pump(const Duration(milliseconds: 200));
  }
}
