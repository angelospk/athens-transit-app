import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/eta.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/stop_arrivals.dart';
import 'package:athens_transit/data/api.dart' hide Place;
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/favs_screen.dart';
import 'package:athens_transit/ui/stop_arrival_summary.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_cache.dart';

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, Object?> _qualityBody(String line, [String level = 'worse']) => {
  'line': 'oasa:$line',
  'vehicles': [
    {
      'id': 'oasa:44548',
      'quality': {
        'level': level,
        'basis': 'headway',
        'gap_s': 720,
        'bunched': false,
      },
    },
  ],
  'segments': <Object>[],
  'sources': [
    {'state': 'ok'},
  ],
};

LineStatic _lineStatic(
  String id, {
  String stopId = 's1',
  String stopName = 'STOP',
}) => LineStatic(
  id: id,
  variants: {
    'v': Variant(
      headsign: 'START - END',
      direction: 0,
      shape: const [(38.0, 23.7), (38.005, 23.7), (38.01, 23.7)],
      stops: ['s0', stopId, 'b'],
    ),
  },
  stops: {
    's0': const StopInfo(name: 'START', lat: 38.0, lon: 23.7),
    stopId: StopInfo(name: stopName, lat: 38.005, lon: 23.7),
    'b': const StopInfo(name: 'END', lat: 38.01, lon: 23.7),
  },
);

LineLive _lineLive(
  String line,
  int nowS, {
  int alongM = 0,
  String nextStopId = 's1',
}) => LineLive(
  line: line,
  updatedAt: nowS,
  nextUpdateAt: nowS + 30,
  vehicles: [
    Vehicle(
      id: 'bus-$line',
      lat: 38.0,
      lon: 23.7,
      positionAt: nowS,
      variant: 'v',
      nextStopId: nextStopId,
      alongM: alongM,
      speed: 5.0,
    ),
  ],
);

