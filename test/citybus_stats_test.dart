// Statistics in the citybus.gr cities: each city's own folder of the stats branch, day files whose line ids carry
// the city code («pat:101»), no `trips` / `headways`, and the sparse-line pill (on-time share of an origin_otp row).
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/core/quality.dart';
import 'package:athens_transit/core/stats.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

// A real day file of Patras (stats/v1/patras/days/2026-12-02.json, kept whole: 9 KB).
const _fixture = 'test/fixtures/citybus_patras_day_2026-12-02.json';
Map<String, dynamic> _raw() => jsonDecode(File(_fixture).readAsStringSync()) as Map<String, dynamic>;

void main() {
  const base = 'https://raw.githubusercontent.com/angelospk/staseis-rt/stats/v1';

  test('a citybus city\'s statistics are in v1/<slug>; a timetable-only city has none', () {
    expect(statsBaseOf(City.patras), '$base/patras');
    expect(statsBaseOf(City.heraklion), '$base/heraklion');
    expect(City.patras.stats, isTrue);
    expect(City.drama.stats, isFalse);
  });

  test('DayStats reads a citybus day file: no trips, no start delays, line ids with the city code', () {
    final d = DayStats.fromJson(_raw());
    expect(d.date, '2026-12-02');
    expect(d.hours, hasLength(24));
    expect(d.trips, isNull);
    expect(tripShare(d), isNull);
    expect(d.kmh, isNotNull);
    expect(d.byLine.first.line, 'pat:101');
    expect(complete(d), isTrue);
    expect(validDay(_raw(), '2026-12-02'), isTrue);
  });

  group('a citybus day is partial by its own span, not by fixed hours (review round 2)', () {
    // 00:00 of the fixture's day in Athens (UTC+2); `first` and `last` are the fix times as hours on that day.
    final t0 = (_raw()['first_fix'] as int) - 1; // the fixture's first fix is 00:00:01
    DayStats day({double first = 5, double last = 23, Set<int> empty = const {}}) {
      final j = _raw();
      j['first_fix'] = t0 + (first * 3600).round();
      j['last_fix'] = t0 + (last * 3600).round();
      final hours = j['hours'] as List;
      for (final h in hours) {
        final n = (h as Map)['h'] as int;
        h['fixes'] = (n < first.floor() || n > last.floor() || empty.contains(n)) ? 0 : 100;
      }
      return DayStats.fromJson(j);
    }

    test('the real day file of Patras is a whole day', () {
      expect(complete(DayStats.fromJson(_raw()), citybus: true), isTrue);
    });

    test('a day from 06:10 to 19:33 (Chios, 1 Dec) is a whole day', () {
      final d = day(first: 6 + 10 / 60, last: 19 + 33 / 60);
      expect(complete(d, citybus: true), isTrue);
      expect(gaps(d, citybus: true), isEmpty);
    });

    test('a day from 06:00 to 14:00 is partial: a span under 10 hours', () {
      final d = day(first: 6, last: 14);
      expect(complete(d, citybus: true), isFalse);
      expect(gaps(d, citybus: true), isNotEmpty);
    });

    test('10 hours is the edge: 06:00-16:00 is whole, 06:00-15:30 is partial', () {
      expect(complete(day(first: 6, last: 16), citybus: true), isTrue);
      expect(complete(day(first: 6, last: 15.5), citybus: true), isFalse);
    });

    test('a late day (10:00-23:00) is whole when its span is long enough', () {
      expect(complete(day(first: 10, last: 23), citybus: true), isTrue);
    });

    test('the same day is partial under the Athens rule (service 05:00-24:00): Athens and Thessaloniki keep it', () {
      final d = day(first: 6, last: 22);
      expect(complete(d), isFalse);
      expect(complete(d, citybus: false), isFalse);
      expect(complete(d, citybus: true), isTrue);
    });

    test('an hour from 05:00 between the first and the last fix without a fix is partial; before 05:00 it is not', () {
      expect(gaps(day(first: 6, last: 21, empty: {12}), citybus: true), [12]);
      expect(complete(day(first: 0, last: 23, empty: {1, 2, 3, 4}), citybus: true), isTrue);
    });

    test('a day without a fix is partial', () {
      final j = _raw()..['fixes'] = 0;
      expect(complete(DayStats.fromJson(j), citybus: true), isFalse);
    });

    test('the Api of a citybus city keeps a 06:00-21:00 day and drops one that runs 14:00-21:00', () async {
      final api = Api(
        city: City.patras,
        cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
        client: MockClient((r) async {
          if (r.url.path.endsWith('/index.json')) {
            return http.Response(jsonEncode({'version': 1, 'days': ['2026-12-01', '2026-12-02']}), 200);
          }
          final date = RegExp(r'(\d{4}-\d{2}-\d{2})\.json$').firstMatch(r.url.path)!.group(1)!;
          final j = _raw()..['date'] = date;
          // Fix times of the requested date, from its own midnight.
          final midnight = t0 + (DateTime.parse('${date}T00:00:00Z').difference(DateTime.parse('2026-12-02T00:00:00Z')).inSeconds);
          final first = date == '2026-12-02' ? 14.0 : 6.0;
          j['first_fix'] = midnight + (first * 3600).round();
          j['last_fix'] = midnight + 21 * 3600;
          for (final h in j['hours'] as List) {
            final n = (h as Map)['h'] as int;
            h['fixes'] = n < first || n > 21 ? 0 : 100;
          }
          return http.Response(jsonEncode(j), 200, headers: {'content-type': 'application/json'});
        }),
      );
      final days = await api.storedDays();
      expect([for (final d in days) d.date], ['2026-12-01']);
    });
  });

  test('stripLinePrefix cuts the city code from every line id, at any depth, and nothing else', () {
    final j = stripLinePrefix(_raw(), 'pat:') as Map<String, dynamic>;
    expect((j['by_line'] as List).first['line'], '101');
    expect(((j['origin_otp'] as Map)['by_line'] as List).first['line'], '101');
    expect(((j['frequency'] as Map)['by_line'] as List).first['line'], '101');
    expect(j['date'], '2026-12-02');
    expect(stripLinePrefix({'line': 'oasa:5'}, 'pat:'), {'line': 'oasa:5'});
  });

  test('the Api of a citybus city reads its folder and gives the lines as the app knows them', () async {
    final asked = <String>[];
    final client = MockClient((r) async {
      asked.add(r.url.toString());
      final p = r.url.path;
      if (p.endsWith('/index.json')) return http.Response(jsonEncode({'version': 1, 'latest': '2026-12-02', 'days': ['2026-12-02']}), 200);
      final j = _raw();
      final m = RegExp(r'(\d{4}-\d{2}-\d{2})\.json$').firstMatch(p);
      if (m != null) j['date'] = m.group(1);
      return http.Response(jsonEncode(j), 200, headers: {'content-type': 'application/json'});
    });
    Api api() => Api(city: City.patras, client: client, cache: DiskCache(dir: Directory.systemTemp.createTempSync()));

    final latest = await api().stats();
    expect(latest.byLine.first.line, '101');
    final days = await api().storedDays();
    expect([for (final d in days) d.date], ['2026-12-02']);
    expect(days.single.byLine.map((l) => l.line), contains('101'));
    final q = await api().qualityDay();
    expect(q, isNotNull);
    expect(lineQuality(q!.day, '101', null)?.kind, QualityKind.otp);
    expect(asked.every((u) => u.startsWith('$base/patras/')), isTrue, reason: asked.join('\n'));
  });

  group('the sparse-line pill of a citybus line (docs/QUALITY.md): per line, >= 5 measured runs', () {
    final day = stripLinePrefix(_raw(), 'pat:') as Map<String, dynamic>;

    test('80 % or more on time: three bars, «10 στα 10»', () {
      final q = lineQuality(day, '101', null)!;
      expect([q.kind, q.level, q.value], [QualityKind.otp, 3, '10']);
    });

    test('70 to 79 %: two bars; below 70 %: one', () {
      expect(lineQuality(day, '503', null)!.level, 2); // 0.722
      expect(lineQuality(day, '503', null)!.value, '7');
      expect(lineQuality(day, '601', null)!.level, 1); // 0.409
      expect(lineQuality(day, '804', null)!.level, 1); // 0.689
    });

    test('fewer than 5 measured runs, or none: no pill', () {
      expect(lineQuality(day, '103', null), isNull); // 1 run
      expect(lineQuality(day, '502', null), isNull); // 3 runs
      expect(lineQuality(day, '401', null), isNull); // 0 runs, no share
      expect(lineQuality(day, '999', null), isNull);
    });

    test('a frequent line without `headways` falls back to its on-time share, in any direction', () {
      expect(lineQuality(day, '101', 0)!.kind, QualityKind.otp);
      expect(lineQuality(day, '101', 1)!.kind, QualityKind.otp);
    });
  });

  test('the live levels of a line are asked under the city\'s own id prefix', () async {
    final asked = <String>[];
    Api api(City c) => Api(
          city: c,
          client: MockClient((r) async {
            asked.add(r.url.toString());
            return http.Response('{"vehicles":[]}', 200, headers: {'content-type': 'application/json'});
          }),
          cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
        );
    expect([City.athens.ns, City.thessaloniki.ns, City.patras.ns], ['oasa', 'oseth', 'pat']);
    await api(City.patras).lineQualityRaw('101');
    await api(City.athens).lineQualityRaw('040');
    await api(City.thessaloniki).lineQualityRaw('10');
    expect(asked, [
      'https://staseis-rt.haroldpoi.dev/pat/v2/lines/pat%3A101/vehicles',
      'https://transit.haroldpoi.dev/v2/lines/oasa%3A040/vehicles',
      'https://transit-thess.haroldpoi.dev/v2/lines/oseth%3A10/vehicles',
    ]);
  });
}
