// #60, background trip mode: the saved trip and its round trip, the card's text for every stage (minutes first,
// where the bus goes, long names under the title), the moments' text, the next bus live or from the stored
// timetable (a missed bus offline too), and the app's side: start, sync with «Επόμενο», the card's tap, stop.
import 'dart:async';

import 'trip_focus_test.dart' show openTripAllSteps;

import 'dart:convert';
import 'dart:isolate';
import 'dart:io';

import 'package:athens_transit/background/trip_bg.dart';
import 'package:athens_transit/background/trip_lock.dart';
import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/metro_exits.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/core/trip_run.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/trip_focus.dart';
import 'package:athens_transit/ui/widgets.dart' show Deps, titleCase;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

// A street due north: 0.001° of latitude is ~111 m.
Pt north(double m) => (38.0 + m / 111195.0, 23.7);

final PlanEnd _from = (label: 'Σπίτι', pts: [north(-300)]);
final PlanEnd _to = (label: 'ΠΛΑΤΕΙΑ', pts: [north(5000)]);

// Walk to Σύνταγμα, the 040 to Ομόνοια, walk to the station, down to the platform, M2, the way out, walk on.
final _steps = [
  RouteStep(
    kind: StepKind.walk,
    from: '',
    to: 'ΣΥΝΤΑΓΜΑ',
    toAt: north(0),
    min: 4,
  ),
  RouteStep(
    kind: StepKind.bus,
    line: '040',
    variant: 'v1',
    from: 'ΣΥΝΤΑΓΜΑ',
    to: 'ΟΜΟΝΟΙΑ',
    toward: 'ΑΚΑΔΗΜΙΑ - ΠΕΙΡΑΙΑΣ',
    fromAt: north(500),
    toAt: north(1500),
    i: 1,
    j: 3,
    stops: 2,
    min: 10,
    wait: 3,
  ),
  RouteStep(
    kind: StepKind.walk,
    from: 'ΟΜΟΝΟΙΑ',
    to: 'ΟΜΟΝΟΙΑ',
    fromAt: north(1500),
    toAt: north(1600),
    min: 2,
  ),
  RouteStep(
    kind: StepKind.walk,
    from: 'ΟΜΟΝΟΙΑ',
    to: 'ΟΜΟΝΟΙΑ',
    fromAt: north(1600),
    toAt: north(1600),
    min: 1,
    entry: true,
  ),
  RouteStep(
    kind: StepKind.metro,
    line: 'M2',
    from: 'ΟΜΟΝΟΙΑ',
    to: 'ΣΥΝΤΑΓΜΑ',
    fromAt: north(1600),
    toAt: north(3000),
    min: 4,
    wait: 2,
  ),
  RouteStep(
    kind: StepKind.walk,
    from: 'ΣΥΝΤΑΓΜΑ',
    to: 'ΣΥΝΤΑΓΜΑ',
    fromAt: north(3000),
    toAt: north(3000),
    min: 2,
    exit: true,
  ),
  RouteStep(
    kind: StepKind.walk,
    from: 'ΣΥΝΤΑΓΜΑ',
    to: '',
    fromAt: north(3000),
    min: 3,
  ),
];
// Leg times from 1000: walk 1000-1240, the 040 at 1420 to 2020, walk 2020-2140, platform 2140-2200, M2 at
// 2320 to 2560, way out 2560-2680, walk 2680-2860.

SavedTrip _trip({List<RouteStep>? steps, TripRun? run}) => SavedTrip(
  id: 't1',
  city: 'athens',
  from: _from,
  to: _to,
  steps: steps ?? _steps,
  startS: 1000,
  run: run ?? const TripRun(leg: 0, phase: TripPhase.walk),
  exits: const [null, null, null, 'Πλατεία Ομονοίας', null, 'Ερμού', null],
  draw: TripDraw(
    const {'type': 'FeatureCollection', 'features': <Object>[]},
    [north(0), north(3000)],
  ),
);

// Line 040 on the same street: stops every 500 m from Σύνταγμα's side.
final _st = LineStatic(
  id: '040',
  variants: {
    'v1': Variant(
      headsign: 'ΑΚΑΔΗΜΙΑ - ΠΕΙΡΑΙΑΣ',
      direction: 0,
      shape: [north(0), north(2000)],
      stops: const ['s0', 's1', 's2', 's3', 's4'],
    ),
  },
  stops: {
    for (var k = 0; k < 5; k++)
      's$k': StopInfo(
        name: 'S$k',
        lat: north(k * 500.0).$1,
        lon: north(k * 500.0).$2,
      ),
  },
);

// 10:00:00 in Athens (December: UTC+2).
final _tenS = DateTime.utc(2026, 12, 10, 8).millisecondsSinceEpoch ~/ 1000;

Map<String, dynamic> _sched(List<String> times) => {
  'date': '2026-12-10',
  'directions': [
    {
      'headsign': 'ΠΕΙΡΑΙΑΣ',
      'departures': [
        for (final t in times) {'t': t},
      ],
    },
  ],
};