void main() {
  test('LiveHub.loadQuality with 5 watched lines fires 1 global notification and 0 per-line notifications', () async {
    const now = 1000000;
    final api = Api(
      cache: MemoryCache(),
      client: MockClient((r) async {
        if (r.url.path.contains('/v2/lines/') &&
            r.url.path.endsWith('/vehicles')) {
          return _json(_qualityBody('040'));
        }
        return http.Response('', 404);
      }),
    );
    final hub = LiveHub(api, clockMs: () => now);
    addTearDown(hub.dispose);

    var globalCalls = 0;
    var lineCalls = 0;
    void onGlobal() => globalCalls++;
    void onLine() => lineCalls++;

    hub.addListener(onGlobal);
    final scoped = hub.listenableForLines(['040', '041', '042', '043', '044']);
    scoped.addListener(onLine);
    expect(hub.lineChannelCount, 5);

    final vBefore = hub.qualityVersion;
    await hub.loadQuality(['040', '041', '042', '043', '044']);

    expect(
      globalCalls,
      1,
      reason: 'loadQuality must batch all 5 lines into 1 global notification',
    );
    expect(
      hub.qualityVersion,
      vBefore + 1,
      reason: 'qualityVersion must increment once per batch',
    );
    expect(
      lineCalls,
      0,
      reason: 'loadQuality must not fire per-line stop-board channels',
    );

    scoped.removeListener(onLine);
    hub.removeListener(onGlobal);
    expect(
      hub.lineChannelCount,
      0,
      reason: 'idle line channels must be cleaned up when listeners detach',
    );
  });

  test('LiveHub per-line channels fire on watch removals and network recovery, never on markOk', () {
    const now = 1000000;
    final api = Api(
      cache: MemoryCache(),
      client: MockClient((_) async => http.Response('', 404)),
    );
    final hub = LiveHub(api, clockMs: () => now);
    addTearDown(hub.dispose);

    var calls040 = 0;
    var calls024 = 0;
    void on040() => calls040++;
    void on024() => calls024++;

    final l040 = hub.listenableForLines(['040']);
    final l024 = hub.listenableForLines(['024']);
    l040.addListener(on040);
    l024.addListener(on024);

    // markOk must NOT fire per-line channels.
    hub.markOk();
    expect(calls040, 0);
    expect(calls024, 0);

    // Active line '040' fires on network recovery, unrelated '024' does not.
    hub.lives['040'] = _lineLive('040', now ~/ 1000);
    api.net.value = false;
    api.net.value = true;
    expect(calls040, 1);
    expect(calls024, 0);

    // Watch then unwatch '040' fires '040' removal notification only.
    hub.watch(['040']);
    final beforeRemove040 = calls040;
    hub.watch(const []);
    expect(calls040, greaterThan(beforeRemove040));
    expect(calls024, 0);

    l040.removeListener(on040);
    l024.removeListener(on024);
    expect(hub.lineChannelCount, 0);
  });

  testWidgets(
    '8 mounted StopArrivalSummary cards have 0 rebuilds across 28 staggered unrelated LiveHub updates',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final store = AppStore(await SharedPreferences.getInstance());
      final staticJson = jsonDecode(
        File('test/fixtures/lines-040.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final liveJson = jsonDecode(
        File('test/fixtures/line-040.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final baseStatic = LineStatic.fromJson(staticJson);
      final baseLive = LineLive.fromJson(liveJson);
      var nowS = baseLive.updatedAt + 5;
      const stopId = '60810';
      final stopInfo = baseStatic.stops[stopId]!;

      final hub = LiveHub(
        Api(
          cache: MemoryCache(),
          client: MockClient((r) async {
            if (r.url.path.contains('/v2/lines/') &&
                r.url.path.endsWith('/vehicles')) {
              return _json(_qualityBody('901'));
            }
            if (r.url.path.endsWith('/lines/999.json')) {
              return _json(staticJson);
            }
            if (r.url.path.endsWith('/line/999.json') ||
                r.url.path.endsWith('/v1/lines/999/live')) {
              return _json({
                ...liveJson,
                'line': '999',
                'updated_at': nowS,
                'next_update_at': nowS + 30,
              });
            }
            return http.Response('', 404);
          }),
        ),
        clockMs: () => nowS * 1000,
      );
      addTearDown(hub.dispose);

      final cardLines = [for (var i = 0; i < 8; i++) '04$i'];
      for (final l in cardLines) {
        hub.statics[l] = LineStatic(
          id: l,
          variants: baseStatic.variants,
          stops: baseStatic.stops,
        );
        hub.lives[l] = LineLive(
          line: l,
          updatedAt: baseLive.updatedAt,
          nextUpdateAt: baseLive.nextUpdateAt,
          vehicles: baseLive.vehicles,
        );
      }

      await t.pumpWidget(
        Deps(
          store: store,
          live: hub,
          api: hub.api,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final l in cardLines)
                      StopArrivalSummary(
                        key: ValueKey('card-$l'),
                        name: stopInfo.name,
                        lat: stopInfo.lat,
                        lon: stopInfo.lon,
                        lines: [l],
                        stopId: stopId,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(hub.lineChannelCount, 8);

      final rebuildsByCard = <String, int>{for (final l in cardLines) l: 0};
      final orig = debugOnRebuildDirtyWidget;
      debugOnRebuildDirtyWidget = (Element e, bool builtOnce) {
        if (e.widget is ListenableBuilder) {
          e.visitAncestorElements((anc) {
            if (anc.widget is StopArrivalSummary) {
              final k = (anc.widget.key as ValueKey<String>).value;
              final line = k.substring('card-'.length);
              rebuildsByCard[line] = (rebuildsByCard[line] ?? 0) + 1;
              return false;
            }
            return true;
          });
        }
        orig?.call(e, builtOnce);
      };
      addTearDown(() => debugOnRebuildDirtyWidget = orig);

      // 28 staggered unrelated ticks:
      // 18 markOk + 5 loadQuality + 5 unrelated line '999' notifications.
      for (var i = 0; i < 18; i++) {
        hub.markOk();
        await t.pump();
      }
      for (var i = 1; i <= 5; i++) {
        nowS += 20;
        await hub.loadQuality(['90$i']);
        await t.pump();
      }
      for (var i = 0; i < 5; i++) {
        hub.notifyLineForTest('999');
        await t.pump();
      }

      final totalRebuilds = rebuildsByCard.values.fold(0, (a, b) => a + b);
      expect(
        totalRebuilds,
        0,
        reason: 'Unrelated LiveHub updates (markOk, loadQuality, unrelated line) must trigger 0 rebuilds on mounted StopArrivalSummary cards',
      );

      // Updating a single watched line '042' rebuilds ONLY card '042'.
      hub.notifyLineForTest('042');
      await t.pump();
      expect(rebuildsByCard['042'], 1);
      for (final l in cardLines.where((x) => x != '042')) {
        expect(rebuildsByCard[l], 0);
      }

      // Unmounting cleans up all idle per-line channels.
      await t.pumpWidget(const SizedBox());
      expect(hub.lineChannelCount, 0);
    },
  );

  testWidgets(
    'updating a watched line rebuilds only its card on both _poll and 10-second _recount ticks',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final store = AppStore(await SharedPreferences.getInstance());
      var nowS = 10000;
      var pollAlongM = 0.0;

      final hub = LiveHub(
        Api(
          cache: MemoryCache(),
          client: MockClient((r) async {
            if (r.url.path.endsWith('/lines/040.json')) {
              return _json({
                'id': '040',
                'variants': {
                  'v': {
                    'headsign': 'START - END',
                    'direction': 0,
                    'shape': [
                      [38.0, 23.7],
                      [38.005, 23.7],
                      [38.01, 23.7],
                    ],
                    'stops': ['s0', 's1', 'b'],
                  },
                },
                'stops': {
                  's0': {'name': 'START', 'lat': 38.0, 'lon': 23.7},
                  's1': {'name': 'STOP', 'lat': 38.005, 'lon': 23.7},
                  'b': {'name': 'END', 'lat': 38.01, 'lon': 23.7},
                },
              });
            }
            if (r.url.path.endsWith('/v1/lines/040')) {
              return _json({
                'line': '040',
                'updated_at': nowS,
                'next_update_at': nowS + 30,
                'vehicles': [
                  {
                    'id': 'bus-040',
                    'lat': 38.0,
                    'lon': 23.7,
                    'position_at': nowS,
                    'variant': 'v',
                    'next_stop_id': 's1',
                    'along_m': pollAlongM,
                    'speed': 5.0,
                  },
                ],
              });
            }
            return http.Response('', 404);
          }),
        ),
        clockMs: () => nowS * 1000,
      );
      addTearDown(hub.dispose);

      hub.statics['040'] = _lineStatic('040');
      hub.statics['024'] = _lineStatic('024');
      // Only '040' is watched (so '024' is not in hub.lives during _recount).
      await t.pumpWidget(
        Deps(
          store: store,
          live: hub,
          api: hub.api,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: const Scaffold(
              body: Column(
                children: [
                  StopArrivalSummary(
                    key: ValueKey('card-040'),
                    name: 'STOP',
                    lat: 38.005,
                    lon: 23.7,
                    lines: ['040'],
                    stopId: 's1',
                  ),
                  StopArrivalSummary(
                    key: ValueKey('card-024'),
                    name: 'STOP',
                    lat: 38.005,
                    lon: 23.7,
                    lines: ['024'],
                    stopId: 's1',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();

      var builds040 = 0;
      var builds024 = 0;
      final orig = debugOnRebuildDirtyWidget;
      debugOnRebuildDirtyWidget = (Element e, bool builtOnce) {
        if (e.widget is ListenableBuilder) {
          e.visitAncestorElements((anc) {
            if (anc.widget is StopArrivalSummary) {
              final k = (anc.widget.key as ValueKey<String>).value;
              if (k == 'card-040') builds040++;
              if (k == 'card-024') builds024++;
              return false;
            }
            return true;
          });
        }
        orig?.call(e, builtOnce);
      };
      addTearDown(() => debugOnRebuildDirtyWidget = orig);

      // Start watching '040': triggers _poll('040').
      hub.watch(['040']);
      await t.pump(const Duration(milliseconds: 50));
      expect(hub.lives.containsKey('040'), isTrue);
      expect(builds040, greaterThan(0));
      expect(builds024, 0);
      expect(find.text('040'), findsOneWidget);

      // Advance 10s so _recount fires: only '040' (in hub.lives) rebuilds.
      final beforeRecount040 = builds040;
      nowS += 10;
      await t.pump(const Duration(seconds: 10));
      expect(builds040, greaterThan(beforeRecount040));
      expect(builds024, 0);

      // Clean up timers before test ends.
      hub.watch(const []);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'when StopBoard._resolve populates board.lines asynchronously, StopArrivalSummary re-subscribes and rebuilds on updates',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final store = AppStore(await SharedPreferences.getInstance());
      var nowS = 10000;
      final tripsCompleter = Completer<http.Response>();

      final hub = LiveHub(
        Api(
          cache: MemoryCache(),
          client: MockClient((r) async {
            if (r.url.path.endsWith('trips.json')) {
              return tripsCompleter.future;
            }
            return http.Response('', 404);
          }),
        ),
        clockMs: () => nowS * 1000,
      );
      addTearDown(hub.dispose);

      hub.statics['040'] = _lineStatic('040');

      await t.pumpWidget(
        Deps(
          store: store,
          live: hub,
          api: hub.api,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: const Scaffold(
              body: StopArrivalSummary(
                name: 'STOP',
                lat: 38.005,
                lon: 23.7,
                lines: [], // empty selected: resolved via TripIndex
                stopId: 's1',
              ),
            ),
          ),
        ),
      );
      await t.pump();
      // Before _resolve completes, board.lines is empty -> 0 line channels.
      expect(hub.lineChannelCount, 0);

      // Complete TripIndex with line '040' serving stop 's1'.
      tripsCompleter.complete(
        _json({
          'v': 'test',
          's': [
            ['STOP', 38.005, 23.7, 's1'],
          ],
          'l': {
            '040': {
              'v': [0],
            },
          },
        }),
      );
      await t.pumpAndSettle();

      // Now subscribed to resolved line '040'.
      expect(hub.lineChannelCount, 1);

      // Inject live data for '040' and fire its channel -> widget must rebuild and show '040'.
      hub.lives['040'] = _lineLive('040', nowS);
      hub.notifyLineForTest('040');
      await t.pump();
      expect(find.text('040'), findsOneWidget);

      await t.pumpWidget(const SizedBox());
      expect(hub.lineChannelCount, 0);
    },
  );

  testWidgets(
    'StopPanel and FavsScreen ignore unrelated LiveHub updates and rebuild on their own lines',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final store = AppStore(await SharedPreferences.getInstance());
      store.addFav(
        const FavStop(
          name: 'STOP',
          lat: 38.005,
          lon: 23.7,
          lines: ['040'],
          stopId: 's1',
          place: Place.home,
        ),
      );
      const nowS = 10000;
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      final hub = LiveHub(
        Api(
          cache: MemoryCache(),
          client: MockClient((_) async => http.Response('', 404)),
        ),
        clockMs: () => nowS * 1000,
      );
      addTearDown(hub.dispose);

      hub.statics['040'] = _lineStatic('040');
      hub.lives['040'] = _lineLive('040', nowS);

      // 1. Test StopPanel
      await t.pumpWidget(
        Deps(
          store: store,
          live: hub,
          api: hub.api,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            locale: greek,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Scaffold(
              body: StopPanel(
                scroll: scroll,
                stop: const StopRef(
                  name: 'STOP',
                  lat: 38.005,
                  lon: 23.7,
                  lines: ['040'],
                  stopId: 's1',
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();

      var panelBuilds = 0;
      final orig = debugOnRebuildDirtyWidget;
      debugOnRebuildDirtyWidget = (Element e, bool builtOnce) {
        if (e.widget is ListenableBuilder) {
          var isDirectPanelBuilder = false;
          e.visitAncestorElements((anc) {
            if (anc.widget is StopPanel) isDirectPanelBuilder = true;
            return false;
          });
          if (isDirectPanelBuilder) panelBuilds++;
        }
        orig?.call(e, builtOnce);
      };
      addTearDown(() => debugOnRebuildDirtyWidget = orig);

      hub.markOk();
      hub.notifyLineForTest('999');
      await t.pump();
      expect(panelBuilds, 0);

      hub.notifyLineForTest('040');
      await t.pump();
      expect(panelBuilds, 1);

      // 2. Test FavsScreen: top-level FavsScreen does not rebuild on unrelated LiveHub updates.
      var favsTopBuilds = 0;
      debugOnRebuildDirtyWidget = (Element e, bool builtOnce) {
        if (e.widget is ListenableBuilder) {
          var parentIsFavs = false;
          e.visitAncestorElements((anc) {
            if (anc.widget is FavsScreen) {
              parentIsFavs = true;
              return false;
            }
            return false;
          });
          if (parentIsFavs) favsTopBuilds++;
        }
        orig?.call(e, builtOnce);
      };

      await t.pumpWidget(
        Deps(
          store: store,
          live: hub,
          api: hub.api,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            locale: greek,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: const FavsScreen(),
          ),
        ),
      );
      await t.pumpAndSettle();
      favsTopBuilds = 0;

      hub.markOk();
      hub.notifyLineForTest('999');
      hub.notifyLineForTest('040');
      await t.pump();
      expect(
        favsTopBuilds,
        0,
        reason:
            'FavsScreen top-level ListenableBuilder must not listen to d.live',
      );

      await t.pumpWidget(const SizedBox());
      expect(hub.lineChannelCount, 0);
    },
  );

  test('plannedStopArrivals and missedRuns with pre-resolved direction return identical results', () {
    final staticJson = jsonDecode(
      File('test/fixtures/lines-040.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final st = LineStatic.fromJson(staticJson);
    final schedule = <String, dynamic>{
      'directions': [
        {
          'headsign': 'ΣΥΝΤΑΓΜΑ',
          'departures': [
            {'t': '10:00', 'seen': false},
            {'t': '10:10', 'seen': true},
            {'t': '10:20', 'seen': false},
            {'t': '10:30'},
            {'t': '10:40'},
          ],
        },
        {
          'headsign': 'ΠΕΙΡΑΙΑΣ',
          'departures': [
            {'t': '10:05', 'seen': false},
            {'t': '10:25'},
          ],
        },
      ],
    };

    final variant = st.variants['5512']!;
    final dir = directionFor(schedule, variant)!;
    expect(departuresOf(dir), departuresFor(schedule, variant));

    final stopIdx = variant.stops.indexOf('60810');
    final nowWallS = 10 * 3600 + 25 * 60;
    final missedDefault = missedRuns(schedule, st, '5512', stopIdx, nowWallS);
    final missedWithDir = missedRuns(
      schedule,
      st,
      '5512',
      stopIdx,
      nowWallS,
      direction: dir,
    );
    expect(missedWithDir, missedDefault);

    final stopInfo = st.stops['60810']!;
    final missedOut = <MissedStop>[];
    final planned = plannedStopArrivals(
      stopId: '60810',
      lines: const ['040'],
      name: stopInfo.name,
      lat: stopInfo.lat,
      lon: stopInfo.lon,
      statics: {'040': st},
      schedules: {'040': schedule},
      live: const [],
      nowWallS: nowWallS,
      byStop: (_) => false,
      returnLabel: (s) => 'Return $s',
      missed: missedOut,
    );
    expect(planned, isNotEmpty);
    expect(missedOut, isNotEmpty);
  });
}
