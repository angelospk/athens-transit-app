import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/core/trip_bus.dart';
import 'package:flutter_test/flutter_test.dart';

const _departure = 1797494400;
const _run = '1547_day_7_4372_2020';

Pt _at(num north, [num east = 0]) => (38 + north / 111195, 23.7 + east / 87600);

Vehicle _bus(
  int offset,
  num metres, {
  String id = 'a',
  String variant = 'out',
  String next = 'middle',
  String? run,
  bool guessed = false,
  double? speed,
}) {
  final at = _at(metres);
  return Vehicle(
    id: id,
    variant: variant,
    positionAt: _departure + offset,
    lat: at.$1,
    lon: at.$2,
    nextStopId: next,
    tripId: run,
    tripGuess: guessed,
    speed: speed,
    path: speed == null ? null : [at, _at(650)],
  );
}

LineStatic _route({bool loop = false, bool sharedStreet = false}) {
  final stops = {
    'start': _at(-250),
    'board': _at(0),
    'middle': _at(400),
    'end': _at(650),
  };
  List<List<double>> shape(List<Pt> pts) => [
    for (final p in pts) [p.$1, p.$2],
  ];
  return LineStatic.fromJson({
    'id': '040',
    'stops': {
      for (final e in stops.entries)
        e.key: {'name': e.key, 'lat': e.value.$1, 'lon': e.value.$2},
    },
    'variants': {
      'out': {
        'headsign': 'Out',
        'stops': loop
            ? ['board', 'middle', 'end', 'board']
            : stops.keys.toList(),
        'shape': shape(
          loop
              ? [_at(0), _at(650), _at(650, 200), _at(0, 200), _at(0)]
              : [_at(-250), _at(650)],
        ),
      },
      'back': {
        'headsign': 'Back',
        'stops': stops.keys.toList().reversed.toList(),
        'shape': shape(
          sharedStreet
              ? [_at(-250), _at(650), _at(650, 200), _at(-250, 200)]
              : [_at(650), _at(-250)],
        ),
      },
    },
  });
}

class _Trace {
  _Trace({String? run, bool loop = false, bool sharedStreet = false})
    : st = _route(loop: loop, sharedStreet: sharedStreet),
      step = RouteStep(
        kind: StepKind.bus,
        line: '040',
        variant: 'out',
        from: 'board',
        to: 'end',
        i: loop ? 0 : 1,
        j: loop ? 2 : 3,
        min: 4,
        run: run,
      );

  final watch = TripBusWatch();
  final RouteStep step;
  final LineStatic st;
  final leg = PlanLeg(
    kind: 'ride',
    departAt: _departure,
    arriveAt: _departure + 240,
    fromAt: _at(0),
    toAt: _at(650),
  );

  ({bool boarded, String? vehicle, bool passed, bool holdWait}) tick(
    int elapsed,
    num? metres, {
    int? gpsAt,
    int? feedAt,
    List<Vehicle>? buses,
  }) {
    final now = _departure + elapsed;
    return watch.observe(
      step,
      leg,
      now: now,
      fix: metres == null
          ? null
          : (t: _departure + (gpsAt ?? elapsed), at: _at(metres)),
      st: st,
      live: buses == null
          ? null
          : LineLive(
              line: '040',
              updatedAt: _departure + (feedAt ?? elapsed),
              nextUpdateAt: now + 30,
              vehicles: buses,
            ),
    );
  }
}

