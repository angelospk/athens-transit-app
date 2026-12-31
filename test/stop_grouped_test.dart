// WS1 (2026-12-11), the stop card: two buses of one line and way on one row («μετά …»), the timetable's runs
// of one line and place on one row, at most 4 such rows before «Περισσότερα», and in a city whose buses send
// no position a bell that sets a note from the timetable.
import 'dart:convert';

import 'package:athens_transit/core/athens_time.dart';
import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_cache.dart';

const lat0 = 38.0, lon0 = 23.7;
List<double> north(double m) => [lat0 + m / 111195, lon0];

// Line [id]: A → B → C due north, 2100 m a leg; the stop is B. No shape: the route is the straight lines.
LineStatic line(String id, {bool shape = false}) => LineStatic.fromJson({
  'id': id,
  'variants': {
    'v1': {
      'headsign': 'ΑΡΧΗ - ΤΕΛΟΣ $id',
      'direction': 0,
      'shape': shape
          ? [
              for (final m in [0.0, 4200.0]) north(m),
            ]
          : [],
      'stops': ['a', 'b', 'c'],
    },
  },
  'stops': {
    for (final (s, m) in [('a', 0.0), ('b', 2100.0), ('c', 4200.0)])
      s: {
        'name': 'ΣΤΑΣΗ ${s.toUpperCase()}',
        'lat': north(m)[0],
        'lon': north(m)[1],
      },
  },
});

// Reproduce the Athens 00:05:50 failure with departures on both sides of midnight.
final _now = DateTime.utc(2026, 12, 31, 22, 5, 50);

// Before 03:00 the timetable still uses the previous service day.
String depIn(int s) {
  final w = athensWall(_now);
  final at =
      (w.hour < 3 ? w.hour + 24 : w.hour) * 3600 + w.minute * 60 + w.second + s;
  return '${(at ~/ 3600).toString().padLeft(2, '0')}:${(at % 3600 ~/ 60).toString().padLeft(2, '0')}';
}

Map<String, dynamic> sched(String id, List<String> deps) => {
  'line': id,
  'directions': [
    {
      'direction': 0,
      'headsign': 'ΤΕΛΟΣ $id',
      'departures': [
        for (final t in deps) {'t': t},
      ],
    },
  ],
};

Future<void> pump(
  WidgetTester t, {
  required City city,
  required Map<String, List<String>> runs,
  Map<String, LineLive> lives = const {},
  int? nowS,
}) async {
  debugLocale = greek;
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final api = Api(
    city: city,
    client: MockClient((r) async {
      final m = RegExp(r'/v1/lines/([^/]+)/schedule').firstMatch(r.url.path);
      if (m != null && runs[m[1]] != null) {
        return http.Response.bytes(
          utf8.encode(jsonEncode(sched(m[1]!, runs[m[1]]!))),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('', 503);
    }),
    cache: MemoryCache(),
  );
  final ids = {...runs.keys, ...lives.keys}.toList();
  final store = AppStore(prefs, city: city);
  for (final l in lives.keys) {
    store.toggleMyLine(l);
  }
  final hub = LiveHub(
    api,
    clockMs: () => nowS == null ? _now.millisecondsSinceEpoch : nowS * 1000,
  );
  for (final l in ids) {
    hub.statics[l] = line(l, shape: lives.containsKey(l));
  }
  hub.lives.addAll(lives);
  final b = hub.statics[ids.first]!.stops['b']!;
  await t.binding.setSurfaceSize(const Size(400, 1400));
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(
    Deps(
      store: store,
      live: hub,
      api: api,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        locale: greek,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: StopPanel(
            stop: StopRef(name: b.name, lat: b.lat, lon: b.lon, lines: ids),
            scroll: ScrollController(),
          ),
        ),
      ),
    ),
  );
  await t.pump();
}

