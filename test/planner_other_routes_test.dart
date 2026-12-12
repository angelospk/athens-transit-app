// The planner results as one list: the timed trips, then «Άλλες διαδρομές» with the phone's own estimates,
// without a bus line that a timed trip already rides alone. Offline (no timed trips) the old headings stay.
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/places_index.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/plan_rows.dart';
import 'package:athens_transit/ui/planner_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _a = (37.9755, 23.7355), _b = (37.9855, 23.7455);

// Two bus lines run straight from Αφετηρία to Τέρμα: 040 and 550.
final _trips = jsonEncode({
  'v': '2026-12-12',
  's': [
    ['ΑΦΕΤΗΡΙΑ', _a.$1, _a.$2],
    ['ΤΕΡΜΑ', _b.$1, _b.$2],
  ],
  'l': {
    '040': {'v1': [0, 1]},
    '550': {'v1': [0, 1]},
  },
  'ids': ['1', '2'],
});
final _lines = jsonEncode({
  'lines': [
    {'id': '040', 'name': 'ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ'},
    {'id': '550', 'name': 'ΚΗΦΙΣΙΑ - Π. ΦΑΛΗΡΟ'},
    {'id': 'A1', 'name': 'ΑΦΕΤΗΡΙΑ - ΑΛΛΑΓΗ'},
    {'id': 'B2', 'name': 'ΑΛΛΑΓΗ - ΜΑΚΡΙΑ'},
  ],
});

Map<String, dynamic> _ride(String line, int dep, int arr) => {
      'kind': 'ride',
      'from': {'stop': 'oasa:1', 'lat': _a.$1, 'lon': _a.$2},
      'to': {'stop': 'oasa:2', 'lat': _b.$1, 'lon': _b.$2},
      'depart_at': dep,
      'arrive_at': arr,
      'line': 'oasa:$line',
      'mode': 'bus',
      'headsign': 'ΤΕΡΜΑ',
    };

// The planner's answer: [rides] as one itinerary each, leaving in 5′.
String _plan(List<String> rides, {List<List<String>> changes = const []}) {
  final n = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 300;
  return jsonEncode({
    'lines': {
      for (final l in [...rides, ...changes.expand((c) => c)]) 'oasa:$l': {'id': 'oasa:$l', 'label': l, 'mode': 'bus'},
    },
    'stops': {
      'oasa:1': {'id': 'oasa:1', 'name': 'ΑΦΕΤΗΡΙΑ'},
      'oasa:2': {'id': 'oasa:2', 'name': 'ΤΕΡΜΑ'},
    },
    'itineraries': [
      for (final l in rides)
        {
          'depart_at': n,
          'arrive_at': n + 600,
          'duration_s': 600,
          'legs': [_ride(l, n, n + 600)],
        },
      for (final c in changes)
        {
          'depart_at': n,
          'arrive_at': n + 1500,
          'duration_s': 1500,
          'legs': [_ride(c[0], n, n + 600), _ride(c[1], n + 900, n + 1500)],
        },
    ],
  });
}

http.Response _json(String body) => http.Response.bytes(utf8.encode(body), 200, headers: {'content-type': 'application/json; charset=utf-8'});

// No line runs from Αφετηρία to Μακριά: the A1 to Αλλαγή, 100 m on foot, then the B2.
const _far = (38.0155, 23.7355);
final _changeTrips = jsonEncode({
  'v': '2026-12-12',
  's': [
    ['ΑΦΕΤΗΡΙΑ', _a.$1, _a.$2],
    ['ΑΛΛΑΓΗ', 37.9955, 23.7355],
    ['ΑΛΛΑΓΗ Β', 37.9964, 23.7355],
    ['ΜΑΚΡΙΑ', _far.$1, _far.$2],
  ],
  'l': {
    'A1': {'v1': [0, 1]},
    'B2': {'v1': [2, 3]},
  },
  'ids': ['1', '2', '3', '4'],
});

