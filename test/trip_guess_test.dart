// citybus.gr buses with a device id get their run from the timetable; the backend marks it (staseis-rt #200,
// contract rev 27) and the bus card says «πιθανό δρομολόγιο».
import 'package:athens_transit/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('trip_guess: true only when the backend says so', () {
    Vehicle v(Map<String, dynamic> extra) => Vehicle.fromJson({'id': 'x', 'lat': 38.0, 'lon': 21.7, 'position_at': 1, ...extra});
    expect(v({'trip_id': '7', 'trip_label': '18:15 Α → Β', 'trip_guess': true}).tripGuess, isTrue);
    expect(v({'trip_id': '7', 'trip_label': '18:15 Α → Β', 'trip_guess': false}).tripGuess, isFalse);
    expect(v({'trip_id': '7', 'trip_label': '18:15 Α → Β'}).tripGuess, isFalse); // Athens, Thessaloniki, older servers
  });
}
