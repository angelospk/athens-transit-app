// Loading speed: the map and a stop's other lines share the z 13 vehicle tiles (one request per tile in
// flight, served again for a few seconds), a stop's lines load their routes at once, and a big disk file is
// decoded off the UI isolate.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

String _tile(List<Map<String, Object?>> vehicles) => jsonEncode({'updated_at': 100, 'next_update_at': 130, 'vehicles': vehicles});

Map<String, Object?> _bus(String id, String line) => {'id': id, 'line': line, 'lat': 37.98, 'lon': 23.73};

DiskCache _disk() => DiskCache(dir: Directory.systemTemp.createTempSync());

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
      expect(identical(a, b), isTrue, reason: 'the second call joins the request in flight');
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

    test('a failed request is not kept: the next call asks again (also offline)', () async {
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
    });

    test('an HTTP error is not kept either', () async {
      var hits = 0;
      final api = Api(
        clockMs: () => 0,
        cache: _disk(),
        client: MockClient((r) async {
          hits++;
          return hits == 1 ? http.Response('busy', 503) : http.Response(_tile([]), 200);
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
    final gates = <String, Completer<void>>{'A': Completer(), 'B': Completer(), 'C': Completer()};
    final asked = <String>[];
    final api = Api(
      cache: _disk(),
      client: MockClient((r) async {
        final p = r.url.path;
        if (p.contains('/vehicles/tiles/')) return http.Response(_tile([_bus('1', 'A'), _bus('2', 'B'), _bus('3', 'C')]), 200);
        final m = RegExp(r'/lines/(\w+)\.json$').firstMatch(p);
        if (m != null) {
          final l = m.group(1)!;
          asked.add(l);
          await gates[l]!.future;
          return http.Response(jsonEncode({'id': l, 'variants': {}, 'stops': {}}), 200);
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

  group('DiskCache', () {
    test('a big file is decoded off the UI isolate and reads back the same', () async {
      final disk = _disk();
      final big = {'s': [for (var i = 0; i < 6000; i++) 'stop $i'], 'n': 1};
      expect(jsonEncode(big).length, greaterThan(bigJsonBytes));
      await disk.write('trips', big);
      expect(await disk.read('trips'), big);
    });

    test('a small file reads back; a missing or broken one is null', () async {
      final disk = _disk();
      await disk.write('lines', {'a': 1});
      expect(await disk.read('lines'), {'a': 1});
      expect(await disk.read('none'), isNull);
      File('${disk.dir!.path}/bad.json').writeAsStringSync('{not json');
      expect(await disk.read('bad'), isNull);
      File('${disk.dir!.path}/badbig.json').writeAsStringSync('[${'1,' * 40000}');
      expect(await disk.read('badbig'), isNull, reason: 'a broken big file is null too, not an error');
    });
  });
}
