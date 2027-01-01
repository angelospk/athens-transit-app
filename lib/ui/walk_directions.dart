// Walking directions in the phone's map app (Apple Maps on iOS, Google Maps elsewhere).

import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/geo.dart';
import '../core/line_stop.dart' show walkUrl;

Uri walkDirectionsUri(Pt p, {bool? ios}) => walkUrl(
  p.$1,
  p.$2,
  ios: ios ?? defaultTargetPlatform == TargetPlatform.iOS,
);

Future<void> openWalkDirections(Pt p) async {
  try {
    await launchUrl(walkDirectionsUri(p), mode: LaunchMode.externalApplication);
  } catch (_) {
    /* no map app or browser */
  }
}
