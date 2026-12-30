import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:athens_transit/background/widget.dart';
import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/widget_config_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    resetWidgetCacheForTest();
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('home_widget'), null);
  });

  test(
    'place widget payload supports a Greek saved place and offline rows',
    () {
      final place = SavedPlace(
        name: homeName,
        label: 'Πλατεία Συντάγματος',
        lat: 37.9755,
        lon: 23.7348,
      );
      final payload = placeWidgetPayload(
        place,
        [
          {
            'line': '040',
            'at': [1000],
            'scheduled': true,
          },
        ],
        offline: true,
        now: 900,
      );
      final j = jsonDecode(jsonEncode(payload)) as Map<String, dynamic>;
      expect(j['name'], 'Σπίτι');
      expect(j['offline'], true);
      expect((j['rows'] as List).single['line'], '040');
      expect(j['at'], 900);
    },
  );

  test('iOS stop widget writes shared keys and updates StopHomeWidget without Android alarms', () async {
    final saved = <String, Object?>{};
    final methods = <String>[];
    final updates = <Map<Object?, Object?>>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('home_widget'), (
          call,
        ) async {
          methods.add(call.method);
          if (call.method == 'saveWidgetData') {
            final args = call.arguments as Map<Object?, Object?>;
            saved[args['id'] as String] = args['data'];
          } else if (call.method == 'updateWidget') {
            updates.add(call.arguments as Map<Object?, Object?>);
          }
          return true;
        });
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(await SharedPreferences.getInstance());
    final fav = const FavStop(
      name: 'ΣΥΝΤΑΓΜΑ',
      lat: 37.9755,
      lon: 23.7348,
      stopId: '400010',
    );
    store.addFav(fav);
    store.setWidgetStop(fav);

    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await pushWidget(store, LiveHub(Api()), force: true);

    expect(
      saved.keys,
      containsAll(['w_title', 'w_sub', 'w_rows', 'w_at', 'w_city']),
    );
    expect(updates, isNotEmpty);
    expect(updates.last['ios'], 'StopHomeWidget');
    expect(methods, isNot(contains('scheduleWidgetUpdates')));
  });

  test('pushPlaceWidget writes p_place, p_title, p_sub, p_payload for both platforms', () async {
    final saved = <String, Object?>{};
    final updates = <Map<Object?, Object?>>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('home_widget'), (
          call,
        ) async {
          if (call.method == 'saveWidgetData') {
            final args = call.arguments as Map<Object?, Object?>;
            saved[args['id'] as String] = args['data'];
          } else if (call.method == 'updateWidget') {
            updates.add(call.arguments as Map<Object?, Object?>);
          }
          return true;
        });
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(await SharedPreferences.getInstance());
    final place = const SavedPlace(
      name: homeName,
      label: 'Πλατεία Συντάγματος',
      lat: 37.9755,
      lon: 23.7348,
    );

    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await pushPlaceWidget(
      store,
      place,
      [
        {
          'line': '040',
          'at': [1234],
          'scheduled': true,
        },
      ],
      offline: true,
      now: 1200,
    );

    expect(saved['p_place'], 'Σπίτι');
    expect(saved['p_title'], 'Σπίτι');
    expect(saved['p_sub'], 'Offline');
    final decoded =
        jsonDecode(saved['p_payload'] as String) as Map<String, dynamic>;
    expect(decoded['name'], 'Σπίτι');
    expect(decoded['offline'], true);
    expect((decoded['rows'] as List).single['line'], '040');
    expect(updates.single['android'], 'StopWidgetProvider');
    expect(updates.single['ios'], 'PlaceHomeWidget');
  });

  testWidgets(
    'showWidgetPlacePicker calls pushPlaceWidget and writes p_payload',
    (tester) async {
      resetWidgetCacheForTest();
      final saved = <String, Object?>{};
      final updates = <Map<Object?, Object?>>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('home_widget'), (
            call,
          ) async {
            if (call.method == 'saveWidgetData') {
              final args = call.arguments as Map<Object?, Object?>;
              saved[args['id'] as String] = args['data'];
            } else if (call.method == 'updateWidget') {
              updates.add(call.arguments as Map<Object?, Object?>);
            }
            return true;
          });
      SharedPreferences.setMockInitialValues({});
      final store = AppStore(await SharedPreferences.getInstance());
      await store.putPlace(
        const SavedPlace(
          name: homeName,
          label: 'Παγκράτι',
          lat: 37.968,
          lon: 23.751,
        ),
      );
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      var done = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  showWidgetPlacePicker(
                    context,
                    store,
                    rows: [
                      {
                        'line': '040',
                        'at': [2000],
                      },
                    ],
                  ).whenComplete(() => done = true);
                },
                child: const Text('Pick'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(homeName));
      for (var i = 0; i < 20 && !done; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(done, isTrue);
      expect(store.widgetPlace?.name, homeName);
      expect(saved['p_place'], homeName);
      expect(saved['p_title'], homeName);
      expect(saved['p_sub'], 'Παγκράτι');
      final decoded =
          jsonDecode(saved['p_payload'] as String) as Map<String, dynamic>;
      expect(decoded['name'], homeName);
      expect((decoded['rows'] as List).single['line'], '040');
      expect(updates.last['android'], 'StopWidgetProvider');
      expect(updates.last['ios'], 'PlaceHomeWidget');
      debugDefaultTargetPlatformOverride = null;
    },
  );

  test(
    'clearing an empty place widget does not cancel stop widget refresh',
    () async {
      final saved = <String, Object?>{};
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('home_widget'), (
            call,
          ) async {
            if (call.method == 'saveWidgetData') {
              final args = call.arguments as Map<Object?, Object?>;
              saved[args['id'] as String] = args['data'];
            }
            return true;
          });
      SharedPreferences.setMockInitialValues({});
      final store = AppStore(await SharedPreferences.getInstance());
      const fav = FavStop(
        name: 'ΣΥΝΤΑΓΜΑ',
        lat: 37.9755,
        lon: 23.7348,
        stopId: '400010',
      );
      store.addFav(fav);
      store.setWidgetStop(fav);
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

      final stopPush = pushWidget(store, LiveHub(Api()), force: true);
      await clearPlaceWidget();
      await stopPush;

      expect(saved['w_title'], 'Συνταγμα');
    },
  );

  test('failed stop widget updateWidget does not cache snapshot and succeeds on retry', () async {
    final saved = <String, Object?>{};
    var updateCalls = 0;
    var scheduleCalls = 0;
    var failUpdates = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('home_widget'), (
          call,
        ) async {
          if (call.method == 'saveWidgetData') {
            final args = call.arguments as Map<Object?, Object?>;
            saved[args['id'] as String] = args['data'];
            return true;
          }
          if (call.method == 'updateWidget') {
            updateCalls++;
            if (failUpdates) {
              throw PlatformException(
                code: 'UNAVAILABLE',
                message: 'launcher busy',
              );
            }
            return true;
          }
          if (call.method == 'scheduleWidgetUpdates') {
            scheduleCalls++;
            return true;
          }
          return true;
        });
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(await SharedPreferences.getInstance());
    const fav = FavStop(
      name: 'ΣΥΝΤΑΓΜΑ',
      lat: 37.9755,
      lon: 23.7348,
      stopId: '400010',
    );
    store.addFav(fav);
    store.setWidgetStop(fav);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;

    await pushWidget(store, LiveHub(Api()), force: true);
    expect(updateCalls, greaterThanOrEqualTo(1));
    expect(scheduleCalls, 0);

    final callsBeforeRetry = updateCalls;
    failUpdates = false;
    await pushWidget(store, LiveHub(Api()), force: true);

    expect(updateCalls, greaterThan(callsBeforeRetry));
    expect(saved['w_title'], 'Συνταγμα');
    expect(scheduleCalls, 1);
  });

  test('pushPlaceWidget schedules Android countdown refreshes like the stop widget', () async {
    final saved = <String, Object?>{};
    final methods = <String>[];
    final updates = <Map<Object?, Object?>>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('home_widget'), (
          call,
        ) async {
          methods.add(call.method);
          if (call.method == 'saveWidgetData') {
            final args = call.arguments as Map<Object?, Object?>;
            saved[args['id'] as String] = args['data'];
          } else if (call.method == 'updateWidget') {
            updates.add(call.arguments as Map<Object?, Object?>);
          }
          return true;
        });
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(await SharedPreferences.getInstance());
    const place = SavedPlace(
      name: homeName,
      label: 'Παγκράτι',
      lat: 37.968,
      lon: 23.751,
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await pushPlaceWidget(store, place, [
      {
        'line': '040',
        'at': [1234, 1800],
      },
    ], now: 1200);
    expect(saved['p_place'], 'Σπίτι');
    expect(updates.single['android'], 'StopWidgetProvider');
    expect(methods, contains('scheduleWidgetUpdates'));
  });

  test('homeRouteWidgetPayload: up to three routes with badges, summary, leave-in and total', () {
    final home = const SavedPlace(
      name: homeName,
      label: 'Παγκράτι',
      lat: 37.968,
      lon: 23.751,
    );
    PlanLeg ride(String line, int depart, int arrive) => PlanLeg(
      kind: 'ride',
      line: line,
      mode: 'bus',
      departAt: depart,
      arriveAt: arrive,
      fromAt: const (37.97, 23.73),
      toAt: const (37.96, 23.74),
    );
    Itinerary route(int k) => Itinerary(
      departAt: 1000 + k * 600,
      arriveAt: 2200 + k * 600,
      durationS: 1200,
      transfers: k == 0 ? 1 : 0,
      walkM: k == 0 ? 250 : 0,
      legs: k == 0
          ? [ride('oasa:040', 1000, 1500), ride('stasy:M2', 1600, 2100)]
          : [ride('oasa:550', 1000 + k * 600, 2200 + k * 600)],
    );
    final payload = homeRouteWidgetPayload(home, [
      for (var k = 0; k < 4; k++) route(k),
    ], now: 900);
    final rows = payload['rows'] as List;
    expect(rows, hasLength(3));
    final first = rows.first as Map<String, Object?>;
    expect(first['line'], '040·M2');
    expect(first['note'], contains('αλλαγή'));
    expect(first['note'], contains('πόδια'));
    expect(first['at'], [1000, 2200]);
    expect(first['leaveS'], 100);
    expect(first['totalMin'], 20);
    expect(first['leaveMin'], 2);
    expect(payload['offline'], false);
    expect(payload['at'], 900);
  });

  test('pushHomeRouteWidget plans from the position and falls back when planning fails or from is null', () async {
    final saved = <String, Object?>{};
    final methods = <String>[];
    final updates = <Map<Object?, Object?>>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('home_widget'), (
          call,
        ) async {
          methods.add(call.method);
          if (call.method == 'saveWidgetData') {
            final args = call.arguments as Map<Object?, Object?>;
            saved[args['id'] as String] = args['data'];
          } else if (call.method == 'updateWidget') {
            updates.add(call.arguments as Map<Object?, Object?>);
          }
          return true;
        });
    var planCalls = 0;
    var failPlan = false;
    final planBody = {
      'itineraries': [
        {
          'depart_at': 1000,
          'arrive_at': 2200,
          'duration_s': 1200,
          'transfers': 1,
          'walk_m': 250,
          'legs': [
            {
              'kind': 'walk',
              'from': {'stop': null, 'lat': 37.97, 'lon': 23.73},
              'to': {'stop': 'oasa:1', 'lat': 37.97, 'lon': 23.73},
              'depart_at': 1000,
              'arrive_at': 1120,
              'distance_m': 250,
            },
            {
              'kind': 'ride',
              'from': {'stop': 'oasa:1', 'lat': 37.97, 'lon': 23.73},
              'to': {'stop': 'oasa:2', 'lat': 37.96, 'lon': 23.74},
              'depart_at': 1200,
              'arrive_at': 1600,
              'line': 'oasa:040',
              'mode': 'bus',
            },
            {
              'kind': 'ride',
              'from': {'stop': 'oasa:2', 'lat': 37.96, 'lon': 23.74},
              'to': {'stop': 'oasa:3', 'lat': 37.95, 'lon': 23.75},
              'depart_at': 1650,
              'arrive_at': 2200,
              'line': 'stasy:M2',
              'mode': 'metro',
            },
          ],
        },
      ],
    };
    final client = MockClient((r) async {
      if (r.url.path.endsWith('/v2/plan')) {
        planCalls++;
        if (failPlan) return http.Response('', 503);
        return http.Response(
          jsonEncode(planBody),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response('', 503);
    });
    final api = Api(
      client: client,
      cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
    );
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(await SharedPreferences.getInstance());
    await store.putPlace(
      const SavedPlace(
        name: homeName,
        label: 'Παγκράτι',
        lat: 37.968,
        lon: 23.751,
      ),
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.android;

    await pushHomeRouteWidget(
      store,
      LiveHub(api),
      from: const (37.97, 23.73),
      force: true,
    );
    expect(planCalls, 1);
    final ok = jsonDecode(saved['p_payload'] as String) as Map<String, dynamic>;
    final rows = ok['rows'] as List;
    expect(rows, hasLength(1));
    expect((rows.single as Map)['line'], '040·M2');
    expect(updates.last['android'], 'StopWidgetProvider');
    expect(methods, contains('scheduleWidgetUpdates'));

    // Planning fails: the place widget falls back to its stop board (empty offline here).
    failPlan = true;
    await pushHomeRouteWidget(
      store,
      LiveHub(api),
      from: const (37.97, 23.73),
      force: true,
    );
    expect(planCalls, 2);
    final failed =
        jsonDecode(saved['p_payload'] as String) as Map<String, dynamic>;
    expect(failed['offline'], true);
    expect(failed['rows'], isEmpty);

    // No position: no planning, same clean fallback.
    await pushHomeRouteWidget(store, LiveHub(api), from: null, force: true);
    expect(planCalls, 2);
    expect(saved['p_place'], homeName);
  });
}
