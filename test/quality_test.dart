import 'package:athens_transit/core/quality.dart';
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
}
