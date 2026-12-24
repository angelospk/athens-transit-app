
import 'package:athens_transit/core/athens_time.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

Map<String, dynamic> _day(String date, String time) => {
      'version': 1,
      'date': date,
      'tz': 'Europe/Athens',
      'first_fix': athensInstant(DateTime.parse('${date}T00:00:00Z')).millisecondsSinceEpoch ~/ 1000,
      'last_fix': athensInstant(DateTime.parse('${date}T23:00:00Z')).millisecondsSinceEpoch ~/ 1000,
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
    final fixedNow = DateTime.utc(2026, 12, 24, 10);
    const hm = '12:20';
    net.on(r'/v1/lines/040/schedule$', (_) => json({
          'line': '040',
          'date': athensDay(fixedNow),
          'expired': false,
          'source': 'oasa-daily',
          'directions': [
            {'direction': 0, 'headsign': 'ΣΥΝΤΑΓΜΑ', 'departures': [{'t': hm, 'seen': null}]},
          ],
        }));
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
      expect(find.text('Συχνά δεν περνάει: $hm'), findsOneWidget);
    }, clockMs: () => fixedNow.millisecondsSinceEpoch);
  });
}
