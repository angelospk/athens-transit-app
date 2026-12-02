// A busy or unreachable planner is asked again (as the web: 30 s apart, a few times), told to the screen.
import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/core/plan_retry.dart';
import 'package:flutter_test/flutter_test.dart';

const ok = PlanResponse(itineraries: []);

void main() {
  test('retryable: offline, 429 and 5xx, only while tries are left', () {
    for (final s in [0, 429, 500, 502, 503]) {
      expect(planRetryable(s, 0), isTrue, reason: '$s');
      expect(planRetryable(s, planMaxRetries - 1), isTrue);
      expect(planRetryable(s, planMaxRetries), isFalse);
    }
    for (final s in [200, 400, 404, 422]) {
      expect(planRetryable(s, 0), isFalse, reason: '$s');
    }
  });

  test('a 503 then an answer: waits 30 s once, reports busy then not busy', () async {
    final answers = [(plan: null, status: 503), (plan: ok, status: 200)];
    final waits = <Duration>[];
    final busy = <bool>[];
    final got = await planRetrying(
      () async => answers.removeAt(0),
      sleep: (d) async => waits.add(d),
      onBusy: busy.add,
    );
    expect(got, same(ok));
    expect(waits, [const Duration(seconds: 30)]);
    expect(busy, [true, false]);
  });

  test('a network error (status 0) is retried too', () async {
    var calls = 0;
    final got = await planRetrying(
      () async => ++calls < 3 ? (plan: null, status: 0) : (plan: ok, status: 200),
      sleep: (_) async {},
    );
    expect(got, same(ok));
    expect(calls, 3);
  });

  test('gives up after planMaxRetries retries: null, not busy any more', () async {
    var calls = 0;
    final busy = <bool>[];
    final got = await planRetrying(
      () async {
        calls++;
        return (plan: null, status: 503);
      },
      sleep: (_) async {},
      onBusy: busy.add,
    );
    expect(got, isNull);
    expect(calls, planMaxRetries + 1);
    expect(busy.last, isFalse);
  });

  test('a 4xx or an answer that did not parse is not asked again', () async {
    for (final s in [400, 404, 200]) {
      var calls = 0;
      final busy = <bool>[];
      final got = await planRetrying(
        () async {
          calls++;
          return (plan: null, status: s);
        },
        sleep: (_) async => fail('no wait'),
        onBusy: busy.add,
      );
      expect(got, isNull, reason: '$s');
      expect(calls, 1);
      expect(busy.contains(true), isFalse);
    }
  });

  test('cancelled (a newer request, the screen gone): stops, no more asks', () async {
    var calls = 0;
    var gone = false;
    final got = await planRetrying(
      () async {
        calls++;
        return (plan: null, status: 503);
      },
      sleep: (_) async => gone = true, // the screen goes while it waits
      cancelled: () => gone,
    );
    expect(got, isNull);
    expect(calls, 1);
  });
}