class _Ops implements TripBgOps {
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

void main() {
  final l = lookupAppLocalizations(greek);
  String tc(String s) => titleCase(s);

  group('the saved trip', () {
    test('goes to JSON and back with its steps, ends, run, exits and draw', () {
      final t = _trip(
        run: TripRun(
          leg: 1,
          phase: TripPhase.wait,
          fired: const {'0:leaveNow'},
          missed: true,
        ),
      ).copyWith(bus: '1|b9', arrivedAt: 77);
      final back = SavedTrip.fromJson(t.toJson())!;
      expect(back.toJson(), t.toJson());
      expect(
        (back.run.leg, back.run.phase, back.run.missed),
        (1, TripPhase.wait, true),
      );
      expect(back.run.fired, {'0:leaveNow'});
      expect(back.steps[1].toward, 'ΑΚΑΔΗΜΙΑ - ΠΕΙΡΑΙΑΣ');
      expect(
        (
          back.steps[1].i,
          back.steps[1].j,
          back.steps[3].entry,
          back.steps[5].exit,
        ),
        (1, 3, true, true),
      );
      expect(back.exits[5], 'Ερμού');
      expect(back.draw!.points, [north(0), north(3000)]);
      expect(
        [for (final g in back.plan.legs) (g.departAt, g.arriveAt)],
        [for (final g in t.plan.legs) (g.departAt, g.arriveAt)],
      );
      expect(back.plan.legs[1].departAt, 1420);
    });

    test(
      'mute survives saved-trip JSON and restore; old trips start audible',
      () {
        final saved = _trip().copyWith(
          alightMuted: true,
          alertsChangedAt: 12345,
        );
        final restored = SavedTrip.fromJson(saved.toJson())!.toActive();
        expect((restored.alightMuted, restored.alertsChangedAt), (true, 12345));
        final old = _trip().toJson()
          ..remove('alightMuted')
          ..remove('alertsChangedAt');
        final back = SavedTrip.fromJson(old)!;
        expect((back.alightMuted, back.alertsChangedAt), (false, 0));
      },
    );

    test('a broken save is no trip', () {
      expect(SavedTrip.fromJson({'id': 'x'}), isNull);
      expect(SavedTrip.fromJson('nonsense'), isNull);
    });

    test('toActive is trip focus mode where the trip is', () {
      final a = _trip(run: const TripRun(leg: 2, phase: TripPhase.walk))
          .toActive();
      expect(
        (a.id, a.run.leg, a.currentLegIndex.value, a.plan.departAt),
        ('t1', 2, 2, 1000),
      );
      expect(a.steps.length, 7);
    });

    test(
      'a trip long past its arrival is left over; one that arrived is not',
      () {
        final t = _trip();
        expect(tripLeftOver(t, 2860 + 1000), isFalse);
        expect(tripLeftOver(t, 2860 + 4000), isTrue);
        expect(
          tripLeftOver(
            _trip(run: const TripRun(leg: 6, phase: TripPhase.arrived)),
            99999,
          ),
          isFalse,
        );
      },
    );
  });

  group('the card', () {
    TripCardText card(TripRun r, int now, {int? bus, SavedTrip? trip}) =>
        tripCardText(l, trip ?? _trip(), r, TripTick(now: now, busEtaS: bus));

    test('walk: minutes first, where to, and the bus after it', () {
      final c = card(const TripRun(leg: 0, phase: TripPhase.walk), 1000);
      expect(c.title, '4′ · ${l.routeWalkTo(tc('ΣΥΝΤΑΓΜΑ'))}');
      expect(c.text, 'το 040 σε 7′');
      expect(c.chip, '4′');
    });

    test('the Live Activity keeps the corrected countdown after restoring the final walk', () {
      final saved = _trip();
      const exit = TripRun(leg: 5, phase: TripPhase.walk);
      final walkedOut = tripAdvance(saved.plan, exit, now: 1200);
      final restored = SavedTrip.fromJson(
        saved.copyWith(run: walkedOut).toJson(),
      )!;
      final fullSeconds = restored.steps.last.min * 60;
      expect(
        card(restored.run, 1200, trip: restored).chip,
        l.countdown(fullSeconds),
      );
      expect(
        card(restored.run, 1260, trip: restored).chip,
        l.countdown(fullSeconds - 60),
      );
    });

    test('a walk to a long stop name keeps the title short and puts the name under it', () {
      final steps = [..._steps]
        ..[0] = RouteStep(
          kind: StepKind.walk,
          from: '',
          to: 'ΠΛΑΤΕΙΑ ΒΙΚΤΩΡΙΑΣ ΑΓΙΟΣ ΓΕΩΡΓΙΟΣ',
          toAt: north(0),
          min: 4,
        );
      final c = card(
        const TripRun(leg: 0, phase: TripPhase.walk),
        1000,
        trip: _trip(steps: steps),
      );
      expect(c.title, '4′ · Περπάτα ως τη στάση');
      expect(
        c.text,
        '${tc('ΠΛΑΤΕΙΑ ΒΙΚΤΩΡΙΑΣ ΑΓΙΟΣ ΓΕΩΡΓΙΟΣ')} · το 040 σε 7′',
      );
    });

    test('wait: minutes, the line, where it goes', () {
      final c = card(
        const TripRun(leg: 1, phase: TripPhase.wait),
        1240,
        bus: 180,
      );
      expect(c.title, '3′ · Περιμένεις το 040');
      expect(c.text, 'προς ${tc('ΠΕΙΡΑΙΑΣ')} · ${tc('ΣΥΝΤΑΓΜΑ')}');
      expect(c.chip, '3′');
    });

    test('ride: only where the bus goes (not both ends), the stop to get off under it', () {
      final c = card(const TripRun(leg: 1, phase: TripPhase.ride), 1660);
      expect(c.title, '6′ · Στο 040 → ${tc('ΠΕΙΡΑΙΑΣ')}');
      expect(c.title, isNot(contains(tc('ΑΚΑΔΗΜΙΑ'))));
      expect(c.text, 'Κατεβαίνεις ${tc('ΟΜΟΝΟΙΑ')}');
    });

    test('ride with a long headsign: the title stays short, the rest goes under it', () {
      final steps = [..._steps]
        ..[1] = RouteStep(
          kind: StepKind.bus,
          line: '040',
          from: 'ΣΥΝΤΑΓΜΑ',
          to: 'ΟΜΟΝΟΙΑ',
          toward: 'ΑΚΑΔΗΜΙΑ - ΠΛΑΤΕΙΑ ΚΑΡΑΪΣΚΑΚΗ ΠΕΙΡΑΙΑ',
          fromAt: north(500),
          toAt: north(1500),
          min: 10,
          wait: 3,
        );
      final c = card(
        const TripRun(leg: 1, phase: TripPhase.ride),
        1660,
        trip: _trip(steps: steps),
      );
      expect(c.title, '6′ · Στο 040');
      expect(
        c.text,
        'προς ${tc('ΠΛΑΤΕΙΑ ΚΑΡΑΪΣΚΑΚΗ ΠΕΙΡΑΙΑ')} · Κατεβαίνεις ${tc('ΟΜΟΝΟΙΑ')}',
      );
    });

    test('transfer: the walk between two rides says the change', () {
      final c = card(const TripRun(leg: 2, phase: TripPhase.walk), 2020);
      expect(c.title, '2′ · Αλλαγή σε M2');
      expect(c.text, '${l.routeWalkTo(tc('ΟΜΟΝΟΙΑ'))} · το M2 σε 5′');
    });

    test(
      'the station: down to the platform by its entrance, out by its exit',
      () {
        final c = card(const TripRun(leg: 3, phase: TripPhase.walk), 2140);
        expect(c.title, '1′ · Κατέβα στην αποβάθρα');
        expect(c.text, 'Είσοδος: Πλατεία Ομονοίας · το M2 σε 3′');
        final out = card(const TripRun(leg: 5, phase: TripPhase.walk), 2560);
        expect(out.title, '2′ · Βγες από τον σταθμό');
        expect(out.text, 'Έξοδος: Ερμού');
      },
    );

    test(
      'missed: the next of the line, or the line alone when none is known',
      () {
        final c = card(
          const TripRun(leg: 1, phase: TripPhase.wait, missed: true),
          1700,
          bus: 720,
        );
        expect(c.title, 'Το έχασες · επόμενο 040 σε 12′');
        expect(c.chip, '12′');
        expect(
          card(
            const TripRun(leg: 1, phase: TripPhase.wait, missed: true),
            1700,
          ).title,
          'Το έχασες το 040',
        );
      },
    );

    test('arrived', () {
      final c = card(const TripRun(leg: 6, phase: TripPhase.arrived), 2900);
      expect((c.title, c.text, c.chip), (l.tripArrived, tc('ΠΛΑΤΕΙΑ'), null));
    });

    test('no title clips: every stage of the trip fits the card title', () {
      for (final (r, now) in [
        (const TripRun(leg: 0, phase: TripPhase.walk), 1000),
        (const TripRun(leg: 1, phase: TripPhase.wait), 1240),
        (const TripRun(leg: 1, phase: TripPhase.ride), 1500),
        (const TripRun(leg: 2, phase: TripPhase.walk), 2020),
        (const TripRun(leg: 3, phase: TripPhase.walk), 2140),
        (const TripRun(leg: 4, phase: TripPhase.wait), 2200),
        (const TripRun(leg: 4, phase: TripPhase.ride), 2400),
        (const TripRun(leg: 5, phase: TripPhase.walk), 2560),
        (const TripRun(leg: 6, phase: TripPhase.walk), 2680),
      ]) {
        final c = card(r, now);
        expect(c.title.length, lessThanOrEqualTo(30), reason: c.title);
        expect(
          c.title,
          startsWith(c.chip!),
          reason: 'minutes first: ${c.title}',
        );
      }
    });

    test('English too', () {
      final en = lookupAppLocalizations(english);
      final c = tripCardText(
        en,
        _trip(),
        const TripRun(leg: 1, phase: TripPhase.ride),
        const TripTick(now: 1660),
      );
      expect(c.title, '6′ · On the 040 → ${tc('ΠΕΙΡΑΙΑΣ')}');
      expect(c.text, 'Get off at ${tc('ΟΜΟΝΟΙΑ')}');
    });
  });

  group('the moments', () {
    test('each says what happened, with the stage now under it', () {
      final t = _trip();
      const wait = TripRun(leg: 1, phase: TripPhase.wait);
      final bus = tripMomentText(
        l,
        t,
        TripMoment.busComing,
        wait,
        const TripTick(now: 1330, busEtaS: 90),
      );
      expect(
        (bus.title, bus.body),
        ('Έρχεται το 040', '2′ · Περιμένεις το 040'),
      );
      expect(
        tripMomentText(
          l,
          t,
          TripMoment.leaveNow,
          const TripRun(leg: 0, phase: TripPhase.walk),
          const TripTick(now: 980),
        ).title,
        'Φύγε τώρα',
      );
      expect(
        tripMomentText(
          l,
          t,
          TripMoment.getOffNext,
          const TripRun(leg: 1, phase: TripPhase.ride),
          const TripTick(now: 1900),
        ).title,
        'Επόμενη στάση: ${tc('ΟΜΟΝΟΙΑ')}',
      );
      expect(
        tripMomentText(
          l,
          t,
          TripMoment.transfer,
          const TripRun(leg: 2, phase: TripPhase.walk),
          const TripTick(now: 2020),
        ).body,
        '2′ · Αλλαγή σε M2',
      );
      final end = tripMomentText(
        l,
        t,
        TripMoment.arrived,
        const TripRun(leg: 6, phase: TripPhase.arrived),
        const TripTick(now: 2900),
      );
      expect((end.title, end.body), (l.tripArrived, tc('ΠΛΑΤΕΙΑ')));
    });

    test('alighting uses the triggering stop after the run advances', () {
      final text = tripMomentText(
        l,
        _trip(),
        TripMoment.getOffNow,
        const TripRun(leg: 4, phase: TripPhase.wait),
        const TripTick(now: 2020),
        sourceLeg: 1,
      );
      expect(text.title, 'Κατέβα τώρα: ${tc('ΟΜΟΝΟΙΑ')}');
      final scheduled = tripMomentText(
        l,
        _trip(),
        TripMoment.approachingOff,
        const TripRun(leg: 1, phase: TripPhase.ride),
        const TripTick(now: 1940),
      );
      expect(scheduled.title, l.tripAlightScheduled);
      expect(scheduled.body, startsWith('Πρόγραμμα '));
    });

    test('vibrate once per leg: a moment fired is not fired again, the next leg fires its own', () {
      final t = _trip();
      var r = const TripRun(leg: 1, phase: TripPhase.wait);
      final first = tripStep(t.plan, r, const TripTick(now: 1330, busEtaS: 90));
      expect(first.moments, [TripMoment.busComing]);
      r = first.run;
      expect(
        tripStep(t.plan, r, const TripTick(now: 1340, busEtaS: 80)).moments,
        isEmpty,
      );
      // The service reads the run containing the already delivered moment.
      final svc = TripRun.fromJson(r.toJson());
      expect(
        tripStep(t.plan, svc, const TripTick(now: 1350, busEtaS: 70)).moments,
        isEmpty,
      );
    });
  });

  group('the next bus at the stop', () {
    final step = _steps[1];

    test('live first: the bus before the stop', () {
      final live = LineLive(
        line: '040',
        updatedAt: _tenS,
        nextUpdateAt: _tenS + 30,
        vehicles: [
          Vehicle(
            id: 'b1',
            lat: north(100).$1,
            lon: north(100).$2,
            positionAt: _tenS,
            variant: 'v1',
            nextStopId: 's1',
          ),
        ],
      );
      final eta = stepBusEta(
        step,
        nowS: _tenS,
        st: _st,
        live: live,
        schedule: _sched(['10:30']),
      );
      expect(eta, isNotNull);
      expect(eta, lessThan(600)); // the live bus, not the 10:30 run
    });

    test('offline: the stored timetable, the next run not yet at the stop', () {
      // 10:05 from the start, ~2′ to the second stop: ~7′.
      final eta = stepBusEta(
        step,
        nowS: _tenS,
        st: _st,
        schedule: _sched(['09:40', '10:05', '10:20']),
      )!;
      expect(eta, inInclusiveRange(400, 440));
      expect(
        stepBusEta(
          step,
          nowS: _tenS,
          st: _st,
          schedule: {
            ..._sched(['10:05']),
            'expired': true,
          },
        ),
        isNull,
      );
      expect(
        stepBusEta(step, nowS: _tenS),
        isNull,
      ); // no stops saved: the plan's times lead
    });

    test('a confirmed miss uses the saved timetable: «Το έχασες · επόμενο 040 σε N′» from the timetable', () {
      // The rider is still at the stop as the 040 passes, then the network drops.
      final dep = _tenS - 240 - 1;
      final it = Itinerary(
        departAt: dep - 300,
        arriveAt: dep + 600,
        legs: [
          PlanLeg(
            kind: 'ride',
            line: '040',
            mode: 'bus',
            departAt: dep,
            arriveAt: dep + 600,
            fromStop: 'ΣΥΝΤΑΓΜΑ',
            toStop: 'ΟΜΟΝΟΙΑ',
            fromAt: north(500),
            toAt: north(1500),
          ),
        ],
      );
      final eta = stepBusEta(
        step,
        nowS: _tenS,
        st: _st,
        schedule: _sched(['09:54', '10:12']),
      );
      final s = tripStep(
        it,
        TripRun.start(it),
        TripTick(now: _tenS, me: north(510), busEtaS: eta, busPassed: true),
      );
      expect(s.run.missed, isTrue);
      expect(s.moments, [TripMoment.missed]);
      final c = tripCard(it, s.run, TripTick(now: _tenS, busEtaS: eta));
      expect(
        c,
        isA<TripMissed>().having(
          (m) => m.nextS,
          'next',
          inInclusiveRange(800, 860),
        ),
      );
      final trip = SavedTrip(
        id: 'm',
        city: 'athens',
        from: _from,
        to: _to,
        steps: [step],
        startS: dep - 180,
        run: s.run,
      );
      expect(
        tripCardText(l, trip, s.run, TripTick(now: _tenS, busEtaS: eta)).title,
        'Το έχασες · επόμενο 040 σε 14′',
      );
    });

    test(
      'the stops left on the bus the phone rides, and whether it still does',
      () {
        final live = LineLive(
          line: '040',
          updatedAt: _tenS,
          nextUpdateAt: _tenS + 30,
          vehicles: [
            Vehicle(
              id: 'b1',
              lat: north(600).$1,
              lon: north(600).$2,
              positionAt: _tenS,
              variant: 'v1',
              nextStopId: 's2',
            ),
          ],
        );
        expect(stepStopsLeft(step, 'b1', nowS: _tenS, st: _st, live: live), 2);
        expect(
          stepStopsLeft(step, 'other', nowS: _tenS, st: _st, live: live),
          isNull,
        );
        expect(stillOnBus('b1', north(630), live, _tenS), isTrue);
        expect(stillOnBus('b1', north(1200), live, _tenS), isFalse);
        expect(athensWallS(_tenS), 36000);
      },
    );
  });

  test('two isolates cannot enter the trip write lock together', () async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/trip.lock';
    final messages = ReceivePort();
    addTearDown(messages.close);
    final events = StreamIterator<Object?>(messages);
    final release = Completer<void>();
    final first = TripLock(path).run(() => release.future);
    final worker = await Isolate.spawn((args) async {
      final (path, send) = args;
      send.send('trying');
      await TripLock(path).run(() async => send.send('entered'));
    }, (path, messages.sendPort));
    addTearDown(worker.kill);
    expect(await events.moveNext(), isTrue);
    expect(events.current, 'trying');
    final entry = events.moveNext();
    try {
      await expectLater(
        entry.timeout(const Duration(milliseconds: 75)),
        throwsA(isA<TimeoutException>()),
      );
    } finally {
      release.complete();
    }
    await first;
    expect(await entry, isTrue);
    expect(events.current, 'entered');
  });

