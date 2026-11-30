// A fix outside the cities (Lefkada) is dropped for the planner and the nearby stops, and kept for the map's dot.
import 'package:athens_transit/data/locate.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('fixAllowed: the city filter, or anywhere for the map', () {
    expect(fixAllowed(37.9755, 23.7348), isTrue); // Athens
    expect(fixAllowed(40.6325, 22.9409), isTrue); // Thessaloniki
    expect(fixAllowed(38.83, 20.70), isFalse); // Lefkada
    expect(fixAllowed(38.83, 20.70, anywhere: true), isTrue);
  });
}
