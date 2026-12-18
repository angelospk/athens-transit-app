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
    'suburban markers read /v2/vehicles/suburban, hold the GPS fix and expire after ten minutes',
    () {
      final gps = TrainMarker.parse({
        'updated_at': 100,
        'next_update_at': 105,
        'vehicles': [
          {
            'id': 'proastiakos:1222',
            'line': 'proastiakos:PIRAIR',
            'run': 'proastiakos:run:1222:2026-10-29',
            'mode': 'suburban',
            'headsign': 'Αεροδρόμιο',
            'label': '1222',
            'position': {'kind': 'gps', 'lat': 38, 'lon': 23.1, 'bearing': 270, 'at': 100},
            'delay_s': 60,
            'next_stop': 'proastiakos:6928c3c150ab5bc72b39cee5',
            'at_terminus': false,
            'direction': 0,
            'motion': {
              'path': [
                [38, 23.1],
                [38.001, 23.2],
              ],
              'knots': null,
            },
            'source': 'proastiakos',
          },
          run,
          {
            'id': 'proastiakos:9',
            'line': 'proastiakos:PIRAIR',
            'mode': 'suburban',
            'label': '9',
            'position': {'kind': 'estimate', 'lat': 38, 'lon': 23.1, 'at': 100},
          },
        ],
        'sources': [],
      }, suburban: true).single;
      expect(gps.id, 'gps|1222');
      expect(gps.label, '1222');
      expect(gps.mode, TrainMode.suburban);
      expect(gps.destination, 'Αεροδρόμιο');
      expect(gps.position(135), (38.0, 23.1));
      expect(gps.position(701), isNull);
    },
  );
  test('a suburban row without a headsign or with bad coordinates is dropped or kept safely', () {
    final rows = TrainMarker.parse({
      'vehicles': [
        {
          'id': 'proastiakos:1301',
          'line': 'proastiakos:KIATO',
          'mode': 'suburban',
          'headsign': null,
          'label': '1301',
          'position': {'kind': 'gps', 'lat': 38, 'lon': 23.1, 'at': 100},
        },
        {
          'id': 'proastiakos:1302',
          'line': 'proastiakos:KIATO',
          'mode': 'suburban',
          'headsign': 'Κιάτο',
          'label': '1302',
          'position': {'kind': 'gps', 'lat': 91, 'lon': 23.1, 'at': 100},
        },
      ],
    }, suburban: true);
    expect(rows.single.id, 'gps|1301');
    expect(rows.single.destination, '');
  });
}
