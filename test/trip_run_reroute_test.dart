import 'package:flutter_test/flutter_test.dart';

import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/core/trip_run.dart';

void main() {
  final corridor = <Pt>[(37.9500, 23.7000), (37.9500, 23.7100)];

  test(
    'off route needs two medium outliers, but one large outlier is enough',
    () {
      final f = OffRouteTracker()..stageChanged(0);
      expect(
        f.update(
          now: 19,
          position: (37.9500, 23.7050),
          accuracyM: 10,
          corridor: corridor,
        ),
        isFalse,
      );
      expect(
        f.update(
          now: 20,
          position: (37.9500, 23.7050),
          accuracyM: 10,
          corridor: corridor,
        ),
        isFalse,
      ); // grace boundary
      expect(
        f.update(
          now: 21,
          position: (37.9520, 23.7050),
          accuracyM: 10,
          corridor: corridor,
        ),
        isFalse,
      );
      expect(
        f.update(
          now: 22,
          position: (37.9520, 23.7050),
          accuracyM: 10,
          corridor: corridor,
        ),
        isTrue,
      );

      final one = OffRouteTracker()..stageChanged(0);
      expect(
        one.update(
          now: 21,
          position: (37.9530, 23.7050),
          accuracyM: 10,
          corridor: corridor,
        ),
        isTrue,
      );
    },
  );

  test('accuracy, offline, cooldown and recovery are suppressed', () {
    final f = OffRouteTracker()..stageChanged(0);
    expect(
      f.update(
        now: 21,
        position: (37.9520, 23.7050),
        accuracyM: 81,
        corridor: corridor,
      ),
      isFalse,
    );
    expect(
      f.update(
        now: 21,
        position: (37.9520, 23.7050),
        accuracyM: 10,
        corridor: corridor,
        online: false,
      ),
      isFalse,
    );
    expect(
      f.update(
        now: 21,
        position: (37.9520, 23.7050),
        accuracyM: 10,
        corridor: corridor,
      ),
      isFalse,
    );
    expect(
      f.update(
        now: 22,
        position: (37.9520, 23.7050),
        accuracyM: 10,
        corridor: corridor,
      ),
      isTrue,
    );
    expect(
      f.update(
        now: 23,
        position: (37.9501, 23.7050),
        accuracyM: 10,
        corridor: corridor,
      ),
      isFalse,
    );
    expect(
      f.update(
        now: 24,
        position: (37.9501, 23.7050),
        accuracyM: 10,
        corridor: corridor,
      ),
      isFalse,
    );
    f.stageChanged(25);
    expect(
      f.update(
        now: 46,
        position: (37.9520, 23.7050),
        accuracyM: 10,
        corridor: corridor,
      ),
      isFalse,
    );
    expect(
      f.update(
        now: 86,
        position: (37.9520, 23.7050),
        accuracyM: 10,
        corridor: corridor,
      ),
      isTrue,
    );
  });

  PlanLeg metro({List<Pt> shape = const [(37.95, 23.70), (37.96, 23.70)]}) =>
      PlanLeg(
        kind: 'ride',
        mode: 'metro',
        departAt: 100,
        arriveAt: 500,
        hops: 4,
        fromAt: shape.first,
        toAt: shape.last,
        shape: shape,
      );

  test('tunnel progress interpolates and honours dwell windows', () {
    final leg = metro();
    expect(
      tunnelProgress(leg, 100, accuracyM: 90, gpsAgeS: 40)!.progress,
      closeTo(0, .001),
    );
    final middle = tunnelProgress(leg, 300, accuracyM: 90, gpsAgeS: 40)!;
    expect(middle.progress, closeTo(.5, .03));
    expect(
      tunnelProgress(leg, 500, accuracyM: 90, gpsAgeS: 40)!.progress,
      closeTo(1, .001),
    );
    final dwell = tunnelProgress(leg, 220, accuracyM: 90, gpsAgeS: 40)!;
    expect(dwell.progress, greaterThan(.20));
    expect(dwell.progress, lessThan(.30));
  });

  test('fresh accurate GPS overrides tunnel estimate', () {
    final leg = metro();
    expect(tunnelProgress(leg, 300, accuracyM: 10, gpsAgeS: 2), isNull);
    final it = Itinerary(departAt: 100, arriveAt: 500, legs: [leg]);
    final result = tripStep(
      it,
      TripRun(leg: 0, phase: TripPhase.ride),
      const TripTick(now: 300, fixAccuracyM: 10, gpsAgeS: 2),
    );
    expect(result.run.isTunnelEstimate, isFalse);
  });
}
