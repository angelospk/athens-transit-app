import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/stop_board.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'memory_cache.dart';

// 2026-10-05 15:43:00 UTC
const _t1543 = 1791214980;
const _stopId = '40054';

Map<String, Object?> _boardJson({
  required int updatedAt,
  required List<Map<String, Object?>> arrivals,
  bool warming = false,
  bool refreshing = false,
}) => {
  'stop': {'id': _stopId, 'name': 'ΣΥΝΤΑΓΜΑ', 'lat': 37.9755, 'lon': 23.7348},
  'lines': ['040'],
  'arrivals': arrivals,
  'usual': [],
  'warming': warming,
  'refreshing': refreshing,
  'updated_at': updatedAt,
};

Map<String, Object?> _arrivalJson({
  String vehicle = 'V1',
  required int at,
  int positionAt = _t1543,
  String line = '040',
}) => {
  'line': line,
  'headsign': 'ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ',
  'variant': 'v1',
  'vehicle': vehicle,
  'eta_s': at - positionAt,
  'at': at,
  'delay_s': 0,
  'position_at': positionAt,
  'source': 'live',
  'trip_id': 't1',
  'stops_away': 3,
  'distance_m': 800,
};

http.Response _json(Object body) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  test('stopBoard persists settled response to disk and serves it offline within 3h', () async {
    final cache = MemoryCache();
    var nowMs = _t1543 * 1000;
    var online = true;

    final client = MockClient((r) async {
      if (!online) throw const SocketException('offline');
      if (r.url.path.endsWith('/v1/stops/$_stopId')) {
        return _json(_boardJson(
          updatedAt: _t1543,
          arrivals: [_arrivalJson(vehicle: 'V1', at: _t1543 + 600)],
        ));
      }
      return http.Response('', 404);
    });

    final api1 = Api(client: client, cache: cache, clockMs: () => nowMs);
    final liveBoard = await api1.stopBoard(_stopId);
    expect(liveBoard, isNotNull);
    expect(liveBoard!.fromCache, isFalse);
    expect(await cache.read('stop_$_stopId'), isNotNull);

    // Cold restart offline 4 minutes later (still well within 3h).
    online = false;
    nowMs = (_t1543 + 240) * 1000;
    final api2 = Api(client: client, cache: cache, clockMs: () => nowMs);
    final cached = await api2.stopBoard(_stopId);
    expect(cached, isNotNull);
    expect(cached!.fromCache, isTrue);
    expect(cached.updatedAt, _t1543);
    expect(api2.net.value, isFalse);

    // Cold restart offline past 3h: stale board is dropped.
    nowMs = (_t1543 + stopBoardMaxAgeS + 1) * 1000;
    final api3 = Api(client: client, cache: cache, clockMs: () => nowMs);
    expect(await api3.stopBoard(_stopId), isNull);
  });

  test('stopBoard does not persist warming or refreshing boards', () async {
    final cache = MemoryCache();
    final client = MockClient((r) async {
      if (r.url.path.endsWith('/v1/stops/$_stopId')) {
        return _json(_boardJson(updatedAt: _t1543, arrivals: [], warming: true));
      }
      return http.Response('', 404);
    });
    final api = Api(client: client, cache: cache, clockMs: () => _t1543 * 1000);
    final b = await api.stopBoard(_stopId);
    expect(b!.warming, isTrue);
    expect(await cache.read('stop_$_stopId'), isNull);
  });

  test('StopBoard offline countdown progresses from row.at and drops passed arrivals', () async {
    var nowMs = _t1543 * 1000;
    final api = Api(client: MockClient((_) async => throw const SocketException('offline')), cache: MemoryCache(), clockMs: () => nowMs);
    api.net.value = false;
    final hub = LiveHub(api, clockMs: () => nowMs);
    addTearDown(hub.dispose);

    final board = StopBoard(hub, name: 'ΣΥΝΤΑΓΜΑ', lat: 37.9755, lon: 23.7348, selected: ['040'], stopId: _stopId);
    board.server = ServerStopBoard(
      arrivals: [
        ServerArrival(line: '040', variant: 'v1', headsign: 'H', vehicle: 'V_SHORT', etaS: 120, at: _t1543 + 120, source: 'live'),
        ServerArrival(line: '040', variant: 'v1', headsign: 'H', vehicle: 'V_10MIN', etaS: 600, at: _t1543 + 600, source: 'live'),
      ],
      usual: const [],
      warming: false,
      refreshing: false,
      updatedAt: _t1543,
      fromCache: true,
    );

    expect(board.dataAt, _t1543);
    expect(board.arrivals, isEmpty, reason: 'live-only arrivals stay empty when offline');

    // At 15:43: V_SHORT is 2′ (120s), V_10MIN is 10′ (600s), both marked as estimates.
    var display = board.displayArrivals;
    expect(display.map((a) => a.vehicleId), ['V_SHORT', 'V_10MIN']);
    expect(display.every((a) => a.estimate), isTrue);
    expect(display[1].etaS, 600);

    // Advance 4 minutes to 15:47: V_SHORT (120s) is 120s past (>60s) so dropped; V_10MIN is 6′ (360s).
    nowMs = (_t1543 + 240) * 1000;
    display = board.displayArrivals;
    expect(display.map((a) => a.vehicleId), ['V_10MIN']);
    expect(display[0].etaS, 360);
    expect(display[0].estimate, isTrue);
  });
}
