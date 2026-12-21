import 'dart:convert';

import 'package:athens_transit/background/trip_bg.dart';
import 'package:athens_transit/core/board.dart';
import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/core/trip_run.dart';
import 'package:athens_transit/core/trip_bus.dart' show TripBusWatch;
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/app_localizations_en.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/trip_focus.dart';
import 'package:athens_transit/ui/vehicle_screen.dart';
import 'package:athens_transit/ui/widgets.dart' show Deps;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_cache.dart';

final _start = DateTime.utc(2026, 12, 10, 8).millisecondsSinceEpoch ~/ 1000;
final _l = AppLocalizationsEn();
const _schedule = {
  'date': '2026-12-10',
  'directions': [
    {
      'headsign': 'Change here',
      'departures': [
        {'t': '10:02'},
        {'t': '10:10'},
      ],
    },
  ],
};

// Synthetic stops on a northbound street, expressed in metres from the first boarding stop.
Pt _at(double metres) => (38 + metres / 111195, 23.7);

final PlanEnd _from = (label: 'Home', pts: [_at(-200)]);
final PlanEnd _to = (label: 'Destination', pts: [_at(2450)]);
final _steps = [
  RouteStep(
    kind: StepKind.walk,
    from: '',
    to: 'First stop',
    toAt: _at(0),
    min: 1,
  ),
  RouteStep(
    kind: StepKind.bus,
    line: '040',
    variant: 'out',
    i: 1,
    j: 3,
    from: 'First stop',
    to: 'Change here',
    fromAt: _at(0),
    toAt: _at(1000),
    min: 3,
    wait: 2,
  ),
  RouteStep(
    kind: StepKind.walk,
    from: 'Change here',
    to: 'Second stop',
    fromAt: _at(1000),
    toAt: _at(1250),
    min: 2,
  ),
  RouteStep(
    kind: StepKind.bus,
    line: '550',
    from: 'Second stop',
    to: 'Last stop',
    fromAt: _at(1250),
    toAt: _at(2200),
    min: 3,
    wait: 1,
  ),
  RouteStep(
    kind: StepKind.walk,
    from: 'Last stop',
    to: '',
    fromAt: _at(2200),
    min: 2,
  ),
];

final _staticJson = {
  'id': '040',
  'variants': {
    'out': {
      'headsign': 'Terminus - Change here',
      'shape': [_at(-252), _at(1000)].map((p) => [p.$1, p.$2]).toList(),
      'stops': ['terminus', 'board', 'middle', 'alight'],
    },
  },
  'stops': {
    for (final (id, name, metres) in [
      ('terminus', 'Terminus', -252.0),
      ('board', 'First stop', 0.0),
      ('middle', 'Middle', 500.0),
      ('alight', 'Change here', 1000.0),
    ])
      id: {'name': name, 'lat': _at(metres).$1, 'lon': _at(metres).$2},
  },
};

Vehicle _bus(
  int now,
  double metres, {
  String id = 'rider-bus',
  String next = 'middle',
  String variant = 'out',
}) => Vehicle(
  id: id,
  lat: _at(metres).$1,
  lon: _at(metres).$2,
  positionAt: now,
  variant: variant,
  nextStopId: next,
);

LineLive _line(int now, List<Vehicle> vehicles) => LineLive(
  line: '040',
  updatedAt: now,
  nextUpdateAt: now + 30,
  vehicles: vehicles,
);

Future<void> _show(
  WidgetTester tester,
  Widget content, {
  required Api api,
  required LiveHub hub,
}) async {
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(await SharedPreferences.getInstance());
  addTearDown(hub.dispose);
  await tester.pumpWidget(
    Deps(
      api: api,
      live: hub,
      store: store,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: content),
      ),
    ),
  );
  await tester.pump();
}

class _ForegroundReplay {
  _ForegroundReplay(this.tester, {required this.online});
  final WidgetTester tester;
  final bool online;
  int seconds = 0;
  double metres = -200;
  late final ActiveTrip trip;
  late final LiveHub hub;
  int get now => _start + seconds;

