// The end-to-end harness: the whole app on a device or emulator (tool/e2e.sh), its HTTP answered by a fake
// backend written in Dart. Every answer is built when it is asked, around the current time, so a scenario
// never goes stale: a bus seen 20 s ago, a run that left 3 min ago.
//
// The app makes its clients with `http.Client()`; inside `http.runWithClient` that gives the fake one. The
// engine builds the frames outside that zone, so `startApp` makes every city's Api (main.dart `apiOf` keeps
// them) in the zone first: each holds the fake client for good. The map's own tiles and style are not faked.
import 'dart:async';
import 'dart:convert';

import 'package:athens_transit/background/disruption_push.dart';
import 'package:athens_transit/background/trip_bg.dart';
import 'package:athens_transit/core/athens_time.dart';
import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/core/names.dart';
import 'package:athens_transit/data/app_update.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/main.dart';
import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/welcome.dart';
import 'package:flutter/material.dart' show TextField;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

typedef Answer = FutureOr<http.Response> Function(http.BaseRequest r);

const _json = {'content-type': 'application/json; charset=utf-8'};

/// A JSON answer.
http.Response json(Object? body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: _json);

/// Seconds since the epoch, now.
int nowS() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

/// [minutes] ahead, in the 03:00–03:00 service-day clock the app compares schedules against.
/// Late at night the run stays inside the current service day instead of wrapping past 03:00.
String timetableTime(int minutes) {
  final w = athensWall(DateTime.now().toUtc());
  final nowMin = (w.hour < 3 ? w.hour + 24 : w.hour) * 60 + w.minute;
  final dep = (nowMin + minutes).clamp(0, 26 * 60 + 59);
  return '${(dep ~/ 60).toString().padLeft(2, '0')}:${(dep % 60).toString().padLeft(2, '0')}';
}

class RecordingTripOps implements TripBgOps {
  final calls = <String>[];
  Set<String>? lines;
  @override
  Future<void> askPermissions() async => calls.add('ask');
  @override
  Future<void> ensureRunning() async => calls.add('ensure');
  @override
  Future<void> nudge() async => calls.add('nudge');
  @override
  Future<void> ended() async => calls.add('ended');
  @override
  Future<void> prefetch(Set<String> lines, String city) async {
    calls.add('prefetch');
    this.lines = lines;
  }
}

class FakeNet extends http.BaseClient {
  FakeNet({this.passThrough = false});

  /// Discovery: ask the real network and log what the app asked (to write a scenario's answers).
  final bool passThrough;
  final _real = http.Client();
  final _rules = <(RegExp, Answer)>[];

  /// Every URL the app asked, in order.
  final asked = <String>[];

  /// URLs no rule answered (they got 404).
  final missing = <String>[];

  /// No network for the URLs that match: the request fails as with the phone offline.
  bool Function(Uri u) offline = (_) => false;

  /// Answer the URLs that match. A rule added later wins over an earlier one.
  void on(String pattern, Answer a) => _rules.insert(0, (RegExp(pattern), a));

  @override
  Future<http.StreamedResponse> send(http.BaseRequest r) async {
    final url = r.url.toString();
    asked.add(url);
    if (offline(r.url))
      throw http.ClientException('Failed host lookup (e2e offline)', r.url);
    if (passThrough) return _real.send(r);
    for (final (re, a) in _rules) {
      if (re.hasMatch(url)) {
        final res = await a(r);
        return http.StreamedResponse(
          Stream.value(res.bodyBytes),
          res.statusCode,
          headers: res.headers,
          request: r,
        );
      }
    }
    // Every launch polls /v1/status for the GTFS expiry notice; scenarios add their own rule to change it.
    if (r.url.path.endsWith('/v1/status')) {
      final res = json({
        'ok': true,
        'gtfs_version': 'e2e',
        'gtfs_expires': '2099-12-31',
      });
      return http.StreamedResponse(
        Stream.value(res.bodyBytes),
        res.statusCode,
        headers: res.headers,
        request: r,
      );
    }
    missing.add(url);
    return http.StreamedResponse(
      Stream.value(utf8.encode('{"error":"not_faked"}')),
      404,
      headers: _json,
      request: r,
    );
  }
}

class _NoUpdates implements UpdatePlatform {
  @override
  Future<PlayUpdateInfo?> checkPlayUpdate() async => null;
  @override
  Future<UpdateFlowResult> startImmediateUpdate() async =>
      UpdateFlowResult.failed;
  @override
  Future<UpdateFlowResult> startFlexibleUpdate() async =>
      UpdateFlowResult.failed;
  @override
  Future<UpdateFlowResult> completeFlexibleUpdate() async =>
      UpdateFlowResult.failed;
  @override
  Future<bool> openUrl(String url) async => false;
  @override
  Stream<void> get flexibleDownloaded => const Stream<void>.empty();
  @override
  void dispose() {}
}

