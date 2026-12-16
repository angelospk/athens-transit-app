import 'package:athens_transit/core/train_marker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final run = {
    'id': 'stasy:run:1',
    'mode': 'metro',
    'line': 'stasy:M1',
    'headsign': 'ΠΕΙΡΑΙΑΣ',
    'position': {'kind': 'estimate', 'at': 1000},
    'motion': {
      'path': [
        [38, 23],
        [38.001, 23],
      ],
      'path_beyond': [
        [38.001, 23],
        [38.001, 23.001],
      ],
      'knots': [
        [0, 1000],
        [111, 1010],
        [111, 1020],
        [198, 1030],
      ],
    },
  };
  final train = TrainMarker.parse({
    'vehicles': [run],
  }, suburban: false).single;
  test(
    'estimate follows a bend, dwells and stops at the end of the prediction',
    () {
      expect(train.label, '~M1');
      expect(train.position(1005)!.$1, closeTo(38.0005, .00001));
      expect(train.position(1019), train.position(1010));
      expect(train.position(1025)!.$2, closeTo(23.0005, .00001));
      expect(train.position(1031), isNull);
    },
  );
  test('a broken feed row cannot remove a valid neighbour or create a false position', () {
    final rows = TrainMarker.parse({
      'vehicles': [
        null,
        {
          ...run,
          'motion': {
            'path': [
              [38, 23],
              [39, 24],
            ],
            'knots': [
              [0, 1],
              [5, 1],
            ],
          },
        },
        run,
      ],
    }, suburban: false);
    expect(rows.single.id, train.id);
    expect(train.position(900), isNull);
  });
  test(
    'suburban markers hold the measured fix and expire after ten minutes',
    () {
      final gps = TrainMarker.parse({
        'trains': [
          {
            'train': '1222',
            'position_at': 100,
            'lat': 38,
            'lon': 23.1,
            'to': 'Αεροδρόμιο',
            'speed_kmh': 50,
          },
        ],
      }, suburban: true).single;
      expect(gps.label, '1222');
      expect(gps.position(135), (38.0, 23.1));
      expect(gps.position(701), isNull);
    },
  );
}
