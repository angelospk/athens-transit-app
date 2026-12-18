// iOS: while the user rides, the rule service holds a location stream with background updates. iOS then
// keeps the app running with the screen locked (the blue location pill shows it), so the service still
// polls the bus and fires «κατέβα στην επόμενη». Without it iOS suspends the app soon after the lock.
// Only a followed trip or a ride holds it: the location is what these alerts are about.

import 'package:geolocator/geolocator.dart';

import '../core/board.dart';
import '../core/geo.dart';
import '../core/rules.dart';

/// A fix older than this is not the phone's place now.
const fixMaxAgeS = 30;

/// True when an active rule follows the user on a bus.
bool ridesAlong(Iterable<Rule> active) => active.any((r) => r.kind == RuleKind.board || r.kind == RuleKind.ride);

/// The trip stream: runs in the background, never pauses itself (a bus waits at lights), every 25 m.
LocationSettings tripLocationSettings() => AppleSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 25,
      activityType: ActivityType.otherNavigation,
      pauseLocationUpdatesAutomatically: false,
      showBackgroundLocationIndicator: true,
      allowBackgroundLocationUpdates: true,
    );

/// The stream's last fix as a point, or null when there is none or it is too old.
Pt? freshFix(Position? p, DateTime now) {
  if (p == null) return null;
  final age = now.difference(p.timestamp);
  return age.isNegative || age > const Duration(seconds: fixMaxAgeS)
      ? null
      : (p.latitude, p.longitude);
}

Fix tripLocationSample(Position p) => (t: p.timestamp.millisecondsSinceEpoch ~/ 1000, at: (p.latitude, p.longitude));
