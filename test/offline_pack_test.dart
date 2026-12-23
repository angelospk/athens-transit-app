// #59: the lines you care about work without a network. Their stops (static file), the stop index and
// 8 days of timetables are saved once a day; offline, today's timetable comes from the disk.
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/athens_time.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/offline_pack.dart';
import 'package:athens_transit/data/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

String day(int ahead) {
  final w = athensWall(DateTime.now().toUtc()).add(Duration(days: ahead));
  return '${w.year}-${w.month.toString().padLeft(2, '0')}-${w.day.toString().padLeft(2, '0')}';
}

void main() {
  late Directory dir;
  late List<String> asked;
  var online = true;

  Api api() => Api(
        cache: DiskCache(dir: dir),
        client: MockClient((r) async {
          if (!online) throw const SocketException('offline');
          asked.add(r.url.toString());
          final p = r.url.path;
          if (p.endsWith('/schedule')) {
            final d = r.url.queryParameters['date'] ?? day(0);
            return http.Response(jsonEncode({'line': '040', 'date': d, 'expired': false, 'directions': []}), 200);
          }
          if (p.contains('/static/') && p.endsWith('.json')) return http.Response.bytes(File('test/fixtures/lines-040.json').readAsBytesSync(), 200);
          if (p.endsWith('trips.json')) return http.Response(jsonEncode({'v': '1', 's': [], 'l': {}}), 200);
          return http.Response('{}', 404);
        }),
      );

  setUp(() {
    dir = Directory.systemTemp.createTempSync();
    asked = [];
    online = true;
  });

  test('a line is saved for 8 days, once a day; offline, today comes from the disk', () async {
    final a = api();
    expect(await prefetchOffline(a, {'040'}, cityId: 'athens'), isTrue);
    final days = asked.where((u) => u.contains('/schedule')).map((u) => Uri.parse(u).queryParameters['date']).toSet();
    expect(days, {for (var i = 0; i < 8; i++) day(i)});
    expect(asked.any((u) => u.endsWith('/static/v1/lines/040.json')), isTrue);

    asked.clear();
    expect(await prefetchOffline(a, {'040'}, cityId: 'athens'), isFalse); // the same day, the same lines: nothing
    expect(asked, isEmpty);

    online = false;
    final b = api(); // a new start of the app, no network
    expect((await b.lineSchedule('040'))?['date'], day(0));
    expect((await b.lineStatic('040')).variants, isNotEmpty);
    expect(b.net.value, isFalse);
  });

  test('a new line is fetched the same day; old days are deleted', () async {
    final a = api();
    await DiskCache(dir: dir).write('sched_040_2020-01-01', {'date': '2020-01-01'});
    await prefetchOffline(a, {'040'}, cityId: 'athens');
    expect(await DiskCache(dir: dir).read('sched_040_2020-01-01'), isNull);
    asked.clear();
    expect(await prefetchOffline(a, {'040', '550'}, cityId: 'athens'), isTrue);
    expect(asked.where((u) => u.contains('/550/schedule')).length, 8);
  });

  test('the network sign: down on a failed connection, up on the next answer', () async {
    final a = api();
    online = false;
    await expectLater(a.lineSchedule('999'), completion(isNull)); // nothing saved: null, not a throw
    expect(a.net.value, isFalse);
    online = true;
    await a.lineSchedule('040');
    expect(a.net.value, isTrue);
  });

  test('offlineLines includes recently visited lines and stops, capped', () async {
    SharedPreferences.setMockInitialValues({
      'search.recent.athens': jsonEncode([
        {'k': 'line', 'n': '040', 'd': '', 'l': '040', 'a': 0, 'o': 0, 'ls': []},
        {'k': 'stop', 'n': 'ΣΥΝΤΑΓΜΑ', 'd': '550, A3', 'a': 37.97, 'o': 23.73, 'ls': ['550', 'A3', 'X95']},
        {'k': 'place', 'n': 'Home', 'd': '', 'a': 37.97, 'o': 23.73, 'ls': []},
        {'k': 'stop', 'n': 'MANY', 'd': '', 'a': 37.97, 'o': 23.73, 'ls': [for (var i = 1; i <= 15; i++) 'L$i']},
      ]),
    });
    final prefs = await SharedPreferences.getInstance();
    final store = AppStore(prefs);
    store.toggleMyLine('025');

    final lines = offlineLines(store);
    expect(lines, containsAll(['025', '040', '550', 'A3', 'X95']));
    // 1 starred line + maxRecentOfflineLines (10) recent lines.
    expect(lines.length, 1 + maxRecentOfflineLines);
  });
}
