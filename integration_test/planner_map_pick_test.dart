import 'dart:io';
import 'dart:math';

import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/data/store.dart' show approxPoint;
import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('choose either trip end on the map and cancel an edit', (
    t,
  ) async {
    const from = (37.9756, 23.7356);
    const to = (37.9633, 23.7251);
    final requests = <Uri>[];
    final net = athens()
      ..on(r'trips\.json$', (_) => json({'v': 'e2e', 's': [], 'l': {}}))
      ..on(r'/v2/plan\?', (r) {
        requests.add(r.url);
        return json({'itineraries': [], 'lines': {}, 'stops': {}});
      });

    await startApp(t, net, () async {
      final option = find.text('Διάλεξε στον χάρτη');
      final map = find.byType(MapLibreMap);
      void tapMap((double, double) pt) {
        t.widget<MapLibreMap>(map).onMapClick!(
          const Point(100, 100),
          LatLng(pt.$1, pt.$2),
        );
      }

      showPlanner();
      await waitFor(t, option.hitTestable());
      await t.tap(option.hitTestable());
      await waitFor(t, find.text('Πάτα στον χάρτη την αφετηρία').hitTestable());
      tapMap(from);
      await waitFor(t, find.text('Αφετηρία στον χάρτη').hitTestable());
      await t.tap(find.text('Προς'));
      await waitFor(
        t,
        find.widgetWithText(ListTile, 'Διάλεξε στον χάρτη').hitTestable(),
      );
      await t.tap(
        find.widgetWithText(ListTile, 'Διάλεξε στον χάρτη').hitTestable(),
      );
      await waitFor(
        t,
        find.text('Πάτα στον χάρτη τον προορισμό').hitTestable(),
      );
      final mapState = t.state<MapScreenState>(find.byType(MapScreen));
      await waitUntil(t, () => mapState.visibleRail != null, 'the map style');

      final bounds =
          Offset.zero &
          (t.getSize(map) * (Platform.isAndroid ? t.view.devicePixelRatio : 1));
      // During zoom, adjacent tiles can briefly report the same pin twice.
      Future<List> readPins() => mapState.controller!
          .queryRenderedFeaturesInRect(bounds, ['addrpin-dot'], null);
      final deadline = DateTime.now().add(const Duration(seconds: 20));
      var pins = await readPins();
      while ((mapState.controller!.isCameraMoving || pins.length != 1) &&
          DateTime.now().isBefore(deadline)) {
        await t.pump(const Duration(milliseconds: 100));
        pins = await readPins();
      }
      expect(pins, hasLength(1));
      expect(pins.single['geometry']['coordinates'], [
        closeTo(from.$2, 1e-6),
        closeTo(from.$1, 1e-6),
      ]);
      tapMap(to);
      await waitFor(t, find.text('Προορισμός στον χάρτη').hitTestable());
      final expected = Uri.parse(
        planUrl('https://example.test', approxPoint(from), approxPoint(to)),
      ).queryParameters;
      expect(
        requests.last.queryParameters,
        containsPair('from', expected['from']),
      );
      expect(requests.last.queryParameters, containsPair('to', expected['to']));

      await t.tap(find.text('Από'));
      await waitFor(
        t,
        find.widgetWithText(ListTile, 'Διάλεξε στον χάρτη').hitTestable(),
      );
      await t.tap(
        find.widgetWithText(ListTile, 'Διάλεξε στον χάρτη').hitTestable(),
      );
      await waitFor(t, find.text('Πάτα στον χάρτη την αφετηρία').hitTestable());
      await t.tap(find.text('Άκυρο').hitTestable());
      await waitFor(t, find.text('Αφετηρία στον χάρτη').hitTestable());
      expect(find.text('Προορισμός στον χάρτη'), findsOneWidget);
    });
  });
}