/// One scenario per file: the files run as separate launches of the app, the tests of one file share its
/// globals (the Apis above, the open screens).
///
/// Runs [body] with the app started in [city] on [net]: the welcome already seen, no saved state.
Future<void> startApp(
  WidgetTester t,
  FakeNet net,
  Future<void> Function() body, {
  City city = City.athens,
  DisruptionPush Function(AppStore)? disruptions,
  Map<String, Object> initial = const {},
  int Function()? clockMs,
  AppUpdateService? updates,
}) => http.runWithClient(() async {
  SharedPreferences.setMockInitialValues({
    welcomeKey: true,
    cityKey: city.id,
    ...initial,
  });
  await loadAccents();
  final prefs = await SharedPreferences.getInstance();
  final store = AppStore(prefs, city: cityOf(prefs));
  showWelcome.value = false;
  debugLocale = greek;
  for (final c in City.values) {
    apiOf(c);
  }
  await apiOf(city).clearCache(); // one disk cache for every city: no answers from an earlier run
  await t.pumpWidget(
    CityRoot(
      store: store,
      prefs: prefs,
      disruptions: disruptions?.call(store),
      clockMs: clockMs,
      updates:
          updates ??
          AppUpdateService(
            platform: _NoUpdates(),
            packageInfo: () async =>
                throw UnsupportedError('no package info in this scenario'),
            releases: () async => const [],
            appStoreLookup: () async => null,
          ),
    ),
  );
  await body();
  if (filmed)
    await idle(t, const Duration(seconds: 3)); // the film ends on the result
}, () => net);

/// Filmed (E2E_VIDEO=1 tool/e2e.sh): each step holds a moment, so a person can follow the film.
const filmed = bool.fromEnvironment('E2E_VIDEO');
Future<void> beat(WidgetTester t) =>
    filmed ? idle(t, const Duration(milliseconds: 900)) : Future.value();

/// Pumps until [finder] shows (real time passes: the fake answers and the app's timers run), or fails.
Future<void> waitFor(
  WidgetTester t,
  Finder finder, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await t.pump(const Duration(milliseconds: 200));
    if (finder.evaluate().isNotEmpty) return beat(t);
  }
  throw TestFailure('not shown after ${timeout.inSeconds}s: $finder');
}

/// Pumps until [finder] shows nothing, or fails.
Future<void> waitGone(
  WidgetTester t,
  Finder finder, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await t.pump(const Duration(milliseconds: 200));
    if (finder.evaluate().isEmpty) return;
  }
  throw TestFailure('still shown after ${timeout.inSeconds}s: $finder');
}

Future<void> openTripAllSteps(WidgetTester t) async {
  final more = find.byKey(const ValueKey('tripMoreBtn')).hitTestable();
  await waitFor(t, more);
  await t.tap(more);
  final steps = find.byKey(const ValueKey('tripAllStepsBtn')).hitTestable();
  await waitFor(t, steps);
  await t.tap(steps);
  await waitFor(t, find.byKey(const ValueKey('tripStep0')).hitTestable());
}

Future<void> waitUntil(
  WidgetTester t,
  bool Function() ready,
  String description,
) async {
  final end = DateTime.now().add(const Duration(seconds: 20));
  while (DateTime.now().isBefore(end)) {
    await t.pump(const Duration(milliseconds: 100));
    if (ready()) return;
  }
  throw TestFailure('Timed out waiting for $description');
}

// MapLibre installs its native channel asynchronously. Wait before switching
// cities or tearing down a short scenario that just created the platform view.
Future<void> waitForMap(WidgetTester t) async {
  final screen = find.byType(MapScreen);
  await waitUntil(
    t,
    () =>
        screen.evaluate().length == 1 &&
        t.state<MapScreenState>(screen).controller != null,
    'the native map',
  );
}

Future<Finder> openCityPicker(WidgetTester t) async {
  await waitForMap(t);
  final menu = find.byTooltip('Μενού').hitTestable();
  await waitFor(t, menu);
  await t.tap(menu);
  final city = find.text('Πόλη').hitTestable();
  await waitFor(t, city);
  await t.tap(city);
  final filter = find.byWidgetPredicate(
    (w) => w is TextField && w.decoration?.hintText == 'Βρες πόλη…',
  );
  await waitFor(t, filter.hitTestable());
  final route = ModalRoute.of(t.element(filter))!;
  await waitUntil(
    t,
    () => route.animation!.isCompleted,
    'the city sheet to finish opening',
  );
  return filter;
}

/// The texts on screen, for a failure message.
String screenText() => find
    .byType(Text)
    .evaluate()
    .map(
      (e) =>
          (e.widget as Text).data ??
          (e.widget as Text).textSpan?.toPlainText() ??
          '',
    )
    .where((s) => s.isNotEmpty)
    .join(' | ');

/// Pumps for [d] of real time.
Future<void> idle(WidgetTester t, Duration d) async {
  final end = DateTime.now().add(d);
  while (DateTime.now().isBefore(end)) {
    await t.pump(const Duration(milliseconds: 200));
  }
}
