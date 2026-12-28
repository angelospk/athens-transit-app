// The long-term statistics, ported from athens-transit-map/tests/stats.test.ts and
// tests/stats-load.test.ts (validDay).
import 'package:athens_transit/core/stats.dart';
import 'package:flutter_test/flutter_test.dart';

// 00:00 and 23:59 on 2026-10-06 in Athens (UTC+3).
final t0 = DateTime.utc(2026, 10, 5, 21).millisecondsSinceEpoch ~/ 1000;
final t24 = t0 + 86399;

Map<String, dynamic> _hour(
  int h, {
  int fixes = 10,
  int vehicles = 0,
  double distM = 0,
  double timeS = 0,
}) => {
  'h': h,
  'fixes': fixes,
  'vehicles': vehicles,
  'lines': 1,
  'dist_m': distM,
  'time_s': timeS,
};

Map<String, dynamic> _line(String id, double speed, double hours) => {
  'line': id,
  'fixes': 1,
  'vehicles': 1,
  'time_s': hours * 3600,
  'dist_m': speed / 3.6 * hours * 3600,
};

Map<String, dynamic> _file({
  String date = '2026-10-06',
  int fixes = 0,
  int first = 0,
  int last = 0,
  List<Map<String, dynamic>> byLine = const [],
  List<Map<String, dynamic>>? hours,
}) => {
  'version': 1,
  'date': date,
  'tz': 'Europe/Athens',
  'generated_at': 0,
  'first_fix': first,
  'last_fix': last,
  'fixes': fixes,
  'vehicles': 0,
  'lines': byLine.length,
  'by_line': byLine,
  'hours':
      hours ??
      [
        for (var h = 0; h < 24; h++)
          _hour(
            h,
            fixes: 10,
            vehicles: h,
            distM: h * 100.0,
            timeS: h == 0 ? 0.0 : 36.0,
          ),
      ],
};

DayStats _day({
  int fixes = 0,
  int first = 0,
  int last = 0,
  int Function(int)? fixesPerHour,
}) => DayStats.fromJson(
  _file(
    fixes: fixes,
    first: first,
    last: last,
    hours: [
      for (var h = 0; h < 24; h++)
        _hour(
          h,
          fixes: fixesPerHour == null ? 10 : fixesPerHour(h),
          vehicles: h,
          distM: h * 100.0,
          timeS: h == 0 ? 0.0 : 36.0,
        ),
    ],
  ),
);

DayStats _full({
  int first = 0,
  int last = 0,
  int Function(int)? fixesPerHour,
}) => _day(fixes: 1, first: first, last: last, fixesPerHour: fixesPerHour);

// Long-term helpers: complete days of known hours and lines.
DayStats _ld(
  String date,
  double? Function(int) kmhAt, {
  int vehicles = 100,
  List<Map<String, dynamic>> byLine = const [],
}) => DayStats.fromJson(
  _file(
    date: date,
    fixes: 1,
    first: t0,
    last: t24,
    byLine: byLine,
    hours: [
      for (var h = 0; h < 24; h++)
        _hour(
          h,
          fixes: 10,
          vehicles: vehicles,
          distM: (kmhAt(h) ?? 0) * 1000,
          timeS: kmhAt(h) == null ? 0.0 : 3600.0,
        ),
    ],
  ),
);

