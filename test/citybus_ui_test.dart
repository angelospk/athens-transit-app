// The statistics UI in a citybus.gr city: the line card's pill (on-time share of a sparse line) and the line's
// speeds sheet, with an empty state for what the backend has not got (no path_speeds; a city without GPS history).
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/line_speed.dart';
import 'package:athens_transit/ui/quality_pill.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> settle(WidgetTester t, bool Function() done) async {
  for (var i = 0; i < 200 && !done(); i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await t.pump();
  }
}

const _headers = {'content-type': 'application/json; charset=utf-8'};
final _dayRe = RegExp(r'/days/(\d{4}-\d{2}-\d{2})\.json$');
final _asked = <String>[];

Future<void> _pump(WidgetTester t, City city, Widget Function(BuildContext) body) async {
  debugLocale = greek;
  _asked.clear();
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final fixture = File('test/fixtures/citybus_patras_day_2026-12-02.json').readAsStringSync();
  final client = MockClient((r) async {
    _asked.add(r.url.toString());
    final p = r.url.path;
    if (p.endsWith('/index.json')) {
      final days = [for (var i = 0; i < 3; i++) DateTime.utc(2026, 12, 2 - i).toIso8601String().substring(0, 10)];
      return http.Response(jsonEncode({'version': 1, 'latest': days.first, 'days': days.reversed.toList()}), 200, headers: _headers);
    }
    final m = _dayRe.firstMatch(p);
    if (m != null) {
      final j = jsonDecode(fixture) as Map<String, dynamic>;
      j['date'] = m[1];
      return http.Response(jsonEncode(j), 200, headers: _headers);
    }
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
      home: Scaffold(body: Builder(builder: body)),
    ),
  ));
}

const _bus = Vehicle(id: 'b', lat: 38.2, lon: 21.7, positionAt: 1000, variant: 'v', nextStopId: 's');
final _busAhead = Vehicle(id: 'b', lat: 38.2, lon: 21.7, positionAt: 1000, variant: 'v', nextStopId: 's', speed: 5, pathSpeeds: const [5, 6, 7]);

void main() {
  tearDown(() => debugLocale = null);

  testWidgets('the pill of a sparse citybus line: expanding shows «Χθες · 10 στα 10 δρομολόγια στην ώρα»; days asked from its folder', (t) async {
    await _pump(t, City.patras, (_) => const SingleChildScrollView(child: QualityPill(line: '101')));
    const pill = 'Χθες · 10 στα 10 δρομολόγια στην ώρα';
    await settle(t, () => _asked.any((u) => u.contains('/days/')));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Ποιότητα γραμμής'), findsOneWidget);
    expect(find.text(pill, findRichText: true), findsNothing);
    await t.tap(find.byKey(const ValueKey('qualityDisclosure')));
    await t.pump();
    await settle(t, () => find.text(pill, findRichText: true).evaluate().isNotEmpty);
    expect(find.text(pill, findRichText: true), findsOneWidget);
    expect(_asked.where((u) => u.contains('/days/')).every((u) => u.contains('/stats/v1/patras/days/')), isTrue, reason: _asked.join('\n'));
  });

  testWidgets('a line with too few measured runs has no pill, but its speeds stay inside the disclosure', (t) async {
    await _pump(t, City.patras, (_) => const SingleChildScrollView(child: QualityPill(line: '103')));
    await settle(t, () => _asked.any((u) => u.contains('/days/')));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('στα 10 δρομολόγια'), findsNothing);
    expect(find.text('Στατιστικά'), findsNothing);
    await t.tap(find.byKey(const ValueKey('qualityDisclosure')));
    await t.pump();
    expect(find.text('Στατιστικά'), findsOneWidget);
  });

  testWidgets('a city with no GPS history has no disclosure row, and asks for no statistics', (t) async {
    await _pump(t, City.drama, (_) => const SingleChildScrollView(child: QualityPill(line: '101')));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('qualityDisclosure')), findsNothing);
    expect(find.byType(TextButton), findsNothing);
    expect(_asked.where((u) => u.contains('/stats/')), isEmpty);
  });

  testWidgets('speeds sheet, a bus with path_speeds: the road ahead and the line\'s days; no empty note', (t) async {
    await _pump(t, City.patras, (c) => TextButton(onPressed: () => showLineSpeed(c, line: '101', vehicle: _busAhead), child: const Text('open')));
    await t.tap(find.text('open'));
    await settle(t, () => find.textContaining('Τις τελευταίες').evaluate().isNotEmpty);
    expect(find.textContaining('Τις τελευταίες'), findsOneWidget);
    expect(find.textContaining('Δεν έχουμε ακόμα τις συνήθεις'), findsNothing);
  });

  testWidgets('speeds sheet, a bus without path_speeds: says so, the line\'s days still show', (t) async {
    await _pump(t, City.patras, (c) => TextButton(onPressed: () => showLineSpeed(c, line: '101', vehicle: _bus), child: const Text('open')));
    await t.tap(find.text('open'));
    await settle(t, () => find.textContaining('Τις τελευταίες').evaluate().isNotEmpty);
    expect(find.textContaining('Δεν έχουμε ακόμα τις συνήθεις'), findsOneWidget);
    expect(find.textContaining('Τις τελευταίες'), findsOneWidget);
  });

  testWidgets('speeds sheet in a city without GPS history: one clear sentence, no statistics asked', (t) async {
    await _pump(t, City.drama, (c) => TextButton(onPressed: () => showLineSpeed(c, line: '101', vehicle: _bus), child: const Text('open')));
    await t.tap(find.text('open'));
    await settle(t, () => find.textContaining('Δεν μετράμε ταχύτητες').evaluate().isNotEmpty);
    expect(find.textContaining('Δεν μετράμε ταχύτητες'), findsOneWidget);
    expect(_asked.where((u) => u.contains('/stats/')), isEmpty);
  });
}
