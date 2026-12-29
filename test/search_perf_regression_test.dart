import 'dart:convert';

import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/nearby.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/search.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_cache.dart';

TripIndex _buildIndex(int count) {
  const prefixes = [
    'ΑΓΙΟΣ ΝΙΚΟΛΑΟΣ',
    'ΑΓΙΑ ΠΑΡΑΣΚΕΥΗ',
    'ΑΓΙΟΣ ΔΗΜΗΤΡΙΟΣ',
    'ΑΓΙΩΝ ΑΝΑΡΓΥΡΩΝ',
    'ΠΛΑΤΕΙΑ ΑΓΙΟΥ ΓΕΩΡΓΙΟΥ',
    'ΛΕΩΦΟΡΟΣ ΑΓΙΑΣ ΒΑΡΒΑΡΑΣ',
    'ΣΥΝΤΑΓΜΑ',
    'ΟΜΟΝΟΙΑ',
    'ΜΟΝΑΣΤΗΡΑΚΙ',
    'ΑΜΠΕΛΟΚΗΠΟΙ',
    'ΚΗΦΙΣΙΑ',
    'ΠΕΙΡΑΙΑΣ',
    'ΓΛΥΦΑΔΑ',
    'ΧΑΛΑΝΔΡΙ',
    'ΜΑΡΟΥΣΙ',
    'ΝΕΑ ΣΜΥΡΝΗ',
    'ΚΑΛΛΙΘΕΑ',
    'ΠΕΡΙΣΤΕΡΙ',
    'ΑΙΓΑΛΕΩ',
    'ΖΩΓΡΑΦΟΥ',
  ];
  final stops = <(String, double, double)>[];
  for (var i = 0; i < count; i++) {
    final base = prefixes[i % prefixes.length];
    final suffix = i ~/ prefixes.length;
    final name = suffix == 0 ? base : '$base $suffix';
    final lat = 37.90 + (i % 200) * 0.001;
    final lon = 23.65 + (i ~/ 200) * 0.003;
    stops.add((name, lat, lon));
  }
  return TripIndex(v: 'perf-$count', s: stops, l: const {});
}

