// A stored day with a wrong shape is skipped, not fatal (#165): an older complete day takes its place.
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

// A whole day of [date] as docs/API.md describes it.
Map<String, dynamic> _day(String date) => {
  'version': 1,
  'date': date,
  'tz': 'Europe/Athens',
  'first_fix': 0,
  'last_fix': 19 * 3600,
  'fixes': 2400,
  'hours': [
    for (var h = 0; h < 24; h++)
      {'h': h, 'fixes': 100, 'vehicles': 1, 'dist_m': 1, 'time_s': 1},
  ],
  'by_line': [
    {'line': 'pat:101', 'dist_m': 1, 'time_s': 1},
  ],
};

void main() {
  test('a day with a malformed payload is skipped and backfilled', () async {
    final broken = <String, void Function(Map<String, dynamic>)>{
      '2026-12-02': (j) => j['by_line'] = {'line': 'pat:101'},
      '2026-12-03': (j) => j['trips'] = <Object>[],
      '2026-12-04': (j) => j['trips'] = {'by_line': 'x'},
      '2026-12-05': (j) => j['vehicles'] = '12',
    };
    final api = Api(
      city: City.patras,
      cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
      client: MockClient((r) async {
        if (r.url.path.endsWith('/index.json')) {
          return http.Response(
            jsonEncode({
              'days': ['2026-12-01', ...broken.keys],
            }),
            200,
          );
        }
        final date = r.url.pathSegments.last.replaceAll('.json', '');
        final j = _day(date);
        broken[date]?.call(j);
        return http.Response(jsonEncode(j), 200);
      }),
    );
    final days = await api.storedDays(max: 1);
    expect([for (final d in days) d.date], ['2026-12-01']);
  });
}
