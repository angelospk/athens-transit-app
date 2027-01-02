import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/data/api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'memory_cache.dart';

Map<String, dynamic> _syntheticLine({
  required String id,
  required int stopCount,
  required bool withShape,
  int variantCount = 2,
}) {
  final stops = <String, Map<String, Object?>>{};
  final stopIds = <String>[];
  for (var i = 0; i < stopCount; i++) {
    final sid = 'S$i';
    stopIds.add(sid);
    stops[sid] = {
      'name': 'Stop $i',
      'lat': 37.97 + i * 0.001,
      'lon': 23.70 + (i % 3) * 0.0002,
    };
  }
  final shape = withShape
      ? [
          for (var i = 0; i < stopCount * 3; i++)
            [37.97 + i * (0.001 / 3), 23.70],
        ]
      : const <List<double>>[];
  final variants = <String, Map<String, Object?>>{
    for (var v = 0; v < variantCount; v++)
      'v$v': {
        'headsign': 'Dir $v',
        'direction': v % 2,
        'shape': v.isEven ? shape : shape.reversed.toList(),
        'stops': v.isEven ? stopIds : stopIds.reversed.toList(),
      },
  };
  return {'id': id, 'stops': stops, 'variants': variants};
}

http.Response _jsonResponse(Object body) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  group('LineStatic.precomputeOffsets', () {
    test('fromJson stays lazy; precomputeOffsets populates all variants identically', () {
      final json = _syntheticLine(id: 'S1', stopCount: 12, withShape: true);
      final lazy = LineStatic.fromJson(json);
      for (final vid in lazy.variants.keys) {
        expect(lazy.cachedOffsetsFor(vid), isNull);
      }

      final pre = LineStatic.fromJson(json)..precomputeOffsets();
      for (final vid in pre.variants.keys) {
        final cached = pre.cachedOffsetsFor(vid);
        expect(cached, isNotNull);
        expect(cached, equals(lazy.offsetsFor(vid)));
      }
    });

    test('precomputeOffsets preserves shapeless straight-line fallback', () {
      final json = _syntheticLine(id: 'NS1', stopCount: 8, withShape: false);
      final lazy = LineStatic.fromJson(json);
      final pre = LineStatic.fromJson(json)..precomputeOffsets();
      for (final vid in pre.variants.keys) {
        final cached = pre.cachedOffsetsFor(vid);
        expect(cached, isNotNull);
        expect(cached, equals(lazy.offsetsFor(vid)));
      }
    });
  });

  group('Api.lineStatic and Api.saveLineStatic offset precomputation', () {
    test(
      'Api.lineStatic precomputes offsets for small shaped line (< 80 stops)',
      () async {
        final raw040 = jsonDecode(
          File('test/fixtures/lines-040.json').readAsStringSync(),
        ) as Map<String, dynamic>;
        expect((raw040['stops'] as Map).length, lessThanOrEqualTo(80));
        expect((raw040['variants'] as Map).length, lessThanOrEqualTo(10));

        final api = Api(
          cache: MemoryCache(),
          client: MockClient((_) async => _jsonResponse(raw040)),
        );
        final st = await api.lineStatic('040');
        final expected = LineStatic.fromJson(raw040);

        expect(st.variants, isNotEmpty);
        for (final vid in st.variants.keys) {
          final cached = st.cachedOffsetsFor(vid);
          expect(
            cached,
            isNotNull,
            reason: 'variant $vid should be precomputed',
          );
          expect(cached, equals(expected.offsetsFor(vid)));
        }
      },
    );

    test(
      'Api.lineStatic precomputes offsets for large shaped line (> 80 stops)',
      () async {
        final largeJson = _syntheticLine(
          id: 'BIG',
          stopCount: 95,
          withShape: true,
        );
        final api = Api(
          cache: MemoryCache(),
          client: MockClient((_) async => _jsonResponse(largeJson)),
        );
        final st = await api.lineStatic('BIG');
        final expected = LineStatic.fromJson(largeJson);

        for (final vid in st.variants.keys) {
          final cached = st.cachedOffsetsFor(vid);
          expect(cached, isNotNull);
          expect(cached, equals(expected.offsetsFor(vid)));
        }
      },
    );

    test(
      'Api.saveLineStatic populates cachedOffsetsFor for all variants',
      () async {
        final smallJson = _syntheticLine(
          id: 'SAVED',
          stopCount: 20,
          withShape: true,
        );
        final api = Api(
          clockMs: () => 5000,
          cache: MemoryCache(),
          client: MockClient((_) async => _jsonResponse(smallJson)),
        );
        await api.saveLineStatic('SAVED');
        final st = await api.lineStatic('SAVED');
        final expected = LineStatic.fromJson(smallJson);

        for (final vid in st.variants.keys) {
          final cached = st.cachedOffsetsFor(vid);
          expect(cached, isNotNull);
          expect(cached, equals(expected.offsetsFor(vid)));
        }
      },
    );

    test(
      'small shaped line (< 80 stops) is offloaded to a background isolate',
      () async {
        final smallShaped = _syntheticLine(
          id: 'SMALL',
          stopCount: 25,
          withShape: true,
        );
        final smallShapeless = _syntheticLine(
          id: 'FLAT',
          stopCount: 25,
          withShape: false,
        );
        final largeShapeless = _syntheticLine(
          id: 'LARGE_FLAT',
          stopCount: 85,
          withShape: false,
        );

        expect(shouldOffloadLineStatic(smallShaped), isTrue);
        expect(shouldOffloadLineStatic(largeShapeless), isTrue);
        expect(shouldOffloadLineStatic(smallShapeless), isFalse);

        // Behavioral check: reading a fresh MemoryCache entry uses microtasks only,
        // so Timer.run (event queue) only runs before lineStatic completes when
        // parsing actually offloads to Isolate.run.
        final cache = MemoryCache();
        await cache.write('line_SMALL', smallShaped);
        await cache.writeMeta('line_SMALL', {'fetchedAt': 1000});

        final api = Api(
          clockMs: () => 2000,
          cache: cache,
          client: MockClient((_) async => http.Response('unused', 500)),
        );

        var done = false;
        var timerRanBeforeComplete = false;
        final future = api.lineStatic('SMALL');
        future.whenComplete(() => done = true);
        Timer.run(() {
          if (!done) timerRanBeforeComplete = true;
        });

        final st = await future;
        expect(
          timerRanBeforeComplete,
          isTrue,
          reason: 'small shaped line must offload via Isolate.run instead of blocking synchronously',
        );
        for (final vid in st.variants.keys) {
          expect(st.cachedOffsetsFor(vid), isNotNull);
        }
      },
    );
  });
}
