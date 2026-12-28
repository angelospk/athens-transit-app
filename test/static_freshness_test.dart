// Static files (lines, trips, line shapes, metro/muni) change only with a new GTFS version. The disk copy
// must not outlive the GTFS version the backend serves now, while offline still reads the saved copy.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/data/api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'memory_cache.dart';

class _FlakyCache extends MemoryCache {
  _FlakyCache(this.fail);
  final bool Function(String key) fail;

  @override
  Future<void> write(String key, Object? json) async {
    if (fail(key)) throw const FileSystemException('disk full');
    await super.write(key, json);
  }

  @override
  Future<void> writeBytes(String key, Uint8List bytes) async {
    if (fail(key)) throw const FileSystemException('disk full');
    await super.writeBytes(key, bytes);
  }
}

http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, Object?> _trips(String v, String stop) => {
  'v': v,
  's': [
    [stop, 37.98, 23.73],
  ],
  'l': <String, Object>{},
};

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

void main() {
  test(
    'new GTFS version: stale disk trips and lines are bypassed and refreshed',
    () async {
      final cache = MemoryCache();
      await cache.write('trips', _trips('old', 'OLD STOP'));
      await cache.write('lines', _lines('old', '001'));
      final asked = <String>[];
      final api = Api(
        cache: cache,
        client: MockClient((r) async {
          asked.add(r.url.path);
          if (r.url.path == '/v1/status')
            return _json({'ok': true, 'gtfs_version': 'new'});
          if (r.url.path == '/trips.json')
            return _json(_trips('new', 'NEW STOP'));
          if (r.url.path.endsWith('/lines.json'))
            return _json(_lines('new', '002'));
          return http.Response('no', 404);
        }),
      );
      final trips = await api.trips();
      expect(trips.v, 'new');
      expect(trips.s.single.$1, 'NEW STOP');
      expect((await api.lines()).single.id, '002');
      expect(asked.where((p) => p == '/trips.json'), hasLength(1));
      expect(asked.where((p) => p.endsWith('/lines.json')), hasLength(1));
      expect((await cache.read('trips') as Map)['v'], 'new');
      expect((await cache.read('lines') as Map)['gtfs_version'], 'new');
      expect(
        (await api.trips()).s.single.$1,
        'NEW STOP',
        reason: 'the session memory holds the fresh answer',
      );
    },
  );

  test(
    'same GTFS version: the disk copy is served without re-downloading',
    () async {
      final cache = MemoryCache();
      const now = 1000000;
      await cache.write('trips', _trips('same', 'OLD STOP'));
      await cache.writeMeta('trips', {'fetchedAt': now});
      var tripsAsked = 0;
      final api = Api(
        cache: cache,
        clockMs: () => now,
        client: MockClient((r) async {
          if (r.url.path == '/v1/status')
            return _json({'ok': true, 'gtfs_version': 'same'});
          if (r.url.path == '/trips.json') {
            tripsAsked++;
            return _json(_trips('same', 'REFRESHED STOP'));
          }
          return http.Response('no', 404);
        }),
      );
      final got = await api.trips();
      expect(got.s.single.$1, 'OLD STOP');
      await Future<void>.delayed(Duration.zero);
      expect(tripsAsked, 0);
    },
  );

  test('unknown GTFS version: the disk copy is served before the background refresh finishes', () async {
    final cache = MemoryCache();
    await cache.write('trips', _trips('same', 'OLD STOP'));
    final refresh = Completer<http.Response>();
    var tripsAsked = 0;
    final api = Api(
      cache: cache,
      client: MockClient((r) async {
        if (r.url.path == '/v1/status') return _json({'ok': true});
        if (r.url.path == '/trips.json') {
          tripsAsked++;
          return refresh.future;
        }
        return http.Response('no', 404);
      }),
    );
    final got = await api.trips();
    expect(got.s.single.$1, 'OLD STOP');
    await Future<void>.delayed(Duration.zero);
    expect(tripsAsked, 1);
    refresh.complete(_json(_trips('same', 'REFRESHED STOP')));
    await Future<void>.delayed(Duration.zero);
    expect((await cache.read('trips') as Map)['s'][0][0], 'REFRESHED STOP');
  });

  test('offline: the saved copy still opens when status and statics cannot be reached', () async {
    final cache = MemoryCache();
    await cache.write('trips', _trips('old', 'SAVED STOP'));
    final api = Api(
      cache: cache,
      client: MockClient((_) async => throw const SocketException('offline')),
    );
    final trips = await api.trips();
    expect(trips.v, 'old');
    expect(trips.s.single.$1, 'SAVED STOP');
    expect(api.net.value, isFalse);
  });

  test(
    'a new GTFS whose static fetch fails falls back to the saved copy',
    () async {
      final cache = MemoryCache();
      await cache.write('trips', _trips('old', 'SAVED STOP'));
      final api = Api(
        cache: cache,
        client: MockClient((r) async {
          if (r.url.path == '/v1/status')
            return _json({'ok': true, 'gtfs_version': 'new'});
          throw const SocketException('offline');
        }),
      );
      expect((await api.trips()).v, 'old');
    },
  );

  test(
    'a stale line static is refreshed when the GTFS version changes',
    () async {
      final cache = MemoryCache();
      await cache.write('line_040', _lineStatic('OLD'));
      final api = Api(
        cache: cache,
        client: MockClient((r) async {
          if (r.url.path == '/v1/status')
            return _json({'ok': true, 'gtfs_version': 'new'});
          if (r.url.path.endsWith('/lines/040.json'))
            return _json(_lineStatic('NEW'));
          return http.Response('no', 404);
        }),
      );
      expect((await api.lineStatic('040')).variants['v']!.headsign, 'NEW');
    },
  );

  test('the offline pack save records the GTFS version: next session refreshes on a new GTFS', () async {
    final cache = MemoryCache();
    final first = Api(
      cache: cache,
      client: MockClient((r) async {
        if (r.url.path.endsWith('/lines.json'))
          return _json(_lines('old', '040'));
        if (r.url.path.endsWith('/lines/040.json'))
          return _json(_lineStatic('OLD'));
        return http.Response('no', 404);
      }),
    );
    await first.lines();
    await first.saveLineStatic('040');
    expect((await first.lineStatic('040')).variants['v']!.headsign, 'OLD');

    final second = Api(
      cache: cache,
      client: MockClient((r) async {
        if (r.url.path == '/v1/status')
          return _json({'ok': true, 'gtfs_version': 'new'});
        if (r.url.path.endsWith('/lines/040.json'))
          return _json(_lineStatic('NEW'));
        return http.Response('no', 404);
      }),
    );
    expect((await second.lineStatic('040')).variants['v']!.headsign, 'NEW');
  });

  test('freshTrips updates the session and the saved version used by the next session', () async {
    final cache = MemoryCache();
    await cache.write('trips', _trips('old', 'OLD STOP'));
    final api = Api(
      cache: cache,
      client: MockClient((r) async {
        if (r.url.path == '/trips.json')
          return _json(_trips('new', 'FRESH STOP'));
        return http.Response('no', 404);
      }),
    );
    await api.freshTrips();
    expect(
      (await api.trips()).v,
      'new',
      reason: 'the fresh index replaces the session memo',
    );
    final next = Api(
      cache: cache,
      client: MockClient((r) async {
        if (r.url.path == '/v1/status')
          return _json({'ok': true, 'gtfs_version': 'new'});
        if (r.url.path == '/trips.json')
          return http.Response('no', 500); // the saved copy is fresh
        return http.Response('no', 404);
      }),
    );
    final ix = await next.trips();
    expect(ix.v, 'new');
    expect(ix.s.single.$1, 'FRESH STOP');
  });

  test('unversioned statics (metro) saved under a version are refreshed when the GTFS changes', () async {
    final cache = MemoryCache();
    final first = Api(
      cache: cache,
      client: MockClient((r) async {
        if (r.url.path.endsWith('/lines.json'))
          return _json(_lines('old', '040'));
        if (r.url.path == '/metro.json')
          return _json({
            'stations': ['OLD'],
          });
        return http.Response('no', 404);
      }),
    );
    await first.lines();
    expect((await first.metro())['stations'], ['OLD']);

    final second = Api(
      cache: cache,
      client: MockClient((r) async {
        if (r.url.path == '/v1/status')
          return _json({'ok': true, 'gtfs_version': 'new'});
        if (r.url.path == '/metro.json')
          return _json({
            'stations': ['NEW'],
          });
        return http.Response('no', 404);
      }),
    );
    expect((await second.metro())['stations'], ['NEW']);
  });

  test('per-city status and cache keys: another city does not touch Athens\'s files', () async {
    final cache = MemoryCache();
    await cache.write('trips', _trips('athens', 'ATHENS'));
    await cache.write('patras_trips', _trips('patras-old', 'OLD PATRAS'));
    final asked = <String>[];
    final api = Api(
      city: City.patras,
      cache: cache,
      client: MockClient((r) async {
        asked.add(r.url.toString());
        if (r.url.path == '/pat/v1/status')
          return _json({'ok': true, 'gtfs_version': 'patras-new'});
        if (r.url.path == '/trips-patras.json')
          return _json(_trips('patras-new', 'NEW PATRAS'));
        return http.Response('no', 404);
      }),
    );
    final ix = await api.trips();
    expect(ix.v, 'patras-new');
    expect(asked, contains('https://staseis-rt.haroldpoi.dev/pat/v1/status'));
    expect((await cache.read('trips') as Map)['v'], 'athens');
    expect((await cache.read('patras_trips') as Map)['v'], 'patras-new');
  });
  test(
    'offline: a remembered GTFS version does not trigger a foreground fetch',
    () async {
      final cache = MemoryCache();
      await cache.write('trips', _trips('old', 'SAVED STOP'));
      final api = Api(
        cache: cache,
        client: MockClient((r) async {
          if (r.url.path.endsWith('/lines.json'))
            return _json(_lines('new', '040'));
          if (r.url.path == '/trips.json')
            return Completer<http.Response>().future;
          return http.Response('no', 404);
        }),
      );
      await api.lines(); // learns the new version this session
      api.net.value = false; // and then the connection drops
      final ix = await api.trips().timeout(const Duration(milliseconds: 200));
      expect(ix.v, 'old');
      expect(ix.s.single.$1, 'SAVED STOP');
    },
  );

  test(
    'a newer version from freshTrips wins over a slower status reply',
    () async {
      final cache = MemoryCache();
      await cache.write('lines', _lines('old', '001'));
      final status = Completer<http.Response>();
      final api = Api(
        cache: cache,
        client: MockClient((r) async {
          if (r.url.path == '/v1/status') return status.future;
          if (r.url.path == '/trips.json')
            return _json(_trips('new', 'NEW STOP'));
          if (r.url.path.endsWith('/lines.json'))
            return _json(_lines('new', '002'));
          return http.Response('no', 404);
        }),
      );
      final lines = api.lines();
      await Future<void>.delayed(Duration.zero);
      await api.freshTrips();
      status.complete(_json({'ok': true, 'gtfs_version': 'old'}));
      expect((await lines).single.id, '002');
    },
  );

  test('an unversioned line static saved while a newer version arrives keeps its fetched version', () async {
    final cache = MemoryCache();
    final lineReply = Completer<http.Response>();
    final first = Api(
      cache: cache,
      client: MockClient((r) async {
        if (r.url.path.endsWith('/lines.json'))
          return _json(_lines('old', '040'));
        if (r.url.path.endsWith('/lines/040.json')) return lineReply.future;
        if (r.url.path == '/trips.json')
          return _json(_trips('new', 'NEW STOP'));
        return http.Response('no', 404);
      }),
    );
    await first.lines(); // version old
    final saving = first.saveLineStatic('040');
    await Future<void>.delayed(Duration.zero);
    await first.freshTrips(); // version new while the old line payload is still in flight
    lineReply.complete(_json(_lineStatic('OLD')));
    await saving;
    expect(await cache.read('gtfsver_line_040'), 'old');

    final next = Api(
      cache: cache,
      client: MockClient((r) async {
        if (r.url.path == '/v1/status')
          return _json({'ok': true, 'gtfs_version': 'new'});
        if (r.url.path.endsWith('/lines/040.json'))
          return _json(_lineStatic('NEW'));
        return http.Response('no', 404);
      }),
    );
    expect((await next.lineStatic('040')).variants['v']!.headsign, 'NEW');
  });

  test(
    'a failed version-marker write does not discard a fresh live fetch',
    () async {
      final cache = _FlakyCache((k) => k.startsWith('gtfsver_'));
      await cache.write('trips', _trips('old', 'OLD STOP'));
      final api = Api(
        cache: cache,
        client: MockClient((r) async {
          if (r.url.path == '/v1/status')
            return _json({'ok': true, 'gtfs_version': 'new'});
          if (r.url.path == '/trips.json') return _json(_trips('new', 'FRESH'));
          return http.Response('no', 404);
        }),
      );
      expect((await api.trips()).s.single.$1, 'FRESH');
      final fresh = Api(
        cache: cache,
        client: MockClient((r) async {
          if (r.url.path == '/trips.json')
            return _json(_trips('new2', 'FRESH2'));
          return http.Response('no', 404);
        }),
      );
      final ix = await fresh.freshTrips();
      expect(ix.s.single.$1, 'FRESH2');
      expect((await fresh.trips()).s.single.$1, 'FRESH2');
    },
  );

  test('a failed cache write does not discard a fresh static fetch; the offline pack still sees it', () async {
    final cache = _FlakyCache((k) => k == 'trips' || k == 'line_040');
    final api = Api(
      cache: cache,
      client: MockClient((r) async {
        if (r.url.path == '/trips.json') return _json(_trips('new', 'FRESH'));
        return http.Response('no', 404);
      }),
    );
    expect((await api.trips()).s.single.$1, 'FRESH');
    final pack = Api(
      cache: cache,
      client: MockClient((r) async {
        if (r.url.path.endsWith('/lines/040.json'))
          return _json(_lineStatic('OLD'));
        return http.Response('no', 404);
      }),
    );
    await expectLater(
      pack.saveLineStatic('040'),
      throwsA(isA<FileSystemException>()),
    );
  });
}
