// #59: the city's map is on the phone. It downloads on Wi-Fi only, again when OpenFreeMap publishes new
// tiles (a new tile set version), and goes when the setting is off.
import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/data/offline_map.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const v1 = '20261122_124456_pt', v2 = '20261129_120000_pt';
  MapAction act({bool on = true, bool wifi = true, String? v = v1, List<({String city, String v})> have = const []}) =>
      mapAction(enabled: on, wifi: wifi, version: v, have: have, city: 'athens');

  test('downloads on Wi-Fi when missing or out of date, never on mobile data', () {
    expect(act(), MapAction.download);
    expect(act(wifi: false), MapAction.keep);
    expect(act(have: [(city: 'athens', v: v1)]), MapAction.keep);
    expect(act(v: v2, have: [(city: 'athens', v: v1)]), MapAction.download);
    expect(act(v: null), MapAction.keep); // the version could not be read: nothing to compare
    expect(act(have: [(city: 'thessaloniki', v: v1)]), MapAction.download); // another city's map is not this one
  });

  test('the setting off deletes it, on any network', () {
    expect(act(on: false, wifi: false, have: [(city: 'athens', v: v1)]), MapAction.delete);
    expect(act(on: false), MapAction.keep);
  });

  test('a city map box is the urban area: about 40 MB for Athens at full street zoom', () {
    final b = City.athens.mapBox;
    expect(b.s < 37.95 && b.n > 38.05 && b.w < 23.65 && b.e > 23.95, isTrue); // Piraeus to Kifisia, the airport
    expect((b.n - b.s) * (b.e - b.w), lessThan(0.2)); // 0.3 x 0.5 degrees: measured ~38 MB (z0-14)
  });

  test('corridor bounds add a 400 m buffer around all trip points', () {
    final b = corridorBounds([(37.98, 23.72), (37.99, 23.73)]);
    expect(b.south, closeTo(37.9764, .0001));
    expect(b.west, lessThan(23.716));
    expect(b.north, closeTo(37.9936, .0001));
    expect(b.east, greaterThan(23.734));
    expect(corridorArea(b), lessThan(.001));
  });
}