  group('the app side (TripBg)', () {
    late _Ops ops;
    late Directory lockDir;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      lockDir = Directory.systemTemp.createTempSync();
      setTripLockForTest("${lockDir.path}/trip.lock");
      setMetroExitsForTest(MetroExits.empty);
      ops = _Ops();
      TripBg.attach(ops, city: () => 'athens');
    });

    tearDown(() {
      TripBg.detach();
      stopTripFocus();
      setTripLockForTest(null);
      lockDir.deleteSync(recursive: true);
      setMetroExitsForTest(null);
    });

    Future<void> put(SavedTrip saved) => editSavedTrip((_) => saved);

    test(
      'turning off the lock screen keeps the trip in the app, even on resume',
      () async {
        final trip = ActiveTrip(
          from: _from,
          to: _to,
          steps: _steps,
          background: false,
        );
        startTripFocus(trip);
        await TripBg.resumed();
        await TripBg.sync(trip, nudge: true);
        expect(activeTrip.value, same(trip));
        expect(ops.calls, isEmpty);
        expect((await readSavedTrip()), isNull);
      },
    );

    test(
      'a failed save cannot prevent stopping the background service',
      () async {
        final trip = ActiveTrip(
          from: (label: 'A', pts: [(double.nan, 23.7)]),
          to: _to,
          steps: _steps,
        );
        startTripFocus(trip);
        await expectLater(
          TripBg.pending,
          throwsA(isA<JsonUnsupportedObjectError>()),
        );
        stopTripFocus();
        await TripBg.pending;
        expect(ops.calls, ['ended']);
      },
    );

