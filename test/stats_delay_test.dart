// «Στατιστικά» → «Τάσεις» → «Χειρότερες γραμμές»: the ranking of the lines by start delay (start_delay), shown only
// when some day of the period has the field (athens-transit-app#15).
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/city.dart';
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

const _headers = {'content-type': 'application/json; charset=utf-8'};
final _dayRe = RegExp(r'/days/(\d{4}-\d{2}-\d{2})\.json$');

Map<String, dynamic> _delay(String line, int runs, int sum, List<List<int>> minutes) =>
    {'line': line, 'runs': runs, 'mean_s': sum ~/ runs, 'p90_s': 0, 'sum_s': sum, 'minutes': minutes};

// Three complete days of the real fixture; [delays] is put on each as `start_delay` (none: the field is missing).
Future<void> _open(WidgetTester t, {City city = City.athens, List<Map<String, dynamic>>? delays}) async {
  debugLocale = greek;
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final fixture = File('test/fixtures/stats_day.json').readAsStringSync();
  Map<String, dynamic> day(String date) {
    final j = jsonDecode(fixture) as Map<String, dynamic>;
    j['date'] = date;
    for (final h in j['hours'] as List) {
      if ((h as Map)['fixes'] == 0) h['fixes'] = 10; // the fixture has silent night hours: a day with one is partial
    }
    if (delays != null) j['start_delay'] = {'runs': 0, 'by_line': delays};
    return j;
  }

  final dates = ['2026-10-24', '2026-10-25', '2026-10-26'];
  final client = MockClient((r) async {
    final p = r.url.path;
    if (p.endsWith('/index.json')) return http.Response(jsonEncode({'version': 1, 'latest': dates.last, 'days': dates}), 200, headers: _headers);
    if (p.endsWith('/latest.json')) return http.Response(jsonEncode(day(dates.last)), 200, headers: _headers);
    final m = _dayRe.firstMatch(p);
    if (m != null) return http.Response(jsonEncode(day(m[1]!)), 200, headers: _headers);
    return http.Response('', 404);
  });
  final api = Api(city: city, client: client, cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
  await t.pumpWidget(Deps(
    store: AppStore(prefs, city: city),
    live: LiveHub(api),
    api: api,
    child: MaterialApp(
      theme: buildTheme(Brightness.light),
      locale: greek,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: const StatsScreen(),
    ),
  ));
  // «Τάσεις» is the second tab; wait for its days to load.
  await t.tap(find.text('Τάσεις'));
  for (var i = 0; i < 200 && find.text('Χειρότερες γραμμές').evaluate().isEmpty; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await t.pump(const Duration(milliseconds: 50));
  }
  await t.pump(const Duration(milliseconds: 400));
}

Future<void> _scrollTo(WidgetTester t, Finder f) async {
  await t.scrollUntilVisible(f, 300, scrollable: find.byType(Scrollable).last);
}

void main() {
  tearDown(() => debugLocale = null);

  testWidgets('with start_delay on the days: lines ranked by mean delay, with p90 and runs; a line under 20 runs left out', (t) async {
    await _open(t, delays: [
      _delay('X', 7, 2100, [[5, 7]]), // 3 days: 21 runs, mean 300 s = 5,0′, p90 -> minute 5 -> 6
      _delay('Y', 8, 480, [[1, 8]]), // 24 runs, mean 60 s = 1,0′, p90 -> 2
      _delay('Z', 5, 5000, [[16, 5]]), // 15 runs: not ranked, however late
    ]);
    await _scrollTo(t, find.text('Καθυστέρηση στην αφετηρία'));
    expect(find.text('Καθυστέρηση στην αφετηρία'), findsOneWidget);
    final x = find.text('μέση 5,0′ · 9 στις 10 κάτω από 6′');
    final y = find.text('μέση 1,0′ · 9 στις 10 κάτω από 2′');
    await _scrollTo(t, y);
    expect(x, findsOneWidget);
    expect(y, findsOneWidget);
    expect(t.getTopLeft(x).dy, lessThan(t.getTopLeft(y).dy), reason: 'the later line is on top');
    expect(find.text('21 αναχ.'), findsOneWidget);
    expect(find.text('24 αναχ.'), findsOneWidget);
    expect(find.textContaining('9 στις 10 κάτω από 17′'), findsNothing);
    // The "not recorded yet" note is for days without the field.
    expect(find.textContaining('δεν καταγράφεται ακόμη'), findsNothing);
  });

  testWidgets('days without start_delay (a citybus city, old days): no ranking, one quiet note', (t) async {
    await _open(t);
    await _scrollTo(t, find.textContaining('δεν καταγράφεται ακόμη'));
    expect(find.textContaining('δεν καταγράφεται ακόμη'), findsOneWidget);
    expect(find.text('Καθυστέρηση στην αφετηρία'), findsNothing);
  });
}