void main() {
  test('Latin stopHits caches Greeklish keys per TripIndex even if global cache clears', () {
    final ix = _buildIndex(500);
    const near = (37.9755, 23.7348);

    // Cold Latin query populates _StopMeta.greeklishNames once.
    debugGreeklishComputeCount = 0;
    final cold = stopHits(ix, 'sy', near: near);
    expect(cold, isNotEmpty);
    final coldComputes = debugGreeklishComputeCount;
    expect(coldComputes, greaterThanOrEqualTo(500));

    // Clear the global _keys cache: per-TripIndex _StopMeta must still serve warm queries
    // without recomputing any of the 500 stop names.
    debugClearGreeklishCache();
    debugGreeklishComputeCount = 0;
    final warm = stopHits(ix, 'syn', near: near);
    expect(warm, isNotEmpty);
    // Only the query itself (and its partial-letter variants in greeklishKeys) may be computed.
    expect(
      debugGreeklishComputeCount,
      lessThanOrEqualTo(10),
      reason: 'warm Latin queries must read cached _StopMeta.greeklishNames, not recompute stops',
    );
  });

  test('orderBucket evaluates distM once per stop and skips unused lower-priority buckets', () {
    // 100 prefix matches (b0), 300 word-start matches (b2), 300 substring matches (b4).
    final stops = <(String, double, double)>[
      for (var i = 0; i < 100; i++) ('ΑΓΙΟΣ $i', 37.90 + i * 0.001, 23.70),
      for (var i = 0; i < 300; i++)
        ('ΠΛΑΤΕΙΑ ΑΓΙΟΥ $i', 37.90 + i * 0.001, 23.71),
      for (var i = 0; i < 300; i++) ('ΠΑΡΑΓΩΓΗ $i', 37.90 + i * 0.001, 23.72),
    ];
    final ix = TripIndex(v: 'buckets', s: stops, l: const {});
    const near = (37.95, 23.70);

    debugDistMCallCount = 0;
    final hits = stopHits(ix, 'αγ', near: near, max: 6);
    expect(hits, hasLength(6));
    // Nearest to 37.95 is i=50, then 49/51, 48/52, etc.
    expect(hits.first, 50);
    // b0 has 100 stops: O(M) = 100 distM calls in orderBucket + 6 self-checks in takeFrom (<= 110).
    // Comparator recomputation would be > 1000; eager sorting of b2+b4 would be >= 700.
    expect(
      debugDistMCallCount,
      lessThanOrEqualTo(115),
      reason: 'distM must be O(|b0|) and b2/b4 must not be sorted when b0 fills max',
    );

    // When b0 has fewer than max stops, b2 is sorted too, but b4 is still skipped.
    final partialStops = <(String, double, double)>[
      ('ΑΓΙΟΣ Α', 37.91, 23.70),
      ('ΑΓΙΟΣ Β', 37.95, 23.70),
      for (var i = 0; i < 100; i++)
        ('ΠΛΑΤΕΙΑ ΑΓΙΟΥ $i', 37.90 + i * 0.001, 23.71),
      for (var i = 0; i < 300; i++) ('ΠΑΡΑΓΩΓΗ $i', 37.90 + i * 0.001, 23.72),
    ];
    final ixPartial = TripIndex(
      v: 'buckets-partial',
      s: partialStops,
      l: const {},
    );

    debugDistMCallCount = 0;
    final partialHits = stopHits(ixPartial, 'αγ', near: near, max: 6);
    expect(partialHits, hasLength(6));
    expect(partialHits.sublist(0, 2), [1, 0]);
    expect(
      debugDistMCallCount,
      lessThanOrEqualTo(120),
      reason:
          'only b0 (2) and b2 (100) should be sorted; b4 (300) must be skipped',
    );
  });

  test('stopHits preserves exact proximity, direction boost, tie-breaking, and 150m grouping', () {
    const ix = TripIndex(
      v: 'rank',
      s: [
        ('ΣΥΝΤΑΓΜΑ', 37.980, 23.735), // 0: farther, same name (>150m from 2)
        ('ΣΥΝΤΑΓΜΑ', 37.975, 23.735), // 1: exact tie with 2, lower index
        (
          'ΣΥΝΤΑΓΜΑ',
          37.975,
          23.735,
        ), // 2: exact tie with 1, higher index (within 150m of 1)
        ('ΠΛΑΤΕΙΑ ΣΥΝΤΑΓΜΑΤΟΣ', 37.975, 23.735), // 3: word-start (b2)
        ('ΑΣΥΝΤΑΓΜΑΤΙΣΤΟΙ', 37.975, 23.735), // 4: substring (b4)
      ],
      l: {
        '040': {
          'a': [0, 3],
        },
      },
      dn: ['ΠΕΙΡΑΙΑΣ'],
      ds: [
        [null, 0], // stop 0 points toward ΠΕΙΡΑΙΑΣ
        [],
        [],
        [],
        [],
      ],
    );
    const near = (37.975, 23.735);

    // Without direction: 1 and 2 are nearest (1 before 2 by original index), then 0, then b2 (3), then b4 (4).
    expect(stopHits(ix, 'συνταγμ', near: near, max: 6), [1, 2, 0, 3, 4]);
    expect(stopHits(ix, 'syntagm', near: near, max: 6), [1, 2, 0, 3, 4]);

    // With direction toward ΠΕΙΡΑΙΑΣ: stop 0 is boosted ahead of closer stops 1 and 2 in b0.
    expect(stopHits(ix, 'συνταγμ', near: near, direction: 'πειραια', max: 6), [
      0,
      1,
      2,
      3,
      4,
    ]);
  });

  testWidgets(
    'SearchField._local precomputes station distM once per station synchronously',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final stationsJson = [
        for (var i = 0; i < 40; i++)
          {
            'name': 'ΣΤΑΘΜΟΣ $i',
            'lat': 37.90 + i * 0.002,
            'lon': 23.73,
            'lines': ['Μ2'],
          },
      ];
      final client = MockClient((r) async {
        if (r.url.path.endsWith('lines.json')) {
          return http.Response('{"lines": []}', 200);
        }
        if (r.url.path.endsWith('metro.json')) {
          return http.Response.bytes(
            utf8.encode(jsonEncode({'stations': stationsJson})),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (r.url.path.endsWith('suburban.json')) {
          return http.Response('{"stations": {}, "corridors": []}', 200);
        }
        return http.Response('{"features": []}', 200);
      });
      final api = Api(client: client, cache: MemoryCache());
      const me = (
        37.94,
        23.73,
      ); // nearest to i = 20 (37.90 + 20 * 0.002 = 37.94)

      await t.pumpWidget(
        Deps(
          store: AppStore(prefs),
          live: LiveHub(api),
          api: api,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: const Scaffold(
              body: SafeArea(
                child: Column(
                  children: [Flexible(child: SearchField(ix: null, me: me))],
                ),
              ),
            ),
          ),
        ),
      );
      await t.pump();
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pump();

      debugDistMCallCount = 0;
      await t.enterText(find.byType(TextField), 'σταθμος');
      // Single pump: local search must remain synchronous with zero debounce delay.
      await t.pump();

      // Nearest station (i=20) is shown immediately.
      expect(find.textContaining('20'), findsWidgets);
      // Exactly 40 stations -> exactly 40 distM calls (O(M), not O(M log M) ~300+).
      expect(
        debugDistMCallCount,
        40,
        reason: 'SearchField._local must compute distM once per matched station before sort',
      );

      // Let the places debounce timer finish cleanly before teardown.
      await t.pump(const Duration(milliseconds: 500));
    },
  );
}