    test(
      'stopping immediately cannot leave a saved trip or ask for permissions',
      () async {
        startTripFocus(ActiveTrip(from: _from, to: _to, steps: _steps));
        stopTripFocus();
        await TripBg.pending;
        expect((await readSavedTrip()), isNull);
        expect(ops.calls, ['ended']);
      },
    );

    test('«Ακολούθησε τη διαδρομή» saves the trip, asks once, keeps its lines offline and runs the service', () async {
      final trip = ActiveTrip(from: _from, to: _to, steps: _steps, nowS: 1000);
      startTripFocus(trip);
      await TripBg.pending;
      final saved = (await readSavedTrip())!;
      expect(
        (saved.id, saved.city, saved.startS, saved.steps.length),
        (trip.id, 'athens', 1000, 7),
      );
      expect(saved.run.phase, TripPhase.walk);
      expect(ops.calls, ['ask', 'prefetch', 'ensure']);
      expect(ops.lines, {
        '040',
      }); // the bus lines (the metro has no offline pack)
    });

    test('the run the service moved on comes into the app; «Επόμενο» goes out and nudges the card', () async {
      final trip = ActiveTrip(from: _from, to: _to, steps: _steps, nowS: 1000);
      startTripFocus(trip);
      await TripBg.pending;
      await put(
        (await readSavedTrip())!.copyWith(
          run: const TripRun(
            leg: 1,
            phase: TripPhase.wait,
            fired: {'0:leaveNow'},
          ),
        ),
      );
      await TripBg.sync(trip);
      expect((trip.run.leg, trip.run.phase), (1, TripPhase.wait));
      expect(trip.run.fired, {'0:leaveNow'});
      expect(trip.currentLegIndex.value, 1);
      await trip.setRunManually(
        tripAdvance(trip.plan, trip.run, now: 1000),
      ); // on the bus
      expect((await readSavedTrip())!.run.phase, TripPhase.ride);
      expect(ops.calls.last, 'nudge');
    });

