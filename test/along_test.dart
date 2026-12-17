// Contract rev 20: a vehicle with along_m moves along its variant's static shape, past the end of
// its path, from the server's place on the shape (no projection of the fix on loops).

import 'package:athens_transit/core/eta.dart';
import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/motion.dart';
import 'package:flutter_test/flutter_test.dart';

final m = distM((37.97, 23.70), (37.97, 23.71)); // metres per 0.01° lon
Pt atM(double metres) => (37.97, 23.70 + (metres / m) * 0.01);
// A straight 10 km shape, a point every 500 m.
final long = [for (var i = 0; i <= 20; i++) atM(i * 500.0)];
ShapeRoute routeOf(List<Pt> shape, {double? lengthM}) =>
    ShapeRoute(shape: shape, cum: cumulative(shape), lengthM: lengthM, stopS: const []);

double sAlong(List<Pt> geom, Pt p) => projectCum(geom, cumulative(geom), p).s;

void main() {
  test('Variant and Vehicle read length_m and along_m', () {
    final v = Variant.fromJson({'headsign': 'X', 'direction': 0, 'shape': [[37.97, 23.7], [37.97, 23.71]], 'length_m': 876, 'stops': []});
    expect(v.lengthM, 876);
    expect(Variant.fromJson({'headsign': 'X', 'direction': 0, 'shape': [], 'stops': []}).lengthM, isNull);
    final c = Vehicle.fromJson({'id': '1', 'lat': 37.97, 'lon': 23.7, 'position_at': 5, 'along_m': 4210});
    expect(c.alongM, 4210);
    expect(Vehicle.fromJson({'id': '1', 'lat': 37.97, 'lon': 23.7, 'position_at': 5}).alongM, isNull);
  });

  group('alongS', () {
    test('scales along_m by the client length over length_m', () {
      final r = routeOf(long, lengthM: cumulative(long).last * 1.01);
      expect((alongS(r, 5050, atM(5000))! - 5000).abs(), lessThan(2));
    });

    test('ignores along_m that does not fit the shape or the fix', () {
      final r = routeOf(long);
      expect(alongS(r, 5000, atM(5600)), isNull); // 600 m from the fix
      expect(alongS(r, 20000, atM(10000)), isNull); // past the end
      expect(alongS(r, 10020, atM(10000)), closeTo(r.cum.last, 0.5)); // rounding: clamped
      expect(alongS(routeOf(long, lengthM: 0), 5000, atM(5000)), closeTo(5000, 2)); // no length: factor 1
    });
  });

  group('Motion with along_m', () {
    test('drives on along the shape past the end of its path', () {
      final mv = Motion();
      final path = [atM(1000), atM(1300)];
      Pt? p;
      for (var i = 0; i <= 1500; i++) {
        final t = i / 10;
        mv.update('v', path: path, speed: 10, positionAt: 0, pathSpeeds: null, fix: atM(1000), nowS: t,
            route: routeOf(long), alongM: 1000);
        p = mv.step('v', t);
      }
      expect(sAlong(long, p!), greaterThan(2000)); // 0.85 x 10 m/s x 150 s on, not stopped at 1300
    });

    test('without the shape it stops at the end of its path, as before', () {
      final mv = Motion();
      final path = [atM(1000), atM(1300)];
      Pt? p;
      for (var i = 0; i <= 1500; i++) {
        final t = i / 10;
        mv.update('v', path: path, speed: 10, positionAt: 0, pathSpeeds: null, fix: atM(1000), nowS: t, alongM: 1000);
        p = mv.step('v', t);
      }
      expect(sAlong(long, p!), lessThan(1301));
    });

    test('takes the shape as soon as it is loaded, for the same fix', () {
      final mv = Motion();
      final path = [atM(1000), atM(1300)];
      mv.update('v', path: path, speed: 10, positionAt: 0, pathSpeeds: null, fix: atM(1000), nowS: 0, alongM: 1000);
      mv.step('v', 0);
      final r = routeOf(long);
      Pt? p;
      for (var i = 1; i <= 1500; i++) {
        final t = i / 10;
        mv.update('v', path: path, speed: 10, positionAt: 0, pathSpeeds: null, fix: atM(1000), nowS: t,
            route: t >= 5 ? r : null, alongM: 1000);
        p = mv.step('v', t);
      }
      expect(sAlong(long, p!), greaterThan(2000));
    });

    test('waits at path_stops on a loop, not at the other pass\'s stops', () {
      final back = [atM(0), atM(1000), atM(0)];
      // The client snapped the return stop on the way out (300 m); the server says 300 m ahead.
      final r = ShapeRoute(shape: back, cum: cumulative(back), stopS: const [300]);
      final h = shapePlan(atM(600), r, 1400, 8, 0, 0, pathStops: const [300]);
      final a = h.plan.target(40), b = h.plan.target(45);
      expect((a - b).abs(), lessThan(0.5)); // standing at the stop
      expect((a - 1700).abs(), lessThan(2));
    });

    test('walks path_speeds and stands at the shape end', () {
      final mv = Motion();
      Pt? p;
      for (var i = 0; i <= 1700; i++) {
        final t = i / 10;
        mv.update('v', path: null, speed: 12, positionAt: 0, pathSpeeds: const [5, null], fix: atM(9000), nowS: t,
            route: routeOf(long), alongM: 9000);
        p = mv.step('v', t);
      }
      expect(sAlong(long, p!), greaterThan(9990));
      expect(sAlong(long, p), lessThanOrEqualTo(10000 + 1e-6));
    });

    test('glides on to a new fix a little behind the guess, never backwards', () {
      final mv = Motion();
      final r = routeOf(long);
      for (var i = 0; i <= 300; i++) {
        mv.update('v', path: null, speed: 10, positionAt: 0, pathSpeeds: null, fix: atM(1000), nowS: i / 10, route: r, alongM: 1000);
        mv.step('v', i / 10);
      }
      var prev = sAlong(long, mv.shown('v')!); // ~255 m on
      for (var i = 1; i <= 300; i++) {
        final t = 30 + i / 10;
        mv.update('v', path: null, speed: 10, positionAt: 30, pathSpeeds: null, fix: atM(1230), nowS: t, route: r, alongM: 1230);
        final s = sAlong(long, mv.step('v', t));
        expect(s, greaterThanOrEqualTo(prev - 1e-6));
        prev = s;
      }
      expect(prev, greaterThan(1300));
    });

    test('takes the pass along_m names on an out-and-back shape', () {
      final back = [atM(0), atM(1000), atM(0)];
      final mv = Motion();
      Pt? p;
      for (var i = 0; i <= 200; i++) {
        mv.update('v', path: null, speed: 5, positionAt: 0, pathSpeeds: null, fix: atM(300), nowS: i / 10,
            route: routeOf(back), alongM: 1700);
        p = mv.step('v', i / 10);
      }
      expect(p!.$2, lessThan(atM(300).$2)); // heading west, back to the start
    });
  });

  group('arrivals use along_m', () {
    const now = 1000;
    LineLive live(Vehicle v) => LineLive(line: 'L', updatedAt: now, nextUpdateAt: now + 30, vehicles: [v]);
    Vehicle bus({required double fixM, int? alongM, String? next}) => Vehicle(
          id: 'b',
          lat: atM(fixM).$1,
          lon: atM(fixM).$2,
          positionAt: now,
          variant: 'v',
          alongM: alongM,
          nextStopId: next,
        );

    test('excludes an out-and-back return pass already past the platform', () {
      final back = [atM(0), atM(1000), atM(0)];
      final st = LineStatic(id: 'L', variants: {
        'v': Variant(headsign: 'A - B', direction: 0, shape: back, stops: const ['S', 'T']),
      }, stops: {
        'S': StopInfo(name: 'S', lat: atM(300).$1, lon: atM(300).$2),
        'T': StopInfo(name: 'T', lat: atM(1000).$1, lon: atM(1000).$2),
      });
      // On the way out, before S: arrives at S.
      final before = bus(fixM: 200, alongM: 200);
      expect(arrivalsAt('S', {'L': st}, {'L': live(before)}, now).single.stopIndex, 0);
      // On the way back at the same point (along_m 1700), past S by 1.4 km: not arriving at S.
      final returning = bus(fixM: 300, alongM: 1700);
      expect(arrivalsAt('S', {'L': st}, {'L': live(returning)}, now), isEmpty);
    });

    test('invalid along_m falls back to GPS projection', () {
      final st = LineStatic(id: 'L', variants: {
        'v': Variant(headsign: 'A - B', direction: 0, shape: long, stops: const ['S', 'T']),
      }, stops: {
        'S': StopInfo(name: 'S', lat: atM(2000).$1, lon: atM(2000).$2),
        'T': StopInfo(name: 'T', lat: atM(6000).$1, lon: atM(6000).$2),
      });
      // The fix is 4 km from along_m 1000: invalid, so project the fix at 5000 m.
      final v = bus(fixM: 5000, alongM: 1000);
      expect(vehicleAlongM(st, v), closeTo(5000, 1));
      expect(arrivalsAt('S', {'L': st}, {'L': live(v)}, now), isEmpty); // past S
      expect(arrivalsAt('T', {'L': st}, {'L': live(v)}, now).single.vehicleId, 'b');
    });

    test('a repeated loop stop picks the upcoming occurrence from along_m', () {
      final loop = [atM(0), atM(1000), atM(0)];
      final st = LineStatic(id: 'L', variants: {
        'v': Variant(headsign: 'A - B', direction: 0, shape: loop, stops: const ['A', 'B', 'A']),
      }, stops: {
        'A': StopInfo(name: 'A', lat: atM(300).$1, lon: atM(300).$2),
        'B': StopInfo(name: 'B', lat: atM(1000).$1, lon: atM(1000).$2),
      });
      // Before the first A (outward): occurrence 0.
      final before = bus(fixM: 200, alongM: 200);
      expect(arrivalsAt('A', {'L': st}, {'L': live(before)}, now).single.stopIndex, 0);
      // Between the two A passes, heading back: occurrence 2 (the return pass).
      for (final next in [null, 'A', 'B']) {
        final v = bus(fixM: 400, alongM: 1600, next: next);
        final a = arrivalsAt('A', {'L': st}, {'L': live(v)}, now);
        expect(a.single.stopIndex, 2, reason: 'next_stop_id=$next');
        expect(a.single.etaS, greaterThan(0));
      }
      // Past the second A: no upcoming occurrence, so no arrival.
      expect(arrivalsAt('A', {'L': st}, {'L': live(bus(fixM: 200, alongM: 1800, next: 'A'))}, now), isEmpty);
    });

    test('a repeated loop stop keeps next_stop_id when along_m is missing', () {
      final loop = [atM(0), atM(1000), atM(0)];
      final st = LineStatic(id: 'L', variants: {
        'v': Variant(headsign: 'A - B', direction: 0, shape: loop, stops: const ['A', 'B', 'A']),
      }, stops: {
        'A': StopInfo(name: 'A', lat: atM(300).$1, lon: atM(300).$2),
        'B': StopInfo(name: 'B', lat: atM(1000).$1, lon: atM(1000).$2),
      });
      // 10 m past the first A, next stop B: the bus is heading to the return A, not the first one.
      final v = Vehicle(id: 'b', lat: atM(310).$1, lon: atM(310).$2, positionAt: now, variant: 'v', nextStopId: 'B');
      final a = arrivalsAt('A', {'L': st}, {'L': live(v)}, now).single;
      expect(a.stopIndex, 2);
      expect(a.etaS, greaterThan(60));
    });
  });
}
