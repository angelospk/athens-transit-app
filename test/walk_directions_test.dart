import 'package:athens_transit/ui/walk_directions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('walking directions open the platform map app', () {
    expect(
      walkDirectionsUri((37.98, 23.7), ios: true).toString(),
      'https://maps.apple.com/?daddr=37.98,23.7&dirflg=w',
    );
    expect(
      walkDirectionsUri((37.98, 23.7), ios: false).toString(),
      'https://www.google.com/maps/dir/?api=1&destination=37.98,23.7&travelmode=walking&dir_action=navigate',
    );
  });
}
