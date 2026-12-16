const eveningFrom = (37.9755, 23.7356);
const eveningTo = (37.8926, 23.7471);

Map<String, dynamic> eveningFixture(int now) {
  const board = (37.974, 23.735),
      transfer = (37.951, 23.739),
      off = (37.894, 23.747);
  Map<String, Object?> point((double, double) p, [String? id]) => {
    'lat': p.$1,
    'lon': p.$2,
    'stop': id,
  };
  Map<String, Object?> leg(
    String kind,
    Object from,
    Object to,
    int start,
    int end, {
    String? line,
    String? run,
  }) => {
    'kind': kind,
    'from': from,
    'to': to,
    'depart_at': now + start,
    'arrive_at': now + end,
    'distance_m': kind == 'walk' ? 100 : null,
    'line': line,
    'run': run,
    'mode': 'bus',
  };
  Map<String, Object?> trip(
    int start,
    String run,
    String line, {
    bool change = false,
  }) {
    final end = start + (change ? 930 : 690);
    return {
      'depart_at': now + start,
      'arrive_at': now + end,
      'duration_s': end - start,
      'transfers': change ? 1 : 0,
      'legs': [
        leg(
          'walk',
          point(eveningFrom),
          point(board, 'oasa:1'),
          start,
          start + 120,
        ),
        leg(
          'ride',
          point(board, 'oasa:1'),
          change ? point(transfer, 'oasa:2') : point(off, 'oasa:3'),
          start + 120,
          start + 600,
          line: line,
          run: run,
        ),
        if (change) ...[
          leg(
            'walk',
            point(transfer, 'oasa:2'),
            point(transfer, 'oasa:2'),
            start + 600,
            start + 630,
          ),
          leg(
            'ride',
            point(transfer, 'oasa:2'),
            point(off, 'oasa:3'),
            start + 690,
            start + 840,
            line: 'oasa:550',
            run: 'link',
          ),
        ],
        leg('walk', point(off, 'oasa:3'), point(eveningTo), end - 90, end),
      ],
    };
  }

  return {
    'itineraries': [
      trip(480, 'first', 'oasa:040', change: true),
      trip(1200, 'later', 'oasa:X14'),
    ],
    'stops': {
      'oasa:1': {'name': 'Σύνταγμα'},
      'oasa:2': {'name': 'Αλλαγή'},
      'oasa:3': {'name': 'Ελληνικό'},
    },
    'lines': {
      'oasa:040': {'color': '#1122AA'},
    },
  };
}

Map<String, Object?> eveningBoard(int firstAt, {bool missing = false}) => {
  'arrivals': [
    // A different run at the same stop must never supply this itinerary's countdown.
    {'run': 'other', 'at': firstAt - 400, 'source': 'live', 'line': 'oasa:040'},
    if (!missing)
      {
        'run': 'first',
        'at': firstAt,
        'source': 'live',
        'vehicle': 'oasa:vehicle:42',
      },
  ],
};
