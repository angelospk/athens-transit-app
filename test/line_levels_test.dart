// The line card's vehicle rows say their live level (contract rev 23), as the web v0.2.38 (c0b6497, b54c101).
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/line_panel.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> settle(WidgetTester t, bool Function() done) async {
  for (var i = 0; i < 200 && !done(); i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await t.pump();
  }
}

/// Line 040 with its two headsigns only (one variant each).
String _twoDirections() {
  final j = jsonDecode(
    File('test/fixtures/lines-040.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  (j['variants'] as Map<String, dynamic>).remove('5535');
  return jsonEncode(j);
}

/// The levels of the fixture's buses: a frequent direction's gap, a sparse one's delay, none.
String _levels() => jsonEncode({
  'line': 'oasa:040',
  'vehicles': [
    {
      'id': 'oasa:44548',
      'quality': {
        'level': 'much_worse',
        'basis': 'headway',
        'gap_s': 720,
        'usual_headway_s': 300,
        'bunched': false,
        'early': false,
      },
    },
    {
      'id': 'oasa:44537',
      'quality': {
        'level': 'normal',
        'basis': 'schedule',
        'bunched': false,
        'early': false,
      },
    },
    {'id': 'oasa:44549', 'quality': null},
  ],
  'segments': <Object>[],
  'sources': [
    {'state': 'ok'},
  ],
});

String _fixtures(http.Request r) => File(
  'test/fixtures/${r.url.host == 'transit.haroldpoi.dev' ? 'line-040.json' : 'lines-040.json'}',
).readAsStringSync();

Future<void> _pump(
  WidgetTester t, {
  required String Function(http.Request) body,
  Locale locale = greek,
}) async {
  debugLocale = locale;
  t.view.physicalSize = const Size(
    1000,
    6000,
  ); // tall: the whole stop list is built (UX v2 2C: the buses are in it)
  t.view.devicePixelRatio = 2.5;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final client = MockClient(
    (r) async => http.Response(
      body(r),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    ),
  );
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
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: LinePanel(
            line: '040',
            variants: const {'5512'},
            scroll: ScrollController(),
          ),
        ),
      ),
    ),
  );
}

String _answer(http.Request r) => r.url.path.startsWith('/v2/')
    ? _levels()
    : r.url.host == 'transit.haroldpoi.dev'
    ? _fixtures(r)
    : _twoDirections();

void main() {
  tearDown(() {
    mapSel.value = null;
    debugLocale = null;
  });

  testWidgets(
    'the vehicle rows say their live level in words, in its colour; the delay words are gone',
    (t) async {
      await _pump(t, body: _answer);
      await settle(t, () => find.text('12′ μετά').evaluate().isNotEmpty);
      expect(find.text('12′ μετά'), findsOneWidget);
      expect(find.text('στην ώρα'), findsOneWidget);
      expect(
        t.widget<Text>(find.text('12′ μετά')).style!.color,
        const Color(0xFFC92A2A),
      ); // much_worse, light theme (web --lvt-much)
      expect(
        t.widget<Text>(find.text('στην ώρα')).style!.color,
        const Color(0xFF146C2E),
      ); // normal (WCAG AA)
      expect(find.textContaining('αργεί'), findsNothing);
    },
  );

  testWidgets('in English', (t) async {
    await _pump(t, body: _answer, locale: english);
    await settle(t, () => find.text('12′ after').evaluate().isNotEmpty);
    expect(find.text('12′ after'), findsOneWidget);
    expect(find.text('on time'), findsOneWidget);
  });

  testWidgets('an older backend (no v2 answer): the rows keep the delay text', (
    t,
  ) async {
    await _pump(
      t,
      body: (r) => r.url.path.startsWith('/v2/')
          ? throw const SocketException('offline')
          : _answer(r),
    );
    await settle(t, () => find.textContaining('αργεί').evaluate().isNotEmpty);
    expect(find.textContaining('αργεί'), findsOneWidget); // 44548: 140 s late
    expect(find.text('12′ μετά'), findsNothing);
  });
}
