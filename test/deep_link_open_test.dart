// #65: a staseis.gr link opens its city, then its stop or line on the map. A stop or line the city's data does
// not know leaves the city's map as it is.
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/core/deep_link.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/main.dart' show openDeepLink, openLink;
import 'package:athens_transit/ui/map_sel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Athens: two stops of 040 (ids 60718, 60719) and one of 550 at the same corner as 60718.
const _athensTrips = {
  's': [
    ['ΣΥΝΤΑΓΜΑ', 37.9755, 23.7348, '60718'],
    ['ΠΕΙΡΑΙΑΣ', 37.9420, 23.6470, '60719'],
    ['ΣΥΝΤΑΓΜΑ', 37.9756, 23.7349, '70000'],
  ],
  'l': {
    '040': {'1': [0, 1], '2': [1, 0]},
    '550': {'3': [2]},
  },
};

const _thessTrips = {
  's': [
    ['ΚΑΜΑΡΑ', 40.6330, 22.9510, '1001'],
  ],
  'l': {
    '01': {'1': [0]},
  },
};

// 040: two directions, to ΠΕΙΡΑΙΑΣ (variants 1, 3) and to ΣΥΝΤΑΓΜΑ (variant 2).
const _line040 = {
  'id': '040',
  'variants': {
    '1': {'headsign': 'ΠΕΙΡΑΙΑΣ', 'direction': 0, 'shape': [], 'stops': ['a', 'b']},
    '2': {'headsign': 'ΣΥΝΤΑΓΜΑ', 'direction': 1, 'shape': [], 'stops': ['b', 'a']},
    '3': {'headsign': 'ΠΕΙΡΑΙΑΣ', 'direction': 0, 'shape': [], 'stops': ['a', 'b']},
  },
  'stops': {
    'a': {'name': 'ΣΥΝΤΑΓΜΑ', 'lat': 37.9755, 'lon': 23.7348},
    'b': {'name': 'ΠΕΙΡΑΙΑΣ', 'lat': 37.9420, 'lon': 23.6470},
  },
};

const _metro = {
  'stations': [
    {'name': 'Σύνταγμα', 'lat': 37.9753, 'lon': 23.7355, 'lines': ['M2', 'M3']},
    {'name': 'Σύνταγμα', 'lat': 37.9750, 'lon': 23.7360, 'lines': ['T6']},
    {'name': 'Δ. ΠΛΑΚΕΝΤΙΑΣ', 'lat': 38.0246, 'lon': 23.8343, 'lines': ['M3']},
    {'name': 'Ελληνικό', 'lat': 37.8924, 'lon': 23.7474, 'lines': ['M2']},
    {'name': 'Ελληνικό', 'lat': 37.8925, 'lon': 23.7475, 'lines': ['T7']},
  ],
};

