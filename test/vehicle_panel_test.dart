import 'dart:io';

import 'package:athens_transit/core/eta.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/core/rules.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/vehicle_screen.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Real I/O (the disk cache) between frames: its callbacks run on the next pump.
// Real I/O (the disk cache, the fixtures) until [done]: a fixed wait failed under a parallel test run.
Future<void> settle(WidgetTester t, bool Function() done) async {
  for (var i = 0; i < 200 && !done(); i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await t.pump();
  }
}

bool shown(Finder f) => f.evaluate().isNotEmpty;

void main() {
  // A bus of a line the app does not poll, opened without a network: the panel must recover by itself
  // when the network is back (it used to stay on "Δεν βρέθηκε το λεωφορείο").
  testWidgets('a bus opened offline shows up once the network is back', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    var online = false;
    final client = MockClient((r) async {
      if (!online) throw const SocketException('offline');
      final f = r.url.host == 'transit.haroldpoi.dev' ? 'line-040.json' : 'lines-040.json'; // live : static
      return http.Response(File('test/fixtures/$f').readAsStringSync(), 200, headers: {'content-type': 'application/json; charset=utf-8'});
    });
    final api = Api(client: client, cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
    await t.pumpWidget(Deps(
      store: AppStore(prefs),
      live: LiveHub(api),
      api: api,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(body: VehiclePanel(line: '040', vehicleId: '44548', scroll: ScrollController())),
      ),
    ));
    await settle(t, () => shown(find.textContaining('χωρίς σύνδεση')));
    expect(find.textContaining('χωρίς σύνδεση'), findsOneWidget);

    online = true;
    await t.pump(const Duration(seconds: 15)); // the retry timer, in fake time
    await settle(t, () => shown(find.text('Πότε να φύγω')));
    expect(find.textContaining('χωρίς σύνδεση'), findsNothing);
    // Pack 4: clean top surface; vehicle ID, fresh GPS age, speed, and run guess sit inside collapsed disclosure.
    expect(find.text('Είμαι μέσα'), findsOneWidget);
    expect(find.text('Πότε να φύγω'), findsOneWidget);
    expect(find.text('Κλείδωσε στο λεωφορείο'), findsNothing);
    expect(find.byKey(const ValueKey('vehicleStaleWarning')), findsNothing);
    expect(find.byType(ExpansionTile), findsOneWidget);
    expect(find.text('Λεπτομέρειες οχήματος'), findsOneWidget);
    expect(find.text('όχημα 44548'), findsNothing);
    await t.tap(find.byKey(const ValueKey('vehicleDetailsTile')));
    await t.pumpAndSettle();
    expect(find.text('όχημα 44548'), findsOneWidget);
  });

  // UX v2 1A: «Είμαι μέσα» and «Πότε να φύγω» side by side at the bottom; GPS («you are on this bus») makes
  // them one button, where you get off, without a tap.
  testWidgets('two buttons while you wait, one once you are on the bus', (t) async {
    final (store, api) = await _pump(t);
    final primary = find.byWidgetPredicate((w) => w is FilledButton);
    expect(primary, findsNWidgets(2));
    expect(find.descendant(of: primary, matching: find.text('Είμαι μέσα')), findsOneWidget);
    expect(find.descendant(of: primary, matching: find.text('Πότε να φύγω')), findsOneWidget);
    // Both on one row, «Είμαι μέσα» first.
    expect(t.getCenter(find.text('Είμαι μέσα')).dy, closeTo(t.getCenter(find.text('Πότε να φύγω')).dy, 1));
    expect(t.getCenter(find.text('Είμαι μέσα')).dx, lessThan(t.getCenter(find.text('Πότε να φύγω')).dx));

    onBus.value = '040|44548'; // what the map's GPS check says
    await t.pump();
    expect(primary, findsOneWidget);
    expect(find.text('Πότε να φύγω'), findsNothing);
    expect(find.text('Είμαι μέσα'), findsNothing);
    expect(find.descendant(of: primary, matching: find.text('Πού κατεβαίνεις;')), findsOneWidget);

    // A stop to get off at is set (a ride alert for this bus): the card says where, the button changes it.
    final st = (await t.runAsync(() => api.lineStatic('040')))!;
    final stops = st.variants['5512']!.stops;
    final k = stops.indexOf('60810') + 3;
    store.putRule(Rule(
      id: 'ride1', line: '040', variant: '5512', stopIndex: k, stopId: stops[k], stopName: 'ΣΤ. ΣΥΓΓΡΟΥ-ΦΙΞ',
      mode: AlertMode.stops, n: 1, days: 0, startMin: 0, endMin: 0,
      untilS: DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600, live: true, kind: RuleKind.ride, vehicle: '44548',
    ));
    await t.pump();
    expect(find.text('Κατεβαίνεις'), findsOneWidget);
    expect(find.textContaining('Φιξ'), findsWidgets);
    expect(find.descendant(of: primary, matching: find.text('Άλλαξε στάση')), findsOneWidget);
    onBus.value = null;
  });

  testWidgets('the star on the bus card makes the line yours', (t) async {
    final (store, _) = await _pump(t);
    expect(store.myLines, isNot(contains('040')));
    await t.tap(find.byTooltip('Στις γραμμές μου'));
    await t.pump();
    expect(store.myLines, contains('040'));
    expect(find.byTooltip('Βγάλε από τις γραμμές μου'), findsOneWidget);
  });

  // UX v2 1A + Pack 4: next stops first, details tucked inside collapsed disclosure, buttons last.
  testWidgets('the bus card puts its next stops first and its buttons last', (t) async {
    t.view.physicalSize = const Size(1080, 2400); // a phone's height: the whole card is built
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    await _pump(t, bus: '44537'); // mid-route: more than five stops ahead
    final here = find.textContaining('εδώ τώρα');
    final detailsTile = find.byKey(const ValueKey('vehicleDetailsTile'));
    expect(find.byKey(const ValueKey('vehicleStaleWarning')), findsNothing);
    expect(find.textContaining('θέση πριν'), findsNothing);
    expect(find.text('όχημα 44537'), findsNothing);
    expect(here, findsOneWidget);
    expect(detailsTile, findsOneWidget);
    // Five stops with their minutes, then a link to the rest.
    final more = find.textContaining('Όλες οι επόμενες (');
    expect(more, findsOneWidget);
    final rows = find.byKey(const ValueKey('busStop'));
    expect(rows, findsNWidgets(5));
    double y(Finder f) => t.getTopLeft(f).dy;
    expect(y(find.byType(LineButton)), lessThan(y(here)));
    expect(y(here), lessThan(y(rows.first)));
    expect(y(rows.last), lessThan(y(more)));
    expect(y(more), lessThan(y(detailsTile)));
    expect(y(detailsTile), lessThan(y(find.text('Είμαι μέσα'))));
    // Expanding vehicle details reveals fresh GPS age and vehicle ID.
    await t.tap(detailsTile);
    await t.pumpAndSettle();
    expect(find.textContaining('θέση πριν'), findsOneWidget);
    expect(find.text('όχημα 44537'), findsOneWidget);
    // The old big number and «Περισσότερα» are gone; stats live collapsed inside «Ποιότητα γραμμής».
    expect(find.text('Περισσότερα'), findsNothing);
    expect(find.textContaining('στην επόμενη στάση'), findsNothing);
    expect(find.text('Ποιότητα γραμμής'), findsOneWidget);
    expect(find.text('ταχύτητες γραμμής'), findsNothing);
    await t.tap(find.byKey(const ValueKey('qualityDisclosure')));
    await t.pumpAndSettle();
    expect(find.text('ταχύτητες γραμμής'), findsOneWidget);
    await t.tap(more);
    await t.pump();
    expect(rows.evaluate().length, greaterThan(5));
  });

  testWidgets('the header opens the line in the direction of this vehicle', (t) async {
    await _pump(t);
    addTearDown(() => mapSel.value = null);
    await t.tap(find.descendant(of: find.byType(LineButton), matching: find.text('040')));
    await t.pump();
    final selected = mapSel.value as LineSel;
    expect(selected.line, '040');
    expect(selected.variants, {'5512'});
  });

  // #58: a row of the stop card shows the minutes big, no stops-away or delay line. The next buses of the same
  // line and way stay on the row, muted under it (WS1, 2026-12-11): a busy stop shows them all on one row.
  testWidgets('a stop row in minutes-only form: the minutes, the next buses muted, no delay', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final api = Api(client: MockClient((_) async => http.Response('{}', 404)), cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
    Arrival a(int eta) => Arrival(line: '040', variant: '5512', headsign: 'ΠΕΙΡΑΙΑΣ', vehicleId: 'v$eta', etaS: eta, stopsLeft: 2, delayS: 1260, positionAt: 0);
    await t.pumpWidget(Deps(
      store: AppStore(prefs),
      live: LiveHub(api),
      api: api,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(body: ArrivalRow(first: a(240), then: [a(660), a(1320)], minutesOnly: true)),
      ),
    ));
    expect(find.text('4′'), findsOneWidget);
    expect(find.text('μετά 11′, 22′'), findsOneWidget);
    expect(find.textContaining('αργεί'), findsNothing);
    expect(find.textContaining('στάσεις'), findsNothing);
  });

  test('the delay reads as words, not as a signed number; late >= +120 s, early <= -60 s', () {
    expect(delayWords(0), 'στην ώρα του');
    expect(delayWords(59), 'στην ώρα του');
    expect(delayWords(119), 'στην ώρα του');
    expect(delayWords(-59), 'στην ώρα του');
    expect(delayWords(120), 'αργεί 2′');
    expect(delayWords(-60), 'νωρίτερα 1′');
    expect(delayWords(20 * 60), 'αργεί 20′');
    expect(delayWords(-3 * 60), 'νωρίτερα 3′');
  });

  testWidgets('delayNote: on time within [-59 s, +119 s], late from +120 s, early from -60 s', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final api = Api(client: MockClient((_) async => http.Response('{}', 404)), cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
    final got = <int?, (String, Color)?>{};
    Color? lateColor;
    Color? onTimeColor;
    await t.pumpWidget(Deps(
      store: AppStore(prefs),
      live: LiveHub(api),
      api: api,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Builder(builder: (c) {
          lateColor = c.tones.late;
          onTimeColor = c.tones.onTime;
          for (final d in [null, -60, -59, 0, 59, 119, 120]) {
            got[d] = delayNote(c, d);
          }
          return const SizedBox();
        }),
      ),
    ));
    expect(got[null], isNull);
    for (final d in [-59, 0, 59, 119]) {
      expect(got[d]!.$1, 'στην ώρα του', reason: '$d s');
      expect(got[d]!.$2, onTimeColor);
    }
    expect(got[-60]!.$1, 'νωρίτερα 1′');
    expect(got[-60]!.$2, onTimeColor);
    expect(got[120]!.$1, 'αργεί 2′');
    expect(got[120]!.$2, lateColor);
  });
}

// The 040's bus 44548 opened online, from no stop.
Future<(AppStore, Api)> _pump(WidgetTester t, {String bus = '44548'}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final client = MockClient((r) async {
    final f = r.url.host == 'transit.haroldpoi.dev' ? 'line-040.json' : 'lines-040.json'; // live : static
    return http.Response(File('test/fixtures/$f').readAsStringSync(), 200, headers: {'content-type': 'application/json; charset=utf-8'});
  });
  final api = Api(client: client, cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
  final store = AppStore(prefs);
  await t.pumpWidget(Deps(
    store: store,
    live: LiveHub(api, clockMs: () => (1791187847 + 20) * 1000), // 20″ after the fixture's fix
    api: api,
    child: MaterialApp(
      theme: buildTheme(Brightness.light),
      home: Scaffold(body: VehiclePanel(line: '040', vehicleId: bus, scroll: ScrollController())),
    ),
  ));
  await settle(t, () => shown(find.text('Πότε να φύγω')));
  return (store, api);
}
