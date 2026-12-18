// The user's position in one of the app's cities, or null (no permission, location off, no fix within 10 s,
// or elsewhere).

import 'package:geolocator/geolocator.dart';

import '../core/city.dart';
import '../core/geo.dart';


// A fix is kept inside a city, or anywhere when [anywhere] is set (the map shows the user's dot, with a
// message, even in Lefkada). The planner, the nearby stops and the on-bus check keep the city filter.
bool fixAllowed(double lat, double lon, {bool anywhere = false}) => anywhere || inAnyCity(lat, lon);

// fresh: a new fix, never the last known one (an old one may be far from here).
// anywhere: also a fix outside the cities (only the map's dot and locate button).
Future<Pt?> myPosition({bool fresh = false, bool anywhere = false}) async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await _request();
    if (p == LocationPermission.denied || p == LocationPermission.deniedForever) return null;
    final last = fresh ? null : await Geolocator.getLastKnownPosition();
    // An old last fix (yesterday, elsewhere) is not where the user is: then ask for a new one.
    final pos = last != null && DateTime.now().difference(last.timestamp) < lastFixMaxAge &&
            fixAllowed(last.latitude, last.longitude, anywhere: anywhere)
        ? last
        : await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(timeLimit: Duration(seconds: 10)));
    // Outside the cities (an emulator's default, abroad) says nothing useful for the planner and the
    // nearby stops; only the map asks for it with [anywhere].
    if (!fixAllowed(pos.latitude, pos.longitude, anywhere: anywhere)) return null;
    return (pos.latitude, pos.longitude);
  } catch (_) {
    return null;
  }
}

// The position only when the user already allowed location: never shows the system question. The map
// asks with askPosition() after it says why.
Future<Pt?> knownPosition({bool anywhere = false}) async {
  try {
    final p = await Geolocator.checkPermission();
    if (p != LocationPermission.always && p != LocationPermission.whileInUse) return null;
  } catch (_) {
    return null;
  }
  return myPosition(anywhere: anywhere);
}

// One permission request at a time: the Android plugin keeps only the newest caller's callback, so the
// map and the planner asking together at start left the map waiting for ever.
Future<LocationPermission>? _asking;
Future<LocationPermission> _request() => _asking ??= Geolocator.requestPermission().whenComplete(() => _asking = null);

const lastFixMaxAge = Duration(minutes: 2);

// The user pressed "allow location": it asks again, and when Android no longer shows the question
// (refused for good: checkPermission still says "denied" then) or location is off, it opens the phone's
// settings instead.
Future<Pt?> askPosition({bool anywhere = false}) async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) {
      await Geolocator.openLocationSettings();
      return null;
    }
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await _request();
    if (p == LocationPermission.deniedForever) {
      await Geolocator.openAppSettings();
      return null;
    }
    if (p == LocationPermission.denied) return null;
  } catch (_) {
    return null;
  }
  return myPosition(fresh: true, anywhere: anywhere);
}

// The welcome's «Επίτρεψε»: the system question only, no fix. When Android no longer asks (refused for
// good), it opens the app's settings. true: allowed.
Future<bool> askLocationPermission() async {
  try {
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await _request();
    if (p == LocationPermission.deniedForever) await Geolocator.openAppSettings();
    return p == LocationPermission.whileInUse || p == LocationPermission.always;
  } catch (_) {
    return false;
  }
}

// A fresh fix only when the user already allowed location: never asks, for checks that run by
// themselves (is the user on a bus?). Uses a fresh cached fix (< 15 s) or medium accuracy to save GPS power.
Future<Pt?> quietPosition() async {
  final pos = await quietPositionSample();
  if (pos == null) return null;
  final age = DateTime.now().difference(pos.timestamp);
  return age.isNegative || age > const Duration(seconds: 30) ? null : (pos.latitude, pos.longitude);
}

/// Keep the fix timestamp for callers comparing motion across samples.
Future<Position?> quietPositionSample() async {
  try {
    final p = await Geolocator.checkPermission();
    if (p != LocationPermission.always && p != LocationPermission.whileInUse) return null;
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    final last = await Geolocator.getLastKnownPosition();
    if (last != null) {
      final age = DateTime.now().difference(last.timestamp);
      if (!age.isNegative && age < const Duration(seconds: 15) && fixAllowed(last.latitude, last.longitude)) {
        return last;
      }
    }
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 8)),
    );
    return fixAllowed(pos.latitude, pos.longitude) ? pos : null;
  } catch (_) {
    return null;
  }
}
