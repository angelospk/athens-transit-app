import 'dart:io';
import 'dart:math' show Point;

import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/foundation.dart' show ValueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'rail layer moves estimates, filters modes and clears markers when hidden',
    (t) async {
      final net = athens()
        ..on(r'/v2/vehicles/rail$', (_) {
          final now = nowS();
          return json({
            'vehicles': [
              for (final (line, mode, lat) in [
                ('M1', 'metro', 37.975),
                ('T6', 'tram', 37.9745),
              ])
                {
                  'id': line,
                  'line': 'stasy:$line',
                  'mode': mode,
                  'headsign': 'ΠΕΙΡΑΙΑΣ',
                  'position': {
                    'kind': 'estimate',
                    'at': now,
                    'lat': lat,
                    'lon': 23.73,
                  },
                  'motion': {
                    'path': [
                      [lat, 23.73],
                      [lat, 23.734],
                    ],
                    'knots': [
                      [0, now],
                      [350, now + 60],
                    ],
                  },
                },
            ],
          });
        })
        ..on(
          r'/v2/vehicles/suburban$',
          (_) => json({
            'vehicles': [
              {
                'id': 'proastiakos:1222',
                'line': 'proastiakos:PIRAIR',
                'mode': 'suburban',
                'label': '1222',
                'headsign': 'Αεροδρόμιο',
                'position': {
                  'kind': 'gps',
                  'lat': 37.9755,
                  'lon': 23.731,
                  'at': nowS(),
                },
              },
            ],
          }),
        );
      await startApp(t, net, () async {
        await waitFor(t, find.byType(HomeBar));
        final map = t.state<MapScreenState>(find.byType(MapScreen));
        final store = Deps.of(t.element(find.byType(MapScreen))).store;
        await waitUntil(t, () => map.visibleRail != null, 'the rail layers');
        final m = map.controller!;
        await m.moveCamera(
          CameraUpdate.newLatLngZoom(const LatLng(37.975, 23.731), 15),
        );
        expect(net.asked.where((u) => u.endsWith('/vehicles/rail')), isEmpty);
        store.setRail(tracks: true);
        final bounds =
            Offset.zero &
            (t.getSize(find.byType(MapLibreMap)) *
                (Platform.isAndroid ? t.view.devicePixelRatio : 1.0));
        // MapLibre renders the two feeds asynchronously, after the style loads.
        Future<List> markers(Matcher expected) async {
          final deadline = DateTime.now().add(const Duration(seconds: 20));
          while (true) {
            await t.pump(const Duration(milliseconds: 200));
            final rows = await m.queryRenderedFeaturesInRect(bounds, [
              'train-icon',
            ], null);
            if (expected.matches(rows, {}) ||
                DateTime.now().isAfter(deadline)) {
              expect(rows, expected);
              return rows;
            }
          }
        }

        Matcher trains(List<String> ids) => isA<List>().having(
          (rows) => rows.map((r) => r['id']),
          'train IDs',
          unorderedEquals(ids),
        );
        final all = trains(['train|M1', 'train|T6', 'gps|1222']);
        final first = await markers(all);
        expect(first, hasLength(3));
        double lon(List rows) =>
            rows.firstWhere(
                  (r) => r['id'] == 'train|M1',
                )['geometry']['coordinates'][0]
                as double;
        await markers(
          allOf(
            all,
            isA<List>().having(lon, 'M1 longitude', greaterThan(lon(first))),
          ),
        );
        final train = first.firstWhere((r) => r['id'] == 'train|M1');
        expect(train['properties']['label'], '~M1');
        // Flutter taps do not reach the platform view. Dispatch the native
        // feature callback with the ID returned by the renderer.
        final at = LatLng(37.975, lon(first));
        final point = await m.toScreenLocation(at);
        for (final onTap in m.onFeatureTapped) {
          onTap(
            Point(point.x.toDouble(), point.y.toDouble()),
            at,
            train['id'] as String,
            'train-disc',
            null,
          );
        }
        final card = find.byKey(const ValueKey('trainMarkerCard'));
        await waitFor(t, card.hitTestable());
        expect(
          find.descendant(of: card, matching: find.text('M1 → Πειραιάς')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: card, matching: find.text('βάσει προγράμματος')),
          findsOneWidget,
        );
        store.setRail(metro: false);
        await markers(trains(['train|T6', 'gps|1222']));
        store.setRail(tracks: false);
        await markers(isEmpty);
      });
    },
  );
}
