import 'dart:convert';
import 'dart:math';

import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'memory_cache.dart';

String _tile(int updatedAt, int nextUpdateAt, List<Map<String, Object?>> vehicles) =>
    jsonEncode({'updated_at': updatedAt, 'next_update_at': nextUpdateAt, 'vehicles': vehicles});

Map<String, Object?> _bus(String id, String line, int positionAt, {double lat = 37.98}) =>
    {'id': id, 'line': line, 'lat': lat, 'lon': 23.73, 'position_at': positionAt};

void main() {
  test('a cached tile lives until next_update_at, with a 5 s floor from receipt', () async {
    var hits = 0, mono = 0;
    final api = Api(
      monoMs: () => mono,
      cache: MemoryCache(),
      client: MockClient((r) async {
        hits++;
        final nowS = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        return http.Response(_tile(nowS - 29, nowS + 1, []), 200);
      }),
    );
    await api.tile(13, 1, 2);
    mono = 4999;
    await api.tile(13, 1, 2);
    expect(hits, 1, reason: 'paced tiles stay cached for at least 5 s');
    mono = 5000;
    await api.tile(13, 1, 2);
    expect(hits, 2, reason: 'next_update_at is near: the tile is asked again after the floor');
  });

  test('nearbyLives merges vehicles across overlapping tiles by id: newer position_at, then newer tile updated_at', () async {
    const lat = 37.98, lon = 23.73;
    final n = 1 << 13;
    final x = ((lon + 180) / 360 * n).floor();
    final latR = lat * pi / 180;
    final y = ((1 - log(tan(latR) + 1 / cos(latR)) / pi) / 2 * n).floor();
    final center = '13/$x/$y', east = '13/${x + 1}/$y', north = '13/$x/${y - 1}';
    final api = Api(
      cache: MemoryCache(),
      client: MockClient((r) async {
        final p = r.url.path;
        if (p.endsWith(center)) {
          return http.Response(_tile(200, 230, [_bus('v1', 'A', 1000), _bus('v2', 'A', 1000)]), 200);
        }
        if (p.endsWith(east)) {
          return http.Response(_tile(190, 220, [_bus('v1', 'A', 1005)]), 200);
        }
        if (p.endsWith(north)) {
          return http.Response(_tile(205, 235, [_bus('v2', 'A', 1000, lat: 37.985)]), 200);
        }
        if (p.contains('/vehicles/tiles/')) return http.Response(_tile(100, 130, []), 200);
        return http.Response('no', 404);
      }),
    );
    final hub = LiveHub(api, clockMs: () => 1000000);
    hub.statics['A'] = LineStatic(id: 'A', variants: const {}, stops: const {});
    final lives = await hub.nearbyLives(lat, lon, ['A']);
    final vs = lives.live['A']!.vehicles;
    expect(vs.where((v) => v.id == 'v1'), hasLength(1));
    expect(vs.firstWhere((v) => v.id == 'v1').positionAt, 1005, reason: 'the newer position wins');
    expect(vs.where((v) => v.id == 'v2'), hasLength(1));
    expect(vs.firstWhere((v) => v.id == 'v2').lat, 37.985, reason: 'on a position tie the newer tile updated_at wins');
    hub.dispose();
  });

  test('nearbyLives shows a vehicle seen in a fresh tile and a cached tile once: fresh wins', () async {
    const lat = 37.98, lon = 23.73;
    final n = 1 << 13;
    final x = ((lon + 180) / 360 * n).floor();
    final latR = lat * pi / 180;
    final y = ((1 - log(tan(latR) + 1 / cos(latR)) / pi) / 2 * n).floor();
    final center = '13/$x/$y', east = '13/${x + 1}/$y';
    var firstCall = true;
    final api = Api(
      cache: MemoryCache(),
      tileTtlMs: 0,
      client: MockClient((r) async {
        final p = r.url.path;
        if (p.endsWith(center)) {
          if (firstCall) return http.Response(_tile(200, 230, [_bus('v1', 'A', 1000)]), 200);
          throw http.ClientException('center tile failed', r.url);
        }
        if (p.endsWith(east)) {
          // Fresh copy: older position_at, but fresh; and it is processed after the cached center tile.
          if (!firstCall) return http.Response(_tile(205, 235, [_bus('v1', 'A', 990)]), 200);
          return http.Response(_tile(200, 230, []), 200);
        }
        if (p.contains('/vehicles/tiles/')) {
          return http.Response(_tile(firstCall ? 200 : 205, firstCall ? 230 : 235, []), 200);
        }
        return http.Response('no', 404);
      }),
    );
    final hub = LiveHub(api, clockMs: () => 1000000);
    hub.statics['A'] = LineStatic(id: 'A', variants: const {}, stops: const {});
    await hub.nearbyLives(lat, lon, ['A']);
    firstCall = false;
    final lives = await hub.nearbyLives(lat, lon, ['A']);
    final inLive = lives.live['A']?.vehicles.where((v) => v.id == 'v1').toList() ?? const [];
    final inSaved = lives.saved['A']?.vehicles.where((v) => v.id == 'v1').toList() ?? const [];
    expect([inLive.length, inSaved.length], [1, 0], reason: 'one copy, in the live map');
    expect(inLive.single.positionAt, 990, reason: 'fresh wins over the cached copy even with an older position_at');
    hub.dispose();
  });

  test('nearbyLives keeps vehicles that share an id across different lines', () async {
    const lat = 37.98, lon = 23.73;
    final n = 1 << 13;
    final x = ((lon + 180) / 360 * n).floor();
    final latR = lat * pi / 180;
    final y = ((1 - log(tan(latR) + 1 / cos(latR)) / pi) / 2 * n).floor();
    final center = '13/$x/$y';
    final api = Api(
      cache: MemoryCache(),
      tileTtlMs: 0,
      client: MockClient((r) async {
        if (r.url.path.endsWith(center)) {
          return http.Response(_tile(200, 230, [_bus('slot1', 'A', 1000), _bus('slot1', 'B', 1005)]), 200);
        }
        if (r.url.path.contains('/vehicles/tiles/')) return http.Response(_tile(200, 230, []), 200);
        return http.Response('no', 404);
      }),
    );
    final hub = LiveHub(api, clockMs: () => 1000000);
    hub.statics['A'] = LineStatic(id: 'A', variants: const {}, stops: const {});
    hub.statics['B'] = LineStatic(id: 'B', variants: const {}, stops: const {});
    final lives = await hub.nearbyLives(lat, lon, ['A', 'B']);
    expect(lives.live['A']?.vehicles.map((v) => v.id), ['slot1']);
    expect(lives.live['B']?.vehicles.map((v) => v.id), ['slot1']);
    hub.dispose();
  });
}
