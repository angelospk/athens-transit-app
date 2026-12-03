// The stop card's bell (phone test 2026-12-04): on every line row, outlined without an alert and filled with
// one; it opens the alert sheet of that line at this stop. Only where the city has alerts.
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/core/eta.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/rules.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/alert_sheet.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _nowS = 1791187852;

Future<AppStore> _pump(WidgetTester t, {City city = City.athens, bool withAlert = false}) async {
  debugLocale = greek;
  SharedPreferences.setMockInitialValues({});
  final st = LineStatic.fromJson(jsonDecode(File('test/fixtures/lines-040.json').readAsStringSync()) as Map<String, dynamic>);
  final live = LineLive.fromJson(jsonDecode(File('test/fixtures/line-040.json').readAsStringSync()) as Map<String, dynamic>);
  // A stop a bus of the fixture goes to.
  final id = st.variants.values.expand((v) => v.stops).firstWhere((s) => arrivalsAt(s, {'040': st}, {'040': live}, _nowS).isNotEmpty);
  final info = st.stops[id]!;
  final prefs = await SharedPreferences.getInstance();
  final api = Api(city: city, client: MockClient((_) async => http.Response('', 503)), cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
  final store = AppStore(prefs, city: city)..toggleMyLine('040');
  if (withAlert) {
    final a = arrivalsAt(id, {'040': st}, {'040': live}, _nowS).first;
    store.putRule(Rule(
      id: 'r1', line: '040', variant: a.variant, stopIndex: st.variants[a.variant]!.stops.indexOf(id), stopId: id, stopName: info.name,
      mode: AlertMode.minutes, n: 5, days: 0, startMin: 0, endMin: 0, untilS: _nowS + 3600, city: city.id,
    ));
  }
  final hub = LiveHub(api, clockMs: () => _nowS * 1000)
    ..statics['040'] = st
    ..lives['040'] = live;
  await t.binding.setSurfaceSize(const Size(400, 900));
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(Deps(
    store: store,
    live: hub,
    api: api,
    child: MaterialApp(
      theme: buildTheme(Brightness.light),
      locale: greek,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(body: StopPanel(stop: StopRef(name: info.name, lat: info.lat, lon: info.lon, lines: const ['040']), scroll: ScrollController())),
    ),
  ));
  await t.pump();
  return store;
}

void main() {
  tearDown(() => debugLocale = null);

  testWidgets('no alert: an outlined bell button on the row; it opens the alert sheet of the line here', (t) async {
    await _pump(t);
    expect(find.byIcon(Icons.notifications_outlined), findsOneWidget);
    expect(find.byIcon(Icons.notifications_active), findsNothing);
    expect(find.byTooltip('Ειδοποίησέ με για το 040'), findsOneWidget);
    await t.tap(find.byIcon(Icons.notifications_outlined));
    await t.pump();
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pumpAndSettle();
    expect(find.byType(AlertSheet), findsOneWidget);
    expect(t.widget<AlertSheet>(find.byType(AlertSheet)).line, '040');
  });

  testWidgets('with an alert set: the bell is filled, and still a button', (t) async {
    await _pump(t, withAlert: true);
    expect(find.byIcon(Icons.notifications_active), findsOneWidget);
    expect(find.byIcon(Icons.notifications_outlined), findsNothing);
    expect(find.byTooltip('Ειδοποίηση για το 040: ενεργή'), findsOneWidget);
    await t.tap(find.byIcon(Icons.notifications_active));
    await t.pump();
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pumpAndSettle();
    expect(find.byType(AlertSheet), findsOneWidget);
  });

  testWidgets('a timetable-only city (no vehicles, no alerts): no bell', (t) async {
    await _pump(t, city: City.drama);
    expect(find.byIcon(Icons.notifications_outlined), findsNothing);
    expect(find.byIcon(Icons.notifications_active), findsNothing);
  });
}
