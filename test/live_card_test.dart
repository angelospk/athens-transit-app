// Without a native side (tests, or iOS before 16.2 where ActivityKit is missing) every call must be a quiet
// no-op: the rule service calls show, end and takeEnded on each tick.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:live_card/live_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('show is a no-op without the native side', () async {
    expect(await LiveCard.show(id: 1, title: 't', text: 'x'), isFalse);
  });

  test('show distinguishes a refused iOS activity from a successful iOS or Android card', () async {
    const channel = MethodChannel('dev.haroldpoi/live_card');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    for (final reply in [false, true, null]) {
      messenger.setMockMethodCallHandler(channel, (call) async => reply);
      expect(await LiveCard.show(id: 1, title: 't', text: 'x'), reply ?? true);
    }
  });

  test('end is a no-op without the native side', () async {
    await LiveCard.end();
  });

  test('takeEnded is empty without the native side', () async {
    expect(await LiveCard.takeEnded(), isEmpty);
  });

  test('an iOS tap and a simultaneous resume consume the same payload once', () async {
    const channel = MethodChannel('dev.haroldpoi/live_card');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    String? pending = 'rule:040';
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'takeOpen');
      final payload = pending;
      pending = null;
      return payload;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final opened = <String>[];
    LiveCard.onOpen(opened.add);
    Future<void> tap() async {
      await messenger.handlePlatformMessage(channel.name, channel.codec.encodeMethodCall(const MethodCall('open')), null);
    }

    await tap();
    expect(opened, ['rule:040']);
    expect(await LiveCard.takeOpen(), isNull);
    pending = 'trip:7';
    expect(await LiveCard.takeOpen(), 'trip:7');
    await tap();
    expect(opened, ['rule:040']);
  });

  test('takeOpen is null without the native side', () async {
    expect(await LiveCard.takeOpen(), isNull);
  });
}
