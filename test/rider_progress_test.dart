import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/motion.dart';
import 'package:athens_transit/core/rider_progress.dart';
import 'package:athens_transit/core/rules.dart';
import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/core/trip_run.dart';
import 'package:flutter_test/flutter_test.dart';

final _shape = <Pt>[
  (37.9700, 23.7000),
  (37.9710, 23.7000),
  (37.9720, 23.7000),
  (37.9730, 23.7000),
  (37.9740, 23.7000),
];
final _line = LineStatic(
  id: '040',
  variants: {
    'v': Variant(
      headsign: 'END',
      direction: 0,
      shape: _shape,
      stops: ['a', 'b', 'c', 'd', 'e'],
    ),
  },
  stops: {
    'a': StopInfo(name: 'A', lat: 37.9700, lon: 23.7000),
    'b': StopInfo(name: 'B', lat: 37.9710, lon: 23.7000),
    'c': StopInfo(name: 'C', lat: 37.9720, lon: 23.7000),
    'd': StopInfo(name: 'D', lat: 37.9730, lon: 23.7000),
    'e': StopInfo(name: 'E', lat: 37.9740, lon: 23.7000),
  },
);

void main() {
  test('projects a clean fix and counts stops to the target', () {
    final p = RiderProgress.estimate(
      staticLine: _line,
      variantId: 'v',
      position: (37.9721, 23.7000),
      accuracyM: 8,
      targetStopId: 'd',
      speedMps: 5,
    );
    expect(p, isNotNull);
    expect(p!.nextStopIdx, 2);
    expect(p.stopsLeft, 2);
    expect(p.distanceToTargetM, greaterThan(70));
    expect(p.etaS, greaterThan(10));
  });

  test('rejects inaccurate and off-route fixes', () {
    expect(
      RiderProgress.estimate(
        staticLine: _line,
        variantId: 'v',
        position: (37.972, 23.7),
        accuracyM: 66,
      ),
      isNull,
    );
    expect(
      RiderProgress.estimate(
        staticLine: _line,
        variantId: 'v',
        position: (37.972, 23.705),
        accuracyM: 5,
      ),
      isNull,
    );
  });

  test('does not move backwards after a noisy fix', () {
    final first = RiderProgress.estimate(
      staticLine: _line,
      variantId: 'v',
      position: (37.9730, 23.7000),
      accuracyM: 5,
    )!;
    final second = RiderProgress.estimate(
      staticLine: _line,
      variantId: 'v',
      position: (37.9728, 23.7000),
      accuracyM: 5,
      previousAlongM: first.alongM,
    );
    expect(second, isNotNull);
    expect(second!.alongM, greaterThanOrEqualTo(first.alongM));
  });

  test('requires history to resolve a self-intersection', () {
    final cross = LineStatic(
      id: 'x',
      variants: {
        'v': Variant(
          headsign: 'X',
          direction: 0,
          shape: const [
            (0.0, 0.0),
            (0.001, 0.001),
            (0.0, 0.002),
            (-0.001, 0.001),
            (0.0, 0.0),
          ],
          stops: ['a', 'b', 'c'],
        ),
      },
      stops: {
        'a': const StopInfo(name: 'A', lat: 0, lon: 0),
        'b': const StopInfo(name: 'B', lat: .001, lon: .001),
        'c': const StopInfo(name: 'C', lat: 0, lon: .002),
      },
    );
    expect(
      RiderProgress.estimate(
        staticLine: cross,
        variantId: 'v',
        position: (0.0, 0.0),
        accuracyM: 5,
      ),
      isNull,
    );
  });

  test('ride rules fire from device progress without a live backend fix', () {
    const rule = Rule(
      id: 'ride',
      line: '040',
      variant: 'v',
      stopIndex: 3,
      stopId: 'd',
      stopName: 'D',
      mode: AlertMode.stops,
      n: 1,
      days: 0,
      startMin: 0,
      endMin: 0,
      kind: RuleKind.ride,
      vehicle: 'bus-1',
      untilS: 9999999999,
    );
    final progress = RiderProgress.estimate(
      staticLine: _line,
      variantId: 'v',
      position: (37.9730, 23.7),
      accuracyM: 5,
      targetStopId: 'd',
    )!;
    final hits = RuleWatcher().check(
      [rule],
      {'040': _line},
      const {},
      1000,
      deviceProgress: {'ride': progress},
    );
    expect(hits.single.vehicleId, 'bus-1');
    expect(hits.single.stopsLeft, 1);
  });

  test(
    'device progress wins when the backend fix is stale and next stop is null',
    () {
      const rule = Rule(
        id: 'ride-stale',
        line: '040',
        variant: 'v',
        stopIndex: 3,
        stopId: 'd',
        stopName: 'D',
        mode: AlertMode.stops,
        n: 1,
        days: 0,
        startMin: 0,
        endMin: 0,
        kind: RuleKind.ride,
        vehicle: 'bus-1',
        untilS: 9999999999,
      );
      final progress = RiderProgress.estimate(
        staticLine: _line,
        variantId: 'v',
        position: (37.973, 23.7),
        accuracyM: 5,
        targetStopId: 'd',
      )!;
      final hits = RuleWatcher().check(
        [rule],
        {'040': _line},
        {
          '040': LineLive(
            line: '040',
            updatedAt: 700,
            nextUpdateAt: 700,
            vehicles: [
              const Vehicle(
                id: 'bus-1',
                line: '040',
                lat: 37.971,
                lon: 23.7,
                positionAt: 700,
                variant: 'v',
              ),
            ],
          ),
        },
        1000,
        deviceProgress: {'ride-stale': progress},
      );
      expect(hits.single.stopsLeft, 1);
    },
  );

  test('projects a no-shape variant through its stop coordinates', () {
    final line = LineStatic(
      id: 'no-shape',
      variants: {
        'v': Variant(
          headsign: 'END',
          direction: 0,
          shape: const [],
          stops: ['a', 'b', 'c'],
        ),
      },
      stops: {
        'a': const StopInfo(name: 'A', lat: 37.97, lon: 23.7),
        'b': const StopInfo(name: 'B', lat: 37.971, lon: 23.7),
        'c': const StopInfo(name: 'C', lat: 37.972, lon: 23.7),
      },
    );
    final p = RiderProgress.estimate(
      staticLine: line,
      variantId: 'v',
      position: (37.9711, 23.7),
      accuracyM: 5,
      targetStopId: 'c',
    );
    expect(p, isNotNull);
    expect(p!.stopsLeft, 2);
  });

  test('fuses a stale bus marker only forward and on route', () {
    final old = _shape[1];
    final rider = _shape[3];
    final fused = fuseOnboardBusPosition(
      backendPosition: old,
      route: _shape,
      backendAlongM: shapeLength(_shape) * .25,
      riderAlongM: shapeLength(_shape) * .75,
      backendAgeS: 120,
    );
    expect(distM(fused, rider), lessThan(20));
    expect(
      fuseOnboardBusPosition(
        backendPosition: old,
        route: _shape,
        backendAlongM: shapeLength(_shape) * .25,
        riderAlongM: shapeLength(_shape) * .1,
      ),
      old,
    );
  });

  test('trip mode uses device stop count when backend count is absent', () {
    const leg = PlanLeg(
      kind: 'ride',
      line: '040',
      departAt: 0,
      arriveAt: 1000,
      fromAt: (37.97, 23.7),
      toAt: (37.973, 23.7),
    );
    const itinerary = Itinerary(departAt: 0, arriveAt: 1000, legs: [leg]);
    final run = const TripRun(leg: 0, phase: TripPhase.ride);
    final result = tripStep(
      itinerary,
      run,
      const TripTick(
        now: 500,
        me: (37.972, 23.7),
        riderProgress: RiderProgress(
          alongM: 200,
          nextStopIdx: 2,
          stopsLeft: 1,
          distanceToTargetM: 100,
          etaS: 20,
          offRouteM: 0,
          targetStopIdx: 2,
        ),
      ),
    );
    expect(result.moments, contains(TripMoment.getOffNext));
  });

  test('ride rules still fire from device progress at stopsLeft == 0', () {
    const rule = Rule(
      id: 'ride-at-stop',
      line: '040',
      variant: 'v',
      stopIndex: 3,
      stopId: 'd',
      stopName: 'D',
      mode: AlertMode.stops,
      n: 1,
      days: 0,
      startMin: 0,
      endMin: 0,
      kind: RuleKind.ride,
      vehicle: 'bus-1',
      untilS: 9999999999,
    );
    final hits = RuleWatcher().check(
      [rule],
      {'040': _line},
      const {},
      1000,
      deviceProgress: const {
        'ride-at-stop': RiderProgress(
          alongM: 360,
          nextStopIdx: 4,
          stopsLeft: 0,
          distanceToTargetM: 0,
          etaS: 0,
          offRouteM: 0,
          targetStopIdx: 3,
        ),
      },
    );
    expect(hits.single.stopsLeft, 0);
  });

  test('loop variants use targetStopIdx instead of the first matching stop id', () {
    final loop = LineStatic(
      id: 'loop',
      variants: {
        'v': Variant(
          headsign: 'LOOP',
          direction: 0,
          shape: _shape,
          stops: ['a', 'b', 'c', 'a', 'e'],
        ),
      },
      stops: _line.stops,
    );
    final secondPass = RiderProgress.estimate(
      staticLine: loop,
      variantId: 'v',
      position: (37.9715, 23.7000),
      accuracyM: 5,
      targetStopId: 'a',
      targetStopIdx: 3,
    );
    expect(secondPass, isNotNull);
    expect(secondPass!.targetStopIdx, 3);
    expect(secondPass.stopsLeft, 2);
  });

  test('trip mode suppresses clock approachingOff when device GPS knows multiple stops remain', () {
    const leg = PlanLeg(
      kind: 'ride',
      line: '040',
      departAt: 0,
      arriveAt: 550,
      fromAt: (37.97, 23.7),
      toAt: (37.974, 23.7),
    );
    const itinerary = Itinerary(departAt: 0, arriveAt: 550, legs: [leg]);
    const run = TripRun(leg: 0, phase: TripPhase.ride);
    final byRider = tripStep(
      itinerary,
      run,
      const TripTick(
        now: 500,
        me: (37.971, 23.7),
        riderProgress: RiderProgress(
          alongM: 110,
          nextStopIdx: 1,
          stopsLeft: 3,
          distanceToTargetM: 330,
          etaS: 75,
          offRouteM: 0,
          targetStopIdx: 4,
        ),
      ),
    );
    expect(byRider.moments, isEmpty);
    final byDevice = tripStep(
      itinerary,
      run,
      const TripTick(now: 500, me: (37.971, 23.7), deviceStopsLeft: 3),
    );
    expect(byDevice.moments, isEmpty);
  });

  test('fuseOnboardBusPosition leaves off-route markers unchanged and never snaps glide backward', () {
    const offRoute = (37.9720, 23.7050); // > 400 m off route
    expect(
      fuseOnboardBusPosition(
        backendPosition: offRoute,
        route: _shape,
        riderAlongM: shapeLength(_shape) * .75,
      ),
      offRoute,
    );
    // Glided position already at stop index 3, while rider fix is back at stop index 2:
    final glidedAhead = _shape[3];
    expect(
      fuseOnboardBusPosition(
        backendPosition: glidedAhead,
        route: _shape,
        riderAlongM: shapeLength(_shape) * .5,
        backendAgeS: 60,
      ),
      glidedAhead,
    );
  });

  test('ruleLineKey qualifies non-Athens lines without double-prefixing', () {
    expect(ruleLineKey('athens', '040'), '040');
    expect(ruleLineKey('thessaloniki', '12'), 'thessaloniki:12');
    expect(ruleLineKey('thessaloniki', 'thessaloniki:12'), 'thessaloniki:12');
    expect(ruleLineKey('patras', '1'), 'patras:1');
    const rule = Rule(
      id: 'thess-ride',
      city: 'thessaloniki',
      line: '12',
      variant: 'v',
      stopIndex: 2,
      stopId: 's2',
      stopName: 'Stop',
      mode: AlertMode.stops,
      n: 1,
      days: 0,
      startMin: 0,
      endMin: 0,
      kind: RuleKind.ride,
      vehicle: 'b1',
    );
    expect(rule.lineKey, ruleLineKey('thessaloniki', '12'));
  });
}
