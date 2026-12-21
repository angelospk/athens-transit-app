// The favourites the phone sends to the watch apps (docs/WATCH.md): stop ids from the index, no places.

import 'dart:async';
import 'dart:convert';

import 'package:athens_transit/background/watch_sync.dart';
import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/data/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(resetWatchSync);
  const idx = TripIndex(
    v: 't',
    s: [('ΠΑΠΑΣΠΥΡΟΥ', 37.9551, 23.71535), ('ΣΥΝΤΑΓΜΑ', 37.9755, 23.7348), ('ΣΥΝΤΑΓΜΑ', 37.9760, 23.7352), ('ΧΩΡΙΣ ID', 37.9, 23.7)],
    l: {},
    ids: ['340098', '1001', '1002', ''],
  );

  test('a favourite gets the id of the stop with its name nearby, the nearest one', () {
    expect(stopIdOf(const FavStop(name: 'ΠΑΠΑΣΠΥΡΟΥ', lat: 37.9552, lon: 23.7154), idx), '340098');
    expect(stopIdOf(const FavStop(name: 'ΣΥΝΤΑΓΜΑ', lat: 37.9761, lon: 23.7352), idx), '1002');
    expect(stopIdOf(const FavStop(name: 'ΣΥΝΤΑΓΜΑ', lat: 38.1, lon: 23.9), idx), isNull, reason: 'same name, far away');
    expect(stopIdOf(const FavStop(name: 'ΧΩΡΙΣ ID', lat: 37.9, lon: 23.7), idx), isNull, reason: 'no id in the index');
  });

  test('the payload has the version, the city and the stops, never the place', () {
    final j = jsonDecode(watchPayload(City.thessaloniki, const [
      FavStop(name: 'ΠΑΠΑΣΠΥΡΟΥ', lat: 37.9552, lon: 23.7154, place: Place.home, lines: ['040']),
      FavStop(name: 'ΑΓΝΩΣΤΗ', lat: 37.0, lon: 23.0),
    ], idx)) as Map<String, dynamic>;
    expect(j, {
      'v': 1,
      'city': 'thessaloniki',
      'favs': [
        {'id': '340098', 'name': 'ΠΑΠΑΣΠΥΡΟΥ', 'lines': ['040']},
      ],
    });
    expect(jsonEncode(j), isNot(contains('home')));
    expect(jsonEncode(j), isNot(contains('37.95')), reason: 'no coordinates');
  });

  test('at most 20 stops', () {
    final many = [for (var i = 0; i < 30; i++) const FavStop(name: 'ΠΑΠΑΣΠΥΡΟΥ', lat: 37.9552, lon: 23.7154)];
    final j = jsonDecode(watchPayload(City.athens, many, idx)) as Map<String, dynamic>;
    expect((j['favs'] as List).length, watchMaxFavs);
  });

  test('what the watches would reject is cleaned or left out, never sent', () {
    const odd = TripIndex(v: 't', s: [('ΣΤΑΣΗ', 37.9, 23.7), ('ΚΑΚΟ ID', 37.8, 23.6)], l: {}, ids: ['1001', 'bad id/../x']);
    final long = 'Α' * 100;
    final j = jsonDecode(watchPayload(City.athens, [
      FavStop(name: 'ΣΤΑΣΗ', lat: 37.9, lon: 23.7, lines: ['040', 'Χ95', 'bad line!', '123456789']),
      const FavStop(name: 'ΚΑΚΟ ID', lat: 37.8, lon: 23.6),
    ], odd)) as Map<String, dynamic>;
    expect(j['favs'], [
      {'id': '1001', 'name': 'ΣΤΑΣΗ', 'lines': ['040', 'Χ95']},
    ]);
    final named = jsonDecode(watchPayload(City.athens, [FavStop(name: long, lat: 37.9, lon: 23.7)],
        TripIndex(v: 't', s: [(long, 37.9, 23.7)], l: const {}, ids: const ['1001']))) as Map<String, dynamic>;
    expect(((named['favs'] as List).single as Map)['name'], hasLength(80));
  });

  test('a late index cannot overwrite the next city or delay an offline clear', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(await SharedPreferences.getInstance())
      ..addFav(const FavStop(name: 'ΠΑΠΑΣΠΥΡΟΥ', lat: 37.9552, lon: 23.7154));
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final sent = <String>[];
    messenger.setMockMethodCallHandler(watchChannel, (call) async {
      sent.add(call.arguments as String);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(watchChannel, null));
    final slow = Completer<TripIndex>();
    final first = syncWatch(store, () => slow.future);
    store.setCity(City.thessaloniki);
    await syncWatch(store, () async => throw StateError('offline'));
    expect(jsonDecode(sent.single), {'v': 1, 'city': 'thessaloniki', 'favs': []});
    slow.complete(idx);
    await first;
    expect(sent, hasLength(1));
  });

  test('reverting during delivery restores the last city and drops duplicates', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(await SharedPreferences.getInstance());
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final started = Completer<void>();
    final finish = Completer<void>();
    final cities = <String>[];
    messenger.setMockMethodCallHandler(watchChannel, (call) async {
      cities.add(jsonDecode(call.arguments as String)['city'] as String);
      if (cities.length == 2) {
        started.complete();
        await finish.future;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(watchChannel, null));
    Future<void> sync() => syncWatch(store, () async => idx);
    await sync();
    store.setCity(City.patras);
    final second = sync();
    await started.future;
    store.setCity(City.athens);
    final third = sync();
    finish.complete();
    await Future.wait([second, third]);
    await sync();
    expect(cities, ['athens', 'patras', 'athens']);
  });

  test('a stalled channel times out and the same snapshot can retry', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(await SharedPreferences.getInstance());
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final stalled = Completer<void>();
    var attempts = 0;
    messenger.setMockMethodCallHandler(watchChannel, (call) async {
      if (++attempts == 1) await stalled.future;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(watchChannel, null));
    await syncWatch(store, () async => idx);
    await syncWatch(store, () async => idx);
    stalled.complete();
    await syncWatch(store, () async => idx);
    expect(attempts, 2);
  });

  test('syncWatch sends the favourites of a citybus city, with its id', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final sent = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(watchChannel, (c) async {
      if (c.method == 'sync') sent.add(c.arguments as String);
      return null;
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(watchChannel, null));
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(await SharedPreferences.getInstance(), city: City.patras)
      ..addFav(const FavStop(name: 'ΠΑΠΑΣΠΥΡΟΥ', lat: 37.9552, lon: 23.7154, lines: ['040']));
    await syncWatch(store, () async => idx);
    expect(sent, hasLength(1));
    final j = jsonDecode(sent.single) as Map<String, dynamic>;
    expect(j['city'], 'patras');
    expect(((j['favs'] as List).single as Map)['id'], '340098');
  });
}