    test('latest explicit mute choice wins in both sync directions', () async {
      final trip = ActiveTrip(from: _from, to: _to, steps: _steps, nowS: 1000);
      startTripFocus(trip);
      await TripBg.pending;
      await put(
        (await readSavedTrip())!.copyWith(
          alightMuted: true,
          alertsChangedAt: 10,
        ),
      );
      await TripBg.sync(trip);
      expect((trip.alightMuted, trip.alertsChangedAt), (true, 10));
      trip.alightMuted = false;
      trip.alertsChangedAt = 20;
      await TripBg.sync(trip, nudge: true);
      final saved = (await readSavedTrip())!;
      expect((saved.alightMuted, saved.alertsChangedAt), (false, 20));
      expect(ops.calls.last, 'nudge');
    });

    test('the newer train reading wins: the service\'s steps come in, the app\'s go out', () async {
      final trip = ActiveTrip(from: _from, to: _to, steps: _steps, nowS: 1000);
      startTripFocus(trip);
      await TripBg.pending;
      final late = [..._steps]
        ..[1] = _steps[1].live(late: 480, cancelled: false);
      await put((await readSavedTrip())!.copyWith(steps: late, liveAt: 2000));
      await TripBg.sync(trip);
      expect((trip.steps[1].late, trip.liveAt), (480, 2000));
      expect(
        trip.plan.legs[1].departAt,
        stepItinerary(
          late,
          from: _from,
          to: _to,
          startS: 1000,
        ).legs[1].departAt,
      );
      await TripBg.sync(
        trip,
        revision: trip.revision,
        steps: [..._steps]..[1] = _steps[1].live(late: 0, cancelled: true),
        liveAt: 2030,
      );
      final saved = (await readSavedTrip())!;
      expect(
        (saved.steps[1].late, saved.steps[1].cancelled, saved.liveAt),
        (0, true, 2030),
      );
    });

