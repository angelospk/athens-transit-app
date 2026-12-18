import 'dart:convert';
import 'package:athens_transit/core/models.dart';

import 'package:athens_transit/core/athens_time.dart';
import 'package:athens_transit/background/widget.dart';
import 'package:athens_transit/data/store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/stop_board.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'memory_cache.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('home_widget'), null);
  });
  test('a failed line and old GPS do not appear live while other lines work', () {
    const now = 10000;
    final hub = LiveHub(Api(cache: MemoryCache()), clockMs: () => now * 1000);
    final board = StopBoard(hub, name: 'STOP', lat: 38, lon: 23.7, selected: ['040']);
    board.lines = ['040'];
    hub.statics['040'] = LineStatic(id: '040', variants: {
      'v': const Variant(headsign: 'END', direction: 0, shape: [(38, 23.7), (38.01, 23.7)], stops: ['a', 'b']),
    }, stops: {
      'a': const StopInfo(name: 'STOP', lat: 38, lon: 23.7),
      'b': const StopInfo(name: 'END', lat: 38.01, lon: 23.7),
    });
    LineLive live(int at) => LineLive(line: '040', updatedAt: at, nextUpdateAt: now + 30, vehicles: [
      Vehicle(id: 'bus', lat: 38, lon: 23.7, positionAt: at, variant: 'v', nextStopId: 'a', alongM: 0),
    ]);
    hub.lives['040'] = live(now);
    expect(board.arrivals, hasLength(1));
    hub.offline.add('040');
    expect(hub.isOffline, isFalse);
    expect(board.arrivals, isEmpty);
    hub.offline.clear();
    hub.lives['040'] = live(now - 121);
    expect(board.arrivals, isEmpty);
    hub.dispose();
  });
  test('per-line offline lines are reported while working lines keep their arrivals', () {
    const now = 10000;
    final hub = LiveHub(Api(cache: MemoryCache()), clockMs: () => now * 1000);
    addTearDown(hub.dispose);
    LineStatic statics(String id) => LineStatic(id: id, variants: {
      'v': const Variant(headsign: 'END', direction: 0, shape: [(38, 23.7), (38.01, 23.7)], stops: ['a', 'b']),
    }, stops: {
      'a': const StopInfo(name: 'STOP', lat: 38, lon: 23.7),
      'b': const StopInfo(name: 'END', lat: 38.01, lon: 23.7),
    });
    LineLive live(String line) => LineLive(line: line, updatedAt: now, nextUpdateAt: now + 30, vehicles: [
      Vehicle(id: 'bus-$line', lat: 38, lon: 23.7, positionAt: now, variant: 'v', nextStopId: 'a', alongM: 0),
    ]);
    hub.statics['040'] = statics('040');
    hub.statics['024'] = statics('024');
    hub.lives['040'] = live('040');
    hub.lives['024'] = live('024');
    final board = StopBoard(hub, name: 'STOP', lat: 38, lon: 23.7, selected: ['040', '024']);
    board.lines = ['040', '024'];
    hub.offline.add('024');
    expect(board.offline, isFalse);
    expect(board.offlineLines, {'024'});
    expect(board.arrivals.map((a) => a.line), ['040']);
    hub.offline.add('040');
    expect(board.offline, isTrue);
    expect(board.offlineLines, {'040', '024'});
    expect(board.arrivals, isEmpty);
  });
  test('a stop keeps its saved schedule and estimates when opened offline', () async {
    final day = athensDay(DateTime.now().toUtc());
    final utc = DateTime.parse('${day}T08:00:00Z');
    final now = utc.millisecondsSinceEpoch ~/ 1000;
    final wall = athensWall(utc);
    final hour = wall.hour.toString().padLeft(2, '0');
    final asked = <Uri>[];
    var connected = false;
    final api = Api(cache: MemoryCache(), client: MockClient((r) async {
      asked.add(r.url);
      if (!connected) throw http.ClientException('offline', r.url);
      if (r.url.path.contains('/vehicles/tiles/')) {
        return http.Response(jsonEncode({'updated_at': now, 'next_update_at': now + 30, 'vehicles': []}), 200);
      }
      return http.Response('{}', 404);
    }));
    final hub = LiveHub(api, clockMs: () => now * 1000);
    addTearDown(hub.dispose);
    final line = LineStatic(id: '054', variants: const {
      'out': Variant(headsign: 'START - END', direction: 0, shape: [(37.99, 23.7), (38.01, 23.7)], stops: ['start', 'here', 'end']),
      'back': Variant(headsign: 'END - START', direction: 1, shape: [(38.01, 23.7), (37.99, 23.7)], stops: ['end', 'across', 'start']),
    }, stops: const {
      'start': StopInfo(name: 'START', lat: 37.99, lon: 23.7),
      'here': StopInfo(name: 'STOP', lat: 38, lon: 23.7),
      'across': StopInfo(name: 'STOP', lat: 38.0003, lon: 23.7),
      'end': StopInfo(name: 'END', lat: 38.01, lon: 23.7),
    });
    hub.statics['054'] = line;
    await api.writeSaved('live_054', {
      'line': '054', 'updated_at': now - 60, 'next_update_at': now - 30,
      'vehicles': [
        {'id': 'out-bus', 'lat': 37.99, 'lon': 23.7, 'position_at': now - 60, 'variant': 'out', 'along_m': 0},
        {'id': 'back-bus', 'lat': 38.01, 'lon': 23.7, 'position_at': now - 60, 'variant': 'back', 'along_m': 0},
      ],
    });
    await api.writeSaved('sched_054_$day', {
      'date': day,
      'directions': [
        {'direction': 0, 'headsign': 'END', 'departures': [{'t': '$hour:20'}]},
        {'direction': 1, 'headsign': 'START', 'departures': [{'t': '$hour:10'}]},
      ],
    });

    final board = StopBoard(hub, name: 'STOP', lat: 38, lon: 23.7, selected: ['054'], stopId: 'here');
    await board.load();
    expect(board.offline, isTrue);
    expect(board.hasLiveCoverage, isFalse);
    expect(board.arrivals, isEmpty);
    final estimates = board.displayArrivals;
    expect(estimates.single.vehicleId, 'out-bus');
    expect(estimates.single.estimate, isTrue);
    expect(board.plannedAfter(estimates).single.head, 'END');
    connected = true;
    await board.load();
    expect(board.offline, isFalse);
    expect(board.displayArrivals, isEmpty);
    expect(board.hasLiveCoverage, isTrue);
    expect(asked.where((u) => u.path.endsWith('/v1/lines/054')), isEmpty);
  });

  test('a stop without a public code never exposes its internal id', () async {
    final api = Api(
      cache: MemoryCache(),
      client: MockClient(
        (r) async => http.Response(
          jsonEncode({
            'stop': {'id': 'oasa:40054'},
          }),
          200,
        ),
      ),
    );
    expect(await api.publicStopCode('40054'), isNull);
  });
  test('an explicit stop id survives a failed trips index', () async {
    const now = 10000;
    final api = Api(cache: MemoryCache(), client: MockClient((r) async => http.Response('down', 500)));
    final hub = LiveHub(api, clockMs: () => now * 1000);
    addTearDown(hub.dispose);
    hub.statics['Α7'] = LineStatic(id: 'Α7', variants: {
      'v1': const Variant(headsign: 'END', direction: 0, shape: [(37.98932, 23.74744), (38.01, 23.75)], stops: ['60617', 'end']),
      'v2': const Variant(headsign: 'END', direction: 1, shape: [(37.98885, 23.74825), (38.01, 23.75)], stops: ['60071', 'end']),
    }, stops: const {
      '60617': StopInfo(name: 'ΙΠΠΟΚΡΑΤΟΥΣ', lat: 37.98932, lon: 23.74744),
      '60071': StopInfo(name: 'ΙΠΠΟΚΡΑΤΟΥΣ', lat: 37.98885, lon: 23.74825),
      'end': StopInfo(name: 'END', lat: 38.01, lon: 23.75),
    });
    hub.lives['Α7'] = LineLive(line: 'Α7', updatedAt: now, nextUpdateAt: now + 30, vehicles: [
      const Vehicle(id: 'bus1', lat: 37.98932, lon: 23.74744, positionAt: now, variant: 'v1', nextStopId: '60617', alongM: 0),
      const Vehicle(id: 'bus2', lat: 37.98885, lon: 23.74825, positionAt: now, variant: 'v2', nextStopId: '60071', alongM: 0),
    ]);
    final board = StopBoard(hub, name: 'ΙΠΠΟΚΡΑΤΟΥΣ', lat: 37.98932, lon: 23.74744, selected: ['Α7'], stopId: '60617');
    await board.load();
    expect(board.lines, ['Α7']);
    expect(board.stopId, '60617');
    expect(board.arrivals.map((a) => a.vehicleId), ['bus1']);
  });

  test('an unknown explicit stop id gives no lines, arrivals or planned rows', () async {
    final now = DateTime.utc(2026, 12, 12, 11);
    final api = Api(
      city: City.athens,
      cache: MemoryCache(),
      client: MockClient((r) async {
        if (r.url.path.endsWith('trips.json')) {
          return http.Response.bytes(
            utf8.encode(jsonEncode({
              's': [
                ['ΔΗΜΑΡΧΕΙΟ', 38.0, 23.7, '40054'],
              ],
              'l': {
                '040': {'v': [0]},
              },
              'v': 't',
            })),
            200,
          );
        }
        return http.Response('{}', 404);
      }),
    );
    final hub = LiveHub(api, clockMs: () => now.millisecondsSinceEpoch);
    addTearDown(hub.dispose);
    final board = StopBoard(hub, name: 'ΔΗΜΑΡΧΕΙΟ', lat: 38, lon: 23.7, selected: ['040'], stopId: 'missing');
    await board.load();
    expect(board.lines, isEmpty);
    expect(board.stopId, 'missing');
    expect(board.arrivals, isEmpty);
    expect(board.planned, isEmpty);
  });

  test('empty favourite line selection loads all stop lines and scheduled times; code preserves zeroes', () async {
    final now = DateTime.utc(2026, 12, 12, 11); // 13:00 Athens
    final api = Api(
      city: City.athens,
      cache: MemoryCache(),
      client: MockClient((r) async {
        Object j;
        if (r.url.path.endsWith('trips.json')) {
          j = {
            's': [
              ['ΔΗΜΑΡΧΕΙΟ', 38.0, 23.7, '40054'],
            ],
            'l': {
              '040': {
                'v': [0],
              },
            },
            'v': 't',
          };
        } else if (r.url.path.contains('/v2/stops/')) {
          j = {
            'stop': {'id': 'oasa:40054', 'code': '040054'},
          };
        } else if (r.url.path.endsWith('/040.json')) {
          j = {
            'id': '040',
            'variants': {
              'v': {
                'headsign': 'ΑΡΧΗ - ΤΕΛΟΣ',
                'direction': 0,
                'stops': ['40054', 'end'],
                'shape': [],
              },
            },
            'stops': {
              '40054': {'name': 'ΔΗΜΑΡΧΕΙΟ', 'lat': 38.0, 'lon': 23.7},
              'end': {'name': 'ΤΕΛΟΣ', 'lat': 38.01, 'lon': 23.7},
            },
          };
        } else if (r.url.path.endsWith('/schedule')) {
          j = {
            'directions': [
              {
                'direction': 0,
                'headsign': 'ΤΕΛΟΣ',
                'departures': [
                  {'t': '13:10'},
                  {'t': '13:20'},
                ],
              },
            ],
          };
        } else {
          j = {
            'updated_at': now.millisecondsSinceEpoch ~/ 1000,
            'vehicles': [],
          };
        }
        return http.Response.bytes(utf8.encode(jsonEncode(j)), 200);
      }),
    );
    final hub = LiveHub(api, clockMs: () => now.millisecondsSinceEpoch);
    final board = StopBoard(
      hub,
      name: 'ΔΗΜΑΡΧΕΙΟ',
      lat: 38,
      lon: 23.7,
      selected: [],
    );
    await board.load();
    expect(board.lines, ['040']);
    expect(board.code, '040054');
    expect(board.arrivals, isEmpty);
    expect(board.planned.single.etas, [600, 1200]);
    expect(athensWall(now).hour, 13);
    // The Android payload uses the same schedule and exact public stop code.
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final saved = <String, Object?>{};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('home_widget'), (
          call,
        ) async {
          if (call.method == 'saveWidgetData') {
            final a = call.arguments as Map;
            saved[a['id'] as String] = a['data'];
          }
          return true;
        });
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(await SharedPreferences.getInstance());
    store.addFav(const FavStop(name: 'ΔΗΜΑΡΧΕΙΟ', lat: 38, lon: 23.7));
    await pushWidget(store, hub, force: true);
    final rows = jsonDecode(saved['w_rows'] as String) as List;
    expect(rows.single['scheduled'], isTrue);
    expect(rows.single['at'], [hub.nowS + 600, hub.nowS + 1200]);
    expect(saved['w_sub'], contains('040054'));
    expect(rows.single['note'], contains('Πρόγραμμα'));
    hub.dispose();
  });
}
