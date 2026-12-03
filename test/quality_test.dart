import 'package:athens_transit/core/quality.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final day = <String, dynamic>{
    'headways': {
      'by_line': [
        {'line': '040', 'dir': 0, 'n': 50, 'cv_h': 0.3, 'wait_min': 4.2, 'mean_headway_s': 480},
        {'line': '040', 'dir': 1, 'n': 50, 'cv_h': 0.8, 'wait_min': 9.0, 'mean_headway_s': 600},
        {'line': '550', 'dir': 0, 'n': 50, 'cv_h': 0.5, 'wait_min': 7.0}, // no mean: no pill from it
      ],
    },
    'origin_otp': {
      'by_line': [
        {'line': '601', 'measured': 20, 'on_time': 15, 'share': 0.75},
        {'line': '602', 'measured': 3, 'on_time': 3, 'share': 1.0}, // too few runs
      ],
    },
  };

  test('half minutes', () {
    expect([halfMin(4.2), halfMin(4.3), halfMin(7), halfMin(0.4)], ['4', '4½', '7', '½']);
  });

  test('a frequent direction: the wait, and the usual one below three bars', () {
    final a = lineQuality(day, '040', 0)!;
    expect((a.kind, a.level, a.value, a.usual), (QualityKind.wait, 3, '~4′', null));
    final b = lineQuality(day, '040', 1)!;
    expect((b.level, b.value, b.usual), (1, '~9′', '~5′'));
    expect(lineQuality(day, '040', null), isNull); // direction unknown, no on-time share either
    expect(lineQuality(day, '550', 0), isNull);
  });

  test('a sparse line: runs on time out of 10, from 5 measured runs', () {
    final q = lineQuality(day, '601', null)!;
    expect((q.kind, q.level, q.value), (QualityKind.otp, 2, '8'));
    expect(lineQuality(day, '602', null), isNull);
    expect(lineQuality(null, '040', 0), isNull);
    expect([otpLevel(.8), otpLevel(.7999), otpLevel(.7), otpLevel(.69)], [3, 2, 2, 1]);
  });

  test('the timetable direction of a variant, by its last place', () {
    final dirs = [
      {'direction': 0, 'headsign': 'ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ'},
      {'direction': 1, 'headsign': 'ΣΥΝΤΑΓΜΑ - ΠΕΙΡΑΙΑΣ(ΠΡΟΣΩΡΙΝΗ)'},
    ];
    expect(matchDirection(dirs, 'ΠΕΙΡΑΙΑΣ - Σύνταγμα'), 0);
    expect(matchDirection(dirs, 'ΣΥΝΤΑΓΜΑ - ΠΕΙΡΑΙΑΣ'), 1);
    expect(matchDirection(dirs, 'ΚΗΦΙΣΙΑ'), isNull);
    expect(matchDirection([dirs.first], 'ΚΥΚΛΙΚΗ'), 0);
  });

  // The 7-day detail under the pill (web QualityPill.svelte, quality.ts lastDates/dayBars/onTimeWindow).
  test('lastDates: n dates ending at the given one, oldest first, across a month end', () {
    expect(lastDates('2026-11-03', 7), ['2026-10-28', '2026-10-29', '2026-10-30', '2026-10-31', '2026-11-01', '2026-11-02', '2026-11-03']);
  });

  test('dayBars: one bar per day of the same kind; a day without data is an empty slot', () {
    final bars = dayBars([('a', day), ('b', null), ('c', <String, dynamic>{})], QualityKind.wait, '040', 1);
    expect(bars, [(date: 'a', value: 9.0, level: 1), null, null]);
    expect(dayBars([('a', day)], QualityKind.otp, '601', null), [(date: 'a', value: 0.75, level: 2)]);
    expect(dayBars([('a', day)], QualityKind.wait, '601', 0), [null]); // the line has only an on-time share that day
    expect(dayBars([('a', day)], QualityKind.otp, '602', null), [null]); // too few runs
  });

  group('onTimeWindow', () {
    tearDown(() => debugLocale = null);
    test('in Greek, as the web', () {
      debugLocale = greek;
      expect(onTimeWindow({'early_s': 60, 'late_s': 300}), 'από 1′ νωρίτερα έως 5′ αργότερα');
      expect(onTimeWindow({'late_s': 300}), 'από την ώρα του έως 5′ αργότερα');
      expect(onTimeWindow(null), 'από την ώρα του έως 5′ αργότερα');
      expect(onTimeWindow({'early_s': 90, 'late_s': 300}), 'από 1,5′ νωρίτερα έως 5′ αργότερα');
      expect(onTimeWindow({'early_s': '60', 'late_s': -1}), 'από την ώρα του έως 5′ αργότερα');
    });
    test('in English', () {
      debugLocale = english;
      expect(onTimeWindow({'early_s': 60, 'late_s': 300}), 'from 1′ early to 5′ late');
      expect(onTimeWindow(null), 'from on time to 5′ late');
      expect(onTimeWindow({'early_s': 90, 'late_s': 300}), 'from 1.5′ early to 5′ late');
    });
  });
}
