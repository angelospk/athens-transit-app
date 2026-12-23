// UX v2 7A/7C: a timed trip as a row (when it leaves, its chain with the walks at both ends, from where its
// first ride leaves, the change comfortable or tight) and the same trips on one time axis, where a tap picks one.
import 'dart:io';

import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/plan_rows.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'plan_test.dart' show leg;

PlanResponse _plan() => parsePlan({
      'service_day': '2026-12-10',
      'after': 1000,
      'last': false,
      'walk_only': null,
      'sources': [],
      'lines': {
        'stasy:M1': {'id': 'stasy:M1', 'label': 'M1', 'mode': 'metro', 'color': '#00A651', 'text_color': '#FFFFFF'},
        'stasy:M2': {'id': 'stasy:M2', 'label': 'M2', 'mode': 'metro', 'color': '#ED1C24', 'text_color': '#FFFFFF'},
        'oasa:550': {'id': 'oasa:550', 'label': '550', 'mode': 'bus'},
      },
      'stops': {
        'stasy:k': {'id': 'stasy:k', 'name': 'Κηφισιά'},
        'stasy:o': {'id': 'stasy:o', 'name': 'Ομόνοια'},
        'stasy:s': {'id': 'stasy:s', 'name': 'Σύνταγμα'},
        'oasa:1': {'id': 'oasa:1', 'name': 'ΠΛ. ΚΗΦΙΣΙΑΣ'},
        'oasa:2': {'id': 'oasa:2', 'name': 'ΠΑΝΟΡΜΟΥ'},
      },
      'itineraries': [
        // Κηφισιά → Σύνταγμα: 7′ to the platform, M1, a change at Ομόνοια with 3′ to spare, M2, 5′ out.
        {
          'depart_at': 1000,
          'arrive_at': 4210,
          'duration_s': 3210,
          'transfers': 1,
          'legs': [
            leg('walk', null, 'stasy:k', 1000, 1420, dist: 400),
            leg('ride', 'stasy:k', 'stasy:o', 1480, 3460, line: 'stasy:M1', mode: 'metro', head: 'ΠΕΙΡΑΙΑΣ', hops: 15),
            leg('walk', 'stasy:o', 'stasy:o', 3460, 3580, dist: 0),
            leg('ride', 'stasy:o', 'stasy:s', 3760, 3940, line: 'stasy:M2', mode: 'metro', head: 'ΕΛΛΗΝΙΚΟ', hops: 2),
            leg('walk', 'stasy:s', null, 3940, 4210, dist: 200),
          ],
        },
        // The 550, then M2 with 90 s to spare: tight.
        {
          'depart_at': 1600,
          'arrive_at': 3100,
          'duration_s': 1500,
          'transfers': 1,
          'legs': [
            leg('ride', 'oasa:1', 'oasa:2', 1600, 2600, line: 'oasa:550', mode: 'bus', hops: 9),
            leg('walk', 'oasa:2', 'stasy:o', 2600, 2800, dist: 100),
            leg('ride', 'stasy:o', 'stasy:s', 2890, 3100, line: 'stasy:M2', mode: 'metro', hops: 2),
          ],
        },
      ],
    })!;

Future<void> _pump(WidgetTester t, Widget child) async {
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(await SharedPreferences.getInstance());
  final api = Api(client: MockClient((_) async => http.Response('', 404)), cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
  t.view.physicalSize = const Size(1080, 2400);
  t.view.devicePixelRatio = 2.75;
  addTearDown(t.view.reset);
  await t.pumpWidget(Deps(
    store: store,
    live: LiveHub(api),
    api: api,
    child: MaterialApp(theme: buildTheme(Brightness.light), home: Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.all(16), child: child))),
  ));
  await t.pump();
}

const _ix = TripIndex(v: '', s: [], l: {});

