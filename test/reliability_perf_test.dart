import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:athens_transit/background/trip_bg.dart';
import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/nearby.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/core/trip_run.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/basemap.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/stop_board.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/active_poll.dart';
import 'package:athens_transit/ui/connection_indicator.dart';
import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'memory_cache.dart';

http.Response _json(
  Object body, {
  int status = 200,
  Map<String, String> headers = const {},
}) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8', ...headers},
);

void main() {
  tearDown(() {
    debugLocale = null;
    clearDarkStyleMemo();
  });

  group('plannedVehicle v2 & fallback', () {
    test('parsePlannedVehicle parses /v2 nested position and motion', () {
      final v = Api.parsePlannedVehicle({
        'id': 'oasa:42',
        'variant': 'v1',
        'next_stop_id': 'S2',
        'delay_s': 60,
        'speed': 5.5,
        'position': {
          'lat': 37.981,
          'lon': 23.732,
          'bearing': 142.5,
          'at': 1800000050,
          'kind': 'gps',
        },
        'motion': {
          'path': [
            [37.981, 23.732],
            [37.982, 23.733],
          ],
          'along_m': 320,
        },
      }, 'oasa:040');
      expect(v, isNotNull);
      expect(v!.id, 'oasa:42');
      expect(v.line, '040');
      expect(v.lat, closeTo(37.981, 1e-6));
      expect(v.lon, closeTo(23.732, 1e-6));
      expect(v.bearing, closeTo(142.5, 1e-6));
      expect(v.positionAt, 1800000050);
      expect(v.alongM, 320);
      expect(v.path, hasLength(2));
    });

    test('parsePlannedVehicle falls back cleanly to flat /v1 shape', () {
      final v = Api.parsePlannedVehicle({
        'id': '42',
        'lat': 37.98,
        'lon': 23.73,
        'bearing': 90,
        'position_at': 1800000010,
      }, '040');
      expect(v, isNotNull);
      expect(v!.line, '040');
      expect(v.lat, closeTo(37.98, 1e-6));
      expect(v.lon, closeTo(23.73, 1e-6));
      expect(v.bearing, closeTo(90, 1e-6));
      expect(v.positionAt, 1800000010);
    });

    test('plannedVehicle matches /v2 vehicle and falls back to savedLive when offline', () async {
      final cache = MemoryCache();
      await cache.write('live_040', {
        'line': '040',
        'updated_at': 1800000000,
        'next_update_at': 1800000030,
        'vehicles': [
          {
            'id': '42',
            'lat': 37.979,
            'lon': 23.731,
            'position_at': 1800000000,
            'variant': 'v1',
          },
        ],
      });
      var online = true;
      final api = Api(
        cache: cache,
        client: MockClient((r) async {
          if (!online) throw const SocketException('offline');
          if (r.url.path.contains('/v2/stops/')) {
            // Board momentarily has no live status for this run; tracked.id must be kept.
            return _json({
              'arrivals': [
                {'run': 'r1', 'at': 1800000100, 'source': 'schedule'},
              ],
            });
          }
          if (r.url.path.contains('/v2/lines/')) {
            return _json({
              'vehicles': [
                {
                  'id': 'oasa:42',
                  'position': {
                    'lat': 37.981,
                    'lon': 23.732,
                    'bearing': 120,
                    'at': 1800000020,
                    'kind': 'gps',
                  },
                },
              ],
            });
          }
          return http.Response('', 404);
        }),
      );
      const tracked = (
        id: 'oasa:42',
        line: 'oasa:040',
        mode: 'bus',
        stop: 'oasa:100',
        run: 'r1',
      );
      final v = await api.plannedVehicle(tracked);
      expect(v, isNotNull);
      expect(v!.line, '040');
      expect(v.lat, closeTo(37.981, 1e-6));
      expect(v.positionAt, 1800000020);

      // Now simulate offline: should still return cached position seamlessly.
      online = false;
      final fallback = await api.plannedVehicle(tracked);
      expect(fallback, isNotNull);
      expect(fallback!.line, '040');
      expect(fallback.lat, closeTo(37.979, 1e-6));
    });
  });

  group('estimated trip card & notification indicators', () {
    test(
      'tripCardText marks estimated wait and ride cards with ~ and εκτίμηση',
      () {
        debugLocale = greek;
        final trip = SavedTrip(
          id: 't1',
          city: 'athens',
          from: (label: 'Αφετηρία', pts: const [(37.97, 23.73)]),
          to: (label: 'Προορισμός', pts: const [(37.98, 23.74)]),
          steps: const [
            RouteStep(
              kind: StepKind.bus,
              line: '040',
              from: 'ΣΥΝΤΑΓΜΑ',
              to: 'ΠΕΙΡΑΙΑΣ',
              toward: 'ΠΕΙΡΑΙΑΣ',
              min: 20,
            ),
          ],
          startS: 1000,
          run: const TripRun(leg: 0, phase: TripPhase.wait),
        );
        final wait = tripCardText(
          l10n,
          trip,
          trip.run,
          const TripTick(now: 1000, busEtaS: 180),
          estimated: true,
        );
        expect(wait.title, contains('~'));
        expect(wait.text, contains(l10n.serviceOfflineEstimate));
        expect(wait.chip, contains('~'));

        const rideRun = TripRun(leg: 0, phase: TripPhase.ride);
        final ride = tripCardText(
          l10n,
          trip,
          rideRun,
          const TripTick(now: 1200, busEtaS: 600),
          estimated: true,
        );
        expect(ride.title, contains('~'));
        expect(ride.text, contains(l10n.serviceOfflineEstimate));

        final moment = tripMomentText(
          l10n,
          trip,
          TripMoment.busComing,
          trip.run,
          const TripTick(now: 1000, busEtaS: 180),
          estimated: true,
        );
        expect(moment.body, contains('~'));
      },
    );
  });

  group('bottom bar online/offline transition widget', () {
    Future<void> pumpBar(
      WidgetTester t,
      ConnectionPhase phase, {
      bool disableAnimations = false,
    }) async {
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          locale: greek,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Builder(
            builder: (c) => MediaQuery(
              data: MediaQuery.of(c)
                  .copyWith(disableAnimations: disableAnimations),
              child: Scaffold(
                body: Center(child: HomeBar(connectionPhase: phase)),
              ),
            ),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 260));
    }

    testWidgets(
      'HomeBar hides glyph online and shows animated ConnectionGlyph for reconnecting/offline',
      (t) async {
        await pumpBar(t, ConnectionPhase.online);
        expect(
          find.byKey(const ValueKey('homeBarConnectionGlyph')),
          findsNothing,
        );
        expect(t.getSize(find.byType(HomeBar)), const Size(300, 76));

        await pumpBar(t, ConnectionPhase.offline);
        expect(
          find.byKey(const ValueKey('homeBarConnectionGlyph')),
          findsOneWidget,
        );
        expect(t.getSize(find.byType(HomeBar)), const Size(300, 76));

        await pumpBar(t, ConnectionPhase.reconnecting, disableAnimations: true);
        expect(
          find.byKey(const ValueKey('homeBarConnectionGlyph')),
          findsOneWidget,
        );
        final glyph = t.widget<ConnectionGlyph>(
          find.byKey(const ValueKey('homeBarConnectionGlyph')),
        );
        expect(glyph.phase, ConnectionPhase.reconnecting);
        expect(t.takeException(), isNull);
      },
    );
  });

  group('StopBoard fan-out reduction & coalescing', () {
    test('parses stop.code, distance_m, trip_id and skips publicStopCode & 9-tile fan-out when settled online', () async {
      var codeCalls = 0;
      var tileCalls = 0;
      var boardCalls = 0;
      const nowS = 1800000000;
      final api = Api(
        cache: MemoryCache(),
        clockMs: () => nowS * 1000,
        client: MockClient((r) async {
          if (r.url.path.endsWith('/trips.json')) {
            return _json({
              'v': 't1',
              's': [
                ['ΣΤΑΣΗ', 37.98, 23.73, '40054'],
              ],
              'l': {
                '040': {
                  'v1': [0],
                },
              },
            });
          }
          if (r.url.path.endsWith('/v1/stops/40054')) {
            boardCalls++;
            return _json({
              'stop': {
                'id': '40054',
                'code': '060012',
                'name': 'ΣΤΑΣΗ',
                'lat': 37.98,
                'lon': 23.73,
              },
              'arrivals': [
                {
                  'line': '040',
                  'variant': 'v1',
                  'headsign': 'ΤΕΡΜΑ',
                  'vehicle': 'V1',
                  'eta_s': 120,
                  'at': nowS + 120,
                  'source': 'live',
                  'distance_m': 450,
                  'trip_id': 'trip-99',
                },
              ],
              'usual': [],
              'warming': false,
              'refreshing': false,
              'updated_at': nowS,
            });
          }
          if (r.url.path.contains('/v2/stops/')) {
            codeCalls++;
            return _json({
              'stop': {'code': '060012'},
            });
          }
          if (r.url.path.contains('/vehicles/tiles/')) {
            tileCalls++;
            return _json({
              'updated_at': nowS,
              'next_update_at': nowS + 30,
              'vehicles': [],
            });
          }
          if (r.url.path.endsWith('/lines/040.json')) {
            return _json({
              'id': '040',
              'variants': {
                'v1': {
                  'headsign': 'ΤΕΡΜΑ',
                  'direction': 0,
                  'shape': [
                    [37.98, 23.73],
                    [37.99, 23.73],
                  ],
                  'stops': ['40054'],
                },
              },
              'stops': {
                '40054': {'name': 'ΣΤΑΣΗ', 'lat': 37.98, 'lon': 23.73},
              },
            });
          }
          if (r.url.path.endsWith('/schedule')) {
            return _json({'directions': []});
          }
          return http.Response('', 404);
        }),
      );
      final parsed = await api.stopBoard('40054');
      expect(parsed?.code, '060012');
      expect(parsed?.arrivals.single.distanceM, 450);
      expect(parsed?.arrivals.single.tripId, 'trip-99');

      final hub = LiveHub(api, clockMs: () => nowS * 1000);
      addTearDown(hub.dispose);
      final board = StopBoard(
        hub,
        name: 'ΣΤΑΣΗ',
        lat: 37.98,
        lon: 23.73,
        selected: ['040'],
        stopId: '40054',
      );
      var updates = 0;
      await board.load(onUpdate: () => updates++);
      expect(boardCalls, 1);
      expect(codeCalls, 0, reason: 'stop.code came from /v1/stops/{id}');
      expect(
        tileCalls,
        0,
        reason: 'online settled /v1/stops/{id} avoids 9-tile fan-out',
      );
      expect(board.code, '060012');
      expect(
        updates,
        lessThanOrEqualTo(4),
        reason: 'onUpdate notifications are coalesced',
      );
    });
  });

  group('DiskCache.writeBytes & ETag 304 / TTL', () {
    test(
      'DiskCache.writeBytes persists small and big raw JSON bytes atomically',
      () async {
        final dir = Directory.systemTemp.createTempSync();
        addTearDown(() => dir.deleteSync(recursive: true));
        final disk = DiskCache(dir: dir);

        final smallBytes = Uint8List.fromList(utf8.encode('{"ok":true,"n":7}'));
        await disk.writeBytes('small', smallBytes);
        expect(await disk.read('small'), {'ok': true, 'n': 7});

        final bigPayload = {
          'items': [for (var i = 0; i < 6000; i++) 'item-$i'],
        };
        final bigBytes = Uint8List.fromList(
          utf8.encode(jsonEncode(bigPayload)),
        );
        expect(bigBytes.length, greaterThan(bigJsonBytes));
        await disk.writeBytes('trips', bigBytes);
        expect(await disk.read('trips'), bigPayload);

        await disk.writeMeta('trips', {'etag': '"v1"', 'fetchedAt': 12345});
        expect(await disk.readMeta('trips'), {
          'etag': '"v1"',
          'fetchedAt': 12345,
        });
        await disk.remove('trips');
        expect(await disk.readMeta('trips'), isNull);
      },
    );

    test(
      'Api._static uses TTL window and sends If-None-Match handling 304',
      () async {
        final cache = MemoryCache();
        var now = 1000000;
        final seenIfNoneMatch = <String?>[];
        var hits = 0;
        final api = Api(
          cache: cache,
          clockMs: () => now,
          client: MockClient((r) async {
            if (r.url.path.endsWith('/lines.json')) {
              hits++;
              seenIfNoneMatch.add(r.headers['if-none-match']);
              if (r.headers['if-none-match'] == '"etag-1"') {
                return http.Response('', 304, headers: {'etag': '"etag-1"'});
              }
              return _json(
                {
                  'lines': [
                    {'id': '040', 'name': 'ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ'},
                  ],
                },
                headers: {'etag': '"etag-1"'},
              );
            }
            return http.Response('', 404);
          }),
        );
        final first = await api.lines();
        expect(first.single.id, '040');
        expect(hits, 1);

        // Fresh within TTL: create new Api sharing same cache — zero network hits.
        now += staticTtlMs - 1000;
        final api2 = Api(
          cache: cache,
          clockMs: () => now,
          client: MockClient((r) async {
            if (!r.url.path.endsWith('/lines.json'))
              return http.Response('', 404);
            hits++;
            seenIfNoneMatch.add(r.headers['if-none-match']);
            return http.Response('', 304, headers: {'etag': '"etag-1"'});
          }),
        );
        await api2.lines();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(hits, 1, reason: 'within static TTL, no background fetch fires');

        // Past TTL: background refresh sends If-None-Match and updates fetchedAt on 304.
        now += 2000;
        final api3 = Api(
          cache: cache,
          clockMs: () => now,
          client: MockClient((r) async {
            if (!r.url.path.endsWith('/lines.json'))
              return http.Response('', 404);
            hits++;
            seenIfNoneMatch.add(r.headers['if-none-match']);
            return http.Response('', 304, headers: {'etag': '"etag-1"'});
          }),
        );
        await api3.lines();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(hits, 2);
        expect(seenIfNoneMatch.last, '"etag-1"');
        final meta = await cache.readMeta('lines');
        expect(meta?['fetchedAt'], now);
      },
    );

    test(
      'darkStyle sends If-None-Match on stale refresh and handles 304',
      () async {
        final cache = MemoryCache();
        var now = 2000000;
        var hits = 0;
        final seen = <String?>[];
        final client = MockClient((r) async {
          hits++;
          seen.add(r.headers['if-none-match']);
          if (r.headers['if-none-match'] == '"style-v1"') {
            return http.Response('', 304, headers: {'etag': '"style-v1"'});
          }
          return _json(
            {'version': 8, 'layers': []},
            headers: {'etag': '"style-v1"'},
          );
        });

        final s1 = await darkStyle(
          cache: cache,
          client: client,
          clockMs: () => now,
        );
        expect(s1, isNotNull);
        expect(hits, 1);

        clearDarkStyleMemo();
        now += darkStyleTtlMs - 1000;
        await darkStyle(cache: cache, client: client, clockMs: () => now);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(hits, 1, reason: 'within darkStyle TTL, no fetch');

        clearDarkStyleMemo();
        now += 2000;
        await darkStyle(cache: cache, client: client, clockMs: () => now);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(hits, 2);
        expect(seen.last, '"style-v1"');
        expect((await cache.readMeta('style_dark'))?['fetchedAt'], now);
      },
    );
  });

  group('quality gate & O(1) stop index', () {
    test('LiveHub.loadQuality polls only Athens and Thessaloniki, never citybus cities', () async {
      final asked = <String>[];
      final client = MockClient((r) async {
        asked.add(r.url.toString());
        return _json({'vehicles': [], 'segments': []});
      });
      for (final city in [City.patras, City.athens, City.thessaloniki]) {
        final hub = LiveHub(
          Api(city: city, cache: MemoryCache(), client: client),
        );
        await hub.loadQuality(['101']);
        hub.dispose();
      }
      expect(asked, hasLength(2));
      expect(
        asked.every((u) => u.contains('oasa') || u.contains('oseth')),
        isTrue,
      );
    });

    test('stopIndexAt resolves stopId via O(1) byId cache', () {
      final ix = TripIndex(
        v: '1',
        s: [for (var i = 0; i < 50; i++) ('S$i', 37.9 + i * 0.001, 23.7)],
        l: const {},
        ids: [for (var i = 0; i < 50; i++) 'ID_$i'],
      );
      expect(stopIndexAt(ix, 'S37', 37.9, 23.7, stopId: 'ID_37'), 37);
      expect(stopIndexAt(ix, 'S37', 37.9, 23.7, stopId: 'MISSING'), isNull);
    });
  });

  group('ActivePollMixin', () {
    testWidgets(
      'pauses timer when TickerMode is disabled and resumes when re-enabled',
      (t) async {
        var pauses = 0, resumes = 0;
        await t.pumpWidget(
          MaterialApp(
            home: TickerMode(
              enabled: true,
              child: _ProbePoll(
                onPause: () => pauses++,
                onResume: () => resumes++,
              ),
            ),
          ),
        );
        expect((pauses, resumes), (0, 0));

        await t.pumpWidget(
          MaterialApp(
            home: TickerMode(
              enabled: false,
              child: _ProbePoll(
                onPause: () => pauses++,
                onResume: () => resumes++,
              ),
            ),
          ),
        );
        expect((pauses, resumes), (1, 0));

        await t.pumpWidget(
          MaterialApp(
            home: TickerMode(
              enabled: true,
              child: _ProbePoll(
                onPause: () => pauses++,
                onResume: () => resumes++,
              ),
            ),
          ),
        );
        expect((pauses, resumes), (1, 1));
      },
    );
  });
}

class _ProbePoll extends StatefulWidget {
  const _ProbePoll({required this.onPause, required this.onResume});
  final VoidCallback onPause, onResume;

  @override
  State<_ProbePoll> createState() => _ProbePollState();
}

class _ProbePollState extends State<_ProbePoll>
    with WidgetsBindingObserver, ActivePollMixin {
  @override
  void onPoll(int tick) {}

  @override
  void onPollPause() => widget.onPause();

  @override
  void onPollResume() => widget.onResume();

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
