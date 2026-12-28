// Trip statistics name the schedule they count against, as the web does: an expired GTFS warning
// applies only to lines still planned from the GTFS, not when the server used OASA's daily schedule.
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/stats.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/stats_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _day(
  String? source,
  List<Map<String, dynamic>> byLine, {
  bool expired = true,
}) {
  final j = jsonDecode(
    File('test/fixtures/stats_day.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final trips = j['trips'] as Map<String, dynamic>;
  trips['gtfs'] = '2026-07-08';
  trips['gtfs_expired'] = expired;
  if (source == null) {
    trips.remove('schedule_source');
  } else {
    trips['schedule_source'] = source;
  }
  trips['by_line'] = byLine;
  return j;
}

Map<String, dynamic> _line(String line, String? source) => {
  'line': line,
  'planned': 50,
  'run': 45,
  'partial': 0,
  'missed': 5,
  'unmeasured': 0,
  'missed_trips': null,
  'schedule_source': source,
};

/// The «Χθες» tab on a fake network, answering with [day].
Future<void> _pumpStats(WidgetTester t, Map<String, dynamic> day) async {
  debugLocale = greek;
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final body = jsonEncode(day);
  final client = MockClient((r) async {
    final p = r.url.path;
    if (p.endsWith('/latest.json')) {
      return http.Response(
        body,
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }
    if (p.endsWith('/index.json')) {
      return http.Response(
        jsonEncode({
          'version': 1,
          'days': [day['date']],
        }),
        200,
      );
    }
    if (p.endsWith('/days/${day['date']}.json')) {
      return http.Response(
        body,
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }
    return http.Response('', 404);
  });
  final api = Api(
    client: client,
    cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
  );
  await t.pumpWidget(
    Deps(
      store: AppStore(prefs),
      live: LiveHub(api),
      api: api,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        locale: greek,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const StatsScreen(),
      ),
    ),
  );
  for (var i = 0; i < 60; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await t.pump(const Duration(milliseconds: 10));
    if (find.text('Δρομολόγια').evaluate().isNotEmpty) break;
  }
}

void main() {
  tearDown(() => debugLocale = null);

  test('oasa_daily: an expired GTFS feed is not warned about', () {
    final s = tripShare(
      DayStats.fromJson(_day('oasa_daily', [_line('040', 'oasa_daily')])),
    )!;
    expect(s.expired, isFalse);
    expect(s.source, 'oasa_daily');
    expect(s.gtfsLines, 0);
    expect(s.share, closeTo(10765 / 15064, .0001));
  });

  test('mixed: only the lines still on the expired GTFS are warned about', () {
    final s = tripShare(
      DayStats.fromJson(
        _day('mixed', [_line('040', 'oasa_daily'), _line('Α1', 'gtfs')]),
      ),
    )!;
    expect(s.expired, isTrue);
    expect(s.source, 'mixed');
    expect(s.gtfsLines, 1);
  });

  test('mixed with no GTFS lines is not warned as expired', () {
    final s = tripShare(
      DayStats.fromJson(_day('mixed', [_line('040', 'oasa_daily')])),
    )!;
    expect(s.expired, isFalse);
    expect(s.source, 'mixed');
    expect(s.gtfsLines, 0);
  });

  test('citybus_timetable is not warned as an expired GTFS', () {
    final s = tripShare(
      DayStats.fromJson(
        _day('citybus_timetable', [_line('040', 'citybus_timetable')]),
      ),
    )!;
    expect(s.expired, isFalse);
  });

  test('worstOver does not count oasa_daily days as expired-GTFS days', () {
    final day = DayStats.fromJson(
      _day('oasa_daily', [_line('040', 'oasa_daily')]),
    );
    expect(worstOver([day]).expiredDays, 0);
  });

  test('a valid GTFS feed is not warned about, whatever the source', () {
    final s = tripShare(
      DayStats.fromJson(_day('gtfs', [_line('040', 'gtfs')], expired: false)),
    )!;
    expect(s.expired, isFalse);
  });

  test(
    'a day before schedule_source is reported as gtfs, with its gtfs lines',
    () {
      final s = tripShare(DayStats.fromJson(_day(null, [_line('040', null)])))!;
      expect(s.source, 'gtfs');
      expect(s.gtfsLines, 1);
      expect(s.expired, isTrue);
    },
  );

  testWidgets('oasa_daily says the comparison uses the daily OASA schedule', (
    t,
  ) async {
    await _pumpStats(t, _day('oasa_daily', [_line('040', 'oasa_daily')]));
    expect(
      find.text('Η σύγκριση γίνεται με το ημερήσιο πρόγραμμα του ΟΑΣΑ.'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Η σύγκριση γίνεται με το πρόγραμμα της'),
      findsNothing,
    );
  });

  testWidgets('mixed names the lines still compared with the expired GTFS', (
    t,
  ) async {
    await _pumpStats(
      t,
      _day('mixed', [_line('040', 'oasa_daily'), _line('Α1', 'gtfs')]),
    );
    expect(
      find.text('Η σύγκριση γίνεται με το ημερήσιο πρόγραμμα του ΟΑΣΑ.'),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        'Για 1 γραμμή χωρίς ημερήσιο πρόγραμμα, η σύγκριση γίνεται με το ληγμένο επίσημο πρόγραμμα (GTFS), από την έκδοση 2026-07-08.',
      ),
      findsOneWidget,
    );
  });
}
