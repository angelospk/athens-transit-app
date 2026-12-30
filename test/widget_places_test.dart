import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:athens_transit/background/widget.dart';
import 'package:athens_transit/data/api.dart';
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
}
