import 'dart:convert';

import 'package:athens_transit/background/disruption_push.dart';
import 'package:athens_transit/data/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'an unconfirmed registration can still be unsubscribed after restart',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final store = AppStore(prefs)..toggleMyLine('154');
      final requests = <http.Request>[];
      DisruptionPush create() => DisruptionPush(
        store,
        askPermission: () async => true,
        register: () async => (token: 'ab' * 32, env: 'sandbox'),
        client: MockClient((req) async {
          requests.add(req);
          if (req.method == 'POST') throw http.ClientException('response lost');
          return http.Response('', 204);
        }),
      );

      final first = create();
      await first.sync();
      expect(requests, isEmpty);
      await first.setEnabled(true);
      expect(first.value, DisruptionStatus.pending);
      final id = (jsonDecode(requests.single.body) as Map)['id'];
      first.dispose();

      final restored = create();
      addTearDown(restored.dispose);
      expect(restored.enabled, isTrue);
      await restored.setEnabled(false);
      expect(restored.enabled, isFalse);
      expect(requests.last.method, 'DELETE');
      expect(requests.last.url.path, '/line-disruptions/$id');
      expect(restored.value, DisruptionStatus.idle);
    },
  );

  test('favourite line push routes accept only OASA line IDs', () {
    expect(disruptionLine('disruption:oasa:Α1'), 'oasa:Α1');
    expect(disruptionLine('disruption:stasy:M2'), isNull);
    expect(disruptionLine('disruption:oasa:154/other'), isNull);
    expect(disruptionLine('trip:1234'), isNull);
  });
}
