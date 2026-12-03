// A planned trip drawn on the map: the legs' shapes as GeoJSON (lon, lat), walks dotted, rides in the line's colour.
import 'package:athens_transit/core/plan.dart';
import 'package:flutter_test/flutter_test.dart';

PlanLeg leg(String kind, {String? line, String? mode, int? dist, List<(double, double)> shape = const [], String? a, String? b}) => PlanLeg(
      kind: kind,
      line: line,
      mode: mode,
      departAt: 0,
      arriveAt: 60,
      distanceM: dist,
      fromStop: a,
      toStop: b,
      fromAt: (38.0, 23.7),
      toAt: (38.02, 23.71),
      shape: shape,
    );

Itinerary trip(List<PlanLeg> legs) => Itinerary(departAt: 0, arriveAt: 60, legs: legs);

PlanResponse resp(Map<String, Map<String, dynamic>> lines) => PlanResponse(itineraries: const [], lines: lines);

List<Map<String, dynamic>> feats(TripDraw d) => [for (final f in d.geo['features'] as List) f as Map<String, dynamic>];

void main() {
  test('walk dotted, ride in the line colour; coordinates are lon, lat', () {
    final d = planDraw(
      trip([
        leg('walk', dist: 120, shape: [(38.0, 23.7), (38.001, 23.701)]),
        leg('ride', line: 'oasa:040', shape: [(38.001, 23.701), (38.01, 23.705), (38.02, 23.71)]),
      ]),
      resp({'oasa:040': {'color': '#E4002B'}}),
    );
    final f = feats(d);
    expect(f, hasLength(2));
    expect(f[0]['properties'], {'kind': 'walk', 'color': '#5F6368'});
    expect(f[0]['geometry']['coordinates'], [
      [23.7, 38.0],
      [23.701, 38.001],
    ]);
    expect(f[1]['properties'], {'kind': 'ride', 'color': '#E4002B'});
    expect(f[1]['geometry']['coordinates'], hasLength(3));
  });

  test('any number of points is drawn (the backend will send street paths)', () {
    final pts = [for (var k = 0; k < 40; k++) (38.0 + k * 1e-4, 23.7 + k * 1e-4)];
    final d = planDraw(trip([leg('walk', dist: 400, shape: pts)]), resp({}));
    expect(feats(d).single['geometry']['coordinates'], hasLength(40));
  });

  test('a leg with no shape is drawn straight from its ends', () {
    final d = planDraw(trip([leg('walk', dist: 100)]), resp({}));
    expect(feats(d).single['geometry']['coordinates'], [
      [23.7, 38.0],
      [23.71, 38.02],
    ]);
  });

  test('a walk of 0 m is not drawn', () {
    final d = planDraw(trip([leg('walk', dist: 0), leg('ride', line: 'x:1')]), resp({}));
    expect(feats(d).map((x) => x['properties']['kind']), ['ride']);
  });

  test('line colour: bare hex gets its #; a bad or missing colour falls back', () {
    final d = planDraw(
      trip([leg('ride', line: 'a:1'), leg('ride', line: 'a:2'), leg('ride', line: 'a:3')]),
      resp({
        'a:1': {'color': '00AEEF'},
        'a:2': {'color': 'red'},
      }),
    );
    final c = [for (final f in feats(d)) f['properties']['color']];
    expect(c[0], '#00AEEF');
    expect(c[1], planRideFallback);
    expect(c[2], planRideFallback);
  });

  test('points to frame: every point of every leg', () {
    final d = planDraw(
      trip([
        leg('walk', dist: 50, shape: [(38.0, 23.7), (38.001, 23.7)]),
        leg('ride', line: 'x:1', shape: [(38.001, 23.7), (38.05, 23.8)]),
      ]),
      resp({}),
    );
    expect(d.points, hasLength(4));
  });

  test('pins: get on, change, get off; a change at one stop is one pin', () {
    final d = planDraw(
      trip([
        leg('walk', dist: 80),
        leg('ride', line: 'x:1', a: 'x:A', b: 'x:B'),
        leg('ride', line: 'x:2', a: 'x:B', b: 'x:C'),
      ]),
      resp({}),
    );
    final pins = feats(d).where((f) => f['geometry']['type'] == 'Point').toList();
    expect(pins, hasLength(3));
  });

  test('a pin outside its leg shape is still in the frame', () {
    final d = planDraw(
      trip([leg('ride', line: 'x:1', a: 'x:A', b: 'x:B', shape: [(38.5, 23.5), (38.6, 23.6)])]),
      resp({}),
    );
    expect(d.points, contains((38.0, 23.7))); // the leg's fromAt
    expect(d.points, contains((38.02, 23.71)));
  });
}
