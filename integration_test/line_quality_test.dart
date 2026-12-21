// #64: the native map draws live quality and the line card loads its history on demand.
import 'dart:convert';
import 'dart:math' show Point;

import 'package:athens_transit/core/athens_time.dart';
import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import 'backends.dart';
import 'fixtures.g.dart';
import 'harness.dart';

const _ringColors = {
  'v|040|44548': '#a87c00',
  'v|040|44537': '#c92a2a',
  'v|040|44549': '#6c757d',
  'v|040|normal-bus': '#1a7f37',
};

Map<String, Object> _segment(
  String from,
  String to,
  String level,
  double speed,
) => {
  'pattern': 'oasa:5512',
  'from': 'oasa:$from',
  'to': 'oasa:$to',
  'level': level,
  'ratio': speed / 5.3,
  'speed': speed,
  'usual_speed': 5.3,
  'n': 3,
};

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'open and starred rings, slow-segment details and seven days of line quality',
    (t) async {
      final today = athensWall(DateTime.now().toUtc());
      String day(int ago) => DateTime.utc(
        today.year,
        today.month,
        today.day - ago,
      ).toIso8601String().substring(0, 10);
      final history = [for (var ago = 7; ago >= 1; ago--) day(ago)];
      final asked = <String>[];
      final net = athens()
        ..on(r'/v1/(?:lines/040|vehicles/tiles/\d+/\d+/\d+)$', (_) {
          final feed =
              jsonDecode(fixtures['line-040']!) as Map<String, dynamic>;
          final vehicles = feed['vehicles'] as List;
          final now = nowS();
          vehicles.add({
            'id': 'normal-bus',
            'variant': '5512',
            'lat': 37.946,
            'lon': 23.695,
          });
          for (final vehicle in vehicles) {
            vehicle['line'] = '040';
            vehicle['position_at'] = now - 20;
          }
          return json({...feed, 'updated_at': now, 'next_update_at': now + 30});
        })
        ..on(
          r'/v2/lines/oasa(?:%3A|:)040/vehicles$',
          (_) => json({
            'vehicles': [
              {
                'id': 'oasa:44548',
                'quality': {'level': 'worse', 'basis': 'headway', 'gap_s': 420},
              },
              {
                'id': 'oasa:44537',
                'quality': {
                  'level': 'much_worse',
                  'basis': 'headway',
                  'gap_s': 720,
                },
              },
              {'id': 'oasa:44549', 'quality': null},
              {
                'id': 'oasa:normal-bus',
                'quality': {
                  'level': 'normal',
                  'basis': 'headway',
                  'gap_s': 300,
                },
              },
            ],
            'segments': [
              _segment('60809', '60810', 'worse', 3.9),
              _segment('60810', '60811', 'much_worse', 1.9),
              _segment('60811', '60813', 'normal', 5.1),
            ],
          }),
        )
        ..on(
          r'/v1/lines/040/schedule$',
          (_) => json({
            'directions': [
              {
                'direction': 0,
                'headsign': 'ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ',
                'departures': [],
              },
            ],
          }),
        )
        ..on(r'/days/\d{4}-\d{2}-\d{2}\.json$', (r) {
          final date = r.url.pathSegments.last.split('.').first;
          asked.add(date);
          if (date == day(3)) return json({}, 404);
          return json({
            'version': 1,
            'date': date,
            'headways': {
              'from_h': 7,
              'to_h': 21,
              'by_line': [
                {
                  'line': '040',
                  'dir': 0,
                  'n': 90,
                  'cv_h': .75,
                  'wait_min': 7.0,
                  'mean_headway_s': 540,
                },
              ],
            },
          });
        });

      await startApp(t, net, () async {
        final mapScreen = find.byType(MapScreen);
        await waitFor(t, mapScreen);
        final map = t.state<MapScreenState>(mapScreen);
        await waitUntil(
          t,
          () => map.visibleRail != null,
          'the native map layers',
        );
        final controller = map.controller!;
        final overview = CameraUpdate.newLatLngZoom(
          const LatLng(37.955, 23.68),
          10.5,
        );
        await controller.moveCamera(overview);
        Set<String> ids(List<dynamic> features) => {
          for (final feature in features) feature['id'] as String,
        };
        await waitForMapFeatures(
          t,
          controller,
          'veh-bus',
          (features) => ids(features).contains('v|040|44548'),
        );
        final bounds = Offset.zero & t.view.physicalSize;
        expect(
          await controller.queryRenderedFeaturesInRect(bounds, [
            'veh-ring',
          ], null),
          isEmpty,
        );

        await openLine(t, '040');
        final result = find.text('Πειραιάς - Σύνταγμα').hitTestable();
        await waitFor(t, result);
        await t.tap(result.first);
        final pill = find.text(
          'Χθες · αναμονή ~7′ (κανονικά ~4½′)',
          findRichText: true,
        );
        await waitFor(t, pill.hitTestable());
        expect(asked.toSet(), {
          day(1),
        }, reason: 'history is lazy before opening the pill');

        await controller.moveCamera(overview);
        Future<void> checkRings() async {
          final rings = await waitForMapFeatures(
            t,
            controller,
            'veh-ring',
            (features) => ids(features).containsAll(_ringColors.keys),
          );
          expect({
            for (final feature in rings)
              feature['id']: feature['properties']['lv'],
          }, _ringColors);
        }

        await checkRings();
        final halos = await waitForMapFeatures(
          t,
          controller,
          'route-halo',
          (features) => ids(features).length >= 2,
        );
        expect(
          {for (final feature in halos) feature['properties']['level']},
          {'worse', 'much_worse'},
        );
        final slow = halos.firstWhere(
          (feature) => feature['properties']['level'] == 'worse',
        );
        final coordinate =
            (slow['geometry']['coordinates'] as List).first as List;
        final at = LatLng(
          (coordinate[1] as num).toDouble(),
          (coordinate[0] as num).toDouble(),
        );
        final screen = await controller.toScreenLocation(at);
        for (final onTap in controller.onFeatureTapped) {
          onTap(
            Point(screen.x.toDouble(), screen.y.toDouble()),
            at,
            slow['id'] as String,
            'route-halo',
            null,
          );
        }
        await waitFor(
          t,
          find.textContaining('14 km/h, συνήθως 19', findRichText: true),
        );

        await t.tap(pill.hitTestable());
        await waitFor(
          t,
          find.text('Μέση αναμονή στη στάση, τελευταίες 7 μέρες'),
        );
        final chart = find.byWidgetPredicate(
          (w) =>
              w is Semantics && (w.properties.label ?? '').endsWith('χθες: 7′'),
        );
        await waitFor(t, chart);
        final slots = t.widget<Semantics>(chart).properties.label!.split(', ');
        expect(slots, hasLength(7));
        expect(slots[4], endsWith('χωρίς στοιχεία'));
        expect(slots.where((slot) => slot.endsWith(': 7′')), hasLength(6));
        expect(asked.toSet(), history.toSet());
        await t.tap(pill.hitTestable());
        await waitGone(t, chart);

        final star = find.byTooltip('Στις γραμμές μου').hitTestable();
        await waitFor(t, star);
        await t.tap(star);
        await waitFor(t, find.byTooltip('Βγάλε από τις γραμμές μου'));
        await t.tap(find.byType(CloseSel).hitTestable());
        await waitFor(t, find.byType(HomeBar));
        expect(mapSel.value, isNull);
        await controller.moveCamera(overview);
        await checkRings();
      });
    },
  );
}
