// Nearby stops say where each stop is (an arrow and a compass point from the searched place or the user) and
// where its buses go («προς Σύνταγμα, Πειραιάς»).
import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/near_home.dart';
import 'package:athens_transit/core/nearby.dart';
import 'package:athens_transit/l10n/app_localizations_el.dart';
import 'package:athens_transit/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

const lat0 = 37.98, lon0 = 23.73;
const me = (lat0, lon0);
// About [n] m north and [e] m east of `me`.
Pt at(double n, double e) => (lat0 + n / 111195, lon0 + e / (111195 * 0.78801));

TripIndex ix(List<(String, Pt)> stops, Map<String, List<List<int>>> lines, {List<String> dn = const [], List<List<int?>> ds = const []}) => TripIndex(
      v: 't',
      s: [for (final (name, p) in stops) (name, p.$1, p.$2)],
      l: {
        for (final e in lines.entries) e.key: {for (final (i, seq) in e.value.indexed) '$i': seq},
      },
      dn: dn,
      ds: ds,
    );

void main() {
  group('bearingDeg', () {
    test('the eight main directions', () {
      expect(bearingDeg(me, at(100, 0)), closeTo(0, 0.5));
      expect(bearingDeg(me, at(0, 100)), closeTo(90, 0.5));
      expect(bearingDeg(me, at(-100, 0)), closeTo(180, 0.5));
      expect(bearingDeg(me, at(0, -100)), closeTo(270, 0.5));
      expect(bearingDeg(me, at(100, 100)), closeTo(45, 0.5));
      expect(bearingDeg(me, at(-100, -100)), closeTo(225, 0.5));
    });

    test('always in 0..360', () {
      for (final p in [at(100, -1), at(-100, 1), at(-1, -100)]) {
        final b = bearingDeg(me, p);
        expect(b, inInclusiveRange(0, 360));
      }
    });

    test('bearingOrNull: none at the stop itself', () {
      expect(bearingOrNull(me, at(5, 0), 5), isNull);
      expect(bearingOrNull(me, at(50, 0), 50), closeTo(0, 0.5));
    });
  });

  group('compassLabel', () {
    final el = AppLocalizationsEl(), en = AppLocalizationsEn();
    test('Greek: Β ΒΑ Α ΝΑ Ν ΝΔ Δ ΒΔ', () {
      expect([for (var d = 0; d < 360; d += 45) compassLabel(d.toDouble(), el)], ['Β', 'ΒΑ', 'Α', 'ΝΑ', 'Ν', 'ΝΔ', 'Δ', 'ΒΔ']);
    });
    test('English: N NE E SE S SW W NW', () {
      expect([for (var d = 0; d < 360; d += 45) compassLabel(d.toDouble(), en)], ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW']);
    });
    test('sector edges and wrap-around', () {
      expect(compassLabel(22.4, en), 'N');
      expect(compassLabel(22.5, en), 'NE');
      expect(compassLabel(337.4, en), 'NW');
      expect(compassLabel(337.5, en), 'N');
      expect(compassLabel(359.9, en), 'N');
      expect(compassLabel(360, en), 'N');
      expect(compassLabel(-45, en), 'NW');
    });
  });

  group('stopDirections', () {
    // 0 ΣΤΑΣΗ (here), 1 ΣΥΝΤΑΓΜΑ, 2 ΠΕΙΡΑΙΑΣ, 3 ΓΛΥΦΑΔΑ, 4 ΣΤΑΣΗ (another of the same name).
    final stops = [
      ('ΣΤΑΣΗ', at(0, 0)),
      ('ΣΥΝΤΑΓΜΑ', at(2000, 0)),
      ('ΠΕΙΡΑΙΑΣ', at(-2000, 0)),
      ('ΓΛΥΦΑΔΑ', at(-3000, 1000)),
      ('ΣΤΑΣΗ', at(3000, 3000)),
    ];

    test('the last stop of each variant that leaves the stop', () {
      final x = ix(stops, {
        '040': [
          [2, 0, 1],
        ],
      });
      expect(stopDirections(x, [0]), ['ΣΥΝΤΑΓΜΑ']);
    });

    test('a variant that ends at the stop leaves nobody', () {
      final x = ix(stops, {
        '040': [
          [1, 0],
          [0, 2],
        ],
      });
      expect(stopDirections(x, [0]), ['ΠΕΙΡΑΙΑΣ']);
    });

    test('a terminus of the stop\'s own name is no direction', () {
      final x = ix(stops, {
        '040': [
          [0, 1, 4],
        ],
        '550': [
          [0, 2],
        ],
      });
      expect(stopDirections(x, [0]), ['ΠΕΙΡΑΙΑΣ']);
      // Nor for the stop of the terminus's name itself.
      expect(stopDirections(x, [4]), isEmpty);
    });

    test('ranked by how many lines go there, at most max', () {
      final x = ix(stops, {
        '1': [
          [0, 3],
        ],
        '2': [
          [0, 2],
          [0, 1, 2],
        ],
        '3': [
          [0, 1],
        ],
        '4': [
          [0, 1],
        ],
      });
      // ΣΥΝΤΑΓΜΑ: lines 3, 4; ΠΕΙΡΑΙΑΣ: line 2 (two variants); ΓΛΥΦΑΔΑ: line 1.
      expect(stopDirections(x, [0]), ['ΣΥΝΤΑΓΜΑ', 'ΠΕΙΡΑΙΑΣ']);
      expect(stopDirections(x, [0], max: 3), ['ΣΥΝΤΑΓΜΑ', 'ΠΕΙΡΑΙΑΣ', 'ΓΛΥΦΑΔΑ']);
      expect(stopDirections(x, [0], max: 1), ['ΣΥΝΤΑΓΜΑ']);
    });

    test('termini of one name (accents and case aside) are one entry', () {
      final x = ix([
        ('ΣΤΑΣΗ', at(0, 0)),
        ('ΣΥΝΤΑΓΜΑ', at(2000, 0)),
        ('Σύνταγμα', at(2010, 0)),
        ('ΠΕΙΡΑΙΑΣ', at(-2000, 0)),
      ], {
        '1': [
          [0, 1],
        ],
        '2': [
          [0, 2],
        ],
        '3': [
          [0, 3],
        ],
      });
      expect(stopDirections(x, [0], max: 3), ['ΣΥΝΤΑΓΜΑ', 'ΠΕΙΡΑΙΑΣ']);
    });

    test('a group of stops: their directions together', () {
      final x = ix(stops, {
        '1': [
          [0, 1],
        ],
        '2': [
          [4, 2],
        ],
        '3': [
          [4, 2],
        ],
      });
      expect(stopDirections(x, [0, 4]), ['ΠΕΙΡΑΙΑΣ', 'ΣΥΝΤΑΓΜΑ']);
    });
  });

  group('nearbyStops', () {
    test('the way to each stop and where its buses go', () {
      final x = ix([
        ('ΒΟΡΕΙΑ', at(100, 0)),
        ('ΑΝΑΤΟΛΙΚΑ', at(0, 200)),
        ('ΣΥΝΤΑΓΜΑ', at(3000, 0)),
      ], {
        '040': [
          [0, 1, 2],
        ],
      });
      final got = nearbyStops(x, me, radiusM: 600);
      expect(got.map((s) => s.name), ['ΒΟΡΕΙΑ', 'ΑΝΑΤΟΛΙΚΑ']);
      expect(got[0].bearingDeg, closeTo(0, 1));
      expect(got[1].bearingDeg, closeTo(90, 1));
      expect(got[0].towards, ['ΣΥΝΤΑΓΜΑ']);
      expect(got[1].towards, ['ΣΥΝΤΑΓΜΑ']);
    });

    test('the backend\'s direction (trips.json `d`) wins over the variants', () {
      final x = ix([('ΒΟΡΕΙΑ', at(100, 0)), ('ΣΥΝΤΑΓΜΑ', at(3000, 0))], {
        '040': [
          [0, 1],
        ],
      }, dn: ['Πλ. Συντάγματος'], ds: [
        [0, 0],
        [],
      ]);
      expect(nearbyStops(x, me).single.towards, ['ΠΛ. ΣΥΝΤΑΓΜΑΤΟΣ']);
    });

    test('a stop at the point: no arrow', () {
      final x = ix([('ΕΔΩ', me)], {
        '040': [
          [0, 0],
        ],
      });
      expect(nearbyStops(x, me).single.bearingDeg, isNull);
    });

    test('opposite-side platforms with same name stay distinct with their own arrows and directions', () {
      final x = ix([
        ('ΑΓΟΡΑ', at(40, 0)), // north side: goes east to ΣΥΝΤΑΓΜΑ
        ('ΑΓΟΡΑ', at(-40, 0)), // south side (80 m apart): goes west to ΠΕΙΡΑΙΑΣ
        ('ΣΥΝΤΑΓΜΑ', at(0, 3000)),
        ('ΠΕΙΡΑΙΑΣ', at(0, -3000)),
      ], {
        '040': [
          [0, 2],
          [1, 3],
        ],
      });
      final got = nearbyStops(x, me, radiusM: 600);
      expect(got, hasLength(2));
      expect(got[0].towards, ['ΣΥΝΤΑΓΜΑ']);
      expect(got[0].bearingDeg, closeTo(0, 1));
      expect(got[1].towards, ['ΠΕΙΡΑΙΑΣ']);
      expect(got[1].bearingDeg, closeTo(180, 1));
    });

    test('same-side bays within 150 m sharing a direction still merge', () {
      final x = ix([
        ('ΑΓΟΡΑ', at(40, 0)),
        ('ΑΓΟΡΑ', at(40, 35)), // 35 m along the same side, same destination
        ('ΣΥΝΤΑΓΜΑ', at(0, 3000)),
      ], {
        '040': [
          [0, 2],
        ],
        '550': [
          [1, 2],
        ],
      });
      final got = nearbyStops(x, me, radiusM: 600);
      expect(got, hasLength(1));
      expect(got.single.lines, ['040', '550']);
      expect(got.single.stopIndexes, unorderedEquals([0, 1]));
    });
  });

  group('nearPlaces', () {
    test('a bus stop keeps the way and the direction; a station gets the way', () {
      final x = ix([('ΒΟΡΕΙΑ', at(100, 0)), ('ΣΥΝΤΑΓΜΑ', at(3000, 0))], {
        '040': [
          [0, 1],
        ],
      });
      final st = at(0, -300);
      final got = nearPlaces(x, [Station(name: 'ΜΕΤΡΟ', lat: st.$1, lon: st.$2, lines: const ['M1'])], me);
      expect(got.map((p) => p.name), ['ΒΟΡΕΙΑ', 'ΜΕΤΡΟ']);
      expect(got[0].bearingDeg, closeTo(0, 1));
      expect(got[0].towards, ['ΣΥΝΤΑΓΜΑ']);
      expect(got[1].bearingDeg, closeTo(270, 1));
      expect(got[1].towards, isEmpty);
    });

    test('a place: bus stops, metro, tram and suburban stations, nearest first, each with its way', () {
      final x = ix([('ΒΟΡΕΙΑ', at(100, 0)), ('ΣΥΝΤΑΓΜΑ', at(3000, 0))], {
        '040': [
          [0, 1],
        ],
      });
      final m = at(0, 300), tr = at(-400, 0), r = at(0, -700);
      final got = nearbyForPlace(x, [
        Station(name: 'ΕΥΑΓΓΕΛΙΣΜΟΣ', lat: m.$1, lon: m.$2, lines: const ['M3']),
        Station(name: 'ΣΥΝΤΑΓΜΑ ΤΡΑΜ', lat: tr.$1, lon: tr.$2, lines: const ['T6']),
        Station(name: 'ΡΟΥΦ', lat: r.$1, lon: r.$2, lines: const ['PIRAIR'], railId: 'r1'),
      ], me);
      expect(got.map((p) => p.name), ['ΒΟΡΕΙΑ', 'ΕΥΑΓΓΕΛΙΣΜΟΣ', 'ΣΥΝΤΑΓΜΑ ΤΡΑΜ', 'ΡΟΥΦ']);
      expect(got.map((p) => p.kind), [NearKind.bus, NearKind.metro, NearKind.tram, NearKind.rail]);
      expect([for (final p in got) p.bearingDeg!.round()], [0, 90, 180, 270]);
      expect(got[0].towards, ['ΣΥΝΤΑΓΜΑ']);
      expect(got[3].railId, 'r1');
      expect(got.skip(1).every((p) => p.towards.isEmpty), isTrue);
    });

    test('a place: many bus stops close by do not hide the stations further off', () {
      final x = ix([for (var i = 0; i < 10; i++) ('S$i', at(20.0 + i * 15, 0))], {
        '040': [
          [for (var i = 0; i < 10; i++) i],
        ],
      });
      final m = at(0, 350), r = at(0, -650), tr = at(-850, 0);
      final got = nearbyForPlace(x, [
        Station(name: 'ΜΕΤΡΟ', lat: m.$1, lon: m.$2, lines: const ['M2', 'M3']),
        Station(name: 'ΠΡΟΑΣΤΙΑΚΟΣ', lat: r.$1, lon: r.$2, lines: const ['PIRAIR'], railId: 'r1'),
        Station(name: 'ΤΡΑΜ', lat: tr.$1, lon: tr.$2, lines: const ['T6']),
      ], me);
      expect(got, hasLength(8));
      expect(got.map((p) => p.name), ['S0', 'S1', 'S2', 'S3', 'S4', 'ΜΕΤΡΟ', 'ΠΡΟΑΣΤΙΑΚΟΣ', 'ΤΡΑΜ']);
      for (var i = 1; i < got.length; i++) {
        expect(got[i].distM, greaterThanOrEqualTo(got[i - 1].distM));
      }
    });

    test('a place: bus stops within 600 m, stations within 900 m; no trip index, the stations alone', () {
      final x = ix([('ΚΟΝΤΑ', at(500, 0)), ('ΜΑΚΡΙΑ', at(700, 0))], {
        '040': [
          [0, 1],
        ],
      });
      final a = at(0, 880), b = at(0, -950);
      final st = [
        Station(name: 'ΜΕΣΑ', lat: a.$1, lon: a.$2, lines: const ['M1']),
        Station(name: 'ΕΞΩ', lat: b.$1, lon: b.$2, lines: const ['M1']),
      ];
      expect(nearbyForPlace(x, st, me).map((p) => p.name), ['ΚΟΝΤΑ', 'ΜΕΣΑ']);
      expect(nearbyForPlace(null, st, me).map((p) => p.name), ['ΜΕΣΑ']);
      expect(nearbyForPlace(null, const [], me), isEmpty);
    });

    test('defaults: no way and no direction', () {
      const p = NearPlace(kind: NearKind.bus, name: 'Α', lat: lat0, lon: lon0, distM: 50, lines: ['040']);
      expect(p.bearingDeg, isNull);
      expect(p.towards, isEmpty);
    });
  });
}