  Future<void> start() async {
    final api = Api(
      cache: MemoryCache(),
      clockMs: () => now * 1000,
      client: MockClient((request) async {
        if (!online) {
          throw http.ClientException('Simulated offline', request.url);
        }
        return http.Response('{}', 404);
      }),
    );
    api.net.value = online;
    await api.writeSaved('sched_040_2026-12-10', _schedule);
    hub = LiveHub(api, clockMs: () => now * 1000);
    hub.statics['040'] = LineStatic.fromJson(_staticJson);
    trip = ActiveTrip(
      from: _from,
      to: _to,
      steps: _steps,
      nowS: now,
      id: 'foreground-replay',
      live: online,
      background: false,
    )..alightMuted = true;
    await _show(
      tester,
      TripFocusOverlay(
        trip: trip,
        onFocusPoint: (_) {},
        onFitTrip: () {},
        onStop: () {},
        locate: () async => _at(metres),
        nowS: () => now,
      ),
      api: api,
      hub: hub,
    );
  }

  Future<void> fix(int at, double position) async {
    seconds = at;
    metres = position;
    // Each fix wakes one production poll. The injected clock supplies its replay timestamp.
    await tester.pump(const Duration(seconds: 10));
    await tester.pump();
  }

  void expectStage(int leg, TripPhase phase) => expect(
    (trip.run.leg, trip.run.phase),
    (leg, phase),
    reason: 'At +${seconds}s',
  );
}

