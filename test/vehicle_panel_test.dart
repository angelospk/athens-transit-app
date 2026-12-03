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
    await settle(t, () => shown(find.text('Πες μου πότε να φύγω')));
    expect(find.textContaining('χωρίς σύνδεση'), findsNothing);
    // One primary button while you wait; «Περισσότερα» open by default, the vehicle number in it.
    expect(find.text('Πες μου πότε να φύγω'), findsOneWidget);
    expect(find.text('Πού κατεβαίνω;'), findsNothing);
    expect(find.text('Κλείδωσε στο λεωφορείο'), findsNothing);
    expect(find.text('Περισσότερα'), findsOneWidget);
    expect(find.text('όχημα 44548'), findsOneWidget);
  });

  // #58: the bus card has one primary button, and GPS («you are on this bus») changes it without a tap.
  testWidgets('one primary button that changes by itself once you are on the bus', (t) async {
    final (store, api) = await _pump(t);
    final primary = find.byWidgetPredicate((w) => w is FilledButton);
    expect(primary, findsOneWidget);
    expect(find.descendant(of: primary, matching: find.text('Πες μου πότε να φύγω')), findsOneWidget);

    onBus.value = '040|44548'; // what the map's GPS check says
    await t.pump();
    expect(primary, findsOneWidget);
    expect(find.text('Πες μου πότε να φύγω'), findsNothing);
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
    expect(find.text('Η γραμμή 040'), findsOneWidget); // the line card, one tap away
  });

  // #58: a row of the stop card shows one number, the minutes: no «μετά …», no stops-away or delay line.
  testWidgets('a stop row in minutes-only form shows one number', (t) async {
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
    expect(find.textContaining('μετά'), findsNothing);
    expect(find.textContaining('αργεί'), findsNothing);
    expect(find.textContaining('στάσεις'), findsNothing);
  });

  test('the delay reads as words, not as a signed number', () {
    expect(delayWords(30), 'στην ώρα του');
    expect(delayWords(-60), 'στην ώρα του');
    expect(delayWords(20 * 60), 'αργεί 20′');
    expect(delayWords(-3 * 60), 'νωρίτερα 3′');
  });
}

// The 040's bus 44548 opened online, from no stop.
Future<(AppStore, Api)> _pump(WidgetTester t) async {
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
    live: LiveHub(api),
    api: api,
    child: MaterialApp(
      theme: buildTheme(Brightness.light),
      home: Scaffold(body: VehiclePanel(line: '040', vehicleId: '44548', scroll: ScrollController())),
    ),
  ));
  await settle(t, () => shown(find.text('Πες μου πότε να φύγω')));
  return (store, api);
}
