// «Γυρνάς σπίτι»: the direct ways home from where the user is, and the last run of each, the one that
// goes first on top («το πρώτο από τα τελευταία»).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:athens_transit/core/eta.dart';
import 'package:athens_transit/core/go_home.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/go_home_card.dart';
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

LineStatic line(String id) => LineStatic.fromJson({
  'id': id,
  'variants': {
    'out': {
      'headsign': 'ΚΕΝΤΡΟ - ΠΡΟΑΣΤΙΟ',
      'direction': 0,
      'shape': [
        for (final m in [0.0, 4200.0]) north(m),
      ],
      'stops': ['a', 'b', 'c'],
    },
  },
  'stops': {
    for (final (s, m) in [('a', 0.0), ('b', 3600.0), ('c', 4200.0)])
      s: {'name': s.toUpperCase(), 'lat': north(m)[0], 'lon': north(m)[1]},
  },
});

Map<String, dynamic> sched(List<String> deps) => {
  'directions': [
    {
      'direction': 0,
      'headsign': 'ΠΡΟΑΣΤΙΟ',
      'departures': [
        for (final t in deps) {'t': t},
      ],
    },
  ],
};

void main() {
  final ix = TripIndex(
    v: 't',
    s: [
      for (final (s, m) in [('A', 0.0), ('B', 3600.0), ('C', 4200.0)])
        (s, north(m)[0], north(m)[1]),
    ],
    l: {
      '040': {
        'out': [0, 1, 2],
      },
      '209': {
        'out': [0, 1, 2],
      },
      'X': {
        'back': [2, 1, 0],
      }, // the other way: not home
    },
  );
  final from = (north(50)[0], north(50)[1]);
  final home = (north(3650)[0], north(3650)[1]);

  test('the ways home: lines that ride from near here to near home, with where to board', () {
    final b = homeBoards(ix, from, home);
    expect(b.map((x) => x.line).toSet(), {'040', '209'});
    expect(b.first.stop, 'A');
    expect(b.first.i, 0);
  });

  test('the last runs home, the one that goes first on top; a line without a timetable is left out', () {
    final b = homeBoards(ix, from, home);
    final now = DateTime.utc(2026, 10, 29, 19); // 21:00 Athens
    final last = lastHome(
      b,
      {
        '040': sched(['22:00', '24:40']),
        '209': sched(['21:00', '23:10']),
      },
      {'040': line('040'), '209': line('209')},
      now: now,
    );
    expect(last.map((x) => (x.line, x.atS)), [
      ('209', 23 * 3600 + 10 * 60),
      ('040', 24 * 3600 + 40 * 60),
    ]);
    expect(
      lastHome(
        b,
        {
          '040': sched(['22:00']),
        },
        {'040': line('040'), '209': line('209')},
        now: now,
      ).map((x) => x.line),
      ['040'],
    );
  });

  test('already home: no ways', () {
    expect(homeBoards(ix, home, home), isEmpty);
  });

  test('the last run as a moment, from the schedule\'s own day: at 00:10 the new day\'s «24:40» is tomorrow\'s 00:40', () {
    final b = homeBoards(ix, from, home);
    final now = DateTime.utc(
      2026,
      11,
      30,
      22,
      10,
    ); // 00:10 Athens on 2026-12-01
    Map<String, dynamic> dated(String date) => {
      'date': date,
      ...sched(['22:00', '24:40']),
    };
    final st = {'040': line('040'), '209': line('209')};
    // What the backend serves after midnight: the new day.
    final fresh = lastHome(b, {'040': dated('2026-12-01')}, st, now: now);
    expect(
      fresh.single.at,
      DateTime.utc(2026, 12, 1, 22, 40),
    ); // Wed 00:40 Athens
    // A copy cached before midnight: still yesterday's, its 24:40 is 00:40 tonight.
    final stale = lastHome(b, {'040': dated('2026-11-30')}, st, now: now);
    expect(stale.single.at, DateTime.utc(2026, 11, 30, 22, 40));
    expect(stale.single.atS, 24 * 3600 + 40 * 60);
    // Two lines, one cached copy of yesterday (24:40 = 00:40 tonight) and one new (23:10 = tomorrow evening):
    // the earliest moment first, though its seconds are the larger.
    final mixed = lastHome(
      b,
      {
        '040': dated('2026-11-30'),
        '209': {
          'date': '2026-12-01',
          ...sched(['21:00', '23:10']),
        },
      },
      st,
      now: now,
    );
    expect(mixed.map((x) => x.line), ['040', '209']);
  });

  group('TripCard batched tile fetches', () {
    (double, double) tileCorner(int x, int y) {
      const n = 1 << 13;
      final lon = x / n * 360 - 180;
      final m = pi * (1 - 2 * y / n);
      final lat = atan((exp(m) - exp(-m)) / 2) * 180 / pi;
      return (lat, lon);
    }

    Map<String, dynamic> lineJson(
      String id,
      (double, double) boardAt,
      (double, double) destAt,
    ) {
      // Shape starts 2500 m south of boardAt, passes through boardAt, ends at destAt.
      final startLat = boardAt.$1 - 2500 / 111195;
      return {
        'id': id,
        'variants': {
          'out': {
            'headsign': 'HOME',
            'direction': 0,
            'shape': [
              [startLat, boardAt.$2],
              [boardAt.$1, boardAt.$2],
              [destAt.$1, destAt.$2],
            ],
            'stops': ['s0', 's1', 's2'],
          },
        },
        'stops': {
          's0': {'name': 'START', 'lat': startLat, 'lon': boardAt.$2},
          's1': {'name': 'BOARD_$id', 'lat': boardAt.$1, 'lon': boardAt.$2},
          's2': {'name': 'DEST', 'lat': destAt.$1, 'lon': destAt.$2},
        },
      };
    }

    testWidgets(
      'fetches all 16 unique corner tiles and statics in one wave, notifies once, preserves _next offline',
      (t) async {
        final (cLat, cLon) = tileCorner(4637, 3157);
        final me = (cLat, cLon);
        final dest = (cLat + 4000 / 111195, cLon);
        final boardPts = [
          (cLat + 0.001, cLon - 0.001),
          (cLat + 0.001, cLon + 0.001),
          (cLat - 0.001, cLon - 0.001),
          (cLat - 0.001, cLon + 0.001),
        ];
        final lineIds = ['L1', 'L2', 'L3', 'L4'];
        final ix = TripIndex(
          v: 't',
          s: [
            for (var i = 0; i < 4; i++)
              ('BOARD_${lineIds[i]}', boardPts[i].$1, boardPts[i].$2),
            ('DEST', dest.$1, dest.$2),
          ],
          l: {
            for (var i = 0; i < 4; i++)
              lineIds[i]: {
                'out': [i, 4],
              },
          },
        );
        expect(homeBoards(ix, me, dest), hasLength(4));

        var clockS = 1000000;
        var offline = false;
        var tileReqs = <String>[];
        final staticReqs = <String>[];
        final gate = Completer<void>();

        final api = Api(
          clockMs: () => clockS * 1000,
          tileTtlMs: 25000,
          cache: MemoryCache(),
          client: MockClient((r) async {
            final p = r.url.path;
            final tm = RegExp(r'/vehicles/tiles/13/(\d+)/(\d+)$').firstMatch(p);
            if (tm != null) {
              final key = '${tm.group(1)}/${tm.group(2)}';
              tileReqs.add(key);
              if (!gate.isCompleted) await gate.future;
              if (offline) throw const SocketException('offline');
              // Put a bus approaching board L3 (index 2) 1800 m south of its stop.
              final vehicles = key == '4636/3157'
                  ? [
                      {
                        'id': 'bus3',
                        'line': 'L3',
                        'variant': 'out',
                        'lat': boardPts[2].$1 - 1800 / 111195,
                        'lon': boardPts[2].$2,
                        'position_at': clockS,
                      },
                    ]
                  : <Map<String, Object?>>[];
              return http.Response(
                jsonEncode({
                  'updated_at': clockS,
                  'next_update_at': clockS + 30,
                  'vehicles': vehicles,
                }),
                200,
              );
            }
            final lm = RegExp(r'/lines/(\w+)\.json$').firstMatch(p);
            if (lm != null) {
              final id = lm.group(1)!;
              staticReqs.add(id);
              if (!gate.isCompleted) await gate.future;
              final idx = lineIds.indexOf(id);
              return http.Response(
                jsonEncode(lineJson(id, boardPts[idx], dest)),
                200,
              );
            }
            return http.Response('{}', 404);
          }),
        );
        final live = LiveHub(api, clockMs: () => clockS * 1000);
        var notifications = 0;
        live.addListener(() => notifications++);
        SharedPreferences.setMockInitialValues({});
        final store = AppStore(await SharedPreferences.getInstance());

        await t.pumpWidget(
          Deps(
            api: api,
            live: live,
            store: store,
            child: MaterialApp(
              theme: buildTheme(Brightness.light),
              locale: const Locale('en'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: Scaffold(
                body: SizedBox(
                  width: 320,
                  child: TripCard(me: me, ix: ix, to: dest, home: false),
                ),
              ),
            ),
          ),
        );
        // Pump microtasks so _loadNext starts both loadStatics and nearbyLivesBatch.
        await t.pump();
        await t.pump();

        expect(
          tileReqs,
          hasLength(16),
          reason: 'all 16 unique corner tiles start in one wave',
        );
        expect(tileReqs.toSet(), hasLength(16));
        expect(
          staticReqs.toSet(),
          lineIds.toSet(),
          reason: 'statics load concurrently with the batch tile fetch',
        );
        expect(notifications, 0);

        gate.complete();
        await t.pumpAndSettle();

        expect(
          notifications,
          1,
          reason: 'one notifyListeners call per refresh',
        );
        expect(find.textContaining('L3'), findsOneWidget);
        expect(find.text('leave in'), findsOneWidget);

        // Warm-cache 30 s refresh: still 1 notification, 0 new HTTP requests.
        notifications = 0;
        tileReqs = [];
        await t.pump(const Duration(seconds: 30));
        await t.pumpAndSettle();
        expect(tileReqs, isEmpty, reason: 'warm cache serves tiles');
        expect(notifications, 1, reason: 'one notifyListeners on warm cache');
        expect(find.textContaining('L3'), findsOneWidget);

        // Expire cache and go offline: 0 notifications and _next stays unchanged.
        await api.clearCache();
        offline = true;
        notifications = 0;
        await t.pump(const Duration(seconds: 30));
        await t.pumpAndSettle();
        expect(notifications, 0, reason: 'markOk must not run offline');
        expect(
          find.textContaining('L3'),
          findsOneWidget,
          reason: '_next must remain unchanged when all tiles fail offline',
        );
        expect(find.text('leave in'), findsOneWidget);

        // Even offline, a stale estimate must expire once its bus has passed.
        clockS += 100000;
        await t.pump(const Duration(seconds: 30));
        await t.pumpAndSettle();
        expect(find.text('leave in'), findsNothing);
        expect(find.textContaining('comes in'), findsNothing);

        await t.pumpWidget(const SizedBox.shrink());
        live.dispose();
        store.dispose();
      },
    );

    testWidgets(
      'preserves boards tie-breaking order on identical leaveS and handles empty boards',
      (t) async {
        final (cLat, cLon) = tileCorner(4637, 3157);
        final me = (cLat, cLon);
        final dest = (cLat + 4000 / 111195, cLon);
        // Two stops at the exact same location -> identical walkS and identical bus ETA.
        final stopPt = (cLat + 0.0005, cLon);
        final ix = TripIndex(
          v: 't',
          s: [('SAME_STOP', stopPt.$1, stopPt.$2), ('DEST', dest.$1, dest.$2)],
          l: {
            '040': {
              'out': [0, 1],
            },
            '209': {
              'out': [0, 1],
            },
          },
        );
        final expectedFirst = homeBoards(ix, me, dest).first.line;
        const nowS = 1000000;
        var tileHits = 0;

        final api = Api(
          clockMs: () => nowS * 1000,
          tileTtlMs: 30000,
          cache: MemoryCache(),
          client: MockClient((r) async {
            final p = r.url.path;
            if (p.contains('/vehicles/tiles/')) {
              tileHits++;
              return http.Response(
                jsonEncode({
                  'updated_at': nowS,
                  'next_update_at': nowS + 30,
                  'vehicles': [
                    {
                      'id': 'v1',
                      'line': '040',
                      'variant': 'out',
                      'lat': stopPt.$1 - 1800 / 111195,
                      'lon': stopPt.$2,
                      'position_at': nowS,
                    },
                    {
                      'id': 'v2',
                      'line': '209',
                      'variant': 'out',
                      'lat': stopPt.$1 - 1800 / 111195,
                      'lon': stopPt.$2,
                      'position_at': nowS,
                    },
                  ],
                }),
                200,
              );
            }
            final lm = RegExp(r'/lines/(\w+)\.json$').firstMatch(p);
            if (lm != null) {
              final id = lm.group(1)!;
              return http.Response(jsonEncode(lineJson(id, stopPt, dest)), 200);
            }
            return http.Response('{}', 404);
          }),
        );
        final live = LiveHub(api, clockMs: () => nowS * 1000);
        var notifications = 0;
        live.addListener(() => notifications++);
        SharedPreferences.setMockInitialValues({});
        final store = AppStore(await SharedPreferences.getInstance());

        // Empty boards (already at dest): zero tile fetches and zero notifications.
        await t.pumpWidget(
          Deps(
            api: api,
            live: live,
            store: store,
            child: MaterialApp(
              theme: buildTheme(Brightness.light),
              locale: const Locale('en'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: Scaffold(
                body: SizedBox(
                  width: 320,
                  child: TripCard(me: dest, ix: ix, to: dest, home: false),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(tileHits, 0);
        expect(notifications, 0);

        // Two tied stops: earlier board in homeBoards order wins.
        await t.pumpWidget(
          Deps(
            api: api,
            live: live,
            store: store,
            child: MaterialApp(
              theme: buildTheme(Brightness.light),
              locale: const Locale('en'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: Scaffold(
                body: SizedBox(
                  width: 320,
                  child: TripCard(me: me, ix: ix, to: dest, home: false),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(notifications, 1);
        expect(find.textContaining(expectedFirst), findsOneWidget);
        expect(find.text('leave in'), findsOneWidget);

        await t.pumpWidget(const SizedBox.shrink());
        live.dispose();
        store.dispose();
      },
    );
  });

  test('goHomeNextForDisplay expires after the bus passes or the walk window closes', () {
    final board = (
      line: 'L3',
      variant: 'out',
      i: 0,
      stop: 'BOARD',
      at: (37.98, 23.73),
      min: 1.0,
      stopId: null,
    );
    const arr = Arrival(
      line: 'L3',
      variant: 'out',
      headsign: '',
      vehicleId: 'v',
      etaS: 300,
      stopsLeft: 2,
      delayS: null,
      positionAt: 0,
    );
    final raw = (b: board, a: arr, leaveS: 120, atS: 1000);
    final d = goHomeNextForDisplay(raw, 1100);
    expect(d, isNotNull);
    expect(d!.etaS, 200);
    expect(d.leaveS, 20);
    final atDeadline = goHomeNextForDisplay(raw, 1120);
    expect(atDeadline, isNotNull);
    expect(atDeadline!.leaveS, 0);
    expect(
      goHomeNextForDisplay(raw, 900)!.etaS,
      300,
    ); // clock skew clamps elapsed to 0
    expect(goHomeNextForDisplay(raw, 1121), isNull); // walk window closed
    expect(goHomeNextForDisplay(raw, 1300), isNull); // bus passed
    expect(goHomeNextForDisplay(null, 1000), isNull);
  });
}
