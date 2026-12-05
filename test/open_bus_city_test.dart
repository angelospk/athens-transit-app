// A tapped notification opens its bus on the map. The city is read before the lookup awaits: if the user
// switches city meanwhile, the answer of the old city is dropped, not shown on the new city's map.
import 'package:athens_transit/background/service.dart';
import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/main.dart' show openBus;
import 'package:athens_transit/ui/map_sel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const OpenBus _open = (line: '040', vehicleId: 'b1', stop: 'ΣΤΑΣΗ', lat: 37.97, lon: 23.73, busLat: null, busLon: null, variant: null, city: 'athens');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => mapSel.value = null);

  test('the notification\'s bus opens on the map of its city', () async {
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(await SharedPreferences.getInstance());
    await openBus(store, _open);
    expect(mapSel.value, isA<BusSel>());
  });

  test('a city switch while the lookup runs: nothing opens on the other city\'s map', () async {
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(await SharedPreferences.getInstance());
    final open = openBus(store, _open); // runs up to its first await
    store.setCity(City.thessaloniki);
    await open;
    expect(mapSel.value, isNull);
  });
}
