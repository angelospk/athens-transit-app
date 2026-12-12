// #60 follow-up: a followed trip moves with its train after «Ακολούθησε». The board's delay is kept beside the
// plan's own time (the planned train is still found by it), a second delay replaces the first, a cancelled train
// holds the wait, and a ride the delay makes the rider miss is named with the reason.
import 'package:athens_transit/background/trip_bg.dart';
import 'package:athens_transit/core/rail.dart';
import 'package:athens_transit/core/rail_live.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/core/trip_run.dart';
import 'package:athens_transit/ui/trip_focus.dart' show stepItinerary;
import 'package:athens_transit/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';

const t0 = 1765530000; // unix s
const from = (label: 'Α', pts: [(38.0, 23.7)]);
const to = (label: 'Β', pts: [(38.1, 23.8)]);

// Train 1520 from Κηφισίας at t0+600 to Ηράκλειο at t0+1500, walk 3′, bus 040 timed at t0+1800.
List<RouteStep> steps() => const [
      RouteStep(kind: StepKind.walk, from: '', to: 'ΚΗΦΙΣΙΑΣ', toAt: (38.01, 23.71), min: 5),
      RouteStep(
          kind: StepKind.metro, suburban: true, line: 'PIRAIR', from: 'ΚΗΦΙΣΙΑΣ', to: 'ΗΡΑΚΛΕΙΟ', fromAt: (38.01, 23.71), toAt: (38.05, 23.75),
          min: 15, departAt: t0 + 600, arriveAt: t0 + 1500, run: 'proastiakos:run:1520:2026-12-12'),
      RouteStep(kind: StepKind.walk, from: 'ΗΡΑΚΛΕΙΟ', to: 'ΣΤΑΣΗ', fromAt: (38.05, 23.75), toAt: (38.051, 23.751), min: 3),
      RouteStep(
          kind: StepKind.bus, line: '040', from: 'ΣΤΑΣΗ', to: 'ΤΕΛΟΣ', fromAt: (38.051, 23.751), toAt: (38.1, 23.8), min: 10, departAt: t0 + 1800),
    ];

RailDeparture dep(int scheduled, {int delayMin = 0, String status = 'scheduled'}) => RailDeparture(
      train: '1520',
      next: 'Ηράκλειο',
      scheduled: DateTime.fromMillisecondsSinceEpoch(scheduled * 1000, isUtc: true),
      expected: DateTime.fromMillisecondsSinceEpoch((scheduled + delayMin * 60) * 1000, isUtc: true),
      platform: null,
      status: status,
      delayMin: delayMin,
    );