void main() {
  tearDown(() {
    debugLocale = null;
    setTimetableNote = (context, utc, title, body) async =>
        throw StateError('no fake');
  });

  testWidgets(
    'two live buses of one line and way: one row, the second muted under the first',
    (t) async {
      const nowS = 1791187852;
      Map<String, Object?> bus(String id, double m) => {
        'id': id,
        'lat': north(m)[0],
        'lon': north(m)[1],
        'position_at': nowS,
        'variant': 'v1',
        'next_stop_id': 'b',
        'speed': 4.2,
      };
      final live = LineLive.fromJson({
        'line': '040',
        'updated_at': nowS,
        'vehicles': [
          bus('x1', 1092),
          bus('x2', 0),
        ], // 1008 m (4′) and 2100 m (8′) from the stop
      });
      await pump(
        t,
        city: City.athens,
        runs: const {},
        lives: {'040': live},
        nowS: nowS,
      );
      expect(find.byType(ArrivalRow), findsOneWidget);
      expect(find.text('4′'), findsOneWidget);
      expect(find.text('μετά 8′'), findsOneWidget);
    },
  );

  testWidgets(
    'the timetable: one row per line and place, the next runs muted under the first',
    (t) async {
      await pump(
        t,
        city: City.athens,
        runs: {
          'L1': [depIn(300), depIn(1200), depIn(2100)],
        },
      );
      expect(find.text('→ Τελος L1'), findsOneWidget);
      expect(find.textContaining('μετά ~'), findsOneWidget);
      expect(find.text('Περισσότερα (+0)'), findsNothing);
    },
  );

  testWidgets(
    'more than 4 planned rows: 4, then «Περισσότερα (+N)» shows the rest',
    (t) async {
      await pump(
        t,
        city: City.athens,
        runs: {
          for (var k = 1; k <= 6; k++) 'L$k': [depIn(120 + k * 60)],
        },
      );
      expect(find.textContaining('→ Τελος L'), findsNWidgets(4));
      expect(find.text('Περισσότερα (+2)'), findsOneWidget);
      await t.tap(find.text('Περισσότερα (+2)'));
      await t.pump();
      expect(find.textContaining('→ Τελος L'), findsNWidgets(6));
      expect(find.textContaining('Περισσότερα'), findsNothing);
    },
  );

  testWidgets('a city with live buses: no timetable bell', (t) async {
    await pump(
      t,
      city: City.athens,
      runs: {
        'L1': [depIn(600)],
      },
    );
    expect(find.byIcon(Icons.notifications_outlined), findsNothing);
  });

  testWidgets(
    'a timetable-only city (Drama): the bell sets a note 5′ before the run passes, from the timetable',
    (t) async {
      final got = <(DateTime, String, String)>[];
      setTimetableNote = (context, utc, title, body) async {
        got.add((utc, title, body));
        return true;
      };
      await pump(
        t,
        city: City.drama,
        runs: {
          'L1': [depIn(600), depIn(1500)],
        },
      );
      expect(find.text('→ Τελος L1'), findsOneWidget);
      final bell = find.byTooltip('Ειδοποίησέ με για το L1 (από το πρόγραμμα)');
      expect(bell, findsOneWidget);
      final before = DateTime.now().toUtc();
      await t.tap(bell);
      await t.pump();
      await t.pump();
      expect(got, hasLength(1));
      // The run passes the stop ~600 + 500 s from now (to the minute below): the note 5′ before that.
      final inS = got.single.$1.difference(before).inSeconds;
      expect(inS, inInclusiveRange(1100 - 60 - 300 - 2, 1100 - 300 + 2));
      expect(got.single.$2, 'L1 → Τελος L1 · από το πρόγραμμα');
      expect(
        got.single.$3,
        startsWith('Σταση B: προγραμματισμένο πέρασμα σε ~5′ ('),
      );
      expect(got.single.$3, endsWith('· χωρίς GPS'));
      expect(find.textContaining('Θα σε ειδοποιήσουμε στις'), findsOneWidget);
    },
  );

  testWidgets(
    'Drama: a run under 6′ away gets its note a minute from now; one about to pass gets none',
    (t) async {
      final got = <DateTime>[];
      setTimetableNote = (context, utc, title, body) async {
        got.add(utc);
        return true;
      };
      // L1 passes in ~4′ (at least 1′ from now); L2 is due now (its departure + 500 s is this minute).
      await pump(
        t,
        city: City.drama,
        runs: {
          'L1': [depIn(-250)],
          'L2': [depIn(-500)],
        },
      );
      final before = DateTime.now().toUtc();
      await t.tap(find.byTooltip('Ειδοποίησέ με για το L1 (από το πρόγραμμα)'));
      await t.pump();
      await t.pump();
      expect(got, hasLength(1));
      expect(got.single.difference(before).inSeconds, inInclusiveRange(58, 62));
      ScaffoldMessenger.of(t.element(find.byType(StopPanel)))
          .removeCurrentSnackBar();
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Ειδοποίησέ με για το L2 (από το πρόγραμμα)'));
      await t.pump();
      expect(got, hasLength(1)); // no new note
      expect(
        find.text('Το L2 περνά τώρα, σύμφωνα με το πρόγραμμα.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('Drama: no notification permission, no note, and it says so', (
    t,
  ) async {
    setTimetableNote = (context, utc, title, body) async => false;
    await pump(
      t,
      city: City.drama,
      runs: {
        'L1': [depIn(900)],
      },
    );
    await t.tap(find.byTooltip('Ειδοποίησέ με για το L1 (από το πρόγραμμα)'));
    await t.pump();
    await t.pump();
    expect(
      find.text('Για να σε ειδοποιήσουμε, χρειάζεται άδεια ειδοποιήσεων.'),
      findsOneWidget,
    );
  });
}
