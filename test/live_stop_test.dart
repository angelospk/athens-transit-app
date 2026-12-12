// #37, #60: the app knows which one card is shown (AlertService.live) and can stop it (stopLive), as the card's own
// «Σταμάτα» does: that rule stops until later today, every other alert keeps running.

import 'package:athens_transit/background/service.dart';
import 'package:athens_transit/core/rules.dart';
import 'package:athens_transit/data/store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Rule rule(String id, RuleKind kind) => Rule(
      id: id, line: '040', variant: 'v', stopIndex: 1, stopId: 's', stopName: 'S', mode: AlertMode.stops, n: 2,
      days: 0, startMin: 0, endMin: 0, untilS: DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600, kind: kind,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(AndroidFlutterLocalNotificationsPlugin.registerWith);
  final sent = <Object?>[];

  setUp(() {
    sent.clear();
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(const MethodChannel('flutter_foreground_task/methods'), (c) async {
      sent.add(c.method);
      return c.method == 'isRunningService' ? true : null;
    });
    m.setMockMethodCallHandler(const MethodChannel('dexterous.com/flutter/local_notifications'), (c) async => null);
    m.setMockMethodCallHandler(const MethodChannel('dev.fluttercommunity.plus/android_alarm_manager'), (c) async => true);
  });

  test('the card the service shows is read back; a gone or stopped rule is no card', () async {
    SharedPreferences.setMockInitialValues({'live_shown_v1': 'r'});
    final store = AppStore(await SharedPreferences.getInstance());
    store.putRule(rule('a', RuleKind.arrive));
    store.putRule(rule('r', RuleKind.ride));
    expect(await AlertService.refreshLive(store), (id: 'r', kind: LiveKind.ride));
    expect(AlertService.live.value?.id, 'r');
    (await SharedPreferences.getInstance()).setString('live_shown_v1', 'gone');
    expect(await AlertService.refreshLive(store), isNull);
    (await SharedPreferences.getInstance()).setString('live_shown_v1', 'trip:ended');
    expect(await AlertService.refreshLive(store), isNull);
  });

  test('stopLive stops that rule for today only; the other alert runs on', () async {
    SharedPreferences.setMockInitialValues({'live_shown_v1': 'a'});
    final store = AppStore(await SharedPreferences.getInstance());
    store.putRule(rule('a', RuleKind.arrive));
    store.putRule(rule('b', RuleKind.arrive));
    await AlertService.stopLive(store, 'a');
    expect(await AlertService.stoppedNow(), {'a'});
    expect(store.rules.map((r) => r.id), ['a', 'b'], reason: 'the rule itself stays, as after the card\'s «Σταμάτα»');
    expect(sent, contains('sendData'), reason: 'the service picks the next card at once');
    expect(AlertService.live.value, isNull, reason: 'the stopped rule is no longer the card');
  });
}
