// One platform, not its same-name neighbours: along_m positions a bus on its pass, and an explicit
// stop id keeps a stop card, its lines and its direction on the platform the user picked.
import 'dart:convert';

import 'package:athens_transit/background/service.dart';
import 'package:athens_transit/core/eta.dart';
import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/nearby.dart';
import 'package:flutter_test/flutter_test.dart';

// An out-and-back route, 400 m out, 10 m back, 400 m home. A fix on the return pass is 8 m from the
// return leg and only 2 m from the outbound leg: projection alone would put the bus on the wrong pass.
const lat0 = 38.0, lon0 = 23.70, mSouth = 10.0;
final mPerLon = distM((lat0, lon0), (lat0, lon0 + 0.01)) / 0.01;
final mPerLat = distM((lat0, lon0), (lat0 + 0.01, lon0)) / 0.01;
double lonAt(double m) => lon0 + m / mPerLon;
Pt atM(double m) => (lat0 + m / mPerLat, lon0);
final latReturn = lat0 - mSouth / mPerLat;

final shape = <Pt>[
  (lat0, lonAt(0)),
  (lat0, lonAt(400)),
  (latReturn, lonAt(400)),
  (latReturn, lonAt(0)),
];

final line = LineStatic(id: 'L', variants: {
  'v': Variant(headsign: 'ΔΟΚΙΜΗ', direction: 0, shape: shape, stops: const ['p1', 'pMid', 'pTurn', 'p2', 'pEnd']),
}, stops: {
  'p1': StopInfo(name: 'ΔΟΚΙΜΗ', lat: lat0, lon: lonAt(5)),
  'pMid': StopInfo(name: 'ΜΕΣΗ', lat: lat0, lon: lonAt(300)),
  'pTurn': StopInfo(name: 'ΣΤΡΟΦΗ', lat: lat0, lon: lonAt(390)),
  'p2': StopInfo(name: 'ΔΟΚΙΜΗ', lat: latReturn, lon: lonAt(100)),
  'pEnd': StopInfo(name: 'ΤΕΛΟΣ', lat: latReturn, lon: lonAt(20)),
});

// A fix 8 m toward the outbound leg from the return pass at [x] metres from the start.
Pt returnFix(double x) => (latReturn + 8.0 / mPerLat, lonAt(x));