    test(
      'a missed bus the service saw at the same stage comes into the app',
      () async {
        final trip = ActiveTrip(from: _from, to: _to, steps: _steps, nowS: 1000)
          ..run = const TripRun(leg: 1, phase: TripPhase.wait);
        startTripFocus(trip);
        await TripBg.pending;
        await put(
          (await readSavedTrip())!.copyWith(
            run: const TripRun(
              leg: 1,
              phase: TripPhase.wait,
              missed: true,
              fired: {'1:missed'},
            ),
          ),
        );
        await TripBg.sync(trip);
        expect(trip.run.missed, isTrue);
        expect(trip.run.fired, {'1:missed'});
      },
    );

    for (final (label, kind, initial, alight) in [
      (
        '154',
        StepKind.bus,
        const TripRun(leg: 0, phase: TripPhase.walk),
        'ΕΛΛΗΝΙΚΟ',
      ),
      (
        'M2',
        StepKind.metro,
        const TripRun(leg: 1, phase: TripPhase.wait),
        'ΣΥΝΤΑΓΜΑ',
      ),
    ]) {
      test(
        '$label boards before departure without GPS and rejects in-flight ticks after correction',
        () async {
          const now = 1000;
          final steps = [
            _steps[0],
            RouteStep(
              kind: kind,
              line: label,
              from: 'ΑΦΕΤΗΡΙΑ',
              to: alight,
              toAt: north(1000),
              min: 10,
              wait: 17,
            ),
            _steps.last,
          ];
          final trip = ActiveTrip(from: _from, to: _to, steps: steps, nowS: now)
            ..run = initial;
          startTripFocus(trip);
          await TripBg.pending;
          final observed = (await readSavedTrip())!;
          expect(observed.plan.legs[1].departAt, greaterThan(now));
          final release = Completer<void>();
          final stale = release.future.then(
            (_) => commitTripTick(
              observed,
              observed.copyWith(
                run: const TripRun(
                  leg: 2,
                  phase: TripPhase.walk,
                  fired: {'1:getOffNow'},
                ),
                liveAt: now,
              ),
            ),
          );
          await trip.setRunManually(tripBoard(trip.plan, trip.run)!);
          release.complete();
          expect(await stale, isFalse);
          final boarded = (await readSavedTrip())!;
          final reopened = boarded.toActive();
          expect(
            (reopened.run.leg, reopened.run.phase, reopened.activeStep?.to),
            (1, TripPhase.ride, alight),
          );
          expect(
            tripStep(
              reopened.plan,
              reopened.run,
              const TripTick(now: now),
            ).run.phase,
            TripPhase.ride,
          );
          expect(boarded.run.fired, isEmpty);
          expect(
            tripBoard(
              reopened.plan,
              const TripRun(leg: 2, phase: TripPhase.walk),
            ),
            isNull,
          );

          await trip.setRunManually(initial);
          expect(
            await commitTripTick(
              boarded,
              boarded.copyWith(run: reopened.run, liveAt: now),
            ),
            isFalse,
          );
          expect((trip.run.leg, trip.run.phase), (initial.leg, initial.phase));
          expect((await readSavedTrip())!.run.phase, initial.phase);

          // An undo from the older ride card cannot overwrite a stage already
          // advanced by the service, even before the app has synced that stage.
          await trip.setRunManually(tripBoard(trip.plan, trip.run)!);
          final observedRide = (await readSavedTrip())!;
          final finalWalk = observedRide.run.copyWith(
            leg: 2,
            phase: TripPhase.walk,
          );
          expect(
            await commitTripTick(
              observedRide,
              observedRide.copyWith(run: finalWalk),
            ),
            isTrue,
          );
          await trip.setRunManually(initial, expectedStage: observedRide.run);
          expect((trip.run.leg, trip.run.phase), (2, TripPhase.walk));
          expect((await readSavedTrip())!.run.leg, 2);
        },
      );
    }

