// «Ακρίβεια των αφίξεων» (app #121), ported from the web's eta-accuracy: the weekly JSON, its formatting, and
// the section under «Τάσεις» (Athens only; hidden when the file is missing or malformed).
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/core/eta_accuracy.dart';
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

final _file = File('test/fixtures/eta_accuracy.json').readAsStringSync();
Map<String, dynamic> _raw() => jsonDecode(_file) as Map<String, dynamic>;

const _headers = {'content-type': 'application/json; charset=utf-8'};

Api _api(MockClientHandler handler, {City city = City.athens}) => Api(
  city: city,
  client: MockClient(handler),
  cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
);

Future<List<Uri>> _open(
  WidgetTester t, {
  City city = City.athens,
  int status = 200,
  String? body,
  Locale locale = greek,
}) async {
  t.view.physicalSize = const Size(1080, 2400);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  debugLocale = locale;
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final asked = <Uri>[];
  final api = _api((r) async {
    asked.add(r.url);
    if (r.url.toString() == etaAccuracyUrl) {
      return http.Response(body ?? _file, status, headers: _headers);
    }
    // No stored days: «Τάσεις» says so, and the accuracy section does not depend on them.
    if (r.url.path.endsWith('/index.json')) {
      return http.Response('{"version":1,"days":[]}', 200, headers: _headers);
    }
    return http.Response('', 404);
  }, city: city);
  await t.pumpWidget(
    Deps(
      store: AppStore(prefs, city: city),
      live: LiveHub(api),
      api: api,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const StatsScreen(),
      ),
    ),
  );
  await t.tap(find.byType(Tab).last);
  for (var i = 0; i < 20; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await t.pump(const Duration(milliseconds: 100));
  }
  return asked;
}

void main() {
  tearDown(() => debugLocale = null);

  group('parseAccuracy', () {
    test('reads the published file', () {
      final a = parseAccuracy(_raw())!;
      expect((a.from, a.to, a.stops), ('2026-12-21', '2026-12-27', 5));
      expect(a.buckets.map((b) => b.label), ['0-5′', '5-10′', '10-20′']);
      expect(a.buckets.first.medianS, 33);
      expect(a.buckets.first.within120, 0.94);
      expect(a.measured, 229833);
      expect(a.unseenPct, 10);
    });

    test('a bucket under 500 predictions is left out; none left: null', () {
      final j = _raw();
      (j['buckets'] as List)[1]['n'] = 499;
      (j['buckets'] as List)[2]['n'] = 500;
      final a = parseAccuracy(j)!;
      expect(a.buckets.map((b) => b.label), ['0-5′', '10-20′']);
      expect(a.measured, 69200);
      for (final b in j['buckets'] as List) {
        b['n'] = 10;
      }
      expect(parseAccuracy(j), isNull);
    });

    test('malformed: null', () {
      for (final x in <Object?>[
        null,
        1,
        'x',
        <Object>[],
        <String, dynamic>{},
      ]) {
        expect(parseAccuracy(x), isNull, reason: '$x');
      }
      for (final (key, value) in <(String, Object?)>[
        ('v', 2),
        ('from', '21/12/2026'),
        ('to', null),
        ('stops', '5'),
        ('preds', null),
        ('phantom_share', double.nan),
        ('buckets', 'x'),
        ('buckets', <Object>[]),
        ('buckets', [null]),
        (
          'buckets',
          [
            {'label': '0-5′', 'n': 600, 'median_s': 30},
          ],
        ),
      ]) {
        expect(parseAccuracy(_raw()..[key] = value), isNull, reason: key);
      }
    });
  });

  group('loader', () {
    test('asks the public weekly file', () async {
      Uri? asked;
      final a = await _api((r) async {
        asked = r.url;
        return http.Response(_file, 200, headers: _headers);
      }).etaAccuracy();
      expect(
        '$asked',
        'https://raw.githubusercontent.com/angelospk/staseis-map/eta/v1/latest.json',
      );
      expect(a!.stops, 5);
    });

    test('404, no network, broken JSON: null', () async {
      expect(
        await _api((_) async => http.Response('', 404)).etaAccuracy(),
        isNull,
      );
      expect(
        await _api((r) async => throw http.ClientException('offline', r.url))
            .etaAccuracy(),
        isNull,
      );
      expect(
        await _api((_) async => http.Response('{', 200)).etaAccuracy(),
        isNull,
      );
    });
  });

  test('errors: seconds under 90, then minutes with one decimal', () {
    const el = 'el', en = 'en';
    expect(fmtErr(37, el), '37″');
    expect(fmtErr(89.4, el), '89″');
    expect(fmtErr(89.5, el), '1,5′');
    expect(fmtErr(103, el), '1,7′');
    expect(fmtErr(103, en), '1.7′');
  });

  testWidgets('Athens: the section with its buckets, Greek', (t) async {
    final semantics = t.ensureSemantics();
    await _open(t);
    expect(find.text('Ακρίβεια των αφίξεων'), findsOneWidget);
    expect(
      find.text(
        '21/12–27/12: 229.833 προβλέψεις σε 5 στάσεις, με λεωφορείο έως 20′ μακριά.',
      ),
      findsOneWidget,
    );
    for (final s in [
      'Έρχεται σε', 'Συνήθως', 'Μέσα σε 2′', //
      'έως 5′', '±33″', '94%',
      '5–10′', '±67″', '74%',
      '10–20′', '±1,9′', '53%',
    ]) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
    expect(find.textContaining('Σε 10% των προβλέψεων'), findsOneWidget);
    expect(find.textContaining('Ανανεώνεται κάθε εβδομάδα'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        'Λεωφορείο που έρχεται σε έως 5′: συνήθως πέφτουμε έξω 33″, 94% μέσα σε 2 λεπτά',
      ),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('Athens: English', (t) async {
    await _open(t, locale: english);
    expect(find.text('Arrival time accuracy'), findsOneWidget);
    expect(
      find.text(
        '21/12–27/12: 229,833 predictions at 5 stops, with the bus up to 20′ away.',
      ),
      findsOneWidget,
    );
    expect(find.text('up to 5′'), findsOneWidget);
    expect(find.text('±1.9′'), findsOneWidget);
  });

  testWidgets('another city: not asked, not shown', (t) async {
    final asked = await _open(t, city: City.thessaloniki);
    expect(asked.map((u) => '$u'), isNot(contains(etaAccuracyUrl)));
    expect(find.text('Ακρίβεια των αφίξεων'), findsNothing);
  });

  for (final (name, status, body) in [
    ('404', 404, ''),
    ('malformed JSON', 200, '{'),
    ('unknown version', 200, '{"v":2}'),
  ]) {
    testWidgets('hidden without an error on $name', (t) async {
      final asked = await _open(t, status: status, body: body);
      expect(asked.map((u) => '$u'), contains(etaAccuracyUrl));
      expect(find.text('Ακρίβεια των αφίξεων'), findsNothing);
      expect(find.textContaining('Χρειάζονται'), findsOneWidget);
    });
  }
}