void main() {
  group('along_m on an out-and-back shape', () {
    test('stop offsets follow the ordered passes', () {
      final offs = line.offsetsFor('v');
      expect(offs, hasLength(5));
      expect(offs[0], closeTo(5, 2));
      expect(offs[1], closeTo(300, 2));
      expect(offs[2], closeTo(390, 2));
      expect(offs[3], closeTo(710, 2)); // return pass at x = 100
      expect(offs[4], closeTo(790, 2)); // return pass at x = 20
    });

    test('a bus past the return platform is not at it, despite a fix nearer the outbound pass', () {
      const now = 10000;
      final past = Vehicle(
        id: 'past', lat: returnFix(40).$1, lon: returnFix(40).$2,
        positionAt: now, variant: 'v', alongM: 770, // return pass at x = 40: 60 m past p2
      );
      expect(vehicleAlongM(line, past), closeTo(770, 2));
      expect(pastByPosition(line, past, 3), isTrue);
      expect(etaSeconds(line, past, 3, now), isNull);
      final arrivals = arrivalsAt('p2', {'L': line}, {
        'L': LineLive(line: 'L', updatedAt: now, nextUpdateAt: now + 30, vehicles: [past]),
      }, now);
      expect(arrivals, isEmpty);
    });

    test('a bus before the return platform keeps its along_m ETA', () {
      const now = 10000;
      final before = Vehicle(
        id: 'before', lat: returnFix(160).$1, lon: returnFix(160).$2,
        positionAt: now, variant: 'v', alongM: 650, // return pass at x = 160: 60 m before p2
      );
      expect(vehicleAlongM(line, before), closeTo(650, 2));
      expect(pastByPosition(line, before, 3), isFalse);
      // 60 m at the fallback 4.2 m/s is about 14 s, not the ~130 s of a projection onto the outbound pass.
      expect(etaSeconds(line, before, 3, now), closeTo(14, 3));
      final arrivals = arrivalsAt('p2', {'L': line}, {
        'L': LineLive(line: 'L', updatedAt: now, nextUpdateAt: now + 30, vehicles: [before]),
      }, now);
      expect(arrivals.map((a) => a.vehicleId), ['before']);
    });

    test('invalid along_m falls back to the projecting fix', () {
      const now = 10000;
      final beyondEnd = Vehicle(
        id: 'beyond', lat: lat0, lon: lonAt(200),
        positionAt: now, variant: 'v', alongM: 5000,
      );
      expect(vehicleAlongM(line, beyondEnd), closeTo(200, 2));

      final farFromFix = Vehicle(
        id: 'far', lat: lat0, lon: lonAt(350),
        positionAt: now, variant: 'v', alongM: 770, // its return point is > 200 m from this fix
      );
      expect(vehicleAlongM(line, farFromFix), closeTo(350, 2));
    });
  });

  group('explicit stop ids', () {
    const platStops = [
      ('ΠΛΑΤΕΙΑ', 38.0000, 23.7000),
      ('ΠΛΑΤΕΙΑ', 38.0001, 23.7000),
      ('ΠΛΑΤΕΙΑ', 38.0002, 23.7000),
    ];
    const platIx = TripIndex(
      v: 'platform',
      s: platStops,
      ids: ['A', 'B', 'C'],
      l: {
        '1': {'v': [0]},
        '2': {'v': [1]},
        '3': {'v': [2]},
      },
      dn: ['ΑΡΧΗ', 'ΜΕΣΗ', 'ΤΕΛΟΣ'],
      ds: [
        [null, 0],
        [null, 1],
        [null, 2],
      ],
    );

    test('lookups pin one platform and reject an unknown id', () {
      final (_, latB, lonB) = platStops[1];
      expect(stopIndexAt(platIx, 'ΠΛΑΤΕΙΑ', latB, lonB, stopId: 'A'), 0);
      expect(stopIndexAt(platIx, 'ΠΛΑΤΕΙΑ', latB, lonB, stopId: 'absent'), isNull);
      expect(linesAt(platIx, 'ΠΛΑΤΕΙΑ', latB, lonB, stopId: 'A'), ['1']);
      expect(linesAt(platIx, 'ΠΛΑΤΕΙΑ', latB, lonB, stopId: 'absent'), isEmpty);
      expect(stopIdAt(platIx, 'ΠΛΑΤΕΙΑ', latB, lonB, stopId: 'A'), 'A');
      expect(stopIdAt(platIx, 'ΠΛΑΤΕΙΑ', latB, lonB, stopId: 'absent'), isNull);
      expect(towardAt(platIx, 'ΠΛΑΤΕΙΑ', latB, lonB, stopId: 'C')?.names, ['ΤΕΛΟΣ']);
      expect(towardAt(platIx, 'ΠΛΑΤΕΙΑ', latB, lonB, stopId: 'absent'), isNull);
      expect(stopIdForIndex(platIx, 2), 'C');
      expect(stopIdForIndex(platIx, -1), isNull);
      expect(stopIdForIndex(platIx, 3), isNull);
      expect(stopIdForIndex(const TripIndex(v: 'empty', s: [('Α', 38.0, 23.7)], ids: [''], l: {}), 0), isNull);
    });

    test('nearby groups carry a stop id only when they are one platform', () {
      const nearIx = TripIndex(
        v: 'near',
        s: [
          ('ΠΛΑΤΕΙΑ', 38.0, 23.7000),
          ('ΠΛΑΤΕΙΑ', 38.0, 23.7001),
          ('ΠΛΑΤΕΙΑ', 38.0, 23.7025),
          ('ΠΛΑΤΕΙΑ', 38.0, 23.7050),
        ],
        ids: ['N1', 'N2', 'N3', 'N4'],
        l: {
          '1': {'v': [0, 1, 2, 3]},
        },
      );
      final groups = nearbyStops(nearIx, (38.0, 23.7000));
      expect(groups, hasLength(3));
      expect(groups[0].stopIndexes, [0, 1]);
      expect(groups[0].stopId, isNull);
      expect(groups[1].stopIndexes, [2]);
      expect(groups[1].stopId, 'N3');
      expect(groups[2].stopIndexes, [3]);
      expect(groups[2].stopId, 'N4');
    });

    test('across-road lookup uses the chosen platform and reports its id', () {
      const acrossIx = TripIndex(
        v: 'across',
        s: [
          ('ΓΩΝΙΑ', 38.0000, 23.7000),
          ('ΓΩΝΙΑ', 38.0000, 23.7003),
          ('ΑΠΕΝΑΝΤΙ', 38.0001, 23.7000),
          ('ΔΥΤΙΚΑ', 38.0001, 23.6990),
        ],
        ids: ['g0', 'g1', 'opp', 'w'],
        l: {
          'L': {
            'e': [0, 1],
            'w': [2, 3],
          },
        },
      );
      final found = acrossStop(acrossIx, 'ΓΩΝΙΑ', 38.0000, 23.7000);
      expect(found?.name, 'ΑΠΕΝΑΝΤΙ');
      expect(found?.stopId, 'opp');
      final pinned = acrossStop(acrossIx, 'ΓΩΝΙΑ', 38.0000, 23.7000, stopId: 'g0');
      expect(pinned?.name, 'ΑΠΕΝΑΝΤΙ');
      expect(pinned?.stopId, 'opp');
      expect(acrossStop(acrossIx, 'ΓΩΝΙΑ', 38.0000, 23.7000, stopId: 'absent'), isNull);
    });
  });

  test('a loop without next_stop_id takes the occurrence the bus is heading to', () {
    final a = atM(0);
    final line = LineStatic(id: 'L', variants: {
      'v': Variant(headsign: 'ΚΥΚΛΙΚΗ', direction: 0, shape: [atM(0), atM(400), atM(0)], stops: const ['a', 'b', 'a']),
    }, stops: {
      'a': StopInfo(name: 'Α', lat: a.$1, lon: a.$2),
      'b': StopInfo(name: 'Β', lat: atM(400).$1, lon: atM(400).$2),
    });
    expect(line.offsetsFor('v')[2], closeTo(line.offsetsFor('v').first + 800, 5));
    const now = 1000;
    Arrival at(int along, {String? next}) {
      final fix = atM(along.toDouble() <= 400 ? along.toDouble() : 800 - along.toDouble());
      final v = Vehicle(
        id: 'b1', lat: fix.$1, lon: fix.$2, positionAt: now, variant: 'v', alongM: along, nextStopId: next,
      );
      return arrivalsAt('a', {'L': line}, {'L': LineLive(line: 'L', updatedAt: now, nextUpdateAt: now + 30, vehicles: [v])}, now).single;
    }

    for (final next in [null, 'a']) {
      final start = at(5, next: next);
      expect(start.stopIndex, 0);
      expect(start.etaS, closeTo(1, 2));
      final end = at(795, next: next);
      expect(end.stopIndex, 2);
      expect(end.etaS, closeTo(1, 2));
    }
    expect(at(200, next: 'a').stopIndex, 2);
  });

  test('a notification payload keeps the platform stop id', () {
    final payload = jsonEncode({
      'line': 'L', 'vehicle': 'v1', 'stop': 'ΔΟΚΙΜΗ', 'lat': 38.0, 'lon': 23.7,
      'busLat': null, 'busLon': null, 'variant': 'v', 'city': 'athens', 'stopId': 'p2',
    });
    expect(parseOpen(payload)?.stopId, 'p2');
    final legacy = jsonEncode({
      'line': 'L', 'vehicle': 'v1', 'stop': 'ΔΟΚΙΜΗ', 'lat': 38.0, 'lon': 23.7,
      'busLat': null, 'busLon': null, 'variant': 'v', 'city': 'athens',
    });
    expect(parseOpen(legacy)?.stopId, isNull);
  });
}