void main() {
  group('gaps', () {
    test('names the hours before the first fix and after the last', () {
      expect(gaps(_full(first: t0 + 2 * 3600 + 600, last: t24)), [0, 1]);
      expect(gaps(_full(first: t0, last: t0 + 21 * 3600)), [22, 23]);
      expect(gaps(_day()), hasLength(24));
    });

    test('names the service hours without any fix', () {
      expect(gaps(_full(first: t0, last: t24)), isEmpty);
      // Night hours 1-4 are often empty: not a gap.
      expect(
        gaps(
          _full(
            first: t0,
            last: t24,
            fixesPerHour: (h) => h >= 1 && h <= 4 ? 0 : 5,
          ),
        ),
        isEmpty,
      );
      expect(
        gaps(_full(first: t0, last: t24, fixesPerHour: (h) => h < 12 ? 0 : 5)),
        [5, 6, 7, 8, 9, 10, 11],
      );
    });
  });

  group('complete / isWeekend', () {
    test('a day with gaps is not complete', () {
      expect(complete(_ld('2026-10-07', (_) => 10.0)), isTrue);
      expect(complete(_full(first: t0 + 12 * 3600, last: t24)), isFalse);
    });

    test('Saturday and Sunday are the weekend', () {
      expect(
        [
          for (final d in [
            '2026-10-09',
            '2026-10-10',
            '2026-10-11',
            '2026-10-12',
          ])
            isWeekend(d),
        ],
        [false, true, true, false],
      );
    });
  });

  group('hourBand', () {
    test('pools sums per hour, never a mean of means; min-max of the days', () {
      final a = _ld('2026-10-07', (h) => h == 3 ? null : 10.0);
      // Day b: hour 8 has 3x the time of day a at 20 km/h; pooled = (10*1 + 20*3) / 4 = 17.5.
      final b = DayStats.fromJson(
        _file(
          date: '2026-10-08',
          fixes: 1,
          first: t0,
          last: t24,
          hours: [
            for (var h = 0; h < 24; h++)
              h == 8
                  ? _hour(
                      h,
                      vehicles: 100,
                      distM: 3 * 20000.0,
                      timeS: 3 * 3600.0,
                    )
                  : _hour(h, vehicles: 100, distM: 20000.0, timeS: 3600.0),
          ],
        ),
      );
      final band = hourBand([a, b]);
      expect(band, hasLength(24));
      expect(band[8].kmh, closeTo(17.5, 1e-9));
      expect(band[8].min, 10);
      expect(band[8].max, 20);
      expect(band[8].n, 2);
      expect(band[3].kmh, 20);
      expect(band[3].min, 20);
      expect(band[3].max, 20);
      expect(band[3].n, 1);
      expect(hourBand([])[0], (h: 0, kmh: null, min: null, max: null, n: 0));
    });
  });

  group('byDayType', () {
    test(
      'splits weekdays from the weekend; vehicles a plain mean, speed pooled',
      () {
        final t = byDayType([
          _ld('2026-10-08', (_) => 10.0, vehicles: 100),
          _ld('2026-10-09', (_) => 20.0, vehicles: 200),
          _ld('2026-10-10', (_) => 30.0, vehicles: 50),
        ]);
        expect(t.weekday.days, 2);
        expect(t.weekend.days, 1);
        expect(t.weekday.hours[9].h, 9);
        expect(t.weekday.hours[9].vehicles, 150);
        expect(t.weekday.hours[9].kmh, closeTo(15, 1e-9));
        expect(t.weekend.hours[9].vehicles, 50);
        expect(t.weekend.hours[9].kmh, closeTo(30, 1e-9));
        expect(
          t.weekday.kmh,
          closeTo(15, 1e-9),
        ); // the whole group pooled: sum dist / sum time
        expect(t.weekend.kmh, closeTo(30, 1e-9));
        final empty = byDayType([]);
        expect(empty.weekend.days, 0);
        expect(empty.weekend.kmh, isNull);
        expect(empty.weekend.hours, hasLength(24));
        expect(empty.weekend.hours[0], (h: 0, vehicles: null, kmh: null));
      },
    );
  });

  group('lineTrends', () {
    // Weekdays 07, 08, 09 (Wed-Fri), weekend 10, 11, Monday 12 the latest.
    List<DayStats> days(List<Map<String, dynamic>> latest) => [
      _ld(
        '2026-10-07',
        (_) => 10.0,
        byLine: [
          _line('a', 20, 20),
          _line('b', 10, 20),
          _line('c', 15, 20),
          _line('thin', 10, 20),
        ],
      ),
      _ld(
        '2026-10-08',
        (_) => 10.0,
        byLine: [_line('a', 20, 20), _line('b', 20, 60), _line('c', 15, 20)],
      ),
      _ld(
        '2026-10-10',
        (_) => 10.0,
        byLine: [_line('a', 99, 20), _line('b', 99, 20), _line('c', 99, 20)],
      ),
      _ld('2026-10-12', (_) => 10.0, byLine: latest),
    ];

    test(
      'compares the latest day with the earlier days of its type, pooled',
      () {
        final r = lineTrends(
          days([
            _line('a', 10, 20),
            _line('b', 22.5, 20),
            _line('c', 15, 20),
            _line('thin', 5, 14),
          ]),
          5,
        )!;
        expect(r.date, '2026-10-12');
        expect(r.weekend, isFalse);
        expect(r.baseDays, 2);
        expect(r.eligible, 3);
        // a: 20 -> 10 = -50 %. b: base (10*20 + 20*60) / 80 = 17.5 -> 22.5. c: no change, in neither list.
        expect([for (final x in r.slower) x.line], ['a']);
        expect(r.slower[0].change, closeTo(-0.5, 1e-9));
        expect([for (final x in r.faster) x.line], ['b']);
        expect(r.faster[0].base, closeTo(17.5, 1e-9));
        expect(r.faster[0].kmh, closeTo(22.5, 1e-9));
      },
    );

    test('orders by change and keeps n', () {
      final d = days([
        _line('a', 18, 20),
        _line('b', 1, 20),
        _line('c', 14, 20),
      ]);
      expect([for (final x in lineTrends(d, 2)!.slower) x.line], ['b', 'a']);
      expect([for (final x in lineTrends(d, 1)!.slower) x.line], ['b']);
    });

    test('is null with fewer than 2 earlier days of the same type', () {
      final d = days([]);
      expect(
        lineTrends(d.take(3).toList(), 5),
        isNull,
      ); // latest Saturday, no earlier weekend day
      expect(lineTrends([d[0], d[3]], 5), isNull);
    });
  });

  group('validDay', () {
    test(
      'rejects a file that is not the day asked for or has broken hours',
      () {
        final d = _file(
          date: '2026-10-07',
          fixes: 24,
          first: t0,
          last: t0 + 86399,
          byLine: [
            {'line': '1', 'fixes': 24, 'vehicles': 1, 'dist_m': 1, 'time_s': 1},
          ],
          hours: [
            for (var h = 0; h < 24; h++)
              _hour(h, fixes: 1, vehicles: 1, distM: 1, timeS: 1),
          ],
        );
        Map<String, dynamic> edit(Map<String, dynamic> f) =>
            Map<String, dynamic>.of(f);
        expect(validDay(d, '2026-10-07'), isTrue);
        expect(validDay(d, '2026-10-08'), isFalse);
        expect(validDay(edit(d)..['version'] = 2, '2026-10-07'), isFalse);
        final short = [
          for (final h in d['hours'] as List) h as Map<String, dynamic>,
        ]..removeAt(0);
        expect(validDay(edit(d)..['hours'] = short, '2026-10-07'), isFalse);
        final moved = [
          for (var i = 0; i < 24; i++)
            if (i == 3)
              {...(d['hours'] as List)[i] as Map<String, dynamic>, 'h': 4}
            else
              (d['hours'] as List)[i] as Map<String, dynamic>,
        ];
        expect(validDay(edit(d)..['hours'] = moved, '2026-10-07'), isFalse);
        final negative = [
          for (var i = 0; i < 24; i++)
            if (i == 3)
              {...(d['hours'] as List)[i] as Map<String, dynamic>, 'time_s': -1}
            else
              (d['hours'] as List)[i] as Map<String, dynamic>,
        ];
        expect(validDay(edit(d)..['hours'] = negative, '2026-10-07'), isFalse);
        expect(
          validDay(
            edit(d)
              ..['by_line'] = [
                {'line': '1', 'dist_m': double.nan},
              ],
            '2026-10-07',
          ),
          isFalse,
        );
        expect(
          validDay(edit(d)..['tz'] = 'Mars/Olympus', '2026-10-07'),
          isFalse,
        );
      },
    );
  });

  group('lineReliability', () {
    DayStats reliabilityDay(
      String date, {
      required int missed,
      bool expired = false,
      int totalMissed = 5,
      String source = 'oasa_daily',
      int unmeasured = 0,
      int run = 18,
    }) {
      final row = {
        'line': 'A',
        'planned': 20,
        'run': run,
        'partial': 0,
        'missed': missed,
        'unmeasured': unmeasured,
        'schedule_source': source,
      };
      return DayStats.fromJson({
        ..._file(date: date, fixes: 1, first: t0, last: t24),
        'trips': {
          'gtfs': 'g',
          'gtfs_expired': expired,
          'planned': 100,
          'run': 95,
          'partial': 0,
          'missed': totalMissed,
          'unmeasured': 0,
          'by_line': [row],
        },
      });
    }

    test('splits complete OASA days and ignores unreliable days', () {
      final r = lineReliability(
        [
          reliabilityDay('2026-10-08', missed: 2), // weekday
          reliabilityDay('2026-10-10', missed: 3), // weekend
          reliabilityDay('2026-10-13', missed: 9, totalMissed: 30),
        ],
        'A',
        minMeasured: 1,
      );
      expect(r.weekday, (missed: 2, measured: 20));
      expect(r.weekend, (missed: 3, measured: 20));
    });

    test(
      'an expired GTFS feed counts when the line has the OASA daily timetable',
      () {
        final r = lineReliability(
          [
            reliabilityDay('2026-10-08', missed: 2, expired: true),
            reliabilityDay('2026-10-10', missed: 3, expired: true),
            reliabilityDay(
              '2026-10-12',
              missed: 9,
              expired: true,
              source: 'gtfs',
            ),
            reliabilityDay(
              '2026-10-13',
              missed: 9,
              expired: true,
              unmeasured: 1,
            ),
          ],
          'A',
          minMeasured: 1,
        );
        expect(r.weekday, (missed: 2, measured: 20));
        expect(r.weekend, (missed: 3, measured: 20));
      },
    );

    test(
      'ignores a malformed line row that missed more trips than it measured',
      () {
        final bad = reliabilityDay('2026-10-08', missed: 2);
        final row = bad.trips!.byLine.first;
        final json = {
          'line': row.line,
          'planned': 20,
          'run': 1,
          'partial': 5,
          'missed': 25,
          'unmeasured': 0,
          'schedule_source': 'oasa_daily',
        };
        final day = DayStats.fromJson({
          ..._file(date: '2026-10-08', fixes: 1, first: t0, last: t24),
          'trips': {
            'gtfs': 'g',
            'gtfs_expired': false,
            'planned': 100,
            'run': 95,
            'partial': 0,
            'missed': 2,
            'unmeasured': 0,
            'by_line': [json],
          },
        });
        final r = lineReliability([day], 'A', minMeasured: 1);
        expect(r.weekday, isNull);
        expect(r.weekend, isNull);
      },
    );

    test('requires the minimum measured trips for each side', () {
      final r = lineReliability(
        [reliabilityDay('2026-10-08', missed: 1)],
        'A',
        minMeasured: 21,
      );
      expect(r.weekday, isNull);
      expect(r.weekend, isNull);
    });

    test('ignores incomplete, non-daily, unmeasured and unseen line rows', () {
      final incomplete = reliabilityDay('2026-10-08', missed: 1);
      final incompleteJson =
          _file(date: '2026-10-08', fixes: 1, first: t0, last: t24)
            ..['hours'] = [
              for (final h in incomplete.hours)
                if (h.h != 10)
                  {
                    'h': h.h,
                    'fixes': h.fixes,
                    'vehicles': h.vehicles,
                    'lines': h.lines,
                    'dist_m': h.distM,
                    'time_s': h.timeS,
                  },
            ];
      final incompleteDay = DayStats.fromJson(incompleteJson);
      final noSource = reliabilityDay('2026-10-09', missed: 1, source: 'gtfs');
      final unmeasured = reliabilityDay('2026-10-10', missed: 1, unmeasured: 1);
      final unseenJson = _file(
        date: '2026-10-12',
        fixes: 1,
        first: t0,
        last: t24,
      );
      unseenJson['trips'] = {
        'gtfs': 'g',
        'gtfs_expired': false,
        'planned': 100,
        'run': 95,
        'partial': 0,
        'missed': 5,
        'unmeasured': 0,
        'by_line': [
          {
            'line': 'A',
            'planned': 20,
            'run': 0,
            'partial': 0,
            'missed': 0,
            'unmeasured': 0,
            'schedule_source': 'oasa_daily',
          },
        ],
      };
      final r = lineReliability(
        [incompleteDay, noSource, unmeasured, DayStats.fromJson(unseenJson)],
        'A',
        minMeasured: 1,
      );
      expect(r.weekday, isNull);
      expect(r.weekend, isNull);
    });
  });

  group('worstOver', () {
    test('sums missed trips per line over the days and ranks by share; small lines are not ranked', () {
      final days = [
        _tripDay('2026-10-01', [
          ('A', 20, 15, 5),
          ('B', 20, 19, 1),
          ('C', 5, 1, 4),
        ]),
        _tripDay('2026-10-02', [
          ('A', 20, 10, 10),
          ('B', 20, 18, 2),
          ('C', 5, 1, 4),
        ]),
      ];
      final w = worstOver(days, n: 5);
      expect(w.missed.map((x) => (x.line, x.missed, x.measured)), [
        ('A', 15, 40),
        ('B', 3, 40),
      ]);
      expect(w.expiredDays, 0);
    });

    test('a day a line was never seen does not count for it (it may not have run at all)', () {
      final days = [
        _tripDay('2026-10-01', [('A', 20, 0, 20)]),
        _tripDay('2026-10-02', [('A', 20, 18, 2)]),
      ];
      expect(
        worstOver(days).missed.map((x) => (x.line, x.missed, x.measured)),
        [('A', 2, 20)],
      );
    });

    test('slowest lines by pooled speed over the days, with enough hours; days with an expired timetable counted', () {
      final days = [
        _tripDay(
          '2026-10-01',
          const [],
          expired: true,
          byLine: [_line('S', 10, 10), _line('F', 20, 10), _line('X', 5, 1)],
        ),
        _tripDay(
          '2026-10-02',
          const [],
          byLine: [_line('S', 14, 10), _line('F', 20, 10)],
        ),
      ];
      final w = worstOver(days, n: 1);
      expect(w.slow.map((x) => x.line), ['S']);
      expect(w.slow.first.kmh, closeTo(12, 0.01));
      expect(w.expiredDays, 1);
    });
  });

  group('slowStarts (start_delay, as the web ranks it)', () {
    Map<String, dynamic> dl(
      String line,
      int runs,
      int sum,
      List<List<int>> minutes,
    ) => {
      'line': line,
      'runs': runs,
      'mean_s': 0,
      'p90_s': 0,
      'sum_s': sum,
      'minutes': minutes,
    };
    DayStats withDelay(String date, List<Map<String, dynamic>>? lines) =>
        DayStats.fromJson({
          ..._file(date: date, fixes: 1, first: t0, last: t24),
          if (lines != null) 'start_delay': {'runs': 0, 'by_line': lines},
        });

    // Two hand-made days. A: 10 runs (mean 98 s) + 12 runs (mean 430 s). B: 25 runs on day 1 only. C: 19 runs.
    // A day 1: 6 runs in minute 0 (30 s each) + 4 in minute 3 (200 s each) = 980 s.
    // A day 2: 4 runs in minute 0 (30 s) + 8 in minute 10 (630 s) = 5160 s.
    final d1 = withDelay('2026-10-01', [
      dl('A', 10, 980, [
        [0, 6],
        [3, 4],
      ]),
      dl('B', 25, 250, [
        [-1, 5],
        [0, 20],
      ]), // 5 x -30 s + 20 x 20 s
      dl('C', 19, 1900, [
        [1, 19],
      ]),
    ]);
    final d2 = withDelay('2026-10-02', [
      dl('A', 12, 5160, [
        [0, 4],
        [10, 8],
      ]),
    ]);
    final old = withDelay(
      '2026-09-20',
      null,
    ); // before the backend measured start delays

    test('the mean is the sum of sum_s over the sum of runs (not a mean of the days\' means)', () {
      final r = slowStarts([d1, d2, old]);
      final a = r.rows.firstWhere((x) => x.line == 'A');
      expect(a.runs, 22);
      expect(
        a.meanS,
        closeTo(6140 / 22, 1e-9),
      ); // 279.09; the mean of the two day means would be 264
    });

    test('p90 comes from the summed histograms: the first minute reaching ceil(0.9 x runs), plus 1', () {
      final r = slowStarts([d1, d2]);
      // A: need ceil(19.8) = 20; running totals 10 (min 0), 14 (min 3), 22 (min 10) -> minute 10 -> «κάτω από 11′».
      expect(r.rows.firstWhere((x) => x.line == 'A').p90Min, 11);
      // B: need ceil(22.5) = 23; -1: 5, 0: 25 -> minute 0 -> 1.
      expect(r.rows.firstWhere((x) => x.line == 'B').p90Min, 1);
    });

    test('worst first; a line under 20 runs is not ranked; days without the field are skipped and not counted', () {
      final r = slowStarts([old, d1, d2]);
      expect(r.rows.map((x) => x.line), ['A', 'B']);
      expect(r.days, 2);
      expect(r.runs, 10 + 25 + 19 + 12);
      expect(r.eligible, 2);
      expect(slowStarts([d1, d2], n: 1).rows.map((x) => x.line), ['A']);
      expect(slowStarts([d1, d2], minRuns: 10).rows.map((x) => x.line), [
        'A',
        'C',
        'B',
      ]);
    });

    test('no day with the field: no ranking and no measured day', () {
      final r = slowStarts([old, old]);
      expect(r.days, 0);
      expect(r.rows, isEmpty);
    });

    test('a line whose histogram does not add up to its runs, or a malformed one, is dropped, not fatal', () {
      final bad = withDelay('2026-10-03', [
        dl('A', 30, 100, [
          [0, 5],
        ]), // histogram has 5 runs, not 30
        {'line': 'Z', 'runs': 30, 'sum_s': 1, 'minutes': 'x'},
        dl('B', 25, 250, [
          [-1, 5],
          [0, 20],
        ]),
      ]);
      expect(slowStarts([bad]).rows.map((x) => x.line), ['B']);
    });

    test('a tie on the mean goes to the higher p90, then the line id', () {
      final t = withDelay('2026-10-03', [
        dl('B2', 20, 600, [
          [0, 10],
          [2, 10],
        ]), // mean 30 s, p90 -> minute 2 -> 3
        dl('B1', 20, 600, [
          [0, 18],
          [10, 2],
        ]), // mean 30 s, p90 -> minute 0 -> 1
        dl('A1', 20, 600, [
          [0, 18],
          [10, 2],
        ]),
      ]);
      expect(slowStarts([t]).rows.map((x) => x.line), ['B2', 'A1', 'B1']);
    });
  });
}

// "Ποιες γραμμές πήγαν χειρότερα" over the last days: missed trips and pooled speed, summed per line.
Map<String, dynamic> _trips(
  List<(String, int planned, int run, int missed)> lines, {
  bool expired = false,
}) => {
  'gtfs': 'g',
  'gtfs_expired': expired,
  'planned': 0,
  'run': 0,
  'partial': 0,
  'missed': 0,
  'unmeasured': 0,
  'by_line': [
    for (final (l, p, r, m) in lines)
      {
        'line': l,
        'planned': p,
        'run': r,
        'partial': 0,
        'missed': m,
        'unmeasured': 0,
      },
  ],
};

DayStats _tripDay(
  String date,
  List<(String, int, int, int)> lines, {
  bool expired = false,
  List<Map<String, dynamic>> byLine = const [],
}) => DayStats.fromJson({
  ..._file(date: date, byLine: byLine),
  'trips': _trips(lines, expired: expired),
});
