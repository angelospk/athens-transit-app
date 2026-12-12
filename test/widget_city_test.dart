// The home-screen widget shows the selected saved stop in the current city.
// Switching to a city without favourites clears the previous city.
import 'dart:io';

import 'package:athens_transit/background/widget.dart';
import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final saved = <String, Object?>{}; // what the native side keeps (SharedPreferences of the widget)
  var updates = 0;

  setUp(() {
    saved.clear();
    updates = 0;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('home_widget'), (call) async {
      final a = call.arguments;
      switch (call.method) {
        case 'saveWidgetData':
          final m = a as Map;
          if (m['data'] == null) {
            saved.remove(m['id']);
          } else {
            saved[m['id'] as String] = m['data'];
          }
          return true;
        case 'getWidgetData':
          return saved[(a as Map)['id']] ?? (a)['defaultValue'];
        case 'updateWidget':
          updates++;
          return true;
      }
      return true;
    });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('home_widget'), null);
  });

  Future<(AppStore, LiveHub)> open(City city, {List<FavStop> favs = const []}) async {
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(await SharedPreferences.getInstance(), city: city);
    for (final f in favs) {
      store.addFav(f);
    }
    final api = Api(city: city, cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
    return (store, LiveHub(api));
  }

  const patrasStop = FavStop(name: 'ΠΛΑΤΕΙΑ ΓΕΩΡΓΙΟΥ', lat: 38.2466, lon: 21.7346, lines: ['101']);
  const athensStop = FavStop(name: 'ΣΥΝΤΑΓΜΑ', lat: 37.975, lon: 23.735, lines: ['040']);

  test('a citybus city\'s saved stop goes to the widget, with its city', () async {
    final (store, live) = await open(City.patras, favs: [patrasStop]);
    await pushWidget(store, live, force: true);
    expect(saved['w_title'].toString().toUpperCase(), contains('ΓΕΩΡΓΙΟΥ'));
    expect(saved['w_city'], 'patras');
    expect(updates, greaterThan(0));
  });

  test('a city without stops clears another city from the widget', () async {
    final (ath, athLive) = await open(City.athens, favs: [athensStop]);
    await pushWidget(ath, athLive, force: true);
    expect(saved['w_city'], 'athens');
    final (pat, patLive) = await open(City.patras);
    await pushWidget(pat, patLive, force: true);
    expect(saved['w_city'], isNull);
    expect(saved['w_title'], isNull);
  });

  test('the city that owns the widget\'s stop clears it when its last stop goes', () async {
    final (pat, live) = await open(City.patras, favs: [patrasStop]);
    await pushWidget(pat, live, force: true);
    expect(saved['w_city'], 'patras');
    final (empty, emptyLive) = await open(City.patras);
    await pushWidget(empty, emptyLive, force: true);
    expect(saved.containsKey('w_title'), isFalse);
    expect(saved.containsKey('w_city'), isFalse);
  });

  const dramaStop = FavStop(name: 'ΠΛΑΤΕΙΑ ΕΛΕΥΘΕΡΙΑΣ', lat: 41.147, lon: 24.143, lines: ['1']);

  test('a timetable-only city replaces the widget with its own stop', () async {
    final (dra, live) = await open(City.drama, favs: [dramaStop]);
    await pushWidget(dra, live, force: true);
    expect(saved['w_city'], 'drama');
    expect(saved['w_title'], isNotNull);
    expect(updates, greaterThan(0));
  });

  test('switching to a timetable-only city replaces another city', () async {
    final (ath, athLive) = await open(City.athens, favs: [athensStop]);
    await pushWidget(ath, athLive, force: true);
    final (dra, draLive) = await open(City.drama, favs: [dramaStop]);
    await pushWidget(dra, draLive, force: true);
    expect(saved['w_city'], 'drama');
    expect(saved['w_title'].toString().toUpperCase(), contains('ΕΛΕΥΘΕΡΙΑΣ'));
  });
}