void main() {
  setUp(() => onBus.value = null);
  tearDown(() => onBus.value = null);

  testWidgets(
    '#58 co-motion switches the open vehicle card to choosing an alighting stop',
    (tester) async {
      final api = Api(
        cache: MemoryCache(),
        client: MockClient(
          (request) async => request.url.path.endsWith('/lines/040.json')
              ? http.Response(jsonEncode(_staticJson), 200)
              : http.Response('{}', 404),
        ),
      );
      var now = _start;
      final hub = LiveHub(api, clockMs: () => now * 1000);
      hub.lives['040'] = _line(now, [_bus(now, -90, next: 'board')]);
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await _show(
        tester,
        VehiclePanel(
          line: '040',
          vehicleId: 'rider-bus',
          stop: const StopRef(
            name: 'First stop',
            lat: 38,
            lon: 23.7,
            lines: ['040'],
            stopId: 'board',
          ),
          scroll: scroll,
        ),
        api: api,
        hub: hub,
      );

      void expectWaiting() {
        expect(find.text(_l.vehicleLeaveShort), findsOneWidget);
        expect(find.text(_l.vehiclePickAlight), findsNothing);
      }

      expectWaiting();
      // Exercise the map's real matcher, then publish its result at the map-to-card notifier boundary.
      final phone = <Fix>[];
      final tracks = <String, List<Fix>>{'040|rider-bus': [], '040|other': []};
      for (var elapsed = 0; elapsed <= 60; elapsed += 15) {
        now = _start + elapsed;
        final position = elapsed * 3.0;
        phone.add((t: now, at: _at(position)));
        tracks['040|rider-bus']!.add((t: now, at: _at(position + 10)));
        // The bus briefly closest to the phone still has the worse full track.
        tracks['040|other']!.add((
          t: now,
          at: _at(position + (elapsed == 60 ? 2 : 25)),
        ));
        hub.lives['040'] = _line(now, [_bus(now, position + 10)]);
        onBus.value = boardedOn(phone, tracks);
        await tester.pump();
        if (elapsed < 60) expectWaiting();
      }

      expect(onBus.value, '040|rider-bus');
      expect(find.text(_l.vehicleOnBoard), findsOneWidget);
      expect(find.text(_l.vehiclePickAlight), findsOneWidget);
      expect(find.text(_l.vehicleLeaveShort), findsNothing);
      expect(find.text(_l.vehicleChangeAlight), findsNothing);
      // A boarding match for a different vehicle must not switch this card.
      onBus.value = '040|other';
      await tester.pump();
      expectWaiting();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final online in [true, false]) {
    testWidgets(
      '#60 foreground GPS completes a two-bus transfer ${online ? 'online' : 'offline'} without taps',
      (tester) async {
        final replay = _ForegroundReplay(tester, online: online);
        await replay.start();
        await replay.fix(30, -85);
        replay.expectStage(0, TripPhase.walk);
        await replay.fix(60, 0);
        replay.expectStage(1, TripPhase.wait);

        for (
          var elapsed = 120;
          elapsed <= (online ? 180 : 140);
          elapsed += 10
        ) {
          final metres = (elapsed - 120) * (online ? 3.2 : 7.0);
          if (online) {
            replay.hub.lives['040'] = _line(_start + elapsed, [
              _bus(_start + elapsed, metres + 10),
            ]);
          }
          await replay.fix(elapsed, metres);
          replay.expectStage(
            1,
            elapsed == (online ? 180 : 140) ? TripPhase.ride : TripPhase.wait,
          );
        }
        expect(find.text(_l.routeGetOff('Change here')), findsOneWidget);
        expect(replay.trip.bus, online ? '1|rider-bus' : null);

        await replay.fix(290, 900);
        replay.expectStage(1, TripPhase.ride);
        if (online) {
          replay.hub.lives['040'] = _line(_start + 310, [
            _bus(_start + 310, 1190),
          ]);
        }
        await replay.fix(310, 1000);
        replay.expectStage(2, TripPhase.walk);
        expect(replay.trip.activeBusLine, '550');
        await replay.fix(400, 1170);
        replay.expectStage(2, TripPhase.walk);
        await replay.fix(440, 1250);
        replay.expectStage(3, TripPhase.wait);
        if (!online) {
          // A GPS spike during the transfer wait must not look like driving off.
          for (final (elapsed, metres) in [
            (450, 1258.0),
            (460, 1228.0),
            (470, 1300.0),
            (480, 1245.0),
          ]) {
            await replay.fix(elapsed, metres);
            replay.expectStage(3, TripPhase.wait);
            expect(replay.trip.run.missed, isFalse);
          }
        }
        await replay.fix(490, 1250);
        await replay.fix(500, 1320);
        replay.expectStage(3, TripPhase.wait);
        await replay.fix(510, 1390);
        replay.expectStage(3, TripPhase.ride);
        await replay.fix(660, 2200);
        replay.expectStage(4, TripPhase.walk);
        await replay.fix(780, 2450);
        replay.expectStage(4, TripPhase.arrived);
        expect(find.text(_l.tripArrived), findsOneWidget);
        expect(
          replay.trip.run.fired.where((key) => key.endsWith(':transfer')),
          ['1:transfer'],
        );
        expect(replay.trip.run.boarding, isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  test('#60 movement on a street shared by two variants cannot identify the planned bus', () {
    final trip = ActiveTrip(from: _from, to: _to, steps: _steps, nowS: _start);
    final step = _steps[1], leg = trip.plan.legs[1];
    final variants = _staticJson['variants'] as Map;
    final st = LineStatic.fromJson({
      ..._staticJson,
      'variants': {...variants, 'alternate': variants['out']},
    });
    final watch = TripBusWatch();
    for (var elapsed = 0; elapsed <= 30; elapsed += 10) {
      final now = leg.departAt + elapsed;
      final metres = elapsed * 5.0;
      final observation = watch.observe(
        step,
        leg,
        now: now,
        fix: (t: now, at: _at(metres)),
        st: st,
        live: _line(now, [
          _bus(now, metres + 10, id: 'alternate-bus', variant: 'alternate'),
        ]),
      );
      expect(observation, (
        boarded: false,
        vehicle: null,
        passed: false,
        holdWait: true,
      ));
    }
    final now = leg.departAt + 40;
    final noFeed = watch.observe(
      step,
      leg,
      now: now,
      fix: (t: now, at: _at(200)),
      st: st,
    );
    expect(
      noFeed.boarded,
      isTrue,
      reason: 'sustained motion is sufficient for the offline estimate',
    );
    expect(noFeed.vehicle, isNull);
  });

  testWidgets('#97 walking away from the stop keeps the foreground waiting', (
    tester,
  ) async {
    final replay = _ForegroundReplay(tester, online: false);
    await replay.start();
    await replay.fix(60, 0);
    await replay.fix(100, -80);
    await replay.fix(150, -180);
    await replay.fix(190, -240);
    replay.expectStage(1, TripPhase.wait);
    await replay.fix(200, -260);
    replay.expectStage(1, TripPhase.wait);
    expect(onBus.value, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    '#98 a late bus stays upcoming until it passes the waiting rider',
    (tester) async {
      final replay = _ForegroundReplay(tester, online: true);
      await replay.start();
      await replay.fix(60, 0);
      for (var elapsed = 70; elapsed <= 450; elapsed += 10) {
        final now = _start + elapsed;
        replay.hub.lives['040'] = _line(now, [
          _bus(now, -120, id: 'late', next: 'board'),
        ]);
        await replay.fix(elapsed, 0);
        replay.expectStage(1, TripPhase.wait);
        expect(
          replay.trip.run.missed,
          isFalse,
          reason: 'The delayed bus is still upstream at +${elapsed}s',
        );
      }
      replay.hub.lives['040'] = _line(_start + 460, [
        _bus(_start + 460, 45, id: 'late'),
        _bus(_start + 460, -120, id: 'next', next: 'board'),
      ]);
      await replay.fix(460, 0);
      expect(replay.trip.run.missed, isTrue);
      expect(
        find.text(
          _l.tripCardMissedNext('040', _l.countdown(29, estimated: true)),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('tripReplanBtn')), findsOneWidget);
      replay.hub.api.net.value = false;
      await replay.fix(470, 0);
      expect(find.byKey(const ValueKey('tripReplanBtn')), findsNothing);
      expect(
        find.text(
          _l.tripCardMissedNext('040', _l.countdown(190, estimated: true)),
        ),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    '#99 an explicit tap sends the missed stop and original destination to the planner',
    (tester) async {
      final replay = _ForegroundReplay(tester, online: true);
      await replay.start();
      addTearDown(() => planRequest.value = null);
      await replay.fix(60, 0);
      replay.trip.run = replay.trip.run.copyWith(missed: true);
      await replay.fix(200, 30);
      expect(planRequest.value, isNull);
      final button = find.byKey(const ValueKey('tripReplanBtn'));
      expect(button, findsOneWidget);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
      expect(planRequest.value?.from?.pts, [_at(0)]);
      expect(planRequest.value?.to, _to);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test('#60 background boarding primitives carry the matched vehicle through alighting and into the transfer', () {
    final trip = ActiveTrip(
      from: _from,
      to: _to,
      steps: _steps,
      nowS: _start,
      id: 'background-replay',
    );
    final watch = BoardWatch();
    final st = LineStatic.fromJson(_staticJson);
    var run = tripStep(
      trip.plan,
      trip.run,
      TripTick(now: _start + 60, me: _at(0)),
    ).run;
    expect((run.leg, run.phase), (1, TripPhase.wait));

    String? matched;
    for (var elapsed = 0; elapsed <= 60; elapsed += 10) {
      final now = _start + 180 + elapsed;
      final metres = elapsed * 3.0;
      matched = watch.add(now, _at(metres), [
        _bus(now, metres + 10),
        _bus(now, metres + 100, id: 'other'),
      ]);
      run = tripStep(
        trip.plan,
        run,
        TripTick(now: now, me: _at(metres), onLine: matched != null),
      ).run;
      expect(run.phase, elapsed < 60 ? TripPhase.wait : TripPhase.ride);
    }
    expect(matched, 'rider-bus');

    final now = _start + 360;
    final near = _line(now, [_bus(now, 970, next: 'alight')]);
    expect(
      stepStopsLeft(_steps[1], matched!, nowS: now, st: st, live: near),
      1,
    );
    expect(stillOnBus(matched, _at(1000), near, now), isTrue);
    run = tripStep(
      trip.plan,
      run,
      TripTick(
        now: now,
        me: _at(1000),
        onLine: stillOnBus(matched, _at(1000), near, now),
      ),
    ).run;
    expect(
      run.phase,
      TripPhase.ride,
      reason: 'Reaching the stop with the tracked bus still beside the phone does not alight',
    );

    final away = _line(now + 20, [_bus(now + 20, 1180)]);
    final off = tripStep(
      trip.plan,
      run,
      TripTick(
        now: now + 20,
        me: _at(1000),
        onLine: stillOnBus(matched, _at(1000), away, now + 20),
      ),
    );
    expect((off.run.leg, off.run.phase), (2, TripPhase.walk));
    expect(off.moments, [TripMoment.transfer]);
    final tick = TripTick(now: now + 20);
    expect(
      tripCardText(_l, SavedTrip.of(trip, city: 'athens'), off.run, tick).title,
      contains(_l.tripCardChange('550')),
    );
  });

  test('#97 background wait requires fresh, sustained movement in the route direction', () {
    final trip = ActiveTrip(from: _from, to: _to, steps: _steps, nowS: _start);
    final step = _steps[1], leg = trip.plan.legs[1];
    final st = LineStatic.fromJson(_staticJson);
    for (final points in [
      [0.0, -70.0, -160.0, -260.0], // fast in the wrong direction
      [
        0.0,
        25.0,
        50.0,
        75.0,
        100.0,
        125.0,
        150.0,
        175.0,
        200.0,
        225.0,
        250.0,
        275.0,
      ],
    ]) {
      final watch = TripBusWatch();
      for (final (i, metres) in points.indexed) {
        final t = leg.departAt + i * 10;
        expect(
          watch
              .observe(step, leg, now: t, fix: (t: t, at: _at(metres)), st: st)
              .boarded,
          isFalse,
        );
      }
    }

    final watch = TripBusWatch();
    for (final (i, metres) in [0.0, 60.0, 120.0].indexed) {
      final t = leg.departAt + i * 10;
      expect(
        watch
            .observe(step, leg, now: t, fix: (t: t, at: _at(metres)), st: st)
            .boarded,
        i == 2,
      );
    }
    final now = leg.departAt + 70;
    final stale = watch.observe(
      step,
      leg,
      now: now,
      fix: (t: now - 31, at: _at(300)),
      st: st,
    );
    expect(stale.boarded, isFalse);
    expect(stale.holdWait, isTrue);
  });

  test(
    '#97 a moving forecast from one vehicle fix cannot establish boarding',
    () {
      final trip = ActiveTrip(
        from: _from,
        to: _to,
        steps: _steps,
        nowS: _start,
      );
      final step = _steps[1], leg = trip.plan.legs[1];
      final watch = TripBusWatch();
      final bus = Vehicle(
        id: 'frozen',
        variant: 'out',
        lat: _at(0).$1,
        lon: _at(0).$2,
        positionAt: leg.departAt,
        speed: 4,
        path: [_at(0), _at(1000)],
      );
      for (var elapsed = 0; elapsed <= 70; elapsed += 10) {
        final now = leg.departAt + elapsed;
        final fix = (t: now, at: _at(elapsed * 4.0));
        expect(
          watch
              .observe(step, leg, now: now, fix: fix, live: _line(now, [bus]))
              .boarded,
          isFalse,
        );
      }
    },
  );

  test(
    '#98 background card shows the next departure after observed passage',
    () {
      final trip = ActiveTrip(
        from: _from,
        to: _to,
        steps: _steps,
        nowS: _start,
        id: 'missed-replay',
      );
      final st = LineStatic.fromJson(_staticJson);
      final watch = TripBusWatch();
      final step = _steps[1], leg = trip.plan.legs[1];
      var run = const TripRun(leg: 1, phase: TripPhase.wait);
      for (var elapsed = -10; elapsed <= 70; elapsed += 10) {
        final now = leg.departAt + elapsed;
        final live = elapsed <= 60
            ? _line(now, [
                _bus(
                  now,
                  elapsed < 50 ? -120 : 45,
                  id: 'late',
                  next: elapsed < 50 ? 'board' : 'middle',
                ),
                _bus(now, -240, id: 'next', next: 'board'),
              ])
            : null;
        final fix = (t: now, at: _at(0));
        final observed = watch.observe(
          step,
          leg,
          now: now,
          fix: fix,
          st: st,
          live: live,
        );
        final eta = stepBusEta(
          step,
          nowS: now,
          st: st,
          live: live,
          schedule: _schedule,
        );
        final tick = TripTick(
          now: now,
          me: fix.at,
          busPassed: observed.passed,
          busEtaS: eta,
        );
        final result = tripStep(trip.plan, run, tick);
        run = result.run;
        expect(run.phase, TripPhase.wait);
        expect(run.missed, elapsed >= 50);
        expect(result.moments.contains(TripMoment.missed), elapsed == 50);
        if (!run.missed) continue;
        expect(eta, live != null ? 57 : 410);
        final card = tripCardText(
          _l,
          SavedTrip.of(trip, city: 'athens'),
          run,
          tick,
        );
        expect(card.title, _l.tripCardMissedNext('040', _l.countdown(eta!)));
      }
    },
  );

  test(
    '#98 elapsed time and stale location do not establish that a bus passed',
    () {
      final trip = ActiveTrip(
        from: _from,
        to: _to,
        steps: _steps,
        nowS: _start,
      );
      final step = _steps[1], leg = trip.plan.legs[1];
      final st = LineStatic.fromJson(_staticJson);
      final watch = TripBusWatch();
      final now = leg.departAt + 250;
      final near = _line(now, [_bus(now, -40, next: 'board')]);
      expect(
        watch
            .observe(
              step,
              leg,
              now: now,
              fix: (t: now, at: _at(0)),
              st: st,
              live: near,
            )
            .passed,
        isFalse,
      );
      final past = _line(now + 40, [_bus(now + 40, 80)]);
      expect(
        watch
            .observe(
              step,
              leg,
              now: now + 40,
              fix: (t: now, at: _at(0)),
              st: st,
              live: past,
            )
            .passed,
        isFalse,
      );
      expect(
        watch
            .observe(
              step,
              leg,
              now: now + 50,
              fix: (t: now + 50, at: _at(0)),
              st: st,
            )
            .passed,
        isFalse,
      );
    },
  );
}
