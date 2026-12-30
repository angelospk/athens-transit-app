// «Το τελευταίο προς το σπίτι» (screen 24): Friday and Saturday evening the app suggests an alert for
// the last bus of the day that passes the home stop, coming from the far end.
import 'package:athens_transit/core/eta.dart';
import 'package:athens_transit/core/last_bus.dart';
import 'package:athens_transit/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

const lat0 = 38.0, lon0 = 23.7;
List<double> north(double m) => [lat0 + m / 111195, lon0];

// Centre (a) — home (b, 3600 m from a, 600 m from c) — suburb end (c).
final st = LineStatic.fromJson({
  'id': '040',
  'variants': {
    'out': {
      'headsign': 'ΚΕΝΤΡΟ - ΠΡΟΑΣΤΙΟ',
      'direction': 0,
      'shape': [
        for (final m in [0.0, 4200.0]) north(m),
      ],
      'stops': ['a', 'b', 'c'],
    },
    'in': {
      'headsign': 'ΠΡΟΑΣΤΙΟ - ΚΕΝΤΡΟ',
      'direction': 0,
      'shape': [
        for (final m in [4200.0, 0.0]) north(m),
      ],
      'stops': ['c', 'b', 'a'],
    },
  },
  'stops': {
    for (final (id, m) in [('a', 0.0), ('b', 3600.0), ('c', 4200.0)])
      id: {'name': id, 'lat': north(m)[0], 'lon': north(m)[1]},
  },
});

final sched = {
  'line': '040',
  'source': 'oasa-daily',
  'directions': [
    {
      'direction': 0,
      'headsign': 'ΠΡΟΑΣΤΙΟ',
      'departures': [
        for (final t in ['22:00', '23:30', '24:40']) {'t': t},
      ],
    },
    {
      'direction': 1,
      'headsign': 'ΚΕΝΤΡΟ',
      'departures': [
        for (final t in ['22:10', '23:10']) {'t': t},
      ],
    },
  ],
};

