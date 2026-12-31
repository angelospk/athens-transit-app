import 'geo.dart';

enum TrainMode { metro, tram, suburban }

/// Timetable runs have timed distances along a track. A suburban GPS fix
/// stands on its own and is never extrapolated through a junction.
class TrainMarker {
  TrainMarker._(
    this.id,
    this.line,
    this.mode,
    this.destination,
    this.at,
    this.path,
    this.knots,
  );
  final String id, line, destination;
  final TrainMode mode;
  final int at;
  final List<Pt> path;
  final List<(double, int)> knots;

  bool get gps => mode == TrainMode.suburban;
  String get label => gps ? line : '~$line';
  String get color => switch (line) {
    'M1' => '#00A651',
    'M2' => '#E30613',
    'M3' => '#0072BC',
    'T6' || 'T7' => '#F39200',
    _ => '#365580',
  };

  Pt? position(double now) {
    final age = now - at;
    if (age < -30 || age > (gps ? 600 : 90)) return null;
    if (gps) return path.first;
    if (now > knots.last.$2) return null;
    for (var i = 1; i < knots.length; i++) {
      final (a, start) = knots[i - 1];
      final (b, end) = knots[i];
      if (now <= end) {
        return pointAt(
          path,
          a + (b - a) * ((now - start) / (end - start)).clamp(0, 1),
        );
      }
    }
    return null;
  }

  static List<TrainMarker> parse(Object? body, {required bool suburban}) {
    final rows = body is Map ? body['vehicles'] : null;
    if (rows is! List) throw const FormatException('rail vehicles');
    final result = <TrainMarker>[];
    for (final row in rows) {
      if (row is! Map) continue;
      if (suburban) {
        if (row case {
          'id': String id,
          'mode': 'suburban',
          'label': String number,
          'position': {
            'kind': 'gps',
            'at': int at,
            'lat': num lat,
            'lon': num lon,
          },
        }) {
          final to = row['headsign'];
          if (id.isNotEmpty && number.isNotEmpty && _valid(lat, lon)) {
            result.add(
              TrainMarker._(
                'gps|$number',
                number,
                TrainMode.suburban,
                to is String ? to : '',
                at,
                [(lat.toDouble(), lon.toDouble())],
                [],
              ),
            );
          }
        }
      } else if (row case {
        'id': String id,
        'line': String line,
        'mode': String mode,
        'headsign': String to,
        'position': {'kind': 'estimate', 'at': int at},
        'motion': {'path': List path, 'knots': List knots},
      }) {
        if (id.isEmpty ||
            !line.startsWith('stasy:') ||
            (mode != 'metro' && mode != 'tram')) {
          continue;
        }
        final beyond = row['motion']['path_beyond'];
        final track = <Pt>[];
        for (final p in [...path, if (beyond is List) ...beyond]) {
          if (p case [num lat, num lon] when _valid(lat, lon)) {
            track.add((lat.toDouble(), lon.toDouble()));
          } else {
            track.clear();
            break;
          }
        }
        final times = <(double, int)>[];
        for (final k in knots) {
          if (k case [num metres, int time]
              when metres.isFinite &&
                  metres >= 0 &&
                  (times.isEmpty ||
                      (time > times.last.$2 && metres >= times.last.$1))) {
            times.add((metres.toDouble(), time));
          } else {
            times.clear();
            break;
          }
        }
        if (track.length >= 2 && times.length >= 2) {
          result.add(
            TrainMarker._(
              'train|$id',
              line.substring(6),
              mode == 'tram' ? TrainMode.tram : TrainMode.metro,
              to,
              at,
              track,
              times,
            ),
          );
        }
      }
    }
    return result;
  }

  static bool _valid(num lat, num lon) => lat.abs() <= 90 && lon.abs() <= 180;
}
