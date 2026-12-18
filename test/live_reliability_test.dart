import 'dart:async';
import 'dart:convert';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'memory_cache.dart';

void main() {
  test('503 with error warming_up is warmingUp, other 503 is not', () async {
    Object? body;
    final api = Api(
      client: MockClient((_) async => http.Response(body as String, 503)),
      cache: MemoryCache(),
    );
    body = jsonEncode({'error': 'warming_up'});
    await expectLater(
      api.live('040'),
      throwsA(isA<ApiError>().having((e) => e.warmingUp, 'warmingUp', isTrue).having((e) => e.errorCode, 'errorCode', 'warming_up')),
    );
    body = jsonEncode({'error': 'maintenance'});
    await expectLater(
      api.live('040'),
      throwsA(isA<ApiError>().having((e) => e.warmingUp, 'warmingUp', isFalse).having((e) => e.errorCode, 'errorCode', 'maintenance')),
    );
    body = 'Service Unavailable';
    await expectLater(
      api.live('040'),
      throwsA(isA<ApiError>().having((e) => e.warmingUp, 'warmingUp', isFalse)),
    );
  });

  testWidgets('a 404 unknown line stops polling', (t) async {
    var liveCalls = 0;
    final api = Api(
      client: MockClient((r) async {
        if (r.url.path.endsWith('/040.json')) {
          return http.Response(jsonEncode({'id': '040', 'variants': {}, 'stops': {}}), 200);
        }
        if (r.url.path.endsWith('/v1/lines/040')) {
          liveCalls++;
          return http.Response(jsonEncode({'error': 'unknown_line'}), 404);
        }
        return http.Response('{}', 404);
      }),
      cache: MemoryCache(),
    );
    final live = LiveHub(api)..watch(['040']);
    await t.pump();
    await t.pump(const Duration(milliseconds: 10));
    expect(liveCalls, 1);
    await t.pump(const Duration(minutes: 5));
    expect(liveCalls, 1, reason: 'a 404 is terminal');
    expect(live.offline.contains('040'), isFalse);
    live.dispose();
  });

  testWidgets('503 warming_up keeps the line online and retries at a fixed 10-12 s', (t) async {
    var liveCalls = 0;
    final api = Api(
      client: MockClient((r) async {
        if (r.url.path.endsWith('/040.json')) {
          return http.Response(jsonEncode({'id': '040', 'variants': {}, 'stops': {}}), 200);
        }
        if (r.url.path.endsWith('/v1/lines/040')) {
          liveCalls++;
          return http.Response(jsonEncode({'error': 'warming_up'}), 503);
        }
        return http.Response('{}', 404);
      }),
      cache: MemoryCache(),
    );
    final live = LiveHub(api)..watch(['040']);
    await t.pump();
    await t.pump(const Duration(milliseconds: 10));
    expect(liveCalls, 1);
    expect(live.offline.contains('040'), isFalse);

    await t.pump(const Duration(milliseconds: 9900));
    expect(liveCalls, 1);
    await t.pump(const Duration(milliseconds: 2100));
    expect(liveCalls, 2);
    expect(live.offline.contains('040'), isFalse);

    // A doubling backoff would wait 20 s here; warming_up keeps 10-12 s.
    // The second request fired up to 2.1 s into the previous pump, so 7.8 s stays under 10 s.
    await t.pump(const Duration(milliseconds: 7800));
    expect(liveCalls, 2);
    await t.pump(const Duration(milliseconds: 4300));
    expect(liveCalls, 3);
    expect(live.offline.contains('040'), isFalse);
    live.dispose();
  });

  testWidgets('the first live poll of a line times out after 5 s', (t) async {
    final hanging = Completer<http.Response>();
    var liveCalls = 0;
    final api = Api(
      client: MockClient((r) async {
        if (r.url.path.endsWith('/040.json')) {
          return http.Response(jsonEncode({'id': '040', 'variants': {}, 'stops': {}}), 200);
        }
        if (r.url.path.endsWith('/v1/lines/040')) {
          liveCalls++;
          return hanging.future;
        }
        return http.Response('{}', 404);
      }),
      cache: MemoryCache(),
    );
    final live = LiveHub(api)..watch(['040']);
    await t.pump();
    await t.pump(const Duration(milliseconds: 10));
    expect(liveCalls, 1);
    await t.pump(const Duration(milliseconds: 4800));
    expect(live.offline.contains('040'), isFalse);
    await t.pump(const Duration(milliseconds: 300));
    expect(live.offline.contains('040'), isTrue);
    live.dispose();
  });
}
