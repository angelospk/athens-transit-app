// «Στείλε το στο Telegram» on the route screen: a visible button with its label in both languages, and the
// message a rider shares: ends, time and changes, and each ride's line, direction and stops.
import 'dart:io';

import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_sel.dart' show PlanEnd;
import 'package:athens_transit/ui/route_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const Pt _a = (37.9755, 23.7355), _b = (37.9842, 23.7287), _c = (38.0734, 23.8082);
final PlanEnd _from = (label: 'Σύνταγμα', pts: const [_a]);
final PlanEnd _to = (label: 'Κηφισιά', pts: const [_c]);
const _ix = TripIndex(v: '', s: [], l: {}, ids: []);
const _steps = [
  RouteStep(kind: StepKind.walk, from: '', to: 'Σύνταγμα', toAt: _a, min: 3),
  RouteStep(kind: StepKind.bus, line: '040', from: 'Σύνταγμα', to: 'Ομόνοια', toward: 'Ομόνοια', fromAt: _a, toAt: _b, stops: 2, min: 6),
  RouteStep(kind: StepKind.metro, line: 'M1', from: 'Ομόνοια', to: 'Κηφισιά', toward: 'Κηφισιά', fromAt: _b, toAt: _c, min: 20, wait: 4),
  RouteStep(kind: StepKind.walk, from: 'Κηφισιά', to: '', fromAt: _c, min: 2),
];

Future<void> _pump(WidgetTester t, Locale locale, {({DateTime depart, DateTime arrive})? timed}) async {
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(await SharedPreferences.getInstance());
  final api = Api(client: MockClient((_) async => http.Response('', 404)), cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
  t.view.physicalSize = const Size(1080, 2600);
  t.view.devicePixelRatio = 2.75;
  addTearDown(t.view.reset);
  await t.pumpWidget(Deps(
    store: store,
    live: LiveHub(api),
    api: api,
    child: MaterialApp(
      theme: buildTheme(Brightness.light),
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: RouteScreen(ix: _ix, steps: _steps, from: _from, to: _to, live: false, timed: timed),
    ),
  ));
}

void main() {
  test('the shared message has the ends, the time and changes, and every ride', () {
    final l = lookupAppLocalizations(greek);
    final text = routeShareText(l, _steps, _from, _to, total: 35,
        timed: (depart: DateTime.utc(2026, 12, 18, 6, 2), arrive: DateTime.utc(2026, 12, 18, 6, 37)));
    expect(text, [
      'Διαδρομή: Σύνταγμα → Κηφισιά',
      'Ξεκίνα στις 08:02',
      '08:02 → 08:37 · ~35′ · 1 αλλαγή',
      '040 προς Ομόνοια: Σύνταγμα → Ομόνοια',
      'Μετρό M1 προς Κηφισιά: Ομόνοια → Κηφισιά',
    ].join('\n'));
    final en = routeShareText(lookupAppLocalizations(english), _steps, _from, _to, total: 35);
    expect(en, [
      'Route: Σύνταγμα → Κηφισιά',
      '~35′ · 1 change',
      '040 toward Ομόνοια: Σύνταγμα → Ομόνοια',
      'Metro M1 toward Κηφισιά: Ομόνοια → Κηφισιά',
    ].join('\n'));
  });

  testWidgets('the route screen shows «Στείλε το στο Telegram» icon button', (t) async {
    debugLocale = greek;
    addTearDown(() => debugLocale = null);
    await _pump(t, greek);
    await t.pump();
    final btn = find.byKey(const ValueKey('routeShareTelegram'));
    expect(btn, findsOneWidget);
    expect(t.widget<IconButton>(btn).tooltip, 'Στείλε το στο Telegram');
  });

  testWidgets('Telegram button posts to bot API and opens t.me/oasa_bus_bot?start=<token>', (t) async {
    debugLocale = greek;
    addTearDown(() => debugLocale = null);
    final prevLaunch = tripShareLauncher;
    final prevReq = tripTelegramRequester;
    final shared = <Uri>[];
    Map<String, Object?>? sentTrip;
    String? sentCity;
    const token = 't0123456789abcdef0123';
    tripTelegramRequester = (trip, city) async {
      sentTrip = trip;
      sentCity = city;
      return token;
    };
    tripShareLauncher = (url) async {
      shared.add(url);
      return true;
    };
    addTearDown(() {
      tripShareLauncher = prevLaunch;
      tripTelegramRequester = prevReq;
    });
    final depart = DateTime.now().add(const Duration(minutes: 9));
    await _pump(t, greek, timed: (depart: depart, arrive: depart.add(const Duration(minutes: 30))));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('routeShareTelegram')));
    await t.pumpAndSettle();
    expect(sentCity, 'athens');
    expect(sentTrip?['from'], 'Σύνταγμα');
    expect(sentTrip?['to'], 'Κηφισιά');
    expect(sentTrip?['rides'], hasLength(2));
    expect(shared.single.toString(), 'https://t.me/oasa_bus_bot?start=$token');
    expect(find.text('Άνοιξε το @oasa_bus_bot'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Telegram button falls back cleanly to share/url when bot request fails', (t) async {
    debugLocale = greek;
    addTearDown(() => debugLocale = null);
    final prevLaunch = tripShareLauncher;
    final prevReq = tripTelegramRequester;
    final shared = <Uri>[];
    tripTelegramRequester = (trip, city) async => null;
    tripShareLauncher = (url) async {
      shared.add(url);
      return true;
    };
    addTearDown(() {
      tripShareLauncher = prevLaunch;
      tripTelegramRequester = prevReq;
    });
    final depart = DateTime.now().add(const Duration(minutes: 9));
    await _pump(t, greek, timed: (depart: depart, arrive: depart.add(const Duration(minutes: 30))));
    await t.pump();
    final clock = RouteScreen.hm(depart);
    await t.tap(find.byKey(const ValueKey('routeShareTelegram')));
    await t.pumpAndSettle();
    expect(shared.single.host, 't.me');
    expect(shared.single.path, '/share/url');
    final text = shared.single.queryParameters['text']!;
    expect(text, startsWith('Διαδρομή: Σύνταγμα → Κηφισιά'));
    expect(text, contains('Ξεκίνα στις $clock'));
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a Telegram that does not open says so', (t) async {
    debugLocale = greek;
    addTearDown(() => debugLocale = null);
    final prevLaunch = tripShareLauncher;
    final prevReq = tripTelegramRequester;
    tripTelegramRequester = (trip, city) async => null;
    tripShareLauncher = (url) async => false;
    addTearDown(() {
      tripShareLauncher = prevLaunch;
      tripTelegramRequester = prevReq;
    });
    await _pump(t, greek);
    await t.pump();
    await t.tap(find.byKey(const ValueKey('routeShareTelegram')));
    await t.pumpAndSettle();
    expect(find.text('Δεν άνοιξε το Telegram.'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('in English the button tooltip reads «Send it to Telegram»', (t) async {
    debugLocale = english;
    addTearDown(() => debugLocale = null);
    await _pump(t, english);
    await t.pump();
    expect(t.widget<IconButton>(find.byKey(const ValueKey('routeShareTelegram'))).tooltip, 'Send it to Telegram');
  });
}
