// Where the phone points (degrees clockwise from north), from its compass sensor: the stop's «προς»
// arrow turns with it, so it shows the way the buses leave as seen from where the user faces.
// No sensor, a desktop or a test: an empty stream, and the arrows stay north-up.

import 'package:flutter/foundation.dart';
import 'package:flutter_compass/flutter_compass.dart';

Stream<double> phoneHeading() {
  if (kIsWeb || !(defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS)) {
    return const Stream.empty();
  }
  final events = FlutterCompass.events;
  if (events == null) return const Stream.empty();
  return events.map((e) => e.heading).where((h) => h != null).map((h) => h! % 360);
}
