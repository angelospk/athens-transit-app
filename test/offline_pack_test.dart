// #59: the lines you care about work without a network. Their stops (static file), the stop index and
// 8 days of timetables are saved once a day; offline, today's timetable comes from the disk.
import 'dart:async';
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
        return http.Response(
          jsonEncode({
            'line': '040',
            'date': d,
            'expired': false,
            'directions': [],
          }),
          200,
        );
      }
      if (p.contains('/static/') && p.endsWith('.json'))
        return http.Response.bytes(
          File('test/fixtures/lines-040.json').readAsBytesSync(),
          200,
        );
      if (p.endsWith('trips.json'))
        return http.Response(jsonEncode({'v': '1', 's': [], 'l': {}}), 200);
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
    final days = asked
        .where((u) => u.contains('/schedule'))
        .map((u) => Uri.parse(u).queryParameters['date'])
        .toSet();
    expect(days, {for (var i = 0; i < 8; i++) day(i)});
    expect(asked.any((u) => u.endsWith('/static/v1/lines/040.json')), isTrue);

    asked.clear();
    expect(
      await prefetchOffline(a, {'040'}, cityId: 'athens'),
      isFalse,
    ); // the same day, the same lines: nothing
    expect(asked, isEmpty);

    online = false;
    final b = api(); // a new start of the app, no network
    expect((await b.lineSchedule('040'))?['date'], day(0));
    expect((await b.lineStatic('040')).variants, isNotEmpty);
    expect(b.net.value, isFalse);
  });

  test('a new line is fetched the same day; old days are deleted', () async {
    final a = api();
    await DiskCache(dir: dir)
        .write('sched_040_2020-01-01', {'date': '2020-01-01'});
    await prefetchOffline(a, {'040'}, cityId: 'athens');
    expect(await DiskCache(dir: dir).read('sched_040_2020-01-01'), isNull);
    asked.clear();
    expect(await prefetchOffline(a, {'040', '550'}, cityId: 'athens'), isTrue);
    expect(asked.where((u) => u.contains('/550/schedule')).length, 8);
  });

  test(
    'the network sign: down on a failed connection, up on the next answer',
    () async {
      final a = api();
      online = false;
      await expectLater(
        a.lineSchedule('999'),
        completion(isNull),
      ); // nothing saved: null, not a throw
      expect(a.net.value, isFalse);
      online = true;
      await a.lineSchedule('040');
      expect(a.net.value, isTrue);
    },
  );

  test(
    'offlineLines includes recently visited lines and stops, capped',
    () async {
      SharedPreferences.setMockInitialValues({
        'search.recent.athens': jsonEncode([
          {
            'k': 'line',
            'n': '040',
            'd': '',
            'l': '040',
            'a': 0,
            'o': 0,
            'ls': [],
          },
          {
            'k': 'stop',
            'n': 'ΣΥΝΤΑΓΜΑ',
            'd': '550, A3',
            'a': 37.97,
            'o': 23.73,
            'ls': ['550', 'A3', 'X95'],
          },
          {
            'k': 'place',
            'n': 'Home',
            'd': '',
            'a': 37.97,
            'o': 23.73,
            'ls': [],
          },
          {
            'k': 'stop',
            'n': 'MANY',
            'd': '',
            'a': 37.97,
            'o': 23.73,
            'ls': [for (var i = 1; i <= 15; i++) 'L$i'],
          },
        ]),
      });
      final prefs = await SharedPreferences.getInstance();
      final store = AppStore(prefs);
      store.toggleMyLine('025');

      final lines = offlineLines(store);
      expect(lines, containsAll(['025', '040', '550', 'A3', 'X95']));
      // 1 starred line + maxRecentOfflineLines (10) recent lines.
      expect(lines.length, 1 + maxRecentOfflineLines);
    },
  );

  test('benchmark & concurrency regression: 15 lines x 8 days at 20ms RTT stays bounded at <= 6 and > 1', () async {
    final lineFixture = File('test/fixtures/lines-040.json').readAsBytesSync();
    final lines = {
      for (var i = 1; i <= 15; i++) 'L${i.toString().padLeft(2, '0')}',
    };
    var inFlight = 0;
    var peakInFlight = 0;
    var totalReqs = 0;

    final a = Api(
      cache: DiskCache(dir: dir),
      client: MockClient((r) async {
        totalReqs++;
        inFlight++;
        if (inFlight > peakInFlight) peakInFlight = inFlight;
        try {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          final p = r.url.path;
          if (p.endsWith('/schedule')) {
            final d = r.url.queryParameters['date'] ?? day(0);
            final line = p.split('/').reversed.skip(1).first;
            return http.Response(
              jsonEncode({
                'line': line,
                'date': d,
                'expired': false,
                'directions': [],
              }),
              200,
            );
          }
          if (p.contains('/static/') && p.endsWith('.json')) {
            return http.Response.bytes(lineFixture, 200);
          }
          if (p.endsWith('trips.json')) {
            return http.Response(jsonEncode({'v': '1', 's': [], 'l': {}}), 200);
          }
          return http.Response('{}', 404);
        } finally {
          inFlight--;
        }
      }),
    );

    final sw = Stopwatch()..start();
    final ok = await prefetchOffline(a, lines, cityId: 'athens');
    sw.stop();

    // Emit benchmark metrics for verification logs.
    // ignore: avoid_print
    print(
      'OFFLINE_PACK_BENCHMARK: elapsed_ms=${sw.elapsedMilliseconds} '
      'total_http_reqs=$totalReqs peak_in_flight=$peakInFlight',
    );

    expect(ok, isTrue);
    expect(totalReqs, 1 + 15 * (1 + packDays)); // 136 requests
    expect(peakInFlight, greaterThan(1));
    expect(peakInFlight, lessThanOrEqualTo(offlinePackConcurrency));

    final mark = await a.readSaved('offline_pack') as Map?;
    expect(mark, isNotNull);
    expect((mark!['lines'] as List).toSet(), lines);
    for (final l in lines) {
      expect(await a.readSaved('sched_${l}_${day(0)}'), isNotNull);
    }
  });

  test('per-line failure isolation: HTTP 503 on one line does not block other lines', () async {
    final lineFixture = File('test/fixtures/lines-040.json').readAsBytesSync();
    final a = Api(
      cache: DiskCache(dir: dir),
      client: MockClient((r) async {
        asked.add(r.url.toString());
        final p = r.url.path;
        if (p.endsWith('/schedule')) {
          final d = r.url.queryParameters['date'] ?? day(0);
          final line = p.split('/').reversed.skip(1).first;
          if (line == 'BAD' && d == day(0)) {
            return http.Response(jsonEncode({'error': 'warming_up'}), 503);
          }
          return http.Response(
            jsonEncode({
              'line': line,
              'date': d,
              'expired': false,
              'directions': [],
            }),
            200,
          );
        }
        if (p.contains('/static/') && p.endsWith('.json')) {
          return http.Response.bytes(lineFixture, 200);
        }
        if (p.endsWith('trips.json')) {
          return http.Response(jsonEncode({'v': '1', 's': [], 'l': {}}), 200);
        }
        return http.Response('{}', 404);
      }),
    );

    expect(
      await prefetchOffline(a, {'040', 'BAD', '550'}, cityId: 'athens'),
      isTrue,
    );
    final mark = await a.readSaved('offline_pack') as Map?;
    expect(mark, isNotNull);
    final savedLines = (mark!['lines'] as List).toSet();
    expect(savedLines, {'040', '550'});
    expect(savedLines, isNot(contains('BAD')));
  });

  test(
    'cancelOfflinePack stops pending workers and skips writing offline_pack',
    () async {
      final lineFixture = File('test/fixtures/lines-040.json')
          .readAsBytesSync();
      final lines = {
        for (var i = 1; i <= 10; i++) 'C${i.toString().padLeft(2, '0')}',
      };
      var lineRequests = 0;
      var cancelled = false;

      final a = Api(
        cache: DiskCache(dir: dir),
        client: MockClient((r) async {
          final p = r.url.path;
          if (p.endsWith('trips.json')) {
            return http.Response(jsonEncode({'v': '1', 's': [], 'l': {}}), 200);
          }
          lineRequests++;
          if (!cancelled && lineRequests >= 2) {
            cancelled = true;
            cancelOfflinePack();
          }
          await Future<void>.delayed(const Duration(milliseconds: 10));
          if (p.endsWith('/schedule')) {
            final d = r.url.queryParameters['date'] ?? day(0);
            return http.Response(
              jsonEncode({
                'line': 'C01',
                'date': d,
                'expired': false,
                'directions': [],
              }),
              200,
            );
          }
          if (p.contains('/static/') && p.endsWith('.json')) {
            return http.Response.bytes(lineFixture, 200);
          }
          return http.Response('{}', 404);
        }),
      );

      expect(await prefetchOffline(a, lines, cityId: 'athens'), isFalse);
      // At most the initial bounded batch of workers should have dispatched before observing cancellation.
      expect(lineRequests, lessThan(lines.length * (1 + packDays)));
      expect(await a.readSaved('offline_pack'), isNull);
    },
  );

  test('expired sched_ keys are deleted in batches while current and future keys remain', () async {
    final cache = DiskCache(dir: dir);
    final a = api();
    final expiredKeys = [
      for (var i = 1; i <= 14; i++)
        'sched_L${i}_2020-01-${i.toString().padLeft(2, '0')}',
    ];
    for (final k in expiredKeys) {
      await a.writeSaved(k, {'date': k.substring(k.length - 10)});
    }
    final todayKey = 'sched_KEEP_${day(0)}';
    final futureKey = 'sched_KEEP_${day(2)}';
    await a.writeSaved(todayKey, {'date': day(0)});
    await a.writeSaved(futureKey, {'date': day(2)});

    expect(await prefetchOffline(a, {'040'}, cityId: 'athens'), isTrue);

    for (final k in expiredKeys) {
      expect(
        await a.readSaved(k),
        isNull,
        reason: '$k should have been deleted',
      );
    }
    expect(await a.readSaved(todayKey), isNotNull);
    expect(await a.readSaved(futureKey), isNotNull);
    expect(await cache.keys('sched_'), isNotEmpty);
  });

  test('offline trips gate returns false immediately without launching line requests', () async {
    final a = api();
    online = false;
    expect(await prefetchOffline(a, {'040', '550'}, cityId: 'athens'), isFalse);
    expect(asked, isEmpty);
    expect(await a.readSaved('offline_pack'), isNull);
  });

  test('overlapping prefetchOffline call queues as _pending and reruns after first finishes', () async {
    final lineFixture = File('test/fixtures/lines-040.json').readAsBytesSync();
    final firstTripsStarted = Completer<void>();
    final releaseFirstTrips = Completer<void>();
    final secondLineDone = Completer<void>();
    var tripsCalls = 0;

    final a = Api(
      cache: DiskCache(dir: dir),
      client: MockClient((r) async {
        final p = r.url.path;
        if (p.endsWith('trips.json')) {
          tripsCalls++;
          if (tripsCalls == 1) {
            firstTripsStarted.complete();
            await releaseFirstTrips.future;
          }
          return http.Response(jsonEncode({'v': '1', 's': [], 'l': {}}), 200);
        }
        if (p.endsWith('/schedule')) {
          final d = r.url.queryParameters['date'] ?? day(0);
          final line = p.split('/').reversed.skip(1).first;
          if (line == '550' &&
              d == day(packDays - 1) &&
              !secondLineDone.isCompleted) {
            // Let the response return; we'll poll for offline_pack below.
            scheduleMicrotask(() {
              if (!secondLineDone.isCompleted) secondLineDone.complete();
            });
          }
          return http.Response(
            jsonEncode({
              'line': line,
              'date': d,
              'expired': false,
              'directions': [],
            }),
            200,
          );
        }
        if (p.contains('/static/') && p.endsWith('.json')) {
          return http.Response.bytes(lineFixture, 200);
        }
        return http.Response('{}', 404);
      }),
    );

    final firstRun = prefetchOffline(a, {'040'}, cityId: 'athens');
    await firstTripsStarted.future;

    // Second call while first is busy should return false immediately and queue.
    final secondImmediate = await prefetchOffline(a, {
      '040',
      '550',
    }, cityId: 'athens');
    expect(secondImmediate, isFalse);

    releaseFirstTrips.complete();
    expect(await firstRun, isTrue);

    await secondLineDone.future.timeout(const Duration(seconds: 5));
    // Wait briefly for the queued run to persist offline_pack.
    Map? mark;
    for (var i = 0; i < 50; i++) {
      mark = await a.readSaved('offline_pack') as Map?;
      if (mark != null && (mark['lines'] as List).contains('550')) break;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(mark, isNotNull);
    expect((mark!['lines'] as List).toSet(), {'040', '550'});
  });
}
