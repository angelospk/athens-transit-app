import 'package:athens_transit/core/missed_history.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _day(String date, {List<String>? missed, String source = 'oasa_daily', int networkMissed = 1, int unmeasured = 0}) => {
      'version': 1,
      'date': date,
      'tz': 'Europe/Athens',
      'first_fix': DateTime.utc(int.parse(date.substring(0, 4)), int.parse(date.substring(5, 7)), int.parse(date.substring(8, 10)) - 1, 22).millisecondsSinceEpoch ~/ 1000,
      'last_fix': DateTime.utc(int.parse(date.substring(0, 4)), int.parse(date.substring(5, 7)), int.parse(date.substring(8, 10)), 21).millisecondsSinceEpoch ~/ 1000,
      'fixes': 24,
      'hours': [for (var h = 0; h < 24; h++) {'h': h, 'fixes': 1, 'vehicles': 1, 'dist_m': 1, 'time_s': 1}],
      'by_line': [
        {'line': '040', 'dist_m': 1, 'time_s': 1},
      ],
      'trips': {
        'planned': 20,
        'run': 15,
        'partial': 2,
        'missed': networkMissed,
        'unmeasured': unmeasured,
        'by_line': [
          {
            'line': '040',
            'schedule_source': source,
            'planned': 4,
            'run': 3,
            'partial': 1,
            'missed': 0,
            'unmeasured': unmeasured,
            'missed_trips': missed,
          },
        ],
      },
    };

Map<String, dynamic> _schedule({String source = 'oasa-daily', bool expired = false}) => {
      'source': source,
      'expired': expired,
      'directions': [
        {
          'direction': 0,
          'departures': [
            {'t': '14:30', 'seen': null},
            {'t': '16:15', 'seen': null},
            {'t': '18:00', 'seen': false},
          ],
        },
        {
          'direction': 1,
          'departures': [
            {'t': '15:00', 'seen': null},
          ],
        },
      ],
    };

List<String> _dates() => ['2026-12-23', '2026-12-22', '2026-12-21', '2026-12-18', '2026-12-17'];

void main() {
  final now = DateTime.utc(2026, 12, 24, 10);

  test('flags only departures missed on four of five days, by direction, once per day', () {
    final files = [
      for (var i = 0; i < 5; i++)
        _day(_dates()[i], missed: [if (i > 0) 'go 14:30', if (i > 1) 'come 15:00', if (i == 1) 'go 14:30']),
    ];
    final flags = missedHistory(dayFiles: files, line: '040', schedule: _schedule(), now: now);
    expect(flags, contains(const MissedDeparture(direction: 0, time: '14:30')));
    expect(flags, isNot(contains(const MissedDeparture(direction: 1, time: '15:00'))));
    expect(flags.length, 1);
  });

  test('needs five usable weekdays and replaces an outage with an older weekday', () {
    final files = [
      _day('2026-12-23', missed: ['go 14:30']),
      _day('2026-12-22', missed: ['go 14:30'], networkMissed: 10),
      _day('2026-12-21', missed: ['go 14:30']),
      _day('2026-12-18', missed: ['go 14:30']),
      _day('2026-12-17', missed: ['go 14:30']),
      _day('2026-12-16', missed: ['go 14:30']),
    ];
    expect(missedHistory(dayFiles: files.take(4), line: '040', schedule: _schedule(), now: now), isEmpty);
    expect(missedHistory(dayFiles: files, line: '040', schedule: _schedule(), now: now), hasLength(1));
  });

  test('rejects invalid sources, unmeasured lines, weekends, past and malformed departures', () {
    final files = [for (final date in _dates()) _day(date, source: 'gtfs', missed: ['go 14:30'])];
    expect(missedHistory(dayFiles: files, line: '040', schedule: _schedule(), now: now), isEmpty);
    expect(missedHistory(dayFiles: [for (final date in _dates()) _day(date, missed: ['go 14:30'], unmeasured: 1)], line: '040', schedule: _schedule(), now: now), isEmpty);
    expect(missedHistory(dayFiles: [for (final date in _dates()) _day(date, missed: ['go 14:30'])], line: '040', schedule: _schedule(source: 'gtfs'), now: now), isEmpty);
  });
}
