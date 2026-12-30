import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeMapController implements MapLibreMapController {
  final sources = <String, List<Map<String, dynamic>>>{};

  @override
  Future<void> setGeoJsonSource(
    String sourceId,
    Map<String, dynamic> geojson, {
    String? promoteId,
  }) async {
    sources.putIfAbsent(sourceId, () => []).add(geojson);
  }

  @override
  Future<void> setLayerVisibility(String layerId, bool isVisible) async {}

  @override
  Future<void> addImage(
    String name,
    Uint8List bytes, [
    bool sdf = false,
  ]) async {}

  @override
  CameraPosition? get cameraPosition =>
      const CameraPosition(target: LatLng(37.9755, 23.7348), zoom: 14);

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const mapChannel = MethodChannel('plugins.flutter.io/maplibre_gl_0');

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform_views, (call) async {
          if (call.method == 'create') return 0;
          return null;
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(mapChannel, (call) async => null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform_views, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(mapChannel, null);
    mapSel.value = null;
    activeTrip.value = null;
    followBus.value = false;
  });

  testWidgets(
    'delayed lineStatic request does not block subsequent vehicle redraw frames',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        stateKey: jsonEncode({
          'myLines': ['040'],
          'onlyMine': true,
        }),
      });
      final staticRequested = Completer<void>.sync();
      final staticRelease = Completer<http.Response>.sync();

      final api = Api(
        client: MockClient((req) async {
          if (req.url.path.endsWith('/lines/040.json')) {
            if (!staticRequested.isCompleted) staticRequested.complete();
            return staticRelease.future;
          }
          return http.Response('{}', 404);
        }),
        cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
      );
      final store = AppStore(await SharedPreferences.getInstance());
      final live = LiveHub(api);
      final now = live.nowS;
      live.lives['040'] = LineLive(
        line: '040',
        updatedAt: now,
        nextUpdateAt: now + 30,
        vehicles: [
          Vehicle(
            id: 'v1',
            line: '040',
            lat: 37.9755,
            lon: 23.7348,
            bearing: 90,
            positionAt: now,
            variant: 'v1',
          ),
        ],
      );
      final key = GlobalKey<MapScreenState>();

      await tester.pumpWidget(
        Deps(
          store: store,
          live: live,
          api: api,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            locale: greek,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Scaffold(body: MapScreen(key: key)),
          ),
        ),
      );
      await tester.pump();

      final controller = _FakeMapController();
      final state = key.currentState!;
      state.attachMapForTest(controller);

      await tester.runAsync(() async {
        mapSel.value = const LineSel('040');
        // Full redraw starts _drawRoutes unawaited (which awaits lineStatic('040')).
        await state.drawForTest(vehiclesOnly: false);
        await staticRequested.future.timeout(const Duration(seconds: 5));

        final busWritesAfterFull = controller.sources['vehicles']?.length ?? 0;
        expect(busWritesAfterFull, greaterThanOrEqualTo(1));
        expect(controller.sources['routes'], isNull);

        // While lineStatic('040') is still pending, vehicle frames must keep running.
        await state.drawForTest(vehiclesOnly: true);
        expect(
          controller.sources['vehicles']?.length ?? 0,
          greaterThan(busWritesAfterFull),
        );
        expect(controller.sources['routes'], isNull);

        // Releasing lineStatic completes the background route draw.
        staticRelease.complete(
          http.Response(
            jsonEncode({
              'id': '040',
              'stops': {
                '1': {'name': 'ΣΥΝΤΑΓΜΑ', 'lat': 37.9755, 'lon': 23.7348},
                '2': {'name': 'ΠΕΙΡΑΙΑΣ', 'lat': 37.9430, 'lon': 23.6470},
              },
              'variants': {
                'v1': {
                  'headsign': 'ΠΕΙΡΑΙΑΣ',
                  'stops': ['1', '2'],
                  'shape': [
                    [37.9755, 23.7348],
                    [37.9430, 23.6470],
                  ],
                },
              },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });

      await tester.pump();
      expect(
        controller.sources['routes']?.length ?? 0,
        greaterThanOrEqualTo(1),
      );
      expect(store.city, City.athens);

      // Unmount MapScreen so periodic timers are cleanly disposed.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );
}