void main() {
  test('the last run of a direction, after midnight too, and when it passes the stop', () {
    final r = lastRun(sched, st, 'out', 1)!;
    expect(r.t, '24:40');
    expect(r.atStopS, 24 * 3600 + 40 * 60 + (3600 / 4.2).round());
    expect(lastRun(const {'directions': []}, st, 'out', 1), isNull);
    expect(
      lastRun({...sched, 'expired': true}, st, 'out', 1),
      isNull,
    ); // an old feed: not today's last
  });

  test('home: the direction that comes from the far end (most of the line before the stop)', () {
    final h = homeLast(sched, st, ['b'])!;
    expect((h.variant, h.t, h.from), ('out', '24:40', 'a'));
  });

  test('the evening nudge: next evening at 21:00 Athens (every day)', () {
    // Wednesday 2026-10-28 12:00 UTC (14:00 Athens, EET) -> same day 21:00 Athens = 19:00 UTC.
    expect(
      nextNudgeUtc(DateTime.utc(2026, 10, 28, 12)),
      DateTime.utc(2026, 10, 28, 19),
    );
    // Friday 21:30 Athens -> Saturday 21:00.
    expect(
      nextNudgeUtc(DateTime.utc(2026, 10, 30, 19, 30)),
      DateTime.utc(2026, 10, 31, 19),
    );
    // Saturday 22:00 Athens -> Sunday 21:00.
    expect(
      nextNudgeUtc(DateTime.utc(2026, 10, 31, 20)),
      DateTime.utc(2026, 11, 1, 19),
    );
  });

  test('the evening of the suggestion: 20:00 to 03:00 Athens', () {
    expect(
      lastBusEvening(DateTime.utc(2026, 10, 30, 18, 30)),
      isTrue,
    ); // Fri 20:30
    expect(
      lastBusEvening(DateTime.utc(2026, 10, 31, 21, 30)),
      isTrue,
    ); // Sat 23:30
    expect(lastBusEvening(DateTime.utc(2026, 10, 29, 19)), isTrue); // Thu 21:00
    expect(lastBusEvening(DateTime.utc(2026, 11, 1, 19)), isTrue); // Sun 21:00
    expect(
      lastBusEvening(DateTime.utc(2026, 10, 30, 23, 30)),
      isTrue,
    ); // Sat 01:30
    expect(
      lastBusEvening(DateTime.utc(2026, 10, 31, 0, 59)),
      isTrue,
    ); // Sun 02:59
    expect(lastBusEvening(DateTime.utc(2026, 10, 31, 1)), isFalse); // Sun 03:00
    expect(
      lastBusEvening(DateTime.utc(2026, 10, 31, 12)),
      isFalse,
    ); // Sat 14:00
  });

  test('plannedEtas falls back to the next scheduled runs within 12 hours', () {
    // 20:00 Athens, run at 24:40 is 4 h 40 min away.
    expect(plannedEtas(['24:40'], st, 'out', 0, 20 * 3600), [
      4 * 3600 + 40 * 60,
    ]);
    // 11:00 Athens, the same run is 13 h 40 min away: beyond the fallback.
    expect(plannedEtas(['24:40'], st, 'out', 0, 11 * 3600), isEmpty);
    // 00:30 Athens, the next morning's first run at 05:00 is 4 h 30 min away.
    expect(plannedEtas(['05:00'], st, 'out', 0, 30 * 60), [4 * 3600 + 30 * 60]);
    // Normal hourly horizon still wins when something is within it.
    expect(plannedEtas(['20:30', '24:40'], st, 'out', 0, 20 * 3600), [30 * 60]);
  });

  test('lastBusIsLive requires non-timetable city and fresh vehicle GPS', () {
    final live = LineLive(
      line: '040',
      updatedAt: 1000,
      nextUpdateAt: 1030,
      vehicles: const [
        Vehicle(id: 'b1', lat: 37.9, lon: 23.7, positionAt: 980),
      ],
    );
    expect(lastBusIsLive(live: live, nowS: 1000, timetableOnly: false), isTrue);
    expect(lastBusIsLive(live: live, nowS: 1000, timetableOnly: true), isFalse);
    expect(
      lastBusIsLive(live: live, nowS: 1200, timetableOnly: false),
      isFalse,
    ); // stale GPS
    expect(
      lastBusIsLive(live: null, nowS: 1000, timetableOnly: false),
      isFalse,
    );
  });

  test('Athens midnight in UTC, either side of the October change', () {
    expect(
      athensMidnightUtc(DateTime.utc(2026, 10, 28, 12)),
      DateTime.utc(2026, 10, 27, 22),
    );
    expect(
      athensMidnightUtc(DateTime.utc(2026, 10, 20, 12)),
      DateTime.utc(2026, 10, 19, 21),
    );
  });

  test('a time of the day the clock goes back: 23:00 Athens is 21:00 UTC, not 20:00', () {
    expect(
      athensDayUtc(DateTime.utc(2026, 10, 25, 12), 23 * 3600),
      DateTime.utc(2026, 10, 25, 21),
    );
    expect(
      athensDayUtc(DateTime.utc(2026, 10, 25, 12), 0),
      DateTime.utc(2026, 10, 24, 21),
    );
  });

  test('remind the last run: after Athens midnight the timetable is the new day\'s, so its last run is the next night\'s', () {
    // Wed 2026-11-11 00:30 Athens (EET) = 2026-11-10 22:30 UTC; last run passes at 25:10.
    final now = DateTime.utc(2026, 11, 10, 22, 30);
    final at = athensDayUtc(now, 25 * 3600 + 10 * 60);
    expect(
      at,
      DateTime.utc(2026, 11, 11, 23, 10),
    ); // Thu 01:10 Athens, not tonight's 01:10
    expect(lastRunDayLabel(now, at), 'την Πέμπτη');
    // Wed 23:50 Athens, run at 24:20: tonight, 30 minutes ahead, no day named.
    final late = DateTime.utc(2026, 11, 11, 21, 50);
    final at2 = athensDayUtc(late, 24 * 3600 + 20 * 60);
    expect(at2, DateTime.utc(2026, 11, 11, 22, 20));
    expect(lastRunDayLabel(late, at2), isNull);
  });

  // The backend (staseis-rt) names the schedule by the Athens calendar day and turns it at 00:00
  // (docs/research/24-after-midnight-2026-12-01.md): the run's seconds count from that day's midnight.
  group('the last run counts from the schedule\'s own day (issue #24)', () {
    Map<String, dynamic> day(String date) => {'date': date};

    test('00:30: the schedule of the new day, the run at 25:10 is the next night\'s', () {
      final now = DateTime.utc(
        2026,
        11,
        30,
        22,
        30,
      ); // Tue 2026-12-01 00:30 Athens (EET)
      expect(
        scheduleMomentUtc(day('2026-12-01'), 25 * 3600 + 10 * 60, now),
        DateTime.utc(2026, 12, 1, 23, 10),
      ); // Wed 01:10
    });

    test('00:10 with a schedule still of the day before (a cached copy): 24:40 is 00:40 tonight, not tomorrow', () {
      final now = DateTime.utc(2026, 11, 30, 22, 10); // 00:10 Athens on the 1st
      final at = scheduleMomentUtc(day('2026-11-30'), 24 * 3600 + 40 * 60, now);
      expect(at, DateTime.utc(2026, 11, 30, 22, 40));
      expect(at.isAfter(now), isTrue);
      expect(lastRunDayLabel(now, at), isNull);
    });

    test('02:30 with the day before: a 26:10 run has gone, it is not set for tomorrow', () {
      final now = DateTime.utc(2026, 12, 1, 0, 30); // 02:30 Athens on the 1st
      final at = scheduleMomentUtc(day('2026-11-30'), 26 * 3600 + 10 * 60, now);
      expect(at, DateTime.utc(2026, 12, 1, 0, 10)); // 02:10 Athens
      expect(at.isBefore(now), isTrue);
    });

    test('02:30 with the new day (what the backend serves): a 26:10 run is tomorrow\'s 02:10', () {
      final now = DateTime.utc(2026, 12, 1, 0, 30);
      expect(
        scheduleMomentUtc(day('2026-12-01'), 26 * 3600 + 10 * 60, now),
        DateTime.utc(2026, 12, 2, 0, 10),
      );
    });

    test('a normal evening: the run at 23:10 is tonight, 3 hours ahead', () {
      final now = DateTime.utc(2026, 11, 30, 18); // 20:00 Athens
      expect(
        scheduleMomentUtc(day('2026-11-30'), 23 * 3600 + 10 * 60, now),
        DateTime.utc(2026, 11, 30, 21, 10),
      );
    });

    test('no date, or a garbled one: today\'s, as before', () {
      final now = DateTime.utc(2026, 11, 30, 18);
      final want = DateTime.utc(2026, 11, 30, 21, 10);
      expect(scheduleMomentUtc(const {}, 23 * 3600 + 10 * 60, now), want);
      expect(scheduleMomentUtc(day('soon'), 23 * 3600 + 10 * 60, now), want);
      expect(
        scheduleMomentUtc(day('2026-13-45'), 23 * 3600 + 10 * 60, now),
        want,
      );
      expect(
        scheduleMomentUtc(day('2026-02-30'), 23 * 3600 + 10 * 60, now),
        want,
      );
    });

    test(
      'the night the clocks go back (Sun 2026-10-25, 04:00 EEST to 03:00 EET)',
      () {
        final now = DateTime.utc(
          2026,
          10,
          24,
          21,
          40,
        ); // 00:40 Athens (EEST) on the 25th
        // Saturday\'s schedule, run at 24:30: 00:30 EEST, 10 minutes ago.
        expect(
          scheduleMomentUtc(day('2026-10-24'), 24 * 3600 + 30 * 60, now),
          DateTime.utc(2026, 10, 24, 21, 30),
        );
        // Sunday\'s schedule, run at 26:00: 02:00 on the 26th, after the change: EET.
        expect(
          scheduleMomentUtc(day('2026-10-25'), 26 * 3600, now),
          DateTime.utc(2026, 10, 26, 0),
        );
      },
    );
  });
}
