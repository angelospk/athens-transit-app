// The offline note says the clock time of the last data in Athens time, not «πριν N′» (phone test 2026-12-04).
import 'dart:io';

import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _now = 1796400000; // 2026-12-04 16:00 UTC = 18:00 in Athens (EET)
const _today = 1796387520; // 2026-12-04 12:32 UTC = 14:32 in Athens
const _yesterday = 1796301120; // 2026-12-03 12:32 UTC = 14:32 in Athens
const _lateNight = 1796337000; // 2026-12-03 22:30 UTC = 2026-12-04 00:30 in Athens

// [dataAt]: the updated_at of the line's copy (what the note must show); [lastOk]: when the fetch worked (null on a
// cold start); the note must not take its time from it.
Future<LiveHub> _pump(WidgetTester t, Locale locale, int dataAt, {int? lastOk}) async {
  debugLocale = locale;
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final api = Api(client: MockClient((_) async => throw const SocketException('offline')), cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
  final live = LiveHub(api, clockMs: () => _now * 1000)
    ..watch(['x'])
    ..offline.add('x')
    ..lastOkAt = lastOk
    ..lives['x'] = LineLive(line: 'x', updatedAt: dataAt, nextUpdateAt: dataAt + 30, vehicles: const []);
  await t.pumpWidget(Deps(
    store: AppStore(prefs),
    live: live,
    api: api,
    child: MaterialApp(
      theme: buildTheme(Brightness.light),
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: const Scaffold(body: LiveNote()),
    ),
  ));
  return live;
}

void main() {
  tearDown(() => debugLocale = null);

  test('dataClock: the Athens clock, with the date when it is not today (Athens day)', () {
    expect(dataClock(_today, _now), '14:32');
    expect(dataClock(_yesterday, _now), '3/12 14:32');
    expect(dataClock(_lateNight, _now), '00:30'); // 22:30 UTC is already the Athens day of «now»
  });

  testWidgets('offline, data from today', (t) async {
    final live = await _pump(t, greek, _today);
    expect(find.text('Χωρίς σύνδεση · δεδομένα 14:32'), findsOneWidget);
    live.dispose(); // its recount timer
  });

  testWidgets('offline, data from another day', (t) async {
    final live = await _pump(t, greek, _yesterday);
    expect(find.text('Χωρίς σύνδεση · δεδομένα 3/12 14:32'), findsOneWidget);
    live.dispose(); // its recount timer
  });

  testWidgets('offline: the data time, not the time of the last fetch', (t) async {
    final live = await _pump(t, greek, _today, lastOk: _now - 60);
    expect(find.text('Χωρίς σύνδεση · δεδομένα 14:32'), findsOneWidget);
    live.dispose(); // its recount timer
  });

  testWidgets('offline after a cold start (no fetch yet): the time of the saved copy', (t) async {
    final live = await _pump(t, greek, _today);
    expect(live.lastOkAt, isNull);
    expect(find.text('Χωρίς σύνδεση · δεδομένα 14:32'), findsOneWidget);
    live.dispose(); // its recount timer
  });

  testWidgets('in English', (t) async {
    final live = await _pump(t, english, _today);
    expect(find.text('Offline · data from 14:32'), findsOneWidget);
    live.dispose(); // its recount timer
  });
}