MockClient _net(String? plan, {String? trips}) => MockClient((req) async {
      final p = req.url.path;
      if (p.endsWith('trips.json')) return _json(trips ?? _trips);
      if (p.endsWith('lines.json')) return _json(_lines);
      if (p.endsWith('metro.json')) return _json('{"lines":{},"stations":[]}');
      if (p.contains('/v2/plan')) return plan == null ? http.Response('', 404) : _json(plan);
      return http.Response('', 404);
    });

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 15; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await t.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _pump(WidgetTester t, MockClient client, {(double, double) to = _b}) async {
  debugLocale = greek;
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(await SharedPreferences.getInstance());
  final api = Api(client: client, cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
  t.view.physicalSize = const Size(1080, 4000);
  t.view.devicePixelRatio = 2.75;
  addTearDown(t.view.reset);
  await t.runAsync(loadPlacesIndex);
  planRequest.value = (from: (label: 'Αφετηρία', pts: const [_a]), to: (label: 'Τέρμα', pts: [to]));
  await t.pumpWidget(Deps(
    store: store,
    live: LiveHub(api),
    api: api,
    child: MaterialApp(
      theme: buildTheme(Brightness.light),
      locale: greek,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: const Scaffold(body: PlannerScreen()),
    ),
  ));
  await _settle(t);
}

Finder _card(String line) => find.byKey(ValueKey('$line|Αφετηρία|Τέρμα'));

void main() {
  tearDown(() {
    debugLocale = null;
    planRequest.value = null;
    rootBundle.clear();
  });

  testWidgets('timed trips, then «Άλλες διαδρομές» without the line a timed trip rides alone', (t) async {
    await _pump(t, _net(_plan(['040'])));
    expect(find.byType(PlanRow), findsOneWidget);
    expect(find.text('Άλλες διαδρομές'), findsOneWidget);
    expect(find.text('Γραμμές κοντά, χωρίς ώρες'), findsNothing);
    expect(find.text('Χωρίς αλλαγή'), findsNothing);
    expect(_card('040'), findsNothing); // the timed trip has it already
    expect(_card('550'), findsOneWidget);
    expect(find.textContaining('η αναμονή είναι live'), findsOneWidget); // the footnote stays
  });

  testWidgets('every local line already timed: no «Άλλες διαδρομές» heading', (t) async {
    await _pump(t, _net(_plan(['040', '550'])));
    expect(find.byType(PlanRow), findsNWidgets(2));
    expect(_card('040'), findsNothing);
    expect(_card('550'), findsNothing);
    expect(find.text('Άλλες διαδρομές'), findsNothing);
    expect(find.text('Γραμμές κοντά, χωρίς ώρες'), findsNothing);
  });

  testWidgets('no timed trips (no planner): «Χωρίς αλλαγή» with every local line, as before', (t) async {
    await _pump(t, _net(null));
    expect(find.byType(PlanRow), findsNothing);
    expect(find.text('Χωρίς αλλαγή'), findsOneWidget);
    expect(find.text('Άλλες διαδρομές'), findsNothing);
    expect(_card('040'), findsOneWidget);
    expect(_card('550'), findsOneWidget);
  });

  testWidgets('a change a timed trip makes already is not repeated; offline it is the one change card', (t) async {
    final change = find.byIcon(Icons.arrow_forward);
    await _pump(t, _net(null, trips: _changeTrips), to: _far);
    expect(find.text('Με μία αλλαγή'), findsOneWidget);
    expect(change, findsOneWidget);
    rootBundle.clear();
    await _pump(t, _net(_plan(const [], changes: const [['A1', 'B2']]), trips: _changeTrips), to: _far);
    expect(find.byType(PlanRow), findsOneWidget);
    expect(change, findsNothing);
    expect(find.text('Άλλες διαδρομές'), findsNothing);
  });
}