void main() {
  test('a delay moves the ride and what follows it, and keeps the planned time', () {
    final s = followTrain(steps(), 1, dep(t0 + 600, delayMin: 8))!;
    expect(s[1].departAt, t0 + 600, reason: 'the plan keeps its own time: the train is found by it');
    expect(s[1].late, 480);
    final it = stepItinerary(s, from: from, to: to, startS: t0);
    expect(it.legs[1].departAt, t0 + 1080);
    expect(it.legs[1].arriveAt, t0 + 1980);
    expect(it.legs[2].arriveAt, t0 + 1980 + 180);
  });

  test('a second delay replaces the first; the same delay changes nothing', () {
    final a = followTrain(steps(), 1, dep(t0 + 600, delayMin: 8))!;
    expect(followTrain(a, 1, dep(t0 + 600, delayMin: 8)), isNull);
    final b = followTrain(a, 1, dep(t0 + 600, delayMin: 3))!;
    expect(b[1].late, 180);
  });

  test('a cancelled train is kept on the step, and the wait does not end by the clock', () {
    final s = followTrain(steps(), 1, dep(t0 + 600, status: 'cancelled'))!;
    expect(s[1].cancelled, isTrue);
    final it = stepItinerary(s, from: from, to: to, startS: t0);
    final run = TripRun(leg: 1, phase: TripPhase.wait);
    final r = tripStep(it, run, TripTick(now: t0 + 900, cancelled: {1}));
    expect(r.run.phase, TripPhase.wait);
    final card = tripCard(it, run, TripTick(now: t0 + 900, cancelled: {1}));
    expect(card, isA<TripWait>().having((c) => c.cancelled, 'cancelled', isTrue));
  });

  test('the train 8′ late misses the timed 040; 2′ late still makes it', () {
    final late8 = followTrain(steps(), 1, dep(t0 + 600, delayMin: 8))!;
    final m = missedLink(late8, stepItinerary(late8, from: from, to: to, startS: t0), 1);
    expect(m, (leg: 3, line: '040', lateMin: 8));
    final late2 = followTrain(steps(), 1, dep(t0 + 600, delayMin: 2))!;
    expect(missedLink(late2, stepItinerary(late2, from: from, to: to, startS: t0), 1), isNull);
    // Still walking to the train: the 040 after it is already named.
    expect(missedLink(late8, stepItinerary(late8, from: from, to: to, startS: t0), 0), (leg: 3, line: '040', lateMin: 8));
  });

  test('on time: no missed link, no change', () {
    expect(followTrain(steps(), 1, dep(t0 + 600)), isNull);
    expect(missedLink(steps(), stepItinerary(steps(), from: from, to: to, startS: t0), 0), isNull);
  });

  test('a delay already in the step at «Ακολούθησε» is not counted twice', () {
    final baked = [...steps()]..[1] = RouteStep(
        kind: StepKind.metro, suburban: true, line: 'PIRAIR', from: 'ΚΗΦΙΣΙΑΣ', to: 'ΗΡΑΚΛΕΙΟ', fromAt: (38.01, 23.71), toAt: (38.05, 23.75),
        min: 15, departAt: t0 + 1080, arriveAt: t0 + 1980, run: 'proastiakos:run:1520:2026-12-12');
    expect(followTrain(baked, 1, dep(t0 + 600, delayMin: 8)), isNull);
    expect(followTrain(baked, 1, dep(t0 + 600, delayMin: 10))![1].late, 120);
  });

  test('a fixed end after a direct train (the exit walk) moves with its delay', () {
    final s = [
      ...steps().take(2),
      const RouteStep(kind: StepKind.walk, from: 'ΗΡΑΚΛΕΙΟ', to: 'ΗΡΑΚΛΕΙΟ', min: 2, arriveAt: t0 + 1620, exit: true),
    ];
    final late = followTrain(s, 1, dep(t0 + 600, delayMin: 8))!;
    expect(stepItinerary(late, from: from, to: to, startS: t0).legs[2].arriveAt, t0 + 1620 + 480);
  });

  test('the lock-screen card says the missed connection and why, and a cancelled train', () {
    final l = lookupAppLocalizations(greek);
    SavedTrip saved(List<RouteStep> s) => SavedTrip(id: 'x', city: 'athens', from: from, to: to, steps: s, startS: t0, run: const TripRun(leg: 1, phase: TripPhase.wait));
    final late = saved(followTrain(steps(), 1, dep(t0 + 600, delayMin: 8))!);
    final c = tripCardText(l, late, late.run, const TripTick(now: t0 + 700));
    expect(c.text, 'Δεν προλαβαίνεις το 040 · το τρένο αργεί 8′');
    final gone = saved(followTrain(steps(), 1, dep(t0 + 600, status: 'cancelled'))!);
    final x = tripCardText(l, gone, gone.run, const TripTick(now: t0 + 700, cancelled: {1}));
    expect(x.title, 'Το τρένο 1520 ακυρώθηκε');
  });

  group('readTrain', () {
    final sub = Suburban(corridors: const {}, stations: {
      'kif': RailStation(id: 'kif', name: 'Κηφισίας', en: '', lat: 38.01, lon: 23.71, corridors: const []),
      'irak': RailStation(id: 'irak', name: 'Ηράκλειο', en: '', lat: 38.05, lon: 23.75, corridors: const []),
    });
    late List<String> asked;
    var delay = 8;
    Future<List<RailDeparture>> board(String id) async {
      asked.add(id);
      return [dep(t0 + 600, delayMin: delay)];
    }

    Future<List<RouteStep>?> read(List<RouteStep> s, int leg, {bool riding = false, int now = t0, int liveAt = 0}) =>
        readTrain(s, leg, riding, nowS: now, liveAt: liveAt, suburban: () async => sub, board: board);

    setUp(() {
      asked = [];
      delay = 8;
    });

    test('walking to the train and waiting for it: its boarding station; on board: no read', () async {
      expect((await read(steps(), 0))![1].late, 480, reason: 'still walking: the delay is known before the wait');
      expect((await read(steps(), 1))![1].late, 480);
      expect(await read(steps(), 1, riding: true), isNull, reason: 'the next ride is the bus');
      expect(asked, ['kif', 'kif']);
    });

    test('at most every 30 s between app and service; an unchanged reading still counts', () async {
      expect(await read(steps(), 1, now: t0 + 20, liveAt: t0), isNull);
      expect(asked, isEmpty);
      delay = 0;
      final same = await read(steps(), 1, now: t0 + 30, liveAt: t0);
      expect(same, isNotNull);
      expect(same![1].late, 0);
    });

    test('a failed read keeps the last one', () async {
      final r = await readTrain(steps(), 1, false, nowS: t0, liveAt: 0, suburban: () async => sub, board: (_) async => throw Exception('offline'));
      expect(r, isNull);
    });
  });

  test('on the walk of the change the missed connection still shows', () {
    final late8 = followTrain(steps(), 1, dep(t0 + 600, delayMin: 8))!;
    expect(missedLink(late8, stepItinerary(late8, from: from, to: to, startS: t0), 2), (leg: 3, line: '040', lateMin: 8));
  });

  test('a cancelled train does not say it is coming', () {
    final s = followTrain(steps(), 1, dep(t0 + 600, status: 'cancelled'))!;
    final it = stepItinerary(s, from: from, to: to, startS: t0);
    final r = tripStep(it, const TripRun(leg: 1, phase: TripPhase.wait), TripTick(now: t0 + 540, cancelled: {1}));
    expect(r.moments, isEmpty);
  });

  test('walking into the wait of a cancelled train in one tick does not board it', () {
    final s = followTrain(steps(), 1, dep(t0 + 600, status: 'cancelled'))!;
    final it = stepItinerary(s, from: from, to: to, startS: t0);
    final r = tripStep(it, const TripRun(leg: 0, phase: TripPhase.walk), TripTick(now: t0 + 900, cancelled: cancelledSteps(s)));
    expect((r.run.leg, r.run.phase), (1, TripPhase.wait));
  });

  test('a train not on the board is no reading', () async {
    final r = await readTrain(steps(), 1, false, nowS: t0, liveAt: 0,
        suburban: () async => Suburban(corridors: const {}, stations: {
              'kif': RailStation(id: 'kif', name: 'Κηφισίας', en: '', lat: 38.01, lon: 23.71, corridors: const []),
            }),
        board: (_) async => const []);
    expect(r, isNull);
  });
}
