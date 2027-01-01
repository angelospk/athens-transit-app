// Regression tests for ActivePollMixin adoption in PlannerScreen (_DirectCard)
// and RouteScreen (_NextBus): 30-second live polling must pause when the app is
// backgrounded or TickerMode is disabled, resume with a single fresh fetch when
// active again, and keep non-live planner cards idle.
import 'dart:convert';

import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_sel.dart' show PlanEnd, planRequest;
import 'package:athens_transit/ui/planner_screen.dart';
import 'package:athens_transit/ui/route_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_cache.dart';

const _nowS = 1791187852;
const Pt _fromPt = (37.9755, 23.7355);
const Pt _toPt = (37.9855, 23.7455);

final _tripsMap = {
  'v': '2026-12-11',
  's': [
    ['ΑΦΕΤΗΡΙΑ', _fromPt.$1, _fromPt.$2],
    ['ΤΕΡΜΑ', _toPt.$1, _toPt.$2],
  ],
  'l': {
    '040': {
      'v1': [0, 1],
    },
  },
  'ids': ['1', '2'],
};

final _ix = TripIndex.fromJson(_tripsMap);

final PlanEnd _fromEnd = (label: 'Αφετηρία', pts: const [_fromPt]);
final PlanEnd _toEnd = (label: 'Τέρμα', pts: const [_toPt]);

const _routeSteps = [
  RouteStep(
    kind: StepKind.bus,
    line: '040',
    variant: 'v1',
    from: 'ΑΦΕΤΗΡΙΑ',
    to: 'ΤΕΡΜΑ',
    toward: 'ΤΕΡΜΑ',
    fromAt: _fromPt,
    toAt: _toPt,
    i: 0,
    j: 1,
    stops: 1,
    min: 8,
  ),
];

http.Response _jsonRes(Object body) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

class _Harness {
  _Harness({required this.store, required this.api, required this.live});

  final AppStore store;
  final Api api;
  final LiveHub live;
  int tileRequests = 0;
  int liveNotifications = 0;

  void resetCounts() {
    tileRequests = 0;
    liveNotifications = 0;
  }

  void dispose() {
    live.dispose();
    store.dispose();
  }
}

Future<_Harness> _createHarness() async {
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(await SharedPreferences.getInstance());
  late _Harness harness;
  final client = MockClient((req) async {
    final p = req.url.path;
    if (p.contains('/v1/vehicles/tiles/')) {
      harness.tileRequests++;
      return _jsonRes({
        'updated_at': _nowS,
        'next_update_at': _nowS + 10,
        'vehicles': const <Object>[],
      });
    }
    if (p.endsWith('trips.json')) return _jsonRes(_tripsMap);
    if (p.endsWith('lines.json')) {
      return _jsonRes({
        'lines': [
          {'id': '040', 'name': 'ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ'},
        ],
      });
    }
    if (p.endsWith('metro.json')) {
      return _jsonRes({
        'lines': const <String, Object>{},
        'stations': const [],
      });
    }
    if (p.contains('/v2/plan')) {
      return _jsonRes({
        'itineraries': const <Object>[],
        'lines': const <String, Object>{},
        'stops': const <String, Object>{},
      });
    }
    return http.Response('', 404);
  });
  final api = Api(
    client: client,
    cache: MemoryCache(),
    tileTtlMs: 0,
    clockMs: () => _nowS * 1000,
    monoMs: () => _nowS * 1000,
  );
  final live = LiveHub(api, clockMs: () => _nowS * 1000);
  harness = _Harness(store: store, api: api, live: live);
  live.addListener(() => harness.liveNotifications++);
  return harness;
}

Widget _appShell(
  _Harness h, {
  required bool tickerEnabled,
  required Widget home,
}) {
  return Deps(
    store: h.store,
    live: h.live,
    api: h.api,
    child: MaterialApp(
      theme: buildTheme(Brightness.light),
      locale: greek,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
      home: TickerMode(enabled: tickerEnabled, child: home),
    ),
  );
}

Future<void> _pumpMicrotasks(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _advanceFiveMinutes(WidgetTester t) async {
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(seconds: 30));
  }
}

