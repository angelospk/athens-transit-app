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
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/stop_board.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class MemoryCache extends DiskCache {
  final entries = <String, Object?>{};
  @override
  Future<Object?> read(String key) async => entries[key];
  @override
  Future<void> write(String key, Object? json) async {
    entries[key] = json;
  }
}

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