void main() {
  testWidgets('a row: times, the chain with the walk at both ends, from where, no comfortable-change noise', (t) async {
    final r = _plan();
    final it = r.itineraries.first;
    var tapped = 0;
    await _pump(t, PlanRow(it: it, r: r, ix: _ix, now: false, onTap: () => tapped++));
    expect(find.text('${planClock(1000)} – ${planClock(4210)}'), findsOneWidget);
    expect(find.text('54′'), findsOneWidget);
    expect(find.text('7'), findsOneWidget); // 7′ walking to the platform
    expect(find.text('5'), findsOneWidget); // 5′ out of the station and on
    expect(find.text('M1'), findsOneWidget);
    expect(find.text('M2'), findsOneWidget);
    expect(find.text(planClock(1480)), findsOneWidget); // the metro: its timetable clock
    expect(find.text('από Κηφισιά'), findsOneWidget);
    expect(find.text('αλλαγή άνετα'), findsNothing);
    await t.tap(find.text('από Κηφισιά'));
    expect(tapped, 1);
  });

  testWidgets('a row: a tight change says so; no walk at an end shows none', (t) async {
    final r = _plan();
    await _pump(t, PlanRow(it: r.itineraries[1], r: r, ix: _ix, now: false, onTap: () {}));
    expect(find.byKey(const ValueKey('planTightBadge')), findsOneWidget);
    expect(find.text('αλλαγή οριακά'), findsNothing);
    expect(find.text('από ${titleCase('ΠΛ. ΚΗΦΙΣΙΑΣ')}'), findsOneWidget);
    expect(find.byIcon(Icons.directions_walk), findsNothing);
    expect(find.text('550'), findsOneWidget);
  });

  testWidgets('the timeline: one bar per trip, a tap picks one, its steps one tap away', (t) async {
    final r = _plan();
    Itinerary? opened;
    await _pump(t, PlanTimeline(its: r.itineraries, r: r, onOpen: (it) => opened = it));
    expect(find.byKey(const ValueKey('bar-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('bar-1')), findsOneWidget);
    expect(find.text('Φύγε ${planClock(1000)}'), findsOneWidget);
    expect(find.text('αλλαγή Ομόνοια άνετα'), findsNothing);
    expect(find.text('Κατέβα: Ομόνοια'), findsOneWidget);
    expect(find.text('Κατέβα: Σύνταγμα'), findsOneWidget);
    expect(find.text('Πάτα μια μπάρα για να διαλέξεις.'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('bar-1')));
    await t.pump();
    expect(find.text('Φύγε ${planClock(1600)}'), findsOneWidget);
    expect(find.text('Οριακά'), findsWidgets);
    await t.tap(find.text('Βήματα'));
    expect(opened, same(r.itineraries[1]));
  });

  testWidgets('the timeline keeps the picked trip when one before it leaves the list', (t) async {
    final r = _plan();
    final (a, b) = (r.itineraries[0], r.itineraries[1]);
    final its = ValueNotifier([a, b, a]);
    await _pump(t, ValueListenableBuilder(valueListenable: its, builder: (_, v, _) => PlanTimeline(its: v, r: r, onOpen: (_) {})));
    await t.tap(find.byKey(const ValueKey('bar-1')));
    await t.pump();
    its.value = [b, a]; // the first trip left: index 1 is now another trip
    await t.pump();
    expect(find.text('Φύγε ${planClock(1600)}'), findsOneWidget);
  });

  // 7C: at a phone's width the M2 of the first trip (3′ of 54′) is wider than its share of the axis, so «M2» fits,
  // and nothing overflows.
  testWidgets('the timeline on a narrow phone: no overflow, every trip still a bar', (t) async {
    final r = _plan();
    await _pump(t, SizedBox(width: 320, child: PlanTimeline(its: r.itineraries, r: r, onOpen: (_) {})));
    expect(t.takeException(), isNull);
    expect(find.byKey(const ValueKey('bar-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('bar-1')), findsOneWidget);
  });
}
