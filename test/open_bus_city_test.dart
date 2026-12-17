// A tapped notification opens its bus on the map. The city is read before the lookup awaits: if the user
// switches city meanwhile, the answer of the old city is dropped, not shown on the new city's map.
import 'package:athens_transit/background/service.dart';
import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/core/rules.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/main.dart' show openBus, openRule;
import 'package:athens_transit/ui/map_sel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const OpenBus _open = (line: '040', vehicleId: 'b1', stop: 'ΣΤΑΣΗ', lat: 37.97, lon: 23.73, busLat: null, busLon: null, variant: null, city: 'athens', stopId: null);

const _alert = Rule(
  id: 'a', line: '040', variant: '5512', stopIndex: 14, stopId: '380107', stopName: 'ΔΕΛΤΑ',
  mode: AlertMode.minutes, n: 5, days: 0, startMin: 0, endMin: 0,
);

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

  test('only the last of two pending notification taps opens on the map', () async {
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(await SharedPreferences.getInstance());
    final opened = <MapSel?>[];
    void record() => opened.add(mapSel.value);
    mapSel.addListener(record);
    addTearDown(() => mapSel.removeListener(record));
    await Future.wait([openRule(store, _alert), openBus(store, _open)]);
    expect(opened.single, isA<BusSel>());
  });

  test('a live stop lookup respects a later manual city change, even offline', () async {
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(await SharedPreferences.getInstance());
    final opening = openRule(store, _alert);
    store.setCity(City.thessaloniki);
    await opening;
    expect(store.city, City.thessaloniki);
    expect(mapSel.value, isNull);
  });

  // A cold start: the tap of an alert from another city comes before the app's first frame. No frame is on the
  // way, so openBus must not wait for one (it hung there) and the bus opens in the alert's city.
  test('an alert from another city at a cold start: the city switches and the bus opens, no wait for a frame', () async {
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(await SharedPreferences.getInstance());
    expect(store.city, City.athens);
    const axd = (line: '1', vehicleId: 'trip-9', stop: 'ΣΤΑΣΗ', lat: 40.85, lon: 25.87, busLat: null, busLon: null, variant: null, city: 'alexandroupoli', stopId: null);
    await openBus(store, axd).timeout(const Duration(seconds: 5));
    expect(store.city, City.alexandroupoli);
    expect(mapSel.value, isA<BusSel>());
    expect((mapSel.value as BusSel).vehicleId, 'trip-9');
  });
}
