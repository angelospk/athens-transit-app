import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/stats.dart';
import 'package:athens_transit/data/api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'memory_cache.dart';

void main() {
  final day = DayStats.fromJson(jsonDecode(File('test/fixtures/stats_day.json').readAsStringSync()) as Map<String, dynamic>);

  test('stats clears saved stats on HTTP 404; offline and other failures keep the disk copy', () async {
    final body = File('test/fixtures/stats_day.json').readAsStringSync();
    var answer = 'ok';
    var hits = 0;
    final api = Api(
      client: MockClient((r) async {
        hits++;
        if (answer == 'ok') return http.Response(body, 200, headers: {'content-type': 'application/json; charset=utf-8'});
        if (answer == '404') return http.Response('', 404);
        if (answer == '500') return http.Response('', 500);
        throw http.ClientException('offline', r.url);
      }),
      cache: MemoryCache(),
    );
    expect((await api.stats()).date, '2026-10-26');
    expect(hits, 1);
    expect(await api.readSaved('stats'), isNotNull);

    answer = 'offline';
    expect((await api.stats()).date, '2026-10-26', reason: 'offline falls back to the disk copy');
    expect(hits, 2);

    answer = '500';
    expect((await api.stats()).date, '2026-10-26', reason: 'a non-404 failure also falls back');
    expect(hits, 3);

    answer = '404';
    await expectLater(api.stats(), throwsA(isA<ApiError>().having((e) => e.status, 'status', 404)));
    expect(hits, 4);
    expect(await api.readSaved('stats'), isNull, reason: 'a 404 clears the saved copy');

    answer = 'offline';
    await expectLater(api.stats(), throwsA(isA<http.ClientException>()), reason: 'no stale copy is served after a 404');
  });

  test('a day reads the totals and 24 hours', () {
    expect(day.date, '2026-10-26');
    expect(day.vehicles, 1222);
    expect(day.lines, 278);
    expect(day.hours, hasLength(24));
    expect(day.hours[9].vehicles, 1056);
  });

  test('the day speed is pooled: all metres over all seconds', () {
    expect(day.kmh, closeTo(12.94, .01));
  });

  test('slowest and fastest lines need 15 vehicle-hours, and a line is never in both', () {
    final r = ranking(day, 5);
    expect([for (final x in r.slow) x.line], ['2', '4', '214', '230', '035']);
    expect([for (final x in r.fast) x.line], ['Χ93', 'Χ95', '122', 'Χ96', '304']);
    expect(r.slow.first.kmh, closeTo(7.4, .05));
  });

  test('trips that ran out of the measured ones, the worst lines and the unseen ones', () {
    final s = tripShare(day)!;
    expect(s.share, closeTo(.7146, .0001));
    expect(s.run, 10765);
    expect(s.measured, 15064);
    expect(s.expired, isTrue);
    expect([for (final w in s.worst) w.line], ['124', '906', '164', '036', '522']);
    expect(s.worst.first.missed, 28);
    expect(s.worst.first.measured, 34);
    expect(s.unseen, 6);
  });

  test('a day without trips has no share', () {
    final j = jsonDecode(File('test/fixtures/stats_day.json').readAsStringSync()) as Map<String, dynamic>..remove('trips');
    expect(tripShare(DayStats.fromJson(j)), isNull);
  });
}
