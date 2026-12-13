// Full-resolution campaign captures must not include Flutter's test pointer.
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'harness.dart';

Future<void> campaignCapture(WidgetTester t, String name) async {
  // Pointer crosshairs decay on paint, not elapsed time. A static screen may
  // otherwise retain the last painted crosshair even after a long idle.
  for (var i = 0; i < 4; i++) {
    for (final view in t.binding.renderViews) {
      view.markNeedsPaint();
    }
    await t.pump(const Duration(milliseconds: 100));
  }
  await idle(t, const Duration(milliseconds: 500));
  debugPrint('CAMPAIGN_CAPTURE $name');
  await idle(t, const Duration(seconds: 4));
}
