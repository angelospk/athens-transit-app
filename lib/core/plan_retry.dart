// A failed plan request is asked again, as the web (plan.ts): offline, busy (429) or a server error, 30 s
// apart, a few times. A 4xx, or a 200 that did not parse, would only repeat itself. Pure Dart: the fetch,
// the clock and the cancel check are given, so a test needs no network and no waiting.

import 'plan.dart';

const planRetryDelay = Duration(seconds: 30);
const planMaxRetries = 3;

/// One request: the plan when it came and parsed; else the HTTP status (0: no answer, offline or timeout).
typedef PlanTry = ({PlanResponse? plan, int status});

bool planRetryable(int status, int tries) => tries < planMaxRetries && (status == 0 || status == 429 || status >= 500);

/// Asks until a plan comes, the failure is not worth another try, or [cancelled] says the answer is not
/// wanted any more (null then). [onBusy] says when a retry is pending (true) and when it is over (false).
Future<PlanResponse?> planRetrying(
  Future<PlanTry> Function() fetch, {
  Duration delay = planRetryDelay,
  Future<void> Function(Duration) sleep = _sleep,
  void Function(bool busy)? onBusy,
  bool Function()? cancelled,
}) async {
  for (var tries = 0;; tries++) {
    final r = await fetch();
    if (cancelled?.call() ?? false) return null;
    if (r.plan != null || !planRetryable(r.status, tries)) {
      onBusy?.call(false);
      return r.plan;
    }
    onBusy?.call(true);
    await sleep(delay);
    if (cancelled?.call() ?? false) return null;
  }
}

Future<void> _sleep(Duration d) => Future<void>.delayed(d);