    test(
      'an old arrival and stop cannot change a newly started trip',
      () async {
        final first = ActiveTrip(from: _from, to: _to, steps: _steps);
        startTripFocus(first);
        await TripBg.pending;
        final observed = (await readSavedTrip())!;
        stopTripFocus();
        final next = ActiveTrip(from: _from, to: _to, steps: _steps);
        startTripFocus(next);
        await TripBg.pending;
        expect(
          await commitTripTick(
            observed,
            observed.copyWith(
              run: const TripRun(leg: 6, phase: TripPhase.arrived),
            ),
          ),
          isFalse,
        );
        expect(await endSavedTrip(first.id), isFalse);
        expect((await readSavedTrip())?.id, next.id);
      },
    );

    test(
      'one concurrent tick wins and owns the fired moment and train reading',
      () async {
        final trip = ActiveTrip(
          from: _from,
          to: _to,
          steps: _steps,
          nowS: 1000,
        );
        startTripFocus(trip);
        await TripBg.pending;
        final start = (await readSavedTrip())!;
        const run = TripRun(
          leg: 0,
          phase: TripPhase.walk,
          fired: {'0:leaveNow'},
        );
        final first = commitTripTick(
          start,
          start.copyWith(run: run, liveAt: 1000),
        );
        final second = TripBg.sync(
          trip,
          revision: start.revision,
          run: run,
          steps: _steps,
          liveAt: 1000,
        );
        expect(await first, isTrue);
        expect(await second, isEmpty);
        expect((trip.liveAt, trip.revision), (1000, start.revision + 1));
        expect(trip.run.fired, run.fired);
      },
    );

