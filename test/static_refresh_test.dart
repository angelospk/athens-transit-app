// Static files change with a new GTFS version. An online session must revalidate after the 6-hour
// TTL, replace a stale copy when the server version changes, and keep offline reads working.
import 'dart:async';
import 'dart:convert';

import 'package:athens_transit/data/api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'memory_cache.dart';

http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, Object?> _lines(String v, String id) => {
  'gtfs_version': v,
  'lines': [
    {'id': id, 'name': id},
  ],
};

Map<String, Object?> _lineStatic(String headsign) => {
  'id': '040',
  'variants': {
    'v': {'headsign': headsign, 'direction': 0, 'shape': [], 'stops': []},
  },
  'stops': <String, Object>{},
};

Future<void> _waitFor(Future<bool> Function() ok, String what) async {
  for (var i = 0; i < 400; i++) {
    if (await ok()) return;
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  fail('timed out waiting for $what');
}

void main() {
  test('an online session revalidates after the TTL: the same Api rechecks status and fetches a new GTFS version', () async {
    final cache = MemoryCache();
    var now = 1000000;
    var version = 'old';
    var statusAsked = 0, linesAsked = 0;
    final api = Api(
      cache: cache,
      clockMs: () => now,
      client: MockClient((r) async {
        if (r.url.path == '/v1/status') {
          statusAsked++;
          return _json({'ok': true, 'gtfs_version': version});
        }
        if (r.url.path.endsWith('/lines.json')) {
          linesAsked++;
          return _json(_lines(version, version == 'old' ? '001' : '002'));
        }
        return http.Response('no', 404);
      }),
    );
    expect((await api.lines()).single.id, '001');
    expect(
      (statusAsked, linesAsked),
      (0, 1),
      reason: 'the first fetch learns the version from lines.json',
    );

    now += staticTtlMs + 1;
    version = 'new';
    expect((await api.lines()).single.id, '002');
    expect((statusAsked, linesAsked), (1, 2));
    expect((await cache.read('lines') as Map)['gtfs_version'], 'new');
  });

  test('after TTL, a stale saved static revalidates a remembered GTFS version and replaces it when the server changed', () async {
    final cache = MemoryCache();
    const start = 1000000;
    var now = start;
    await cache.write('lines', _lines('old', '001'));
    await cache.writeMeta('lines', {'etag': '"lines-1"', 'fetchedAt': start});
    await cache.write('line_040', _lineStatic('OLD'));
    await cache.writeMeta('line_040', {'etag': '"line-1"', 'fetchedAt': start});
    await cache.write('gtfsver_line_040', 'old');
    var version = 'old';
    final api = Api(
      cache: cache,
      clockMs: () => now,
      client: MockClient((r) async {
        if (r.url.path == '/v1/status') {
          return _json({'ok': true, 'gtfs_version': version});
        }
        if (r.url.path.endsWith('/lines.json')) {
          return _json(_lines(version, version == 'old' ? '001' : '002'));
        }
        if (r.url.path.endsWith('/lines/040.json')) {
          return _json(_lineStatic(version == 'old' ? 'OLD' : 'NEW'));
        }
        return http.Response('no', 404);
      }),
    );
    expect(
      (await api.lines()).single.id,
      '001',
    ); // remembers the old GTFS version

    now = start + staticTtlMs + 1;
    version = 'new';
    expect((await api.lineStatic('040')).variants['v']!.headsign, 'NEW');
    expect(
      (await cache.read('line_040') as Map)['variants']['v']['headsign'],
      'NEW',
    );
  });

  test('after TTL with the same GTFS version, a stale static revalidates behind with ETag and refreshes freshness', () async {
    final cache = MemoryCache();
    var now = 1000000;
    await cache.write('lines', _lines('same', '001'));
    await cache.writeMeta('lines', {'etag': '"lines-1"', 'fetchedAt': now});
    var linesAsked = 0;
    final etags = <String?>[];
    final api = Api(
      cache: cache,
      clockMs: () => now,
      client: MockClient((r) async {
        if (r.url.path == '/v1/status') {
          return _json({'ok': true, 'gtfs_version': 'same'});
        }
        if (r.url.path.endsWith('/lines.json')) {
          linesAsked++;
          etags.add(r.headers['if-none-match']);
          return http.Response('', 304, headers: {'etag': '"lines-1"'});
        }
        return http.Response('no', 404);
      }),
    );
    expect((await api.lines()).single.id, '001');
    expect(linesAsked, 0, reason: 'a fresh disk copy needs no static request');

    now += staticTtlMs + 1;
    expect((await api.lines()).single.id, '001');
    await _waitFor(
      () async =>
          linesAsked == 1 &&
          (await cache.readMeta('lines'))?['fetchedAt'] == now,
      'background refresh',
    );
    expect(linesAsked, 1);
    expect(etags.single, '"lines-1"');
    expect((await cache.readMeta('lines'))?['fetchedAt'], now);
  });

  test('a legacy cache without fetchedAt revalidates behind when the GTFS version matches', () async {
    final cache = MemoryCache();
    const now = 1000000;
    await cache.write('lines', _lines('same', '001'));
    var linesAsked = 0;
    final api = Api(
      cache: cache,
      clockMs: () => now,
      client: MockClient((r) async {
        if (r.url.path == '/v1/status') {
          return _json({'ok': true, 'gtfs_version': 'same'});
        }
        if (r.url.path.endsWith('/lines.json')) {
          linesAsked++;
          return http.Response('', 304, headers: {'etag': '"lines-1"'});
        }
        return http.Response('no', 404);
      }),
    );
    expect((await api.lines()).single.id, '001');
    await _waitFor(
      () async =>
          linesAsked == 1 &&
          (await cache.readMeta('lines'))?['fetchedAt'] == now,
      'legacy cache background refresh',
    );
    expect(linesAsked, 1);
  });

  test(
    'an in-flight request that outlives the TTL is reused, not started twice',
    () async {
      final cache = MemoryCache();
      var now = 1000000;
      final body = Completer<http.Response>();
      var linesAsked = 0;
      final api = Api(
        cache: cache,
        clockMs: () => now,
        client: MockClient((r) async {
          if (r.url.path.endsWith('/lines.json')) {
            linesAsked++;
            return body.future;
          }
          return http.Response('no', 404);
        }),
      );
      final first = api.lines();
      await _waitFor(() async => linesAsked == 1, 'the first lines request');
      now += staticTtlMs + 1;
      final second = api.lines();
      body.complete(_json(_lines('same', '001')));
      expect((await first).single.id, '001');
      expect((await second).single.id, '001');
      expect(linesAsked, 1);
    },
  );

  test('a failed status revalidation backs off before the next stale static asks again', () async {
    final cache = MemoryCache();
    var now = 1000000;
    await cache.write('lines', _lines('old', '001'));
    await cache.writeMeta('lines', {'fetchedAt': now});
    await cache.write('line_040', _lineStatic('OLD'));
    await cache.writeMeta('line_040', {'fetchedAt': now});
    var statusAsked = 0;
    final api = Api(
      cache: cache,
      clockMs: () => now,
      client: MockClient((r) async {
        if (r.url.path == '/v1/status') {
          statusAsked++;
          return http.Response('unavailable', 503);
        }
        return http.Response('no', 404);
      }),
    );
    now += staticTtlMs + 1;
    expect((await api.lines()).single.id, '001');
    expect(statusAsked, 1);
    expect((await api.lineStatic('040')).variants['v']!.headsign, 'OLD');
    expect(statusAsked, 1);
  });

  test('cache hits before the TTL do not postpone the refresh', () async {
    final cache = MemoryCache();
    var now = 1000000;
    var version = 'old';
    var statusAsked = 0;
    final api = Api(
      cache: cache,
      clockMs: () => now,
      client: MockClient((r) async {
        if (r.url.path == '/v1/status') {
          statusAsked++;
          return _json({'ok': true, 'gtfs_version': version});
        }
        if (r.url.path.endsWith('/lines.json')) {
          return _json(_lines(version, version == 'old' ? '001' : '002'));
        }
        return http.Response('no', 404);
      }),
    );
    expect((await api.lines()).single.id, '001');
    now += staticTtlMs - 3600 * 1000; // 5 hours: still cached
    expect((await api.lines()).single.id, '001');
    now += 3600 * 1000 + 1; // past 6 hours from the first fetch
    version = 'new';
    expect((await api.lines()).single.id, '002');
    expect(statusAsked, 1);
  });
}
