// Loading speed: the map and a stop's other lines share the z 13 vehicle tiles (one request per tile in
// flight, served again for a few seconds), a stop's lines load their routes at once, and a big disk file is
// decoded off the UI isolate.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

String _tile(List<Map<String, Object?>> vehicles) => jsonEncode({
  'updated_at': 100,
  'next_update_at': 130,
  'vehicles': vehicles,
});

Map<String, Object?> _bus(String id, String line) => {
  'id': id,
  'line': line,
  'lat': 37.98,
  'lon': 23.73,
};

DiskCache _disk() => DiskCache(dir: Directory.systemTemp.createTempSync());

(double, double) _tileCorner(int x, int y) {
  const n = 1 << 13;
  final lon = x / n * 360 - 180;
  final m = pi * (1 - 2 * y / n);
  final lat = atan((exp(m) - exp(-m)) / 2) * 180 / pi;
  return (lat, lon);
}

void main() {
  group('Api.tile', () {
    test('concurrent calls for one tile share one request; a fresh tile is served again', () async {
      var hits = 0;
      final gate = Completer<void>();
      var now = 0;
      final api = Api(
        clockMs: () => now,
        cache: _disk(),
        client: MockClient((r) async {
          hits++;
          await gate.future;
          return http.Response(_tile([]), 200);
        }),
      );
      final a = api.tile(13, 1, 2), b = api.tile(13, 1, 2);
      expect(
        identical(a, b),
        isTrue,
        reason: 'the second call joins the request in flight',
      );
      gate.complete();
      await Future.wait([a, b]);
      expect(hits, 1);

      now = 9999; // within 10 s
      await api.tile(13, 1, 2);
      expect(hits, 1, reason: 'a fresh tile is not asked again');

      await api.tile(13, 1, 3);
      expect(hits, 2, reason: 'another tile is its own request');
    });

    test('a tile older than the TTL is asked again', () async {
      var hits = 0, now = 0;
      final api = Api(
        clockMs: () => now,
        tileTtlMs: 10000,
        cache: _disk(),
        client: MockClient((r) async {
          hits++;
          return http.Response(_tile([]), 200);
        }),
      );
      await api.tile(13, 1, 2);
      now = 10000;
      await api.tile(13, 1, 2);
      expect(hits, 2);
    });

    test('a TTL of 0 shares only the request in flight', () async {
      var hits = 0;
      final api = Api(
        tileTtlMs: 0,
        cache: _disk(),
        client: MockClient((r) async {
          hits++;
          return http.Response(_tile([]), 200);
        }),
      );
      await api.tile(13, 1, 2);
      await api.tile(13, 1, 2);
      expect(hits, 2);
    });

    test(
      'a failed request is not kept: the next call asks again (also offline)',
      () async {
        var hits = 0, fail = true;
        final api = Api(
          clockMs: () => 0,
          cache: _disk(),
          client: MockClient((r) async {
            hits++;
            if (fail) throw const SocketException('offline');
            return http.Response(_tile([_bus('1', '040')]), 200);
          }),
        );
        await expectLater(api.tile(13, 1, 2), throwsA(isA<SocketException>()));
        expect(api.net.value, isFalse);

        fail = false;
        final t = await api.tile(13, 1, 2);
        expect(hits, 2);
        expect(t.vehicles.single.id, '1');
      },
    );

    test('an HTTP error is not kept either', () async {
      var hits = 0;
      final api = Api(
        clockMs: () => 0,
        cache: _disk(),
        client: MockClient((r) async {
          hits++;
          return hits == 1
              ? http.Response('busy', 503)
              : http.Response(_tile([]), 200);
        }),
      );
      await expectLater(api.tile(13, 1, 2), throwsA(isA<ApiError>()));
      await api.tile(13, 1, 2);
      expect(hits, 2);
    });

    test('clearCache drops the kept tiles', () async {
      var hits = 0;
      final api = Api(
        clockMs: () => 0,
        cache: _disk(),
        client: MockClient((r) async {
          hits++;
          return http.Response(_tile([]), 200);
        }),
      );
      await api.tile(13, 1, 2);
      await api.clearCache();
      await api.tile(13, 1, 2);
      expect(hits, 2);
    });
  });

  test('nearbyLives asks for the routes of its lines at once, not one after the other', () async {
    final gates = <String, Completer<void>>{
      'A': Completer(),
      'B': Completer(),
      'C': Completer(),
    };
    final asked = <String>[];
    final api = Api(
      cache: _disk(),
      client: MockClient((r) async {
        final p = r.url.path;
        if (p.contains('/vehicles/tiles/'))
          return http.Response(
            _tile([_bus('1', 'A'), _bus('2', 'B'), _bus('3', 'C')]),
            200,
          );
        final m = RegExp(r'/lines/(\w+)\.json$').firstMatch(p);
        if (m != null) {
          final l = m.group(1)!;
          asked.add(l);
          await gates[l]!.future;
          return http.Response(
            jsonEncode({'id': l, 'variants': {}, 'stops': {}}),
            200,
          );
        }
        return http.Response('no', 404);
      }),
    );
    final live = LiveHub(api);
    final done = live.nearbyLives(37.98, 23.73, ['A', 'B', 'C']);
    // Sequential loading would ask for B only after A's answer: every route must be asked before any answers.
    for (var i = 0; i < 50 && asked.length < 3; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(asked.toSet(), {'A', 'B', 'C'});
    for (final g in gates.values) {
      g.complete();
    }
    final got = await done;
    expect(got.live.keys.toSet(), {'A', 'B', 'C'});
    expect(live.statics.keys.toSet(), {'A', 'B', 'C'});
  });

  group('LiveHub.nearbyLivesBatch', () {
    test('4 stops on a z13 tile corner fetch all 16 unique tiles in one wave and notifyListeners once', () async {
      final (cLat, cLon) = _tileCorner(4637, 3157);
      final stops = [
        (lat: cLat + 0.001, lon: cLon - 0.001, lines: ['L1']),
        (lat: cLat + 0.001, lon: cLon + 0.001, lines: ['L2']),
        (lat: cLat - 0.001, lon: cLon - 0.001, lines: ['L3']),
        (lat: cLat - 0.001, lon: cLon + 0.001, lines: ['L4']),
      ];
      final gate = Completer<void>();
      final requested = <String>[];
      final api = Api(
        clockMs: () => 100000,
        tileTtlMs: 30000,
        cache: _disk(),
        client: MockClient((r) async {
          final p = r.url.path;
          final m = RegExp(r'/vehicles/tiles/13/(\d+)/(\d+)$').firstMatch(p);
          if (m != null) {
            final key = '${m.group(1)}/${m.group(2)}';
            requested.add(key);
            await gate.future;
            final vehicles = switch (key) {
              '4636/3156' => [_bus('v1', 'L1')],
              '4637/3156' => [_bus('v2', 'L2')],
              '4636/3157' => [_bus('v3', 'L3')],
              '4637/3157' => [_bus('v4', 'L4')],
              _ => <Map<String, Object?>>[],
            };
            return http.Response(_tile(vehicles), 200);
          }
          return http.Response('no', 404);
        }),
      );
      final live = LiveHub(api, clockMs: () => 100000);
      for (final l in ['L1', 'L2', 'L3', 'L4']) {
        live.statics[l] = LineStatic(
          id: l,
          variants: const {},
          stops: const {},
        );
      }
      var notifications = 0;
      live.addListener(() => notifications++);

      final pending = live.nearbyLivesBatch(stops);
      for (var i = 0; i < 50 && requested.length < 16; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      // All 16 unique tiles must start before any response returns (single wave).
      expect(requested, hasLength(16));
      expect(requested.toSet(), hasLength(16));
      expect(notifications, 0);

      gate.complete();
      final res = await pending;
      expect(res, hasLength(4));
      expect(res[0].live['L1']?.vehicles.single.id, 'v1');
      expect(res[1].live['L2']?.vehicles.single.id, 'v2');
      expect(res[2].live['L3']?.vehicles.single.id, 'v3');
      expect(res[3].live['L4']?.vehicles.single.id, 'v4');
      expect(res.every((r) => r.anyFresh), isTrue);
      expect(notifications, 1, reason: 'one notifyListeners call per batch');

      // Warm cache: 0 new HTTP requests and still 1 notification.
      notifications = 0;
      final warm = await live.nearbyLivesBatch(stops);
      expect(requested, hasLength(16));
      expect(warm.every((r) => r.anyFresh), isTrue);
      expect(
        notifications,
        1,
        reason: 'one notifyListeners call on warm cache',
      );

      live.dispose();
    });

    test('offline: all tiles fail -> zero notifyListeners calls and anyFresh is false', () async {
      final (cLat, cLon) = _tileCorner(4637, 3157);
      final api = Api(
        clockMs: () => 100000,
        tileTtlMs: 0,
        cache: _disk(),
        client: MockClient((_) async => throw const SocketException('offline')),
      );
      final live = LiveHub(api, clockMs: () => 100000);
      var notifications = 0;
      live.addListener(() => notifications++);

      final res = await live.nearbyLivesBatch([
        (lat: cLat + 0.001, lon: cLon - 0.001, lines: ['L1']),
        (lat: cLat - 0.001, lon: cLon + 0.001, lines: ['L2']),
      ]);
      expect(res, hasLength(2));
      expect(res.every((r) => !r.anyFresh), isTrue);
      expect(res.every((r) => r.live.isEmpty), isTrue);
      expect(
        notifications,
        0,
        reason: 'markOk must not run when all tiles fail',
      );
      expect(live.lastOkAt, isNull);

      live.dispose();
    });

    test('empty stops returns immediately with zero fetches and zero notifications', () async {
      var hits = 0;
      final api = Api(
        cache: _disk(),
        client: MockClient((_) async {
          hits++;
          return http.Response(_tile([]), 200);
        }),
      );
      final live = LiveHub(api);
      var notifications = 0;
      live.addListener(() => notifications++);

      final res = await live.nearbyLivesBatch(const []);
      expect(res, isEmpty);
      expect(hits, 0);
      expect(notifications, 0);
      live.dispose();
    });

    test('loadStatics dedupes concurrent in-flight per-line requests and retries after failure', () async {
      final gate = Completer<void>();
      var fail = true;
      final hits = <String>[];
      final api = Api(
        cache: _disk(),
        client: MockClient((r) async {
          final m = RegExp(r'/lines/(\w+)\.json$').firstMatch(r.url.path);
          if (m != null) {
            final l = m.group(1)!;
            hits.add(l);
            if (!gate.isCompleted) await gate.future;
            if (fail) throw const SocketException('offline');
            return http.Response(
              jsonEncode({'id': l, 'variants': {}, 'stops': {}}),
              200,
            );
          }
          return http.Response('no', 404);
        }),
      );
      final live = LiveHub(api);

      // Two overlapping calls + duplicate line in one call -> only one request per line.
      final a = live.loadStatics(['A', 'B', 'A']);
      final b = live.loadStatics(['B', 'C']);
      for (var i = 0; i < 50 && hits.length < 3; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(hits, hasLength(3));
      expect(hits.toSet(), {'A', 'B', 'C'});

      gate.complete();
      await Future.wait([a, b]);
      expect(live.statics, isEmpty);

      // After failure completes, _loadingStatics is cleared so a retry succeeds.
      fail = false;
      await live.loadStatics(['A', 'B', 'C']);
      expect(hits, hasLength(6));
      expect(live.statics.keys.toSet(), {'A', 'B', 'C'});
      live.dispose();
    });
  });

  group('DiskCache', () {
    test(
      'a big file is decoded off the UI isolate and reads back the same',
      () async {
        final disk = _disk();
        final big = {
          's': [for (var i = 0; i < 6000; i++) 'stop $i'],
          'n': 1,
        };
        expect(jsonEncode(big).length, greaterThan(bigJsonBytes));
        await disk.write('trips', big);
        expect(await disk.read('trips'), big);
      },
    );

    test('a small file reads back; a missing or broken one is null', () async {
      final disk = _disk();
      await disk.write('lines', {'a': 1});
      expect(await disk.read('lines'), {'a': 1});
      expect(await disk.read('none'), isNull);
      File('${disk.dir!.path}/bad.json').writeAsStringSync('{not json');
      expect(await disk.read('bad'), isNull);
      File('${disk.dir!.path}/badbig.json')
          .writeAsStringSync('[${'1,' * 40000}');
      expect(
        await disk.read('badbig'),
        isNull,
        reason: 'a broken big file is null too, not an error',
      );
    });
  });
}