void main() {
  tearDown(() {
    debugLocale = null;
    planRequest.value = null;
  });

  group('RouteScreen _NextBus ActivePollMixin', () {
    void setPhoneViewport(WidgetTester t) {
      t.view.physicalSize = const Size(1080, 2600);
      t.view.devicePixelRatio = 2.75;
      addTearDown(t.view.reset);
    }

    testWidgets(
      'pauses under AppLifecycleState.paused for 5 minutes and resumes with a fresh fetch',
      (t) async {
        debugLocale = greek;
        setPhoneViewport(t);
        final h = await _createHarness();
        addTearDown(() {
          t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
          h.dispose();
        });

        await t.pumpWidget(
          _appShell(
            h,
            tickerEnabled: true,
            home: RouteScreen(
              ix: _ix,
              steps: _routeSteps,
              from: _fromEnd,
              to: _toEnd,
              live: true,
            ),
          ),
        );
        await _pumpMicrotasks(t);
        expect(h.tileRequests, 9);
        expect(h.liveNotifications, greaterThan(0));

        h.resetCounts();
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await t.pump();

        await _advanceFiveMinutes(t);
        expect(h.tileRequests, 0);
        expect(h.liveNotifications, 0);

        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await _pumpMicrotasks(t);
        expect(h.tileRequests, 9);
        expect(h.liveNotifications, greaterThan(0));

        h.resetCounts();
        await t.pump(const Duration(seconds: 30));
        await _pumpMicrotasks(t);
        expect(h.tileRequests, 9);
        expect(h.liveNotifications, greaterThan(0));
      },
    );

    testWidgets(
      'pauses under TickerMode(enabled: false) for 5 minutes and resumes without double-fetching',
      (t) async {
        debugLocale = greek;
        setPhoneViewport(t);
        final h = await _createHarness();
        addTearDown(h.dispose);

        final screen = RouteScreen(
          ix: _ix,
          steps: _routeSteps,
          from: _fromEnd,
          to: _toEnd,
          live: true,
        );

        await t.pumpWidget(_appShell(h, tickerEnabled: true, home: screen));
        await _pumpMicrotasks(t);
        expect(h.tileRequests, 9);

        await t.pumpWidget(_appShell(h, tickerEnabled: false, home: screen));
        await _pumpMicrotasks(t);
        h.resetCounts();

        await _advanceFiveMinutes(t);
        expect(h.tileRequests, 0);
        expect(h.liveNotifications, 0);

        await t.pumpWidget(_appShell(h, tickerEnabled: true, home: screen));
        await _pumpMicrotasks(t);
        expect(
          h.tileRequests,
          9,
          reason: 'resume should trigger exactly one 3x3 tile fetch, not double-fetch',
        );
        expect(h.liveNotifications, greaterThan(0));

        h.resetCounts();
        await t.pump(const Duration(seconds: 30));
        await _pumpMicrotasks(t);
        expect(h.tileRequests, 9);
      },
    );

    testWidgets(
      'skips initial load when mounted with TickerMode(enabled: false) until enabled',
      (t) async {
        debugLocale = greek;
        setPhoneViewport(t);
        final h = await _createHarness();
        addTearDown(h.dispose);

        final screen = RouteScreen(
          ix: _ix,
          steps: _routeSteps,
          from: _fromEnd,
          to: _toEnd,
          live: true,
        );

        await t.pumpWidget(_appShell(h, tickerEnabled: false, home: screen));
        await _pumpMicrotasks(t);
        await t.pump(const Duration(minutes: 1));
        expect(h.tileRequests, 0);
        expect(h.liveNotifications, 0);

        await t.pumpWidget(_appShell(h, tickerEnabled: true, home: screen));
        await _pumpMicrotasks(t);
        expect(h.tileRequests, 9);
        expect(h.liveNotifications, greaterThan(0));
      },
    );
  });

  group('PlannerScreen _DirectCard ActivePollMixin', () {
    testWidgets(
      'pauses under AppLifecycleState.paused for 5 minutes and resumes with a fresh fetch',
      (t) async {
        debugLocale = greek;
        final h = await _createHarness();
        addTearDown(() {
          t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
          h.dispose();
        });

        planRequest.value = (from: _fromEnd, to: _toEnd);
        await t.pumpWidget(
          _appShell(
            h,
            tickerEnabled: true,
            home: const Scaffold(body: PlannerScreen()),
          ),
        );
        await _pumpMicrotasks(t);
        expect(find.text('040'), findsWidgets);
        expect(h.tileRequests, 9);
        expect(h.liveNotifications, greaterThan(0));

        h.resetCounts();
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await t.pump();

        await _advanceFiveMinutes(t);
        expect(h.tileRequests, 0);
        expect(h.liveNotifications, 0);

        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await _pumpMicrotasks(t);
        expect(h.tileRequests, 9);
        expect(h.liveNotifications, greaterThan(0));

        h.resetCounts();
        await t.pump(const Duration(seconds: 30));
        await _pumpMicrotasks(t);
        expect(h.tileRequests, 9);
        expect(h.liveNotifications, greaterThan(0));
      },
    );

    testWidgets(
      'pauses under TickerMode(enabled: false) for 5 minutes and resumes without double-fetching',
      (t) async {
        debugLocale = greek;
        final h = await _createHarness();
        addTearDown(h.dispose);

        planRequest.value = (from: _fromEnd, to: _toEnd);
        const home = Scaffold(body: PlannerScreen());

        await t.pumpWidget(_appShell(h, tickerEnabled: true, home: home));
        await _pumpMicrotasks(t);
        expect(find.text('040'), findsWidgets);
        expect(h.tileRequests, 9);

        await t.pumpWidget(_appShell(h, tickerEnabled: false, home: home));
        await _pumpMicrotasks(t);
        h.resetCounts();

        await _advanceFiveMinutes(t);
        expect(h.tileRequests, 0);
        expect(h.liveNotifications, 0);

        await t.pumpWidget(_appShell(h, tickerEnabled: true, home: home));
        await _pumpMicrotasks(t);
        expect(
          h.tileRequests,
          9,
          reason: 'resume should trigger exactly one 3x3 tile fetch, not double-fetch',
        );
        expect(h.liveNotifications, greaterThan(0));

        h.resetCounts();
        await t.pump(const Duration(seconds: 30));
        await _pumpMicrotasks(t);
        expect(h.tileRequests, 9);
      },
    );

    testWidgets(
      'skips initial load when mounted with TickerMode(enabled: false) until enabled',
      (t) async {
        debugLocale = greek;
        final h = await _createHarness();
        addTearDown(h.dispose);

        planRequest.value = (from: _fromEnd, to: _toEnd);
        const home = Scaffold(body: PlannerScreen());

        await t.pumpWidget(_appShell(h, tickerEnabled: false, home: home));
        await _pumpMicrotasks(t);
        expect(find.text('040'), findsWidgets);
        await t.pump(const Duration(minutes: 1));
        expect(h.tileRequests, 0);
        expect(h.liveNotifications, 0);

        await t.pumpWidget(_appShell(h, tickerEnabled: true, home: home));
        await _pumpMicrotasks(t);
        expect(h.tileRequests, 9);
        expect(h.liveNotifications, greaterThan(0));
      },
    );

    testWidgets(
      'non-live _DirectCard (later departure) stays idle across pause and resume',
      (t) async {
        debugLocale = greek;
        final h = await _createHarness();
        addTearDown(() {
          t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
          h.dispose();
        });

        planRequest.value = (from: _fromEnd, to: _toEnd);
        const home = Scaffold(body: PlannerScreen());

        await t.pumpWidget(_appShell(h, tickerEnabled: true, home: home));
        await _pumpMicrotasks(t);
        expect(find.text('040'), findsWidgets);
        expect(h.tileRequests, 9);

        // Switch planner to «Αργότερα» with tomorrow selected so live == false.
        await t.tap(find.text('Αργότερα'));
        await _pumpMicrotasks(t);
        await t.tap(find.text('Αύριο'));
        await _pumpMicrotasks(t);
        final ok = MaterialLocalizations.of(t.element(find.byType(AlertDialog)))
            .okButtonLabel;
        await t.tap(find.text(ok));
        await _pumpMicrotasks(t);

        h.resetCounts();

        // Pause and resume both lifecycle and TickerMode: non-live card must remain idle.
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await t.pump();
        await t.pumpWidget(_appShell(h, tickerEnabled: false, home: home));
        await t.pump(const Duration(minutes: 1));

        await t.pumpWidget(_appShell(h, tickerEnabled: true, home: home));
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await _pumpMicrotasks(t);
        await _advanceFiveMinutes(t);

        expect(h.tileRequests, 0);
        expect(h.liveNotifications, 0);
      },
    );
  });
}
