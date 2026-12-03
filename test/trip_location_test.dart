// iOS suspends the app when the phone locks. While the user rides («Πες μου πότε να κατέβω», «Πού κατεβαίνω;»)
// the rule service keeps a location stream with background updates, so iOS keeps the app running and the
// alert still fires with the screen off. Other alerts do not hold the location.
import 'package:athens_transit/background/trip_location.dart';
import 'package:athens_transit/core/rules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

const _base = Rule(
  id: 'r1', line: '040', variant: 'v1', stopIndex: 9, stopId: 's9', stopName: 'ΤΕΛΟΣ', mode: AlertMode.stops, n: 1,
  days: 0, startMin: 0, endMin: 0, untilS: 9999999999, kind: RuleKind.arrive,
);

void main() {
  test('a followed trip or a ride holds the location; stop alerts do not', () {
    expect(ridesAlong([]), isFalse);
    expect(ridesAlong([_base, _base.copyWith(kind: RuleKind.leave)]), isFalse);
    expect(ridesAlong([_base, _base.copyWith(kind: RuleKind.board)]), isTrue);
    expect(ridesAlong([_base.copyWith(kind: RuleKind.ride, vehicle: 'b1')]), isTrue);
  });

  test('the stream may run in the background, shows the blue indicator and never pauses itself', () {
    final s = tripLocationSettings();
    expect(s, isA<AppleSettings>());
    s as AppleSettings;
    expect(s.allowBackgroundLocationUpdates, isTrue);
    expect(s.showBackgroundLocationIndicator, isTrue);
    expect(s.pauseLocationUpdatesAutomatically, isFalse); // a bus at a red light must not end the ride
    expect(s.activityType, ActivityType.otherNavigation);
    expect(s.distanceFilter, greaterThan(0)); // not every metre: the battery
  });

  test('a fix older than the freshness limit is not used', () {
    final now = DateTime.utc(2026, 12, 1, 10);
    Position at(DateTime t) => Position(
        latitude: 38, longitude: 23.7, timestamp: t, accuracy: 10, altitude: 0, altitudeAccuracy: 0, heading: 0,
        headingAccuracy: 0, speed: 0, speedAccuracy: 0);
    expect(freshFix(null, now), isNull);
    expect(freshFix(at(now.subtract(const Duration(seconds: 15))), now), (38.0, 23.7));
    expect(freshFix(at(now.subtract(const Duration(seconds: 31))), now), isNull);
  });
}