    test('«Σταμάτα» clears the trip and lets the service stop', () async {
      startTripFocus(
        ActiveTrip(from: _from, to: _to, steps: _steps, nowS: 1000),
      );
      await TripBg.pending;
      stopTripFocus();
      await TripBg.pending;
      expect((await readSavedTrip()), isNull);
      expect(ops.calls.last, 'ended');
    });

    test('the trip ended by the service (its card\'s «Σταμάτα», the arrival) leaves trip focus mode', () async {
      final trip = ActiveTrip(from: _from, to: _to, steps: _steps, nowS: 1000);
      startTripFocus(trip);
      await TripBg.pending;
      await editSavedTrip((_) => null);
      await TripBg.sync(trip);
      expect(activeTrip.value, isNull);
    });

    testWidgets(
      'resume keeps a bus selected by a notification ahead of a saved trip',
      (t) async {
        await t.pumpWidget(
          MaterialApp(navigatorKey: navKey, home: const SizedBox()),
        );
        final trip = ActiveTrip(from: _from, to: _to, steps: _steps);
        await put(SavedTrip.of(trip, city: 'athens'));
        const bus = BusSel('040', 'b1');
        showOnMap(bus);
        addTearDown(() => mapSel.value = null);
        await TripBg.resumed();
        expect(mapSel.value, bus);
        expect(activeTrip.value, isNull);
      },
    );

    testWidgets(
      'a cold launch accepts the trip tap before the first frame and opens on that frame',
      (t) async {
        final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        final trip = ActiveTrip(from: _from, to: _to, steps: _steps, nowS: now);
        final saved = SavedTrip.of(trip, city: 'athens');
        await put(saved);
        expect(
          await TripBg.open(saved.payload),
          isTrue,
          reason: 'main awaits notification handling before runApp',
        );
        await t.pumpWidget(
          MaterialApp(navigatorKey: navKey, home: const SizedBox()),
        );
        await t.pump();
        await t.pump();
        expect(activeTrip.value?.id, saved.id);
        expect(activeTrip.value?.background, isTrue);
        await TripBg.pending;
      },
    );

    testWidgets(
      'a tap on the card opens trip focus mode on the saved trip, where it is',
      (t) async {
        await t.pumpWidget(
          MaterialApp(navigatorKey: navKey, home: const SizedBox()),
        );
        final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        final saved = SavedTrip(
          id: 'tap',
          city: 'athens',
          from: _from,
          to: _to,
          steps: _steps,
          startS: now - 600,
          run: const TripRun(leg: 2, phase: TripPhase.walk),
        );
        await put(saved);
        expect(await TripBg.open('trip:other'), isFalse);
        expect(
          await TripBg.open('{"line":"040"}'),
          isFalse,
        ); // a bus card's payload
        expect(await TripBg.open('trip:tap'), isTrue);
        await TripBg.pending;
        final a = activeTrip.value!;
        expect((a.id, a.run.leg, a.plan.departAt), ('tap', 2, now - 600));
        expect(ops.calls, [
          'ensure',
        ]); // the same trip: not saved or asked again
        expect((await readSavedTrip())!.run.leg, 2);
      },
    );

    testWidgets('a trip left over from a killed app is dropped, not opened', (
      t,
    ) async {
      await t.pumpWidget(
        MaterialApp(navigatorKey: navKey, home: const SizedBox()),
      );
      await put(
        SavedTrip(
          id: 'old',
          city: 'athens',
          from: _from,
          to: _to,
          steps: _steps,
          startS: 1000,
          run: const TripRun(leg: 0, phase: TripPhase.walk),
        ),
      );
      expect(await TripBg.open(), isFalse);
      expect(activeTrip.value, isNull);
      expect((await readSavedTrip()), isNull);
    });

    testWidgets(
      '«Επόμενο» in trip focus mode saves the run and asks the card to follow',
      (t) async {
        final trip = ActiveTrip(
          from: _from,
          to: _to,
          steps: _steps,
          nowS: 1000,
        );
        startTripFocus(trip);
        await TripBg.pending;
        final store = AppStore(await SharedPreferences.getInstance());
        final api = Api(
          client: MockClient((_) async => http.Response('', 404)),
          cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
        );
        await t.pumpWidget(
          Deps(
            store: store,
            live: LiveHub(api),
            api: api,
            child: MaterialApp(
              theme: buildTheme(Brightness.light),
              locale: greek,
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: Scaffold(
                body: Stack(
                  children: [
                    Positioned.fill(
                      child: TripFocusOverlay(
                        trip: trip,
                        onFocusPoint: (_) {},
                        onFitTrip: () {},
                        onStop: () {},
                        locate: () async => null,
                        nowS: () => 1000,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await t.pump();
        await openTripAllSteps(t);
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('tripAdvanceBtn')));
        await t.pump();
        await t.pump();
        expect((await readSavedTrip())!.run.leg, 1);
        expect(ops.calls, contains('nudge'));
        await t.pumpWidget(const SizedBox()); // the overlay's timer goes
      },
    );
  });
}
