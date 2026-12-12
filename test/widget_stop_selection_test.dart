import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/data/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const a = FavStop(name: 'A', lat: 38, lon: 23);
  const b = FavStop(name: 'B', lat: 38.1, lon: 23);
  test('widget selection persists per city and falls back when removed', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = AppStore(prefs)..addFav(a)..addFav(b);
    expect(store.widgetStop?.key, a.key);
    store.setWidgetStop(b);
    store.setCity(City.volos);
    expect(store.widgetStop, isNull);
    store.addFav(a);
    store.setCity(City.athens);
    expect(store.widgetStop?.key, b.key);
    final reopened = AppStore(prefs);
    expect(reopened.widgetStop?.key, b.key);
    reopened.removeFav(b);
    expect(reopened.widgetStop?.key, a.key);
    reopened.removeFav(a);
    expect(reopened.widgetStop, isNull);
    reopened.setCity(City.volos);
    expect(reopened.widgetStop?.key, a.key);
  });
}
