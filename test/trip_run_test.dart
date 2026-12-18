// #60: one card follows the whole planned trip. The stage moves on by GPS (or by the timetable where GPS
// cannot help: the metro, no fix), the phone vibrates at 4 moments, a missed bus says so.
import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/core/trip_run.dart';
import 'package:flutter_test/flutter_test.dart';

// A street due north: 0.001° of latitude is ~111 m.
Pt north(double m) => (38.0 + m / 111195.0, 23.7);

// Walk 400 m to Σύνταγμα (t 0-300), the 040 to Ομόνοια (bus at 420, off at 900), walk to the metro
// (900-1020), Μ2 to Πανεπιστήμιο (1080-1380), walk to the end (1380-1500).
final trip = Itinerary(departAt: 0, arriveAt: 1500, legs: [
  PlanLeg(kind: 'walk', departAt: 0, arriveAt: 300, toStop: 'ΣΥΝΤΑΓΜΑ', fromAt: north(0), toAt: north(400)),
  PlanLeg(kind: 'ride', line: '040', mode: 'bus', departAt: 420, arriveAt: 900, fromStop: 'ΣΥΝΤΑΓΜΑ', toStop: 'ΟΜΟΝΟΙΑ', fromAt: north(400), toAt: north(3400)),
  PlanLeg(kind: 'walk', departAt: 900, arriveAt: 1020, fromStop: 'ΟΜΟΝΟΙΑ', toStop: 'ΟΜΟΝΟΙΑ Μ2', fromAt: north(3400), toAt: north(3550)),
  PlanLeg(kind: 'ride', line: 'M2', mode: 'metro', departAt: 1080, arriveAt: 1380, fromStop: 'ΟΜΟΝΟΙΑ Μ2', toStop: 'ΠΑΝΕΠΙΣΤΗΜΙΟ', fromAt: north(3550), toAt: north(5550)),
  PlanLeg(kind: 'walk', departAt: 1380, arriveAt: 1500, fromStop: 'ΠΑΝΕΠΙΣΤΗΜΙΟ', fromAt: north(5550), toAt: north(5700)),
]);

