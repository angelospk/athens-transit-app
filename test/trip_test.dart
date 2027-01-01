import 'dart:math';

import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/trip.dart';
import 'package:flutter_test/flutter_test.dart';

// Port of the web planner's tests (athens-transit-map, tests/trip.test.ts).

// ~111 m per 0.001° of latitude: stops on a north-south street, 0.001° apart.
Pt at(int k) => (38 + k * 0.001, 23.7);

TripIndex tripIndex(
  Map<String, Map<String, List<int>>> lines, [
  List<String>? names,
]) {
  var n = 0;
  for (final vs in lines.values) {
    for (final seq in vs.values) {
      for (final k in seq) {
        if (k + 1 > n) n = k + 1;
      }
    }
  }
  return TripIndex(
    v: 't',
    s: [
      for (var k = 0; k < n; k++)
        (
          names != null && k < names.length ? names[k] : 'S$k',
          at(k).$1,
          at(k).$2,
        ),
    ],
    l: lines,
  );
}

void main() {
  group('findTrips', () {
    final ix = tripIndex({
      'A': {
        'up': [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10],
        'down': [10, 9, 8, 7, 6, 5, 4, 3, 2, 1, 0],
      },
      'B': {
        'up': [0, 1, 2, 3, 4, 5],
      }, // never near stop 10
      'C': {
        'x': [20, 21, 22, 10, 9],
      }, // reaches stop 10 from elsewhere
    });

    test('finds the variants that pass near the origin and then near the destination', () {
      final r = findTrips(ix, [at(0)], [at(10)], 300);
      expect(r.map((t) => t.line), ['A']);
      expect(r[0].variants.map((v) => v.id), ['up']);
      expect((r[0].variants[0].from, r[0].variants[0].to), (0, 10));
    });

    test('boards at the nearest stop, not the first one in reach, and alights at the nearest one', () {
      final t = findTrips(ix, [at(2)], [at(8)], 300).single;
      expect(t.variants[0].id, 'up');
      expect((t.variants[0].from, t.variants[0].to), (2, 8));
      expect(t.variants[0].walk, 0);
      expect(t.variants[0].stops, 6);
    });

    test('finds nothing when the ends are too close to need a bus', () {
      expect(findTrips(ix, [at(0)], [at(1)], 300), isEmpty);
    });

    test(
      "uses a line's repeated stop at the occurrence that gives a trip (loops)",
      () {
        // Starts and passes 0 again.
        final loop = tripIndex({
          'L': {
            'v': [0, 1, 2, 3, 4, 5, 6, 0, 7, 8, 9, 10],
          },
        });
        final t = findTrips(loop, [at(0)], [at(10)], 50).single;
        // The later boarding: fewer stops.
        expect(
          (t.variants[0].i, t.variants[0].j, t.variants[0].stops),
          (7, 11, 4),
        );
      },
    );

    test('ranks lines by estimated time (walking and riding), then stops, then id, deterministically', () {
      final two = tripIndex({
        'Z': {
          'v': [0, 5, 10],
        },
        'Y': {
          'v': [0, 10],
        },
        'X': {
          'v': [1, 10],
        },
      });
      expect(findTrips(two, [at(0)], [at(10)], 300).map((t) => t.line), [
        'Y',
        'Z',
        'X',
      ]);
    });

    test('estimates minutes: walking at 4.5 km/h on streets a third longer than the straight line, riding at 15 km/h', () {
      final t = findTrips(ix, [at(0)], [at(10)], 300).single;
      expect(t.min, closeTo(1110 / 250, 0.5)); // 1.1 km on the bus, no walking
      // 88 m west of stop 0.
      final w = findTrips(ix, [(38.0, 23.701)], [at(10)], 300).single;
      expect(w.min - t.min, closeTo(88 * 1.3 / 75, 0.5));
    });

    test('prefers a longer walk that saves a long ride', () {
      // V reaches stop 10 from stop 0 the long way round; W boards 220 m away and goes straight there.
      final long = tripIndex({
        'V': {
          'v': [0, 30, 31, 32, 33, 10],
        },
        'W': {
          'v': [2, 10],
        },
      });
      long.s[30] = ('F1', 38.02, 23.75);
      long.s[31] = ('F2', 38.04, 23.75);
      long.s[32] = ('F3', 38.04, 23.70);
      long.s[33] = ('F4', 38.02, 23.70);
      expect(findTrips(long, [at(0)], [at(10)], 300).map((t) => t.line), [
        'W',
        'V',
      ]);
    });

    test('leaves out lines missing from the current line list', () {
      expect(findTrips(ix, [at(0)], [at(10)], 300, {'B'}), isEmpty);
    });

    test('returns empty for empty endpoints or negative radius', () {
      expect(findTrips(ix, const [], [at(10)], 300), isEmpty);
      expect(findTrips(ix, [at(0)], const [], 300), isEmpty);
      expect(findTrips(ix, [at(0)], [at(10)], -1), isEmpty);
      expect(findTrips(ix, [at(0)], [at(10)], double.nan), isEmpty);
    });

    test('matches brute-force reference across multi-point places, loops, custom radii, and known filters', () {
      // Grid of stops with loops, opposite directions, ties, and multi-point places.
      final rng = Random(7);
      final stops = <(String, double, double)>[
        for (var k = 0; k < 40; k++)
          (
            'S$k',
            37.95 + (k ~/ 8) * 0.004 + rng.nextDouble() * 0.0005,
            23.70 + (k % 8) * 0.004 + rng.nextDouble() * 0.0005,
          ),
      ];
      final complex = TripIndex(
        v: 'eq',
        s: stops,
        l: {
          '10': {
            'fwd': [0, 1, 2, 3, 4, 12, 20, 28, 36, 37, 38, 39],
            'rev': [39, 38, 37, 36, 28, 20, 12, 4, 3, 2, 1, 0],
          },
          '2': {
            'loop': [0, 8, 16, 17, 9, 1, 0, 1, 9, 17, 25, 33, 34, 35, 39],
            'short': [1, 10, 19, 28, 38],
          },
          'A1': {
            'tie1': [0, 1, 39],
            'tie2': [0, 1, 39],
          },
          'A2': {
            'same': [0, 1, 39],
          },
          'OUT': {
            'onlyTo': [35, 36, 37, 38, 39],
            'onlyFrom': [0, 1, 2, 3],
          },
        },
      );

      final queries =
          <({List<Pt> from, List<Pt> to, double r, Set<String>? known})>[
            (
              from: [
                (stops[0].$2, stops[0].$3),
                (stops[8].$2 + 0.0003, stops[8].$3),
              ],
              to: [
                (stops[39].$2, stops[39].$3),
                (stops[38].$2 - 0.0002, stops[38].$3),
              ],
              r: 500,
              known: null,
            ),
            (
              from: [(stops[0].$2, stops[0].$3), (stops[1].$2, stops[1].$3)],
              to: [(stops[39].$2, stops[39].$3)],
              r: 50,
              known: null,
            ),
            (
              from: [(stops[0].$2, stops[0].$3)],
              to: [(stops[39].$2, stops[39].$3)],
              r: 0,
              known: null,
            ),
            (
              from: [(stops[2].$2, stops[2].$3)],
              to: [(stops[36].$2, stops[36].$3)],
              r: 1500,
              known: {'2', '10', 'A1'},
            ),
            (
              from: [(stops[39].$2, stops[39].$3)],
              to: [(stops[0].$2, stops[0].$3)],
              r: 600,
              known: {'10', '2'},
            ),
            // Large radius whose grid cell span exceeds complex.s.length (exercises linear fallback).
            (
              from: [(stops[0].$2, stops[0].$3)],
              to: [(stops[39].$2, stops[39].$3)],
              r: 50000,
              known: null,
            ),
            // Known set excludes all matching lines.
            (
              from: [(stops[0].$2, stops[0].$3)],
              to: [(stops[39].$2, stops[39].$3)],
              r: 500,
              known: {'OUT'},
            ),
          ];

      for (final q in queries) {
        final actual = findTrips(complex, q.from, q.to, q.r, q.known);
        final expected = _bruteForceFindTrips(
          complex,
          q.from,
          q.to,
          q.r,
          q.known,
        );
        _expectTripsEqual(actual, expected);
      }
    });

    test('skips cumulative distances for opposite-direction variants', () {
      // Long 50-stop variant that visits `to` (stop 0) before `from` (stop 49).
      final revOnly = tripIndex({
        'R': {
          'down': [for (var k = 0; k < 50; k++) k],
        },
      });
      // Prime spatial grid and stop-to-variant caches on a separate query.
      findTrips(revOnly, [(39.0, 24.0)], [(39.1, 24.1)], 100);
      debugDistMCallCount = 0;
      final res = findTrips(revOnly, [at(49)], [at(0)], 50);
      expect(res, isEmpty);
      // If _cumulative ran on the 50-stop variant, it would add 49 distM calls.
      expect(debugDistMCallCount, lessThan(20));
    });

    test('prefilters an Athens-scale index without scanning all stops', () {
      final rng = Random(42);
      const numStops = 7500;
      const numLines = 300;
      const stopsPerVariant = 25;
      final stops = <(String, double, double)>[
        for (var k = 0; k < numStops; k++)
          (
            'S$k',
            37.88 + rng.nextDouble() * 0.22,
            23.62 + rng.nextDouble() * 0.24,
          ),
      ];
      final lines = <String, Map<String, List<int>>>{};
      for (var l = 0; l < numLines; l++) {
        final start = (l * stopsPerVariant) % numStops;
        final up = <int>[
          for (var s = 0; s < stopsPerVariant; s++) (start + s) % numStops,
        ];
        lines['L$l'] = {'up': up, 'down': up.reversed.toList()};
      }
      final big = TripIndex(v: 'scale', s: stops, l: lines);
      final from = [(stops[0].$2, stops[0].$3)];
      final to = [(stops[24].$2, stops[24].$3)];

      // Warm caches, then measure work on a warm query.
      final first = findTrips(big, from, to);
      debugDistMCallCount = 0;
      final warm = findTrips(big, from, to);
      final warmCalls = debugDistMCallCount;

      expect(warmCalls, lessThan(500));
      _expectTripsEqual(first, warm);
      _expectTripsEqual(warm, _bruteForceFindTrips(big, from, to));
    });
  });

  group('places and searchPlaces', () {
    // Two ΕΚΚΛΗΣΙΑ stops 5 km apart; three ΑΜΠΕΛΟΚΗΠΟΙ stops each 500 m apart (a chain).
    final ix = TripIndex(
      v: 't',
      s: [
        ('ΕΚΚΛΗΣΙΑ', 38.0, 23.7),
        ('ΕΚΚΛΗΣΙΑ', 38.045, 23.7),
        ('ΑΜΠΕΛΟΚΗΠΟΙ', 37.98, 23.76),
        ('ΑΜΠΕΛΟΚΗΠΟΙ', 37.9845, 23.76),
        ('ΑΜΠΕΛΟΚΗΠΟΙ', 37.989, 23.76),
        ('ΣΤ. ΑΜΠΕΛΟΚΗΠΟΙ', 37.987, 23.757),
        ('ΔΙΑΣΤΑΥΡΩΣΗ', 38.0, 23.8),
        ('ΠΛ. ΑΓ. ΓΕΩΡΓΙΟΥ', 38.0, 23.9),
      ],
      l: {
        '040': {
          'a': [0, 2, 3],
        },
        '550': {
          'a': [1, 4, 5],
        },
        'Α1': {
          'a': [6, 7],
        },
      },
    );
    final ps = places(ix);

    test('keeps same-name stops far apart as separate places, with their lines as a hint', () {
      final e = ps.where((p) => p.label == 'ΕΚΚΛΗΣΙΑ');
      expect(e.map((p) => p.lines), [
        ['040'],
        ['550'],
      ]);
    });

    test("does not chain clusters: a stop is grouped only near the cluster's first stop", () {
      final a = ps.where((p) => p.label == 'ΑΜΠΕΛΟΚΗΠΟΙ');
      expect(a.map((p) => p.pts.length), [2, 1]);
    });

    test('gives the same places for any stop order', () {
      final rev = TripIndex(
        v: 't',
        s: ix.s.reversed.toList(),
        l: {
          'x': {
            'a': [for (var k = 0; k < ix.s.length; k++) ix.s.length - 1 - k],
          },
        },
      );
      String shape(List<Place> list) => ([
        for (final p in list) '${p.label} ${p.pts.length}',
      ]..sort()).join('|');
      expect(shape(places(rev)), shape(ps));
    });

    test('sorts a place lines as numbers, not as text', () {
      final one = TripIndex(
        v: 't',
        s: [('S', 38.0, 23.7)],
        l: {
          '10': {
            'a': [0],
          },
          '2': {
            'a': [0],
          },
          'A2': {
            'a': [0],
          },
          'A1': {
            'a': [0],
          },
          '040': {
            'a': [0],
          },
        },
      );
      expect(places(one).single.lines, ['2', '10', '040', 'A1', 'A2']);
    });

    test('matches at word starts, ignoring case, accents and final sigma', () {
      List<String> labels(String q) => [
        for (final p in searchPlaces(ps, q)) p.label,
      ];
      expect(labels('Αμπελόκηποι')[0], 'ΑΜΠΕΛΟΚΗΠΟΙ');
      expect(labels('αμπελ'), contains('ΣΤ. ΑΜΠΕΛΟΚΗΠΟΙ'));
      expect(labels('ταυρ'), isEmpty); // not ΔΙΑΣΤΑΥΡΩΣΗ
      expect(labels('γεωργιου'), ['ΠΛ. ΑΓ. ΓΕΩΡΓΙΟΥ']);
      expect(labels('αγ. γεωρ'), ['ΠΛ. ΑΓ. ΓΕΩΡΓΙΟΥ']);
      expect(labels('εκκλησιας'), isEmpty);
      expect(labels('  '), isEmpty);
    });
  });

  group('termini', () {
    final names = ['ΑΡΧΗ', 'ΜΕΣΗ', 'ΤΕΡΜΑ', 'ΑΛΛΟ', 'ΑΛΛΟΥ'];
    final ix = tripIndex({
      // Two variants end at ΤΕΡΜΑ.
      'A': {
        'up': [0, 1, 2],
        'up2': [0, 1, 2],
        'other': [0, 1, 3],
      },
      'L': {
        'loop': [0, 1, 0],
      },
      'Z': {'gone': <int>[]},
    }, names);

    test('is where each direction ends, once', () {
      expect(termini(ix, 'A', ['up', 'up2', 'other']), ['ΤΕΡΜΑ', 'ΑΛΛΟ']);
    });

    test('is the first stop again for a loop', () {
      expect(termini(ix, 'L', ['loop']), ['ΑΡΧΗ']);
    });

    test('leaves out a variant or line the index does not know', () {
      expect(termini(ix, 'A', ['nope', 'up']), ['ΤΕΡΜΑ']);
      expect(termini(ix, 'Z', ['gone']), isEmpty);
      expect(termini(ix, 'Q', ['up']), isEmpty);
    });
  });

  group('findTransfers', () {
    // A goes north from stop 0 to stop 5; B starts 44 m east of stop 5 and goes east to stop 10.
    final ix = TripIndex(
      v: 't',
      s: [
        for (var k = 0; k < 6; k++) ('N$k', 38 + k * 0.001, 23.7),
        ('E0', 38.005, 23.7005),
        ('E1', 38.005, 23.702),
        ('E2', 38.005, 23.704),
        ('E3', 38.005, 23.706),
        ('E4', 38.005, 23.708),
      ],
      l: {
        'A': {
          'up': [0, 1, 2, 3, 4, 5],
        },
        'B': {
          'e': [6, 7, 8, 9, 10],
        },
        'C': {
          'e': [0, 1],
        },
      },
    );
    const end = (38.005, 23.708);

    test('changes once, walking to a nearby stop of the second line', () {
      final r = findTransfers(ix, [at(0)], [end], 300).first;
      expect(r.legs.map((l) => l.line), ['A', 'B']);
      expect((r.legs[0].id, r.legs[0].from, r.legs[0].to), ('up', 0, 5));
      expect((r.legs[1].id, r.legs[1].from, r.legs[1].to), ('e', 6, 10));
      expect(r.xfer, greaterThan(30));
      expect(r.xfer, lessThan(60));
      expect(r.min, greaterThan(5)); // a change costs a wait
    });

    test('finds no change when the second line is out of walking reach, or the trip needs none', () {
      final far = TripIndex(
        v: 't',
        s: [
          for (var k = 0; k < ix.s.length; k++)
            k >= 6
                ? (ix.s[k].$1, ix.s[k].$2 - 0.004, ix.s[k].$3 + 0.003)
                : ix.s[k],
        ],
        l: ix.l,
      );
      expect(findTransfers(far, [at(0)], [(38.001, 23.711)], 300), isEmpty);
      expect(
        findTransfers(
          ix,
          [at(0)],
          [at(5)],
          300,
        ).every((r) => r.legs[0].line != r.legs[1].line),
        isTrue,
      );
    });

    test('leaves out lines missing from the current line list', () {
      expect(findTransfers(ix, [at(0)], [end], 300, {'A'}), isEmpty);
    });
  });

  group('metro places', () {
    final data = <MetroStation>[
      (name: 'ΣΥΝΤΑΓΜΑ', lat: 37.975, lon: 23.735, lines: ['M2', 'M3']),
      (name: 'ΑΚΡΟΠΟΛΗ', lat: 37.969, lon: 23.729, lines: ['M2']),
      (name: 'ΖΑΠΠΕΙΟ', lat: 37.970, lon: 23.738, lines: ['T6']),
    ];

    test('are stations to start or end at, with their lines', () {
      final ps = metroPlaces(data);
      expect(ps.map((p) => p.label), ['ΣΥΝΤΑΓΜΑ', 'ΑΚΡΟΠΟΛΗ', 'ΖΑΠΠΕΙΟ']);
      expect(ps[0].kind, PlaceKind.metro);
      expect(ps[0].lines, ['M2', 'M3']);
      expect(ps[0].pts, [(37.975, 23.735)]);
    });

    test('come before a bus stop place of the same name', () {
      final bus = Place(
        label: 'ΣΥΝΤΑΓΜΑ',
        pts: [(37.976, 23.734)],
        lines: ['1', '2', '3', '4'],
        kind: PlaceKind.stop,
      );
      final r = searchPlaces([bus, ...metroPlaces(data)], 'συνταγμα');
      expect(r.first.kind, PlaceKind.metro);
    });

    test('finds a metro or tram line that joins stations near both ends', () {
      final r = metroDirect(
        data,
        [(37.9752, 23.7352)],
        [(37.9692, 23.7292)],
        300,
      );
      expect(r?.line, 'M2');
      expect(r?.from, 'ΣΥΝΤΑΓΜΑ');
      expect(r?.to, 'ΑΚΡΟΠΟΛΗ');
      // ΖΑΠΠΕΙΟ: T6 only, no shared line.
      expect(
        metroDirect(data, [(37.975, 23.735)], [(37.970, 23.738)], 300),
        isNull,
      );
      // No station near the start.
      expect(
        metroDirect(data, [(37.99, 23.70)], [(37.969, 23.729)], 300),
        isNull,
      );
    });
  });

  test('centre of a set of points', () {
    final c = centre([(38.0, 23.7), (38.002, 23.702)]);
    expect(c.$1, closeTo(38.001, 1e-9));
    expect(c.$2, closeTo(23.701, 1e-9));
  });

  group('bus and metro', () {
    // Bus A on stops 0..10 (38.000-38.010, 23.7); metro M1 from R (by stop 10) to S, ~6 km away.
    final ix = tripIndex({
      'A': {
        'up': [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10],
        'down': [10, 9, 8, 7, 6, 5, 4, 3, 2, 1, 0],
      },
    });
    final stations = <MetroStation>[
      (name: 'R', lat: 38.0101, lon: 23.7, lines: ['M1']),
      (name: 'S', lat: 38.05, lon: 23.75, lines: ['M1']),
      (name: 'X', lat: 38.06, lon: 23.80, lines: ['M2']),
    ];
    final s = (38.0502, 23.7502);

    test('a bus to a metro station, then the metro to near the end', () {
      final c = busMetro(ix, stations, [at(0)], [s])!;
      expect(c.busFirst, isTrue);
      expect(c.bus.line, 'A');
      expect((c.station, c.metroLine, c.metroTo), ('R', 'M1', 'S'));
      expect(c.min, greaterThan(c.bus.min));
    });

    test('the metro first, then a bus', () {
      final c = busMetro(ix, stations, [s], [at(0)])!;
      expect(c.busFirst, isFalse);
      expect(c.bus.line, 'A');
      expect((c.station, c.metroLine, c.metroTo), ('S', 'M1', 'R'));
    });

    test('a reachable station behind three closer ones that lead nowhere', () {
      final more = <MetroStation>[
        ...stations,
        // M3 next to the end, its other station far from any bus: no trip there.
        (name: 'P', lat: 38.0503, lon: 23.7501, lines: ['M3']),
        (name: 'Q', lat: 38.0504, lon: 23.7502, lines: ['M3']),
        (name: 'U', lat: 38.0505, lon: 23.7503, lines: ['M3']),
        (name: 'Far', lat: 38.3, lon: 24.0, lines: ['M3']),
      ];
      final c = busMetro(
        ix,
        more,
        [at(0)],
        [(38.0504, 23.7502)],
      )!; // P, Q, U nearer than S
      expect((c.station, c.metroTo), ('R', 'S'));
    });

    test('the same place at both ends: nothing', () {
      expect(busMetro(ix, stations, [s], [s]), isNull);
    });

    test('no metro near either end: nothing', () {
      expect(busMetro(ix, stations, [at(0)], [(38.2, 23.9)]), isNull);
    });
  });
}

