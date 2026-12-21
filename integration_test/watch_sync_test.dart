import 'dart:convert';
import 'dart:ui' show AppLifecycleState;

import 'package:athens_transit/background/watch_sync.dart';
import 'package:athens_transit/ui/map_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('resume retries failed watch delivery without a favourite edit', (
    t,
  ) async {
    final sent = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(watchChannel, (call) async {
      if (sent.isEmpty) throw PlatformException(code: 'unavailable');
      sent.add(call.arguments as String);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(watchChannel, null));
    await startApp(t, athens(), () async {
      await waitFor(t, find.byType(HomeBar));
      await idle(t, const Duration(seconds: 1));
      sent.add('connected');
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await idle(t, const Duration(seconds: 2));
      expect(sent, hasLength(2));
      expect(jsonDecode(sent.last), {'v': 1, 'city': 'athens', 'favs': []});
    });
  });
}