void main() {
  TripRun r = TripRun.start(trip);
  final heard = <TripMoment>[];
  void tick(int now, {Pt? me, bool onLine = false, int? busEta, int? stopsLeft}) {
    final s = tripStep(trip, r, TripTick(now: now, me: me, onLine: onLine, busEtaS: busEta, stopsLeft: stopsLeft));
    r = s.run;
    heard.addAll(s.moments);
  }

  setUp(() {
    r = TripRun.start(trip);
    heard.clear();
  });

  test('a whole trip by GPS, with the 4 moments once each, and the end by itself', () {
    expect((r.leg, r.phase), (0, TripPhase.walk));
    tick(-120, me: north(0));
    expect(heard, isEmpty);
    tick(-20, me: north(0));
    expect(heard, [TripMoment.leaveNow]);
    tick(100, me: north(200));
    tick(280, me: north(395)); // at the stop
    expect((r.leg, r.phase), (1, TripPhase.wait));
    tick(330, me: north(400), busEta: 90);
    expect(heard.last, TripMoment.busComing);
    tick(340, me: north(400), busEta: 80);
    expect(heard.where((m) => m == TripMoment.busComing).length, 1); // once
    tick(430, me: north(450), onLine: true);
    expect(r.phase, TripPhase.ride);
    tick(800, me: north(3000), onLine: true, stopsLeft: 1);
    expect(heard.last, TripMoment.getOffNext);
    tick(900, me: north(3395));
    expect((r.leg, r.phase, heard.last), (2, TripPhase.walk, TripMoment.transfer));
    tick(1010, me: north(3545));
    expect((r.leg, r.phase), (3, TripPhase.wait));
    tick(1085, me: north(3550)); // the metro leaves by the timetable: no live position underground
    expect(r.phase, TripPhase.ride);
    tick(1200); // no fix in the tunnel
    expect(r.phase, TripPhase.ride);
    tick(1390); // past its arrival by the timetable
    expect((r.leg, r.phase), (4, TripPhase.walk));
    tick(1490, me: north(5695));
    expect(r.phase, TripPhase.arrived);
    expect(heard.last, TripMoment.arrived);
    expect(heard.toSet(), {TripMoment.leaveNow, TripMoment.busComing, TripMoment.getOffNext, TripMoment.getOffNow,
        TripMoment.transfer, TripMoment.arrived});
    expect(heard.where((m) => m == TripMoment.transfer).length, 1); // the walk to the metro, not the last walk
    },
  );

  test('clock-only approach never claims the next stop', () {
    const ride = TripRun(leg: 1, phase: TripPhase.ride);
    final s = tripStep(trip, ride, const TripTick(now: 820));
    expect(s.moments.map((m) => m.name), ['approachingOff']);
    expect(s.run.fired, {'1:approachingOff'});
  });

  test('confirmed arrival suppresses simultaneous next-stop warning and fires once', () {
    const ride = TripRun(leg: 1, phase: TripPhase.ride);
    final s = tripStep(
      trip,
      ride,
      TripTick(now: 880, me: north(3400), onLine: true, stopsLeft: 1),
    );
    expect(s.moments.map((m) => m.name), ['getOffNow']);
    expect(s.run.fired, containsAll({'1:getOffNext', '1:getOffNow'}));
    final again = tripStep(
      trip,
      s.run,
      TripTick(now: 890, me: north(3400), onLine: true, stopsLeft: 0),
    );
    expect(again.moments, isEmpty);
  });

  test('a short ride near its target cannot arrive before departure', () {
    final short = Itinerary(
      departAt: 420,
      arriveAt: 900,
      legs: [
        PlanLeg(
          kind: 'ride',
          line: '040',
          mode: 'bus',
          departAt: 420,
          arriveAt: 900,
          fromAt: north(400),
          toAt: north(450),
        ),
      ],
    );
    final s = tripStep(
      short,
      const TripRun(leg: 0, phase: TripPhase.ride),
      TripTick(now: 410, me: north(400)),
    );
    expect(s.moments, isEmpty);
    expect(s.run.phase, TripPhase.ride);
  });

  test(
    'muted alighting moments are consumed and do not replay after unmute',
    () {
      final s = tripStep(
        trip,
        const TripRun(leg: 1, phase: TripPhase.ride),
        TripTick(now: 820, me: north(3000), onLine: true, stopsLeft: 1),
      );
      expect(s.moments, [TripMoment.getOffNext]);
      expect(
        tripMomentAudible(
          s.moments.single,
          '1:getOffNext',
          s.run,
          alightMuted: true,
        ),
        isFalse,
      );
      expect(
        tripStep(
          trip,
          s.run,
          TripTick(now: 830, me: north(3100), onLine: true, stopsLeft: 1),
        ).moments,
        isEmpty,
      );
      expect(
        tripMomentAudible(
          TripMoment.busComing,
          '1:busComing',
          s.run,
          alightMuted: true,
        ),
        isTrue,
      );
    },
  );

  test('later alighting confirmation suppresses earlier same-leg warnings', () {
    const r = TripRun(
      leg: 1,
      phase: TripPhase.ride,
      fired: {'1:approachingOff', '1:getOffNext', '1:getOffNow'},
    );
    expect(
      tripMomentAudible(
        TripMoment.approachingOff,
        '1:approachingOff',
        r,
        alightMuted: false,
      ),
      isFalse,
    );
    expect(
      tripMomentAudible(
        TripMoment.getOffNext,
        '1:getOffNext',
        r,
        alightMuted: false,
      ),
      isFalse,
    );
    expect(
      tripMomentAudible(
        TripMoment.getOffNow,
        '1:getOffNow',
        r,
        alightMuted: false,
      ),
      isTrue,
    );
  });

  test('transfer and arrival keys survive advancement and never replay', () {
    final transfer = tripStep(
      trip,
      const TripRun(leg: 1, phase: TripPhase.ride),
      TripTick(now: 900, me: north(3400)),
    );
    expect(transfer.run.fired, contains('1:transfer'));
    final end = tripStep(
      trip,
      const TripRun(leg: 4, phase: TripPhase.walk),
      TripTick(now: 1500, me: north(5700)),
    );
    expect(end.run.fired, contains('4:arrived'));
    expect(tripStep(trip, end.run, const TripTick(now: 1510)).moments, isEmpty);
  });

  test('confirmed next stop does not also send the scheduled warning', () {
    const ride = TripRun(leg: 1, phase: TripPhase.ride);
    final s = tripStep(
      trip,
      ride,
      TripTick(now: 820, me: north(3000), onLine: true, stopsLeft: 1),
    );
    expect(s.moments, [TripMoment.getOffNext]);
  });

  test('standing at the stop after the bus has gone: missed, then the next bus still counts', () {
    tick(290, me: north(400));
    tick(700, me: north(405), busEta: 720);
    expect(r.missed, isFalse);
    final passed = tripStep(trip, r, TripTick(now: 710, me: north(405), busPassed: true));
    r = passed.run;
    heard.addAll(passed.moments);
    expect(r.missed, isTrue);
    expect(heard, contains(TripMoment.missed));
    expect(tripCard(trip, r, TripTick(now: 700, busEtaS: 720)), isA<TripMissed>().having((c) => c.nextS, 'next', 720));
    tick(1420, me: north(480), onLine: true);
    expect(r.phase, TripPhase.ride);
    expect(r.missed, isFalse);
  });

  test('without GPS a bus stage moves on by the timetable; a hand correction moves it too', () {
    tick(310); // no fix: the walk is over by its time
    expect(r.phase, TripPhase.wait);
    tick(490); // a minute after departure, no fix: on it
    expect(r.phase, TripPhase.ride);
    r = tripAdvance(trip, r, now: 490); // «Κατέβηκα»
    expect((r.leg, r.phase), (2, TripPhase.walk));
  });

  test('an early alight starts the final walk and persists its deadline', () {
    const ride = TripRun(leg: 3, phase: TripPhase.ride);
    final walk = tripAdvance(trip, ride, now: 1150);
    final restored = TripRun.fromJson(walk.toJson());
    expect(tripArrivalAt(trip, restored, 1150), 1270);
    expect(tripCard(trip, restored, const TripTick(now: 1210)),
        isA<TripWalk>().having((c) => c.walkS, 'walk seconds', 60));
    expect(tripStep(trip, restored, const TripTick(now: 1269)).run.phase, TripPhase.walk);
    expect(tripStep(trip, restored, const TripTick(now: 1270)).run.phase, TripPhase.arrived);
  });

  test('a late GPS alight starts the transfer without shifting the next train', () {
    const ride = TripRun(leg: 1, phase: TripPhase.ride);
    final transfer = tripStep(trip, ride, TripTick(now: 940, me: north(3400))).run;
    expect(tripCard(trip, transfer, const TripTick(now: 940)),
        isA<TripWalk>()
            .having((c) => c.walkS, 'walk seconds', 120)
            .having((c) => c.busS, 'departure countdown', 140));
    expect(tripArrivalAt(trip, transfer, 940), trip.arriveAt);
    final earlyBoard = tripBoard(trip, transfer)!;
    final undone = TripRun.fromJson(earlyBoard.toJson()).undoBoarding()!;
    expect(tripCard(trip, undone, const TripTick(now: 1000)),
        isA<TripWalk>().having((c) => c.walkS, 'walk seconds after undo', 60));
    final waiting = tripStep(trip, undone, const TripTick(now: 1060)).run;
    expect(waiting.phase, TripPhase.wait);
    expect(tripStep(trip, waiting, const TripTick(now: 1079)).run.phase, TripPhase.wait);
    expect(tripStep(trip, waiting, const TripTick(now: 1080)).run.phase, TripPhase.ride);
  });

  test('a walk restored without a start time can resume ahead of the plan', () {
    final saved = TripRun.fromJson({'leg': 4, 'phase': 'walk'});
    final resumed = tripStep(trip, saved, const TripTick(now: 1150)).run;
    expect(tripArrivalAt(trip, resumed, 1200), 1270);
  });

  test('the card shows the current stage only', () {
    expect(tripCard(trip, r, const TripTick(now: 0)), isA<TripWalk>().having((c) => c.to, 'to', 'ΣΥΝΤΑΓΜΑ').having((c) => c.line, 'line', '040'));
    tick(300, me: north(400));
    expect(tripCard(trip, r, const TripTick(now: 300, busEtaS: 180)), isA<TripWait>().having((c) => c.etaS, 'eta', 180));
    tick(430, me: north(450), onLine: true);
    expect(tripCard(trip, r, const TripTick(now: 540)), isA<TripRide>().having((c) => c.alight, 'off', 'ΟΜΟΝΟΙΑ').having((c) => c.etaS, 'eta', 360));
  });
}
