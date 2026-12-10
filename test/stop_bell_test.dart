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

Future<AppStore> _pump(WidgetTester t, {City city = City.athens, bool withAlert = false, bool across = false}) async {
  debugLocale = greek;
  SharedPreferences.setMockInitialValues({});
  final st = LineStatic.fromJson(jsonDecode(File('test/fixtures/lines-040.json').readAsStringSync()) as Map<String, dynamic>);
  final live = LineLive.fromJson(jsonDecode(File('test/fixtures/line-040.json').readAsStringSync()) as Map<String, dynamic>);
  // A stop a bus of the fixture goes to.
  final id = st.variants.values.expand((v) => v.stops).firstWhere((s) => arrivalsAt(s, {'040': st}, {'040': live}, _nowS).isNotEmpty);
  final info = st.stops[id]!;
  final prefs = await SharedPreferences.getInstance();
  // [across]: a stop index where this stop has a twin across the road (as test/across_stop_test.dart, moved here).
  final trips = across ? _twinIndex(info.name, info.lat, info.lon) : null;
  final api = Api(
    city: city,
    client: MockClient((r) async => trips != null && r.url.path.endsWith('trips.json')
        ? http.Response.bytes(utf8.encode(jsonEncode(trips)), 200, headers: {'content-type': 'application/json'})
        : http.Response('', 503)),
    cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
  );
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

// A loop line L: out past [name], round at ΑΥΛΑΚΙ, back past ΑΠΕΝΑΝΤΙ on the other side of the road (~58 m).
Map<String, Object?> _twinIndex(String name, double lat, double lon) => {
      'v': 't',
      's': [
        ['ΑΦΕΤΗΡΙΑ', lat - 0.0005, lon - 0.005],
        [name, lat, lon],
        ['ΑΥΛΑΚΙ', lat - 0.0005, lon + 0.015],
        ['ΑΠΕΝΑΝΤΙ', lat - 0.0005, lon + 0.0002],
        ['ΕΠΟΜΕΝΗ', lat, lon + 0.001],
      ],
      'l': {
        'L': {'v': [0, 1, 4, 2, 3, 0]},
      },
    };

void main() {
  tearDown(() => debugLocale = null);

  // UX v2 (3A, Harold 2026-12-10): no «Πώς πάω εκεί» / «Ταξίδι από εδώ», no «N γραμμές»; the stop across the
  // road is a link of its own under the name, so it squeezes neither the name nor «προς …».
  testWidgets('header: no route buttons, no line count, the stop across the road on its own row', (t) async {
    await _pump(t, across: true);
    for (var k = 0; k < 10 && find.textContaining('Απέναντι').evaluate().isEmpty; k++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50))); // the disk cache and the fetch
      await t.pump();
    }
    expect(find.text('Πώς πάω εκεί'), findsNothing);
    expect(find.text('Ταξίδι από εδώ'), findsNothing);
    expect(find.text('1 γραμμή'), findsNothing);
    final link = find.text('Απέναντι στάση · 58 μ.');
    expect(link, findsOneWidget);
    final name = find.byType(Text).first; // the stop's name
    expect(t.getTopLeft(link).dy, greaterThan(t.getBottomLeft(name).dy - 1)); // under the name, not beside it
    expect(t.getTopLeft(link).dy, lessThan(t.getTopLeft(find.byIcon(Icons.notifications_outlined)).dy)); // above the rows
  });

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