void main() {
  test('live co-motion can start beyond the stop with 30-second bus polls', () {
    final trace = _Trace();
    for (var t = 0; t <= 60; t += 10) {
      final poll = t ~/ 30 * 30;
      final observed = trace.tick(
        t,
        70 + t * 4,
        feedAt: poll,
        buses: [_bus(poll, 75 + poll * 4, speed: 4)],
      );
      expect(observed.boarded, t == 60, reason: 'GPS at +${t}s');
      expect(observed.vehicle, t == 60 ? 'a' : null);
    }
  });

  test(
    'slow offline pullout survives a long light and resumes along the route',
    () {
      final trace = _Trace();
      for (final (t, metres) in [
        (0, 0),
        (12, 38),
        (24, 58),
        (60, 67),
        (98, 68),
        (112, 132),
        (126, 201),
      ]) {
        final observed = trace.tick(t, metres);
        expect(observed.boarded, t == 126, reason: 'GPS at +${t}s');
        expect(observed.vehicle, isNull);
      }
    },
  );

  test('offline boarding still requires a recent stop visit', () {
    final trace = _Trace();
    for (final (t, metres) in [
      (0, 0),
      (25, 70),
      (60, 70),
      (95, 70),
      (130, 70),
      (165, 70),
      (200, 70),
      (210, 135),
      (220, 200),
    ]) {
      expect(trace.tick(t, metres).boarded, isFalse);
    }
  });

  test('forecasts cannot borrow raw movement from before co-motion', () {
    final trace = _Trace();
    final frozen = _bus(10, 0, speed: 4);
    expect(trace.tick(0, 0, buses: [_bus(0, -78)]).boarded, isFalse);
    for (var t = 10; t <= 110; t += 10) {
      expect(trace.tick(t, (t - 10) * 4, buses: [frozen]).boarded, isFalse);
    }
  });

  test('old bus history cannot discard a fresh run of matching raw fixes', () {
    final trace = _Trace();
    var boarded = false;
    for (var t = 0; t <= 130; t += 10) {
      final metres = t <= 90 ? 0 : (t - 90) * 4;
      final at = t <= 90 ? 0 : t;
      boarded = trace.tick(t, metres, buses: [_bus(at, metres)]).boarded;
      if (t < 130) expect(boarded, isFalse);
    }
    expect(boarded, isTrue);
  });

  for (final oppositeOnly in [false, true]) {
    test(
      'route motion with ${oppositeOnly ? 'an opposite-only' : 'an empty'} feed carries no vehicle ID',
      () {
        final trace = _Trace();
        for (var t = 0; t <= 20; t += 10) {
          final observed = trace.tick(
            t,
            t * 6,
            buses: [if (oppositeOnly) _bus(t, 120 - t * 6, variant: 'back')],
          );
          expect(observed.boarded, t == 20);
          expect(observed.vehicle, isNull);
        }
      },
    );
  }

  test('parallel service on a shared street leaves boarding ambiguous', () {
    final trace = _Trace(sharedStreet: true);
    for (var t = 0; t <= 60; t += 10) {
      final observed = trace.tick(
        t,
        t * 6,
        buses: [_bus(t, t * 6, variant: 'back')],
      );
      expect(observed.boarded, isFalse);
      expect(observed.vehicle, isNull);
    }
  });

  test('a bare OASA run ID confirms the scheduled bus passing early', () {
    final trace = _Trace(run: 'oasa:run:$_run:2026-12-17');
    expect(
      trace
          .tick(
            -30,
            0,
            buses: [_bus(-30, -115, next: 'board', run: _run)],
          )
          .passed,
      isFalse,
    );
    expect(
      trace.tick(-10, 0, buses: [_bus(-10, 75, run: _run)]).passed,
      isTrue,
    );
  });

  test('an unrelated known run cannot establish a miss', () {
    for (final run in ['other-run', 'oasa:run:$_run:2026-12-16']) {
      final trace = _Trace(run: 'oasa:run:$_run:2026-12-17');
      expect(
        trace
            .tick(
              0,
              0,
              buses: [_bus(0, -115, next: 'board', run: run)],
            )
            .passed,
        isFalse,
      );
      expect(
        trace.tick(20, 0, buses: [_bus(20, 75, run: run)]).passed,
        isFalse,
      );
    }
  });

  test(
    'a vehicle identified as another run during passage cannot mark a miss',
    () {
      final trace = _Trace(run: 'oasa:run:$_run:2026-12-17');
      expect(
        trace.tick(0, 0, buses: [_bus(0, -85, next: 'board')]).passed,
        isFalse,
      );
      expect(
        trace.tick(20, 0, buses: [_bus(20, 65, run: 'other')]).passed,
        isFalse,
      );
    },
  );

  test('a guessed run does not allow an early miss', () {
    final trace = _Trace(run: 'oasa:run:$_run:2026-12-17');
    expect(
      trace
          .tick(
            -30,
            0,
            buses: [_bus(-30, -115, next: 'board', run: _run, guessed: true)],
          )
          .passed,
      isFalse,
    );
    expect(
      trace
          .tick(-10, 0, buses: [_bus(-10, 75, run: _run, guessed: true)])
          .passed,
      isFalse,
    );
  });

  for (final badFix in [null, 180]) {
    test(
      'an approaching bus survives one ${badFix == null ? 'missing fix' : 'GPS jump'}',
      () {
        final trace = _Trace();
        expect(
          trace.tick(0, 0, buses: [_bus(0, -85, next: 'board')]).passed,
          isFalse,
        );
        expect(
          trace.tick(10, badFix, buses: [_bus(10, -48, next: 'board')]).passed,
          isFalse,
        );
        expect(trace.tick(20, 0, buses: [_bus(20, 65)]).passed, isTrue);
      },
    );
  }

  test(
    'a vehicle poll awaits a fresh post-passage fix even if the feed drops',
    () {
      final trace = _Trace();
      expect(
        trace.tick(0, 0, buses: [_bus(0, -85, next: 'board')]).passed,
        isFalse,
      );
      expect(
        trace.tick(20, 0, gpsAt: 16, buses: [_bus(19, 65)]).passed,
        isFalse,
      );
      expect(trace.tick(24, 0, gpsAt: 16, buses: []).passed, isFalse);
      expect(trace.tick(28, 0).passed, isTrue);
    },
  );

  test('passage observed during a GPS outage still needs a rider fix', () {
    final trace = _Trace();
    expect(
      trace.tick(0, 0, buses: [_bus(0, -85, next: 'board')]).passed,
      isFalse,
    );
    expect(trace.tick(20, null, buses: [_bus(20, 65)]).passed, isFalse);
    expect(trace.tick(25, null).passed, isFalse);
    expect(trace.tick(30, 0).passed, isTrue);
  });

  test('a return to a loop terminus can follow its unambiguous departure', () {
    final trace = _Trace(loop: true);
    expect(
      trace.tick(0, 0, buses: [_bus(0, 0, next: 'board')]).passed,
      isFalse,
    );
    expect(
      trace.tick(20, 0, buses: [_bus(20, 100, next: 'board')]).passed,
      isTrue,
    );
  });

  test('small server skew never lets a rider fix confirm a future passage', () {
    final trace = _Trace();
    expect(
      trace.tick(0, 0, buses: [_bus(0, -85, next: 'board')]).passed,
      isFalse,
    );
    expect(
      trace.tick(18, 0, feedAt: 20, buses: [_bus(20, 65)]).passed,
      isFalse,
    );
    expect(trace.tick(19, 0, gpsAt: 20).passed, isFalse);
    expect(trace.tick(21, 0).passed, isTrue);
  });
  test('a larger future offset cannot establish passage', () {
    final trace = _Trace();
    expect(
      trace.tick(0, 0, buses: [_bus(0, -85, next: 'board')]).passed,
      isFalse,
    );
    expect(
      trace.tick(18, 0, feedAt: 25, buses: [_bus(25, 65)]).passed,
      isFalse,
    );
    expect(trace.tick(21, 0, buses: [_bus(25, 65)]).passed, isFalse);
    expect(trace.tick(27, 0).passed, isFalse);
  });
}
