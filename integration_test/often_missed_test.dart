import 'dart:convert';

import 'package:athens_transit/core/athens_time.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

Map<String, dynamic> _day(String date, String time) => {
      'version': 1,
      'date': date,
      'tz': 'Europe/Athens',
      'first_fix': athensInstant(DateTime.parse('${date}T00:00:00')).millisecondsSinceEpoch ~/ 1000,
      'last_fix': athensInstant(DateTime.parse('${date}T23:00:00')).millisecondsSinceEpoch ~/ 1000,
      'fixes': 24,
      'hours': [for (var h = 0; h < 24; h++) {'h': h, 'fixes': 1, 'vehicles': 1, 'dist_m': 1, 'time_s': 1}],
      'by_line': [
        {'line': '040', 'dist_m': 1, 'time_s': 1},
      ],
      'trips': {
        'planned': 20,
        'run': 15,
        'partial': 2,
        'missed': 1,
        'unmeasured': 0,
        'by_line': [
          {'line': '040', 'schedule_source': 'oasa_daily', 'planned': 4, 'run': 3, 'partial': 1, 'missed': 1, 'unmeasured': 0, 'missed_trips': ['go $time']},
        ],
      },
    };

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('timetable shows an often-missed departure after history loads', (t) async {
    final net = athens();
    final now = athensWall(DateTime.now().toUtc());
    final minute = now.hour * 60 + now.minute + 20;
    final hm = '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';
    net.on(r'/v1/lines/040/schedule$', (_) => json({
          'line': '040',
          'date': athensDay(DateTime.now().toUtc()),
          'expired': false,
          'source': 'oasa-daily',
          'directions': [
            {'direction': 0, 'headsign': 'ΣΥΝΤΑΓΜΑ', 'departures': [{'t': hm, 'seen': null}]},
          ],
        }));
    final dates = <String>[];
    for (var days = 1; dates.length < 5; days++) {
      final d = DateTime.utc(now.year, now.month, now.day - days);
      if (d.weekday <= DateTime.friday) dates.add('${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
    }
    net.on(r'raw.githubusercontent.com/angelospk/staseis-rt/stats/v1/days/\d{4}-\d{2}-\d{2}\.json$', (r) {
      final date = r.url.pathSegments.last.substring(0, 10);
      return json(_day(date, hm));
    });
    await startApp(t, net, () async {
      await openLine(t, '040');
      await t.tap(find.text('Πειραιάς - Σύνταγμα').first);
      await waitFor(t, find.text('→ Σύνταγμα'));
      await t.tap(find.text('Δρομολόγια'));
      await waitFor(t, find.textContaining('Συχνά δεν περνάει'));
      expect(find.textContaining(hm), findsWidgets);
    });
  });
}
