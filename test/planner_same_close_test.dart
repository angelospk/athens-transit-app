// Parity with the web planner (athens-transit-map src/lib/trip.ts, TripPlanner.svelte):
// same-point ends are called out without a plan request; close ends show a walking card first.
import 'dart:convert';

import 'package:athens_transit/core/places_index.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/plan_rows.dart';
import 'package:athens_transit/ui/planner_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_cache.dart';

const _a = (37.9755, 23.7355);
const _b = (37.9855, 23.7455);
const _launcher = MethodChannel('plugins.flutter.io/url_launcher');

List<String> _captureLaunches() {
  final urls = <String>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(_launcher, (call) async {
    if (call.method == 'launch') {
      urls.add((call.arguments as Map<Object?, Object?>)['url'] as String);
      return true;
    }
    return null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(_launcher, null));
  return urls;
}

final _trips = jsonEncode({
  'v': '2026-12-12',
  's': [
    ['ΑΦΕΤΗΡΙΑ', _a.$1, _a.$2],
    ['ΤΕΡΜΑ', _b.$1, _b.$2],
  ],
  'l': {
    '040': {
      'v1': [0, 1],
    },
  },
  'ids': ['1', '2'],
});

final _lines = jsonEncode({
  'lines': [
    {'id': '040', 'name': 'ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ'},
  ],
});

String _plan() {
  final n = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 300;
  return jsonEncode({
    'lines': {
      'oasa:040': {'id': 'oasa:040', 'label': '040', 'mode': 'bus'},
    },
    'stops': {
      'oasa:1': {'id': 'oasa:1', 'name': 'ΑΦΕΤΗΡΙΑ'},
      'oasa:2': {'id': 'oasa:2', 'name': 'ΤΕΡΜΑ'},
    },
    'itineraries': [
      {
        'depart_at': n,
        'arrive_at': n + 600,
        'duration_s': 600,
        'legs': [
          {
            'kind': 'ride',
            'from': {'stop': 'oasa:1', 'lat': _a.$1, 'lon': _a.$2},
            'to': {'stop': 'oasa:2', 'lat': _b.$1, 'lon': _b.$2},
            'depart_at': n,
            'arrive_at': n + 600,
            'line': 'oasa:040',
            'mode': 'bus',
            'headsign': 'ΤΕΡΜΑ',
          },
        ],
      },
    ],
  });
}

http.Response _json(String body) => http.Response.bytes(
  utf8.encode(body),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

MockClient _net(List<String> paths, {String? plan}) => MockClient((req) async {
  final p = req.url.path;
  paths.add(p);
  if (p.endsWith('trips.json')) return _json(_trips);
  if (p.endsWith('lines.json')) return _json(_lines);
  if (p.endsWith('metro.json')) return _json('{"lines":{},"stations":[]}');
  if (p.contains('/v2/plan')) return _json(plan ?? _plan());
  return http.Response('', 404);
});

Future<void> _pump(
  WidgetTester t,
  MockClient client,
  ({String label, List<(double, double)> pts}) from,
  ({String label, List<(double, double)> pts}) to,
) async {
  debugLocale = greek;
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(await SharedPreferences.getInstance());
  final api = Api(client: client, cache: MemoryCache());
  t.view.physicalSize = const Size(1080, 4000);
  t.view.devicePixelRatio = 2.75;
  addTearDown(t.view.reset);
  await t.runAsync(loadPlacesIndex);
  planRequest.value = (from: from, to: to);
  await t.pumpWidget(
    Deps(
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
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  tearDown(() {
    debugLocale = null;
    planRequest.value = null;
  });

  testWidgets(
    'same-point ends: alert plus change destination, no plan request',
    (t) async {
      final paths = <String>[];
      await _pump(
        t,
        _net(paths),
        (label: 'ΣΥΝΤΑΓΜΑ', pts: const [(37.975, 23.735)]),
        (label: 'ΣΥΝΤΑΓΜΑ', pts: const [(37.9751, 23.7351)]),
      );
      expect(
        find.text('Αφετηρία και προορισμός είναι το ίδιο σημείο.'),
        findsOneWidget,
      );
      expect(find.text('Άλλαξε προορισμό'), findsOneWidget);
      expect(paths.where((p) => p.contains('/v2/plan')), isEmpty);
      expect(find.byType(PlanRow), findsNothing);
      await t.tap(find.text('Άλλαξε προορισμό'));
      await t.pumpAndSettle();
      expect(find.textContaining('Πού πας;'), findsOneWidget);
    },
  );

  testWidgets('close ends: walk card first, then transit on request', (
    t,
  ) async {
    final paths = <String>[];
    await _pump(
      t,
      _net(paths),
      (label: 'ΑΦΕΤΗΡΙΑ', pts: const [_a]),
      (label: 'ΤΕΡΜΑ', pts: const [(37.9765, 23.7355)]),
    );
    expect(find.text('Με τα πόδια'), findsOneWidget);
    expect(find.text('Δείξε και συγκοινωνία'), findsOneWidget);
    expect(paths.where((p) => p.contains('/v2/plan')), isEmpty);
    expect(find.byType(PlanRow), findsNothing);
    await t.tap(find.text('Δείξε και συγκοινωνία'));
    await t.pumpAndSettle();
    expect(paths.where((p) => p.contains('/v2/plan')), isNotEmpty);
    expect(find.byType(PlanRow), findsOneWidget);
  });

  testWidgets('close ends: tapping «Με τα πόδια» opens walking directions', (
    t,
  ) async {
    final urls = _captureLaunches();
    await _pump(
      t,
      _net(<String>[]),
      (label: 'ΑΦΕΤΗΡΙΑ', pts: const [_a]),
      (label: 'ΤΕΡΜΑ', pts: const [(37.9765, 23.7355)]),
    );
    await t.tap(find.byKey(const ValueKey('planWalkCard')));
    await t.pumpAndSettle();
    expect(urls, [
      'https://www.google.com/maps/dir/?api=1&destination=37.9765,23.7355&travelmode=walking&dir_action=navigate',
    ]);
  });

  testWidgets('tapping «Με τα πόδια» opens Apple Maps on iOS', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final urls = _captureLaunches();
    await _pump(
      t,
      _net(<String>[]),
      (label: 'ΑΦΕΤΗΡΙΑ', pts: const [_a]),
      (label: 'ΤΕΡΜΑ', pts: const [(37.9765, 23.7355)]),
    );
    await t.tap(find.byKey(const ValueKey('planWalkCard')));
    await t.pumpAndSettle();
    expect(urls, ['https://maps.apple.com/?daddr=37.9765,23.7355&dirflg=w']);
  });

  testWidgets('changing to no-transit ends and back refetches the plan', (
    t,
  ) async {
    final paths = <String>[];
    await _pump(
      t,
      _net(paths),
      (label: 'ΑΦΕΤΗΡΙΑ', pts: const [_a]),
      (label: 'ΤΕΡΜΑ', pts: const [_b]),
    );
    expect(paths.where((p) => p.contains('/v2/plan')), isNotEmpty);
    planRequest.value = (
      from: (label: 'ΣΥΝΤΑΓΜΑ', pts: const [(37.975, 23.735)]),
      to: (label: 'ΣΥΝΤΑΓΜΑ', pts: const [(37.9751, 23.7351)]),
    );
    await t.pumpAndSettle();
    expect(
      find.text('Αφετηρία και προορισμός είναι το ίδιο σημείο.'),
      findsOneWidget,
    );
    final before = paths.where((p) => p.contains('/v2/plan')).length;
    planRequest.value = (
      from: (label: 'ΑΦΕΤΗΡΙΑ', pts: const [_a]),
      to: (label: 'ΤΕΡΜΑ', pts: const [_b]),
    );
    await t.pumpAndSettle();
    expect(
      paths.where((p) => p.contains('/v2/plan')).length,
      greaterThan(before),
    );
    expect(find.byType(PlanRow), findsOneWidget);
  });

  testWidgets('far ends still request the plan and show no same/walk card', (
    t,
  ) async {
    final paths = <String>[];
    await _pump(
      t,
      _net(paths),
      (label: 'ΑΦΕΤΗΡΙΑ', pts: const [_a]),
      (label: 'ΤΕΡΜΑ', pts: const [_b]),
    );
    expect(
      find.text('Αφετηρία και προορισμός είναι το ίδιο σημείο.'),
      findsNothing,
    );
    expect(find.text('Με τα πόδια'), findsNothing);
    expect(paths.where((p) => p.contains('/v2/plan')), isNotEmpty);
    expect(find.byType(PlanRow), findsOneWidget);
  });

  testWidgets('walk-only result opens walking directions on tap', (t) async {
    final urls = _captureLaunches();
    await _pump(
      t,
      _net(
        <String>[],
        plan: jsonEncode({
          'itineraries': [],
          'walk_only': {'distance_m': 400, 'duration_s': 300},
        }),
      ),
      (label: 'ΑΦΕΤΗΡΙΑ', pts: const [_a]),
      (label: 'ΤΕΡΜΑ', pts: const [_b]),
    );
    expect(find.byKey(const ValueKey('planWalkOnly')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('planWalkOnly')));
    await t.pumpAndSettle();
    expect(urls, [
      'https://www.google.com/maps/dir/?api=1&destination=37.9855,23.7455&travelmode=walking&dir_action=navigate',
    ]);
  });
}
