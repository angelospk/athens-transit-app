import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/core/stats.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'memory_cache.dart';

class _CountingDiskCache extends DiskCache {
  _CountingDiskCache({super.dir});

  int reads = 0;

  @override
  Future<dynamic> read(String key) {
    reads++;
    return super.read(key);
  }
}

Map<String, dynamic> _completeAthensDayBase() {
  final j = jsonDecode(
    File('test/fixtures/stats_day.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  // stats_day.json has zero fixes in hours 5..7; fill service hours so generated days are complete.
  for (final h in j['hours'] as List) {
    final m = h as Map<String, dynamic>;
    if ((m['h'] as int) >= 5 && (m['fixes'] as int) == 0) {
      m['fixes'] = 1000;
    }
  }
  return j;
}

Map<String, dynamic> _dayJson(
  Map<String, dynamic> base,
  String date, {
  bool partial = false,
}) {
  final copy = Map<String, dynamic>.from(base)..['date'] = date;
  if (partial) {
    copy['hours'] = [
      for (final h in base['hours'] as List)
        {
          ...Map<String, dynamic>.from(h as Map),
          if ((h['h'] as int) == 12) 'fixes': 0,
        },
    ];
  }
  return copy;
}

List<String> _dateRange(DateTime startUtc, int count) => [
  for (var i = 0; i < count; i++)
    startUtc.add(Duration(days: i)).toIso8601String().substring(0, 10),
];

http.Response _jsonResponse(Object body, {int status = 200}) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );

void main() {
  final athensBase = _completeAthensDayBase();

  group('Api.storedDays 365-day benchmark & regression', () {
    test('fetches O(max) days with concurrency <= 6, zero warm disk decodes, and off-isolate disk reads', () async {
      final dates = _dateRange(DateTime.utc(2025, 10, 27), 365);
      final dayPayloads = <String, List<int>>{
        for (final d in dates)
          d: utf8.encode(jsonEncode(_dayJson(athensBase, d))),
      };
      final indexBytes = utf8.encode(jsonEncode({'version': 1, 'days': dates}));

      var dayRequests = 0;
      var activeRequests = 0;
      var peakConcurrency = 0;
      var transferredBytes = 0;

      final tempDir = Directory.systemTemp.createTempSync('stored_days_bench_');
      addTearDown(() => tempDir.deleteSync(recursive: true));
      final cache = _CountingDiskCache(dir: tempDir);

      http.Client makeClient() => MockClient((r) async {
        if (r.url.path.endsWith('/index.json')) {
          transferredBytes += indexBytes.length;
          return http.Response.bytes(
            indexBytes,
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        }
        final m = RegExp(r'/days/(\d{4}-\d{2}-\d{2})\.json$')
            .firstMatch(r.url.path);
        if (m == null) return http.Response('', 404);
        final date = m.group(1)!;
        dayRequests++;
        activeRequests++;
        if (activeRequests > peakConcurrency) {
          peakConcurrency = activeRequests;
        }
        await Future<void>.delayed(const Duration(milliseconds: 2));
        activeRequests--;
        final bytes = dayPayloads[date]!;
        transferredBytes += bytes.length;
        return http.Response.bytes(
          bytes,
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final api = Api(cache: cache, client: makeClient());

      final coldSw = Stopwatch()..start();
      final coldDays = await api.storedDays();
      coldSw.stop();

      final coldDayRequests = dayRequests;
      final coldPeakConcurrency = peakConcurrency;
      final coldTransferredBytes = transferredBytes;

      // Warm repeat on the same Api instance: 0 disk decodes, 0 network requests.
      cache.reads = 0;
      final warmSw = Stopwatch()..start();
      final warmDays = await api.storedDays();
      warmSw.stop();

      expect(coldDays, hasLength(longDays));
      expect(warmDays, hasLength(longDays));
      expect(coldDays.first.date, dates[dates.length - longDays]);
      expect(coldDays.last.date, dates.last);
      expect(
        [for (final d in warmDays) d.date],
        [for (final d in coldDays) d.date],
      );

      // Acceptance criteria & O(H) regression guards.
      expect(
        coldDayRequests,
        lessThanOrEqualTo(30),
        reason: 'cold load at 365 days must issue at most 30 day requests',
      );
      expect(
        coldDayRequests,
        lessThanOrEqualTo(longDays + 6),
        reason: 'regression guard: must not fetch more than max + 1 batch',
      );
      expect(
        coldPeakConcurrency,
        lessThanOrEqualTo(6),
        reason: 'peak concurrency must be bounded to 6',
      );
      expect(
        coldTransferredBytes,
        lessThan(2 * 1024 * 1024),
        reason: 'transferred bytes must scale with O(max), not 365 days',
      );
      expect(
        cache.reads,
        0,
        reason: 'warm repeat must not decode any disk files',
      );
      expect(
        dayRequests,
        coldDayRequests,
        reason: 'warm repeat must not issue any day network requests',
      );
      expect(
        warmSw.elapsedMilliseconds,
        lessThan(50),
        reason: 'warm repeat must complete immediately from memory',
      );

      // A new Api instance sharing the same DiskCache reads the 28 days off-isolate from disk with 0 day network requests.
      cache.reads = 0;
      final secondApi = Api(cache: cache, client: makeClient());
      final diskDays = await secondApi.storedDays();
      expect(diskDays, hasLength(longDays));
      expect(diskDays.first.date, dates[dates.length - longDays]);
      expect(diskDays.last.date, dates.last);
      expect(
        dayRequests,
        coldDayRequests,
        reason: 'disk-cached days must not be re-fetched over the network',
      );
      expect(cache.reads, lessThanOrEqualTo(30));
    });
  });

  group('Api.storedDays behavior', () {
    test('returns oldest-first order, deduplicates dates, ignores invalid index entries, and respects max', () async {
      final dates = _dateRange(DateTime.utc(2026, 10, 1), 15);
      final asked = <String>[];
      final api = Api(
        cache: MemoryCache(),
        client: MockClient((r) async {
          if (r.url.path.endsWith('/index.json')) {
            // Unsorted, with duplicates and non-date entries.
            return _jsonResponse({
              'version': 1,
              'days': [
                dates[5],
                'not-a-date',
                42,
                ...dates.reversed,
                dates.last,
              ],
            });
          }
          final date = RegExp(r'/days/(\d{4}-\d{2}-\d{2})\.json$')
              .firstMatch(r.url.path)!
              .group(1)!;
          asked.add(date);
          return _jsonResponse(_dayJson(athensBase, date));
        }),
      );

      final days = await api.storedDays(max: 5);
      expect([for (final d in days) d.date], dates.sublist(10, 15));
      expect(asked.length, lessThanOrEqualTo(5 + 6));
      expect(await api.storedDays(max: 0), isEmpty);
    });

    test('skips 404, malformed JSON, invalid payload, and partial days and backfills across batches', () async {
      final dates = _dateRange(DateTime.utc(2026, 10, 1), 25);
      // Among the newest 14 dates (indices 11..24), inject 4 broken/partial days across batches.
      final missing404 = dates[24];
      final malformed = dates[22];
      final invalidDate = dates[18];
      final partialDay = dates[15];
      final asked = <String>[];

      final api = Api(
        cache: MemoryCache(),
        client: MockClient((r) async {
          if (r.url.path.endsWith('/index.json')) {
            return _jsonResponse({'version': 1, 'days': dates});
          }
          final date = RegExp(r'/days/(\d{4}-\d{2}-\d{2})\.json$')
              .firstMatch(r.url.path)!
              .group(1)!;
          asked.add(date);
          if (date == missing404) return http.Response('', 404);
          if (date == malformed) return http.Response('{not valid json', 200);
          if (date == invalidDate) {
            return _jsonResponse(_dayJson(athensBase, '1999-01-01'));
          }
          if (date == partialDay) {
            return _jsonResponse(_dayJson(athensBase, date, partial: true));
          }
          return _jsonResponse(_dayJson(athensBase, date));
        }),
      );

      final days = await api.storedDays(max: 10);
      final expected = [
        for (final d in dates.sublist(11, 25))
          if (d != missing404 &&
              d != malformed &&
              d != invalidDate &&
              d != partialDay)
            d,
      ];
      expect(expected, hasLength(10));
      expect([for (final d in days) d.date], expected);
      // Should not have fetched the oldest unused days (indices 0..10).
      expect(asked, isNot(contains(dates.first)));
      expect(asked, isNot(contains(dates[10])));
    });

    test(
      'skips malformed day payloads where by_line is not a List and backfills',
      () async {
        final dates = _dateRange(DateTime.utc(2026, 10, 1), 10);
        final badMapDay = dates[9];
        final badStringDay = dates[7];
        final cache = MemoryCache();

        final api = Api(
          cache: cache,
          client: MockClient((r) async {
            if (r.url.path.endsWith('/index.json')) {
              return _jsonResponse({'version': 1, 'days': dates});
            }
            final date = RegExp(r'/days/(\d{4}-\d{2}-\d{2})\.json$')
                .firstMatch(r.url.path)!
                .group(1)!;
            if (date == badMapDay) {
              final j = _dayJson(athensBase, date)..['by_line'] = {'040': 1};
              return _jsonResponse(j);
            }
            if (date == badStringDay) {
              final j = _dayJson(athensBase, date)..['by_line'] = 'invalid';
              return _jsonResponse(j);
            }
            return _jsonResponse(_dayJson(athensBase, date));
          }),
        );

        final days = await api.storedDays(max: 5);
        final expected = [
          for (final d in dates.sublist(3, 10))
            if (d != badMapDay && d != badStringDay) d,
        ];
        expect(expected, hasLength(5));
        expect([for (final d in days) d.date], expected);
        expect(await cache.read('stats_day_$badMapDay'), isNull);
        expect(await cache.read('stats_day_$badStringDay'), isNull);
      },
    );

    test('preserves citybus prefix stripping, city-scoped disk keys, and citybus complete rules', () async {
      final patrasRaw = jsonDecode(
        File('test/fixtures/citybus_patras_day_2026-12-02.json')
            .readAsStringSync(),
      ) as Map<String, dynamic>;
      final t0 = (patrasRaw['first_fix'] as int) - 1;
      final tempDir = Directory.systemTemp.createTempSync(
        'stored_days_patras_',
      );
      addTearDown(() => tempDir.deleteSync(recursive: true));
      final cache = DiskCache(dir: tempDir);
      var dayFetches = 0;

      MockClient makeClient() => MockClient((r) async {
        if (r.url.path.endsWith('/index.json')) {
          return _jsonResponse({
            'version': 1,
            'days': ['2026-12-01', '2026-12-02'],
          });
        }
        dayFetches++;
        final date = RegExp(r'/days/(\d{4}-\d{2}-\d{2})\.json$')
            .firstMatch(r.url.path)!
            .group(1)!;
        final j = Map<String, dynamic>.from(patrasRaw)..['date'] = date;
        final midnight =
            t0 +
            DateTime.parse('${date}T00:00:00Z')
                .difference(DateTime.parse('2026-12-02T00:00:00Z'))
                .inSeconds;
        final first = date == '2026-12-02' ? 14.0 : 6.0;
        j['first_fix'] = midnight + (first * 3600).round();
        j['last_fix'] = midnight + 21 * 3600;
        j['hours'] = [
          for (final h in patrasRaw['hours'] as List)
            {
              ...Map<String, dynamic>.from(h as Map),
              'fixes': (h['h'] as int) < first || (h['h'] as int) > 21
                  ? 0
                  : 100,
            },
        ];
        return _jsonResponse(j);
      });

      final api1 = Api(city: City.patras, cache: cache, client: makeClient());
      final days1 = await api1.storedDays();
      expect([for (final d in days1) d.date], ['2026-12-01']);
      expect(days1.single.byLine.first.line, '101');
      // Verify city-scoped disk key is written for the complete day, and not for the partial day.
      expect(await cache.read('patras_stats_day_2026-12-01'), isNotNull);
      expect(await cache.read('patras_stats_day_2026-12-02'), isNull);

      // A fresh Api reading from the same DiskCache also strips the prefix off-isolate.
      final api2 = Api(city: City.patras, cache: cache, client: makeClient());
      final days2 = await api2.storedDays();
      expect([for (final d in days2) d.date], ['2026-12-01']);
      expect(days2.single.byLine.first.line, '101');
      // 2026-12-01 came from disk; only the uncached partial 2026-12-02 was requested.
      expect(dayFetches, 3);
    });

    test('propagates non-404 ApiError and network exceptions and never caches failed requests', () async {
      final dates = _dateRange(DateTime.utc(2026, 10, 1), 3);
      var mode = '500';
      var dayHits = 0;

      final api = Api(
        cache: MemoryCache(),
        client: MockClient((r) async {
          if (r.url.path.endsWith('/index.json')) {
            if (mode == 'offline_index') {
              throw const SocketException('offline');
            }
            return _jsonResponse({'version': 1, 'days': dates});
          }
          dayHits++;
          if (mode == '500') return http.Response('server error', 500);
          if (mode == 'offline_day') throw const SocketException('offline');
          final date = RegExp(r'/days/(\d{4}-\d{2}-\d{2})\.json$')
              .firstMatch(r.url.path)!
              .group(1)!;
          return _jsonResponse(_dayJson(athensBase, date));
        }),
      );

      await expectLater(
        api.storedDays(),
        throwsA(isA<ApiError>().having((e) => e.status, 'status', 500)),
      );

      mode = 'offline_day';
      await expectLater(api.storedDays(), throwsA(isA<SocketException>()));

      mode = 'offline_index';
      await expectLater(api.storedDays(), throwsA(isA<SocketException>()));

      mode = 'ok';
      final before = dayHits;
      final days = await api.storedDays();
      expect([for (final d in days) d.date], dates);
      expect(dayHits - before, 3);
    });

    test('clearCache invalidates storedDays and per-day memory caches and does not persist null days', () async {
      final dates = _dateRange(DateTime.utc(2026, 10, 1), 3);
      var indexHits = 0;
      var dayHits = 0;
      var newestMissing = true;

      final api = Api(
        cache: MemoryCache(),
        client: MockClient((r) async {
          if (r.url.path.endsWith('/index.json')) {
            indexHits++;
            return _jsonResponse({'version': 1, 'days': dates});
          }
          dayHits++;
          final date = RegExp(r'/days/(\d{4}-\d{2}-\d{2})\.json$')
              .firstMatch(r.url.path)!
              .group(1)!;
          if (date == dates.last && newestMissing) {
            return http.Response('', 404);
          }
          return _jsonResponse(_dayJson(athensBase, date));
        }),
      );

      final first = await api.storedDays();
      expect([for (final d in first) d.date], dates.sublist(0, 2));
      expect(indexHits, 1);
      expect(dayHits, 3);

      // Warm repeat hits memory cache.
      final repeat = await api.storedDays();
      expect([for (final d in repeat) d.date], dates.sublist(0, 2));
      expect(indexHits, 1);
      expect(dayHits, 3);

      // clearCache drops memory & disk caches; previously-404 day is now picked up.
      newestMissing = false;
      await api.clearCache();
      final afterClear = await api.storedDays();
      expect([for (final d in afterClear) d.date], dates);
      expect(indexHits, 2);
      expect(dayHits, 6);
    });

    test('coalesces concurrent storedDays calls and reuses per-day cache across different max values', () async {
      final dates = _dateRange(DateTime.utc(2026, 10, 1), 10);
      final gate = Completer<void>();
      var indexHits = 0;
      final dayHitCounts = <String, int>{};

      final api = Api(
        cache: MemoryCache(),
        client: MockClient((r) async {
          if (r.url.path.endsWith('/index.json')) {
            indexHits++;
            await gate.future;
            return _jsonResponse({'version': 1, 'days': dates});
          }
          final date = RegExp(r'/days/(\d{4}-\d{2}-\d{2})\.json$')
              .firstMatch(r.url.path)!
              .group(1)!;
          dayHitCounts[date] = (dayHitCounts[date] ?? 0) + 1;
          return _jsonResponse(_dayJson(athensBase, date));
        }),
      );

      // Three concurrent callers (StatsScreen, LineSpeed, LineReliability) share one in-flight load.
      final f1 = api.storedDays(max: 4);
      final f2 = api.storedDays(max: 4);
      final f3 = api.storedDays(max: 4);
      expect(identical(f1, f2), isTrue);
      expect(identical(f2, f3), isTrue);

      gate.complete();
      final results = await Future.wait([f1, f2, f3]);
      for (final r in results) {
        expect([for (final d in r) d.date], dates.sublist(6, 10));
      }
      expect(indexHits, 1);
      expect(dayHitCounts.values.every((c) => c == 1), isTrue);
      expect(dayHitCounts.length, 4);

      // Requesting a larger window reuses the 4 in-memory DayStats without re-fetching them.
      final wider = await api.storedDays(max: 8);
      expect([for (final d in wider) d.date], dates.sublist(2, 10));
      expect(indexHits, 2);
      expect(dayHitCounts.length, 8);
      expect(dayHitCounts.values.every((c) => c == 1), isTrue);
    });
  });

  group('Api.qualityDayOn unified DiskCache & in-flight deduplication', () {
    test('benchmark: 0 HTTP fetches on cold-restart 7-day qualityDayOn (Athens & Patras) and 10-day qualityDayOn after storedDays(max: 10)', () async {
      // Athens: real fixture (~48 KB) with complete service hours.
      final athensDates = _dateRange(DateTime.utc(2026, 10, 1), 10);
      final athensPayloads = <String, List<int>>{
        for (final d in athensDates)
          d: utf8.encode(jsonEncode(_dayJson(athensBase, d))),
      };
      final athensIndexBytes = utf8.encode(
        jsonEncode({'version': 1, 'days': athensDates}),
      );

      final athensDir = Directory.systemTemp.createTempSync(
        'quality_day_bench_athens_',
      );
      addTearDown(() => athensDir.deleteSync(recursive: true));
      final athensCache = _CountingDiskCache(dir: athensDir);

      var httpFetches = 0;
      var transferredBytes = 0;

      MockClient makeAthensClient() => MockClient((r) async {
        if (r.url.path.endsWith('/index.json')) {
          return http.Response.bytes(
            athensIndexBytes,
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        }
        final m = RegExp(r'/days/(\d{4}-\d{2}-\d{2})\.json$')
            .firstMatch(r.url.path);
        if (m == null) return http.Response('', 404);
        final bytes = athensPayloads[m.group(1)!]!;
        httpFetches++;
        transferredBytes += bytes.length;
        return http.Response.bytes(
          bytes,
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      });

      // Session 1: populate 7 days via qualityDayOn.
      final s1 = Api(cache: athensCache, client: makeAthensClient());
      final weekDates = athensDates.sublist(3, 10);
      final s1Week = await Future.wait(weekDates.map(s1.qualityDayOn));
      expect(s1Week.every((d) => d != null), isTrue);
      expect(httpFetches, 7);
      expect(transferredBytes, greaterThan(300 * 1024));

      // Session 2 (cold restart, fresh Api sharing DiskCache): 0 HTTP fetches, 0 bytes.
      httpFetches = 0;
      transferredBytes = 0;
      athensCache.reads = 0;
      final s2 = Api(cache: athensCache, client: makeAthensClient());
      final s2Week = await Future.wait(weekDates.map(s2.qualityDayOn));
      expect([for (final d in s2Week) d?['date']], weekDates);
      expect(httpFetches, 0);
      expect(transferredBytes, 0);
      expect(athensCache.reads, 7);

      // Cross-feature: storedDays(max: 10) populates DiskCache, then 10-day qualityDayOn issues 0 HTTP fetches.
      final crossDir = Directory.systemTemp.createTempSync(
        'quality_day_bench_cross_',
      );
      addTearDown(() => crossDir.deleteSync(recursive: true));
      final crossCache = _CountingDiskCache(dir: crossDir);
      httpFetches = 0;
      transferredBytes = 0;

      final s3 = Api(cache: crossCache, client: makeAthensClient());
      final stored = await s3.storedDays(max: 10);
      expect(stored, hasLength(10));
      expect(httpFetches, 10);

      httpFetches = 0;
      transferredBytes = 0;
      final quality10 = await Future.wait(athensDates.map(s3.qualityDayOn));
      expect([for (final d in quality10) d?['date']], athensDates);
      expect(httpFetches, 0);
      expect(transferredBytes, 0);

      // Patras citybus fixture (~9 KB): cold-restart 7-day qualityDayOn issues 0 HTTP fetches & strips prefix.
      final patrasRaw = jsonDecode(
        File('test/fixtures/citybus_patras_day_2026-12-02.json')
            .readAsStringSync(),
      ) as Map<String, dynamic>;
      final patrasDates = _dateRange(DateTime.utc(2026, 12, 1), 7);
      final patrasPayloads = <String, List<int>>{
        for (final d in patrasDates)
          d: utf8.encode(
            jsonEncode(Map<String, dynamic>.from(patrasRaw)..['date'] = d),
          ),
      };
      final patrasDir = Directory.systemTemp.createTempSync(
        'quality_day_bench_patras_',
      );
      addTearDown(() => patrasDir.deleteSync(recursive: true));
      final patrasCache = _CountingDiskCache(dir: patrasDir);

      var patrasFetches = 0;
      var patrasBytes = 0;
      MockClient makePatrasClient() => MockClient((r) async {
        final m = RegExp(r'/days/(\d{4}-\d{2}-\d{2})\.json$')
            .firstMatch(r.url.path);
        if (m == null) return http.Response('', 404);
        final bytes = patrasPayloads[m.group(1)!]!;
        patrasFetches++;
        patrasBytes += bytes.length;
        return http.Response.bytes(
          bytes,
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final p1 = Api(
        city: City.patras,
        cache: patrasCache,
        client: makePatrasClient(),
      );
      final p1Week = await Future.wait(patrasDates.map(p1.qualityDayOn));
      expect(p1Week.every((d) => d != null), isTrue);
      expect((p1Week.first!['by_line'] as List).first['line'], '101');
      expect(patrasFetches, 7);

      patrasFetches = 0;
      patrasBytes = 0;
      final p2 = Api(
        city: City.patras,
        cache: patrasCache,
        client: makePatrasClient(),
      );
      final p2Week = await Future.wait(patrasDates.map(p2.qualityDayOn));
      expect([for (final d in p2Week) d?['date']], patrasDates);
      expect((p2Week.first!['by_line'] as List).first['line'], '101');
      expect(patrasFetches, 0);
      expect(patrasBytes, 0);
    });

    test('qualityDayOn writes valid complete days to _key(stats_day_date) and fresh Api reads from DiskCache', () async {
      final patrasRaw = jsonDecode(
        File('test/fixtures/citybus_patras_day_2026-12-02.json')
            .readAsStringSync(),
      ) as Map<String, dynamic>;
      final tempDir = Directory.systemTemp.createTempSync(
        'quality_day_persist_',
      );
      addTearDown(() => tempDir.deleteSync(recursive: true));
      final cache = DiskCache(dir: tempDir);

      var fetches = 0;
      MockClient makeClient() => MockClient((r) async {
        fetches++;
        return _jsonResponse(patrasRaw);
      });

      final api1 = Api(city: City.patras, cache: cache, client: makeClient());
      final d1 = await api1.qualityDayOn('2026-12-02');
      expect(d1, isNotNull);
      expect((d1!['by_line'] as List).first['line'], '101');
      expect(fetches, 1);

      // DiskCache stores raw unmutated bytes under city-scoped stats_day_ key.
      final diskEntry = await cache.read(
        'patras_stats_day_2026-12-02',
      ) as Map<String, dynamic>?;
      expect(diskEntry, isNotNull);
      expect((diskEntry!['by_line'] as List).first['line'], 'pat:101');

      // Fresh Api sharing the same DiskCache reads with 0 HTTP fetches and strips prefix.
      final api2 = Api(city: City.patras, cache: cache, client: makeClient());
      final d2 = await api2.qualityDayOn('2026-12-02');
      expect(d2, isNotNull);
      expect((d2!['by_line'] as List).first['line'], '101');
      expect(fetches, 1);
    });

    test('concurrent storedDays and qualityDayOn for the same uncached date trigger only 1 HTTP request', () async {
      const date = '2026-10-15';
      final gate = Completer<void>();
      var dayFetches = 0;

      final api = Api(
        cache: MemoryCache(),
        client: MockClient((r) async {
          if (r.url.path.endsWith('/index.json')) {
            return _jsonResponse({
              'version': 1,
              'days': [date],
            });
          }
          if (r.url.path.endsWith('/days/$date.json')) {
            dayFetches++;
            await gate.future;
            return _jsonResponse(_dayJson(athensBase, date));
          }
          return http.Response('', 404);
        }),
      );

      final qualityFuture = api.qualityDayOn(date);
      final storedFuture = api.storedDays(max: 1);
      // Yield microtasks so both callers enter the shared in-flight day load.
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(dayFetches, 1);

      gate.complete();
      final quality = await qualityFuture;
      final stored = await storedFuture;

      expect(dayFetches, 1);
      expect(quality?['date'], date);
      expect([for (final d in stored) d.date], [date]);
    });

    test('partial day with version == 1 and matching date is returned by qualityDayOn with stripped prefixes without caching to disk', () async {
      final patrasRaw = jsonDecode(
        File('test/fixtures/citybus_patras_day_2026-12-02.json')
            .readAsStringSync(),
      ) as Map<String, dynamic>;
      final t0 = (patrasRaw['first_fix'] as int) - 1;
      // Build a partial citybus day (14:00-21:00, span < 10h) with version == 1 and matching date.
      final partialDay = Map<String, dynamic>.from(patrasRaw)
        ..['date'] = '2026-12-02'
        ..['first_fix'] = t0 + 14 * 3600
        ..['last_fix'] = t0 + 21 * 3600
        ..['hours'] = [
          for (final h in patrasRaw['hours'] as List)
            {
              ...Map<String, dynamic>.from(h as Map),
              'fixes': (h['h'] as int) < 14 || (h['h'] as int) > 21 ? 0 : 100,
            },
        ];

      final cache = MemoryCache();
      final api = Api(
        city: City.patras,
        cache: cache,
        client: MockClient((r) async {
          if (r.url.path.endsWith('/index.json')) {
            return _jsonResponse({
              'version': 1,
              'days': ['2026-12-02'],
            });
          }
          return _jsonResponse(partialDay);
        }),
      );

      final q = await api.qualityDayOn('2026-12-02');
      expect(q, isNotNull);
      expect(q!['date'], '2026-12-02');
      expect((q['by_line'] as List).first['line'], '101');
      expect(
        ((q['origin_otp'] as Map)['by_line'] as List).first['line'],
        '101',
      );
      // Must NOT be persisted under stats_day_ on disk.
      expect(await cache.read('patras_stats_day_2026-12-02'), isNull);
      // storedDays still skips partial days.
      expect(await api.storedDays(), isEmpty);
    });

    test('404 and malformed JSON return null without caching; non-404 errors throw and retry; city.stats == false returns null', () async {
      const date = '2026-10-20';
      var mode = '404';
      var fetches = 0;
      final cache = MemoryCache();

      final api = Api(
        cache: cache,
        client: MockClient((r) async {
          fetches++;
          if (mode == '404') return http.Response('', 404);
          if (mode == 'malformed') return http.Response('{not json', 200);
          if (mode == '500') return http.Response('err', 500);
          if (mode == 'offline') throw const SocketException('offline');
          return _jsonResponse(_dayJson(athensBase, date));
        }),
      );

      // 404 -> null, not cached, retried next time.
      expect(await api.qualityDayOn(date), isNull);
      expect(await cache.read('stats_day_$date'), isNull);
      expect(fetches, 1);

      // FormatException -> null, not cached, retried next time.
      mode = 'malformed';
      expect(await api.qualityDayOn(date), isNull);
      expect(await cache.read('stats_day_$date'), isNull);
      expect(fetches, 2);

      // 500 -> throws ApiError, not cached.
      mode = '500';
      await expectLater(
        api.qualityDayOn(date),
        throwsA(isA<ApiError>().having((e) => e.status, 'status', 500)),
      );
      expect(await cache.read('stats_day_$date'), isNull);
      expect(fetches, 3);

      // SocketException -> throws, not cached.
      mode = 'offline';
      await expectLater(
        api.qualityDayOn(date),
        throwsA(isA<SocketException>()),
      );
      expect(await cache.read('stats_day_$date'), isNull);
      expect(fetches, 4);

      // Subsequent retry succeeds and caches on disk.
      mode = 'ok';
      final ok = await api.qualityDayOn(date);
      expect(ok?['date'], date);
      expect(fetches, 5);
      expect(await cache.read('stats_day_$date'), isNotNull);

      // Session memory cache serves repeat without network.
      expect((await api.qualityDayOn(date))?['date'], date);
      expect(fetches, 5);

      // clearCache drops qualityDayOn memory & disk cache.
      await api.clearCache();
      expect((await api.qualityDayOn(date))?['date'], date);
      expect(fetches, 6);

      // Timetable-only city (city.stats == false) returns null immediately without network.
      var dramaHits = 0;
      final dramaApi = Api(
        city: City.drama,
        cache: MemoryCache(),
        client: MockClient((_) async {
          dramaHits++;
          return http.Response('', 500);
        }),
      );
      expect(await dramaApi.qualityDay(), isNull);
      expect(await dramaApi.qualityDayOn(date), isNull);
      expect(dramaHits, 0);
    });
  });
}
