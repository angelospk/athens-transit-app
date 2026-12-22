import 'package:athens_transit/background/widget.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Stop and place widgets write to the shared App Group on both Android and iOS; Android-only
// launcher alarms and the legacy HomeLastWidgetProvider stay gated to Android.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final (platform, homeCalls) in [(TargetPlatform.android, true), (TargetPlatform.iOS, false)]) {
    test('widget pushes on ${platform.name} (home-last android-only: $homeCalls)', () async {
      resetWidgetCacheForTest();
      final stopSeen = <String>[];
      final homeSeen = <String>[];
      var capturingHome = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('home_widget'), (c) async {
        (capturingHome ? homeSeen : stopSeen).add(c.method);
        return c.method == 'getWidgetData' ? null : true; // nothing saved yet
      });
      SharedPreferences.setMockInitialValues({});
      final store = AppStore(await SharedPreferences.getInstance());
      debugDefaultTargetPlatformOverride = platform;
      await pushWidget(store, LiveHub(Api()), force: true);
      capturingHome = true;
      await clearHomeWidget();
      await pushHomeWidget(store, const [], from: 'ΣΤΑΣΗ');
      debugDefaultTargetPlatformOverride = null;
      expect(stopSeen, isNotEmpty);
      expect(homeSeen.isNotEmpty, homeCalls);
    });
  }
}