final _testChunksRe = RegExp(r'\d+|\D+');
int _testByLine(String a, String b) {
  final x = [for (final m in _testChunksRe.allMatches(a)) m.group(0)!];
  final y = [for (final m in _testChunksRe.allMatches(b)) m.group(0)!];
  for (var i = 0; i < x.length && i < y.length; i++) {
    final np = int.tryParse(x[i]), nq = int.tryParse(y[i]);
    final c = np != null && nq != null
        ? np.compareTo(nq)
        : x[i].compareTo(y[i]);
    if (c != 0) return c;
  }
  if (x.length != y.length) return x.length.compareTo(y.length);
  return a.compareTo(b);
}

List<TripLine> _bruteForceFindTrips(
  TripIndex ix,
  List<Pt> from,
  List<Pt> to, [
  double radius = walkM,
  Set<String>? known,
]) {
  if (from.isEmpty || to.isEmpty || !(radius >= 0)) return [];
  double nearest(Pt p, List<Pt> pts) => pts.map((q) => distM(p, q)).reduce(min);
  for (final p in from) {
    if (nearest(p, to) < radius) return [];
  }
  Pt pt(int k) => (ix.s[k].$2, ix.s[k].$3);
  final out = <TripLine>[];
  for (final e in ix.l.entries) {
    if (known != null && !known.contains(e.key)) continue;
    final variants = <TripVariant>[];
    for (final v in e.value.entries) {
      final seq = v.value;
      final cum = <double>[0];
      for (var k = 1; k < seq.length; k++) {
        cum.add(cum[k - 1] + distM(pt(seq[k - 1]), pt(seq[k])));
      }
      TripVariant? best;
      for (var i = 0; i < seq.length; i++) {
        final a = nearest(pt(seq[i]), from);
        if (a > radius) continue;
        for (var j = i + 1; j < seq.length; j++) {
          final b = nearest(pt(seq[j]), to);
          if (b > radius) continue;
          final ride = cum[j] - cum[i];
          final mn = (a + b) * 1.3 / 75 + ride / 250;
          if (best == null ||
              mn < best.min ||
              (mn == best.min && j - i < best.stops)) {
            best = TripVariant(
              id: v.key,
              i: i,
              j: j,
              from: seq[i],
              to: seq[j],
              walk: a + b,
              stops: j - i,
              ride: ride,
              min: mn,
            );
          }
        }
      }
      if (best != null) variants.add(best);
    }
    if (variants.isEmpty) continue;
    variants.sort((a, b) {
      final c = a.min.compareTo(b.min);
      if (c != 0) return c;
      final s = a.stops.compareTo(b.stops);
      return s != 0 ? s : a.id.compareTo(b.id);
    });
    out.add(
      TripLine(
        line: e.key,
        walk: variants[0].walk,
        stops: variants[0].stops,
        min: variants[0].min,
        variants: variants,
      ),
    );
  }
  return out..sort((a, b) {
    final c = a.min.compareTo(b.min);
    if (c != 0) return c;
    final s = a.stops.compareTo(b.stops);
    return s != 0 ? s : _testByLine(a.line, b.line);
  });
}

void _expectTripsEqual(List<TripLine> actual, List<TripLine> expected) {
  expect(actual.length, expected.length);
  for (var i = 0; i < actual.length; i++) {
    final a = actual[i], b = expected[i];
    expect(a.line, b.line);
    expect(a.walk, b.walk);
    expect(a.stops, b.stops);
    expect(a.min, b.min);
    expect(a.variants.length, b.variants.length);
    for (var j = 0; j < a.variants.length; j++) {
      final va = a.variants[j], vb = b.variants[j];
      expect(va.id, vb.id);
      expect(va.i, vb.i);
      expect(va.j, vb.j);
      expect(va.from, vb.from);
      expect(va.to, vb.to);
      expect(va.walk, vb.walk);
      expect(va.stops, vb.stops);
      expect(va.ride, vb.ride);
      expect(va.min, vb.min);
    }
  }
}