Api _api(City c) => Api(
      city: c,
      cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
      client: MockClient((r) async {
        const json = {'content-type': 'application/json; charset=utf-8'};
        final u = r.url.toString();
        Object? body;
        if (u == tripsUrl) body = _athensTrips;
        if (u == City.thessaloniki.trips) body = _thessTrips;
        if (u == metroUrl) body = _metro;
        if (u == '${City.athens.static}/lines.json') body = {'lines': [{'id': '040', 'name': 'ΣΥΝΤΑΓΜΑ - ΠΕΙΡΑΙΑΣ'}, {'id': '550', 'name': 'x'}]};
        if (u == '${City.thessaloniki.static}/lines.json') body = {'lines': [{'id': '01', 'name': 'x'}]};
        if (u == '${City.athens.static}/lines/040.json') body = _line040;
        return body == null ? http.Response('{}', 404) : http.Response(jsonEncode(body), 200, headers: json);
      }),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppStore store;
  late Map<City, Api> apis;
  Api api(City c) => apis[c] ??= _api(c);

  setUp(() async {
    mapSel.value = null;
    apis = {};
    SharedPreferences.setMockInitialValues({});
    store = AppStore(await SharedPreferences.getInstance());
  });

  Future<void> open(String url) => openDeepLink(store, parseDeepLink(Uri.parse(url))!, api: api);

  test('a bus stop link opens only the physical platform it names', () async {
    await open('https://staseis.gr/athens/stop/oasa-60718');
    final sel = mapSel.value as StopSel;
    expect(sel.stop.name, 'ΣΥΝΤΑΓΜΑ');
    expect((sel.stop.lat, sel.stop.lon), (37.9755, 23.7348));
    expect(sel.stop.lines, ['040']);
  });

  test('a link to another city switches to it first', () async {
    expect(store.city, City.athens);
    await open('https://staseis.gr/thessaloniki/stop/oasa-1001');
    expect(store.city, City.thessaloniki);
    expect((mapSel.value as StopSel).stop.name, 'ΚΑΜΑΡΑ');
  });

  test('a trip link asks the planner for both ends, in its city', () async {
    addTearDown(() => planRequest.value = null);
    store.setCity(City.thessaloniki);
    await open('https://staseis.gr/athens/?from=37.97625,23.73625&fn=A&to=38.07375,23.80875');
    expect(store.city, City.athens);
    expect(planRequest.value?.from?.label, 'A');
    expect(planRequest.value?.from?.pts, [(37.97625, 23.73625)]);
    expect(planRequest.value?.to?.pts, [(38.07375, 23.80875)]);
    expect(planRequest.value?.to?.label, isNotEmpty);
  });

  test('a city page only switches the city', () async {
    await open('https://staseis.gr/thessaloniki/');
    expect(store.city, City.thessaloniki);
    expect(mapSel.value, isNull);
  });

  test('an old link without a city stays in the city open now', () async {
    store.setCity(City.thessaloniki);
    await open('https://staseis.gr/?stop=oasa:1001');
    expect(store.city, City.thessaloniki);
    expect((mapSel.value as StopSel).stop.name, 'ΚΑΜΑΡΑ');
  });

  test('a stop the city does not know: the city\'s map, nothing open', () async {
    await open('https://staseis.gr/thessaloniki/stop/oasa-60718');
    expect(store.city, City.thessaloniki);
    expect(mapSel.value, isNull);
  });

  test('a line opens its card with all directions', () async {
    await open('https://staseis.gr/athens/line/oasa-040');
    final sel = mapSel.value as LineSel;
    expect(sel.line, '040');
    expect(sel.variants, isNull);
  });

  test('?dir= picks the web\'s direction (its order of termini)', () async {
    await open('https://staseis.gr/athens/line/oasa-040?dir=1');
    expect((mapSel.value as LineSel).variants, {'2'});
    await open('https://staseis.gr/athens/line/oasa-040?dir=0');
    expect((mapSel.value as LineSel).variants, {'1', '3'});
  });

  test('a line the city does not know: nothing open', () async {
    await open('https://staseis.gr/athens/line/oasa-999');
    expect(mapSel.value, isNull);
  });

  test('a metro line (no card in the app): nothing open', () async {
    await open('https://staseis.gr/athens/line/stasy-M3');
    expect(mapSel.value, isNull);
  });

  test('a STASY station opens the station of its mode', () async {
    await open('https://staseis.gr/athens/stop/stasy-%CF%83%CF%85%CE%BD%CF%84%CE%B1%CE%B3%CE%BC%CE%B1-metro');
    var sel = mapSel.value as StationSel;
    expect(sel.name, 'Σύνταγμα');
    expect(sel.lines, ['M2', 'M3']);
    await open('https://staseis.gr/athens/stop/stasy-%CF%83%CF%85%CE%BD%CF%84%CE%B1%CE%B3%CE%BC%CE%B1-tram');
    sel = mapSel.value as StationSel;
    expect(sel.lines, ['T6']);
  });

  test('STASY station ids normalize separators and keep metro or tram mode', () async {
    await open('https://staseis.gr/athens/stop/stasy-%CE%B4.%20%CF%80%CE%BB%CE%B1%CE%BA%CE%B5%CE%BD%CF%84%CE%B9%CE%B1%CF%82-metro');
    var sel = mapSel.value as StationSel;
    expect(sel.name, 'Δ. ΠΛΑΚΕΝΤΙΑΣ');
    expect(sel.lines, ['M3']);

    await open('https://staseis.gr/athens/stop/stasy-%CE%B5%CE%BB%CE%BB%CE%B7%CE%BD%CE%B9%CE%BA%CE%BF-metro');
    sel = mapSel.value as StationSel;
    expect(sel.lines, ['M2']);

    await open('https://staseis.gr/athens/stop/stasy-%CE%B5%CE%BB%CE%BB%CE%B7%CE%BD%CE%B9%CE%BA%CE%BF-tram');
    sel = mapSel.value as StationSel;
    expect(sel.lines, ['T7']);

    // Mode-less STASY link falls back cleanly to the matching station name.
    await open('https://staseis.gr/athens/stop/stasy-%CE%B4.-%CF%80%CE%BB%CE%B1%CE%BA%CE%B5%CE%BD%CF%84%CE%B9%CE%B1%CF%82');
    sel = mapSel.value as StationSel;
    expect(sel.name, 'Δ. ΠΛΑΚΕΝΤΙΑΣ');
    expect(sel.lines, ['M3']);
  });

  test('a suburban rail station opens with its railway id', () async {
    await open('https://staseis.gr/athens/stop/proastiakos-6928c3c150ab5bc72b39cee5');
    final sel = mapSel.value as StationSel;
    expect((sel.name, sel.railId), ('Αγ. Ανάργυροι', '6928c3c150ab5bc72b39cee5'));
    await open('https://staseis.gr/athens/stop/proastiakos-nope');
    expect(mapSel.value, same(sel)); // an unknown station opens nothing new
  });

  test('stations are Athens only', () async {
    await open('https://staseis.gr/thessaloniki/stop/proastiakos-6928c3c150ab5bc72b39cee5');
    expect(mapSel.value, isNull);
  });

  test('an old vehicle link opens the bus on its line', () async {
    await open('https://staseis.gr/?line=oasa:040&vehicle=oasa:12345');
    final sel = mapSel.value as BusSel;
    expect((sel.line, sel.vehicleId), ('040', '12345'));
  });

  test('a link the app does not show changes nothing', () async {
    await openLink(store, 'https://staseis.gr/privacy/');
    await openLink(store, 'not a url at all %%');
    expect(store.city, City.athens);
    expect(mapSel.value, isNull);
  });
}
