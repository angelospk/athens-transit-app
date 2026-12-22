// Geocoding bias: the user's fix inside the city (rounded to 2 decimals, as the web) comes before the city
// centre; without a fix, or outside the city, the centre stays.
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/address_rules.dart';
import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/core/places_index.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/map_screen.dart' show AreaSearch;
import 'package:athens_transit/ui/planner_screen.dart' show askPlace;
import 'package:athens_transit/ui/search.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _tachyon(List<(String, double, double)> ps) => http.Response(
      jsonEncode({
        'features': [
          for (final (n, lat, lon) in ps)
            {
              'properties': {'name': n, 'city': 'Αθήνα'},
              'geometry': {
                'coordinates': [lon, lat],
              },
            },
        ],
      }),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Api _api(http.Client client) => Api(
      client: client,
      cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
    );

void main() {
  tearDown(() {
    mapSel.value = null;
  });

  test('a fix inside the city biases geocoding, rounded to 2 decimals', () async {
    final asked = <Uri>[];
    final api = _api(MockClient((r) async {
      asked.add(r.url);
      return _tachyon([('Πλάκα', 37.9715, 23.7300)]);
    }));
    await api.places('Πλακ', near: (37.97787, 23.74035));
    expect(asked, hasLength(1));
    expect(asked.single.queryParameters['lat'], '37.98');
    expect(asked.single.queryParameters['lon'], '23.74');
    expect(asked.single.queryParameters['bbox'], City.athens.placesBox);
  });

  test('without a fix, or outside the city, the city centre is the bias', () async {
    final asked = <Uri>[];
    final api = _api(MockClient((r) async {
      asked.add(r.url);
      return _tachyon([('Πλάκα', 37.9715, 23.7300)]);
    }));
    await api.places('Πλακ', near: (40.70, 22.90)); // Thessaloniki is outside Athens
    expect(asked.single.queryParameters['lat'], '${City.athens.centre.$1}');
    expect(asked.single.queryParameters['lon'], '${City.athens.centre.$2}');
    await api.places('Πλακ'); // the same centre bias: the cached answer is reused
    expect(asked, hasLength(1));
  });

  test('the cache is per rounded location; nearby fixes share an answer, another area asks again', () async {
    final asked = <Uri>[];
    final api = _api(MockClient((r) async {
      asked.add(r.url);
      return _tachyon([('Κολωνάκι', 37.9776, 23.7418)]);
    }));
    await api.places('κολω', near: (37.9776, 23.7418));
    await api.places('κολω', near: (37.9810, 23.7440)); // both round to 37.98, 23.74
    expect(asked, hasLength(1));
    await api.places('κολω', near: (37.9612, 23.7201)); // 37.96, 23.72
    expect(asked, hasLength(2));
  });

  test('cachedPlaces, numberedPlaces and checkAddress use the same bias key', () async {
    final api = _api(MockClient((_) async => http.Response.bytes(
          utf8.encode(jsonEncode({
            'features': [
              {
                'properties': {'type': 'house', 'street': 'Ερμού', 'housenumber': '15', 'city': 'Αθήνα'},
                'geometry': {
                  'coordinates': [23.726, 37.977],
                },
              },
            ],
          })),
          200,
        )));
    const near = (37.97787, 23.74035);
    final hit = (await api.places('Ερμού 15', near: near)).single;
    expect(hit.address, AddressCheck.matched);
    expect(api.checkAddress('Ερμού 15', hit, near: near), isFalse);
    expect(api.numberedPlaces('Ερμού 15', near: near), [hit]);
    expect(api.cachedPlaces('Ερμού 15', near: near)!.single.name, hit.name);
    expect(api.cachedPlaces('Ερμού 15'), isNull, reason: 'no centre-biased answer was asked');
  });

  testWidgets('the map search sends the user\'s location as bias when available', (t) async {
    final asked = <Uri>[];
    final api = _api(MockClient((r) async {
      if (r.url.host == 'geocode.haroldpoi.dev') {
        asked.add(r.url);
        return _tachyon([('Οδός Ζωναράδων', 37.9790, 23.7570)]);
      }
      if (r.url.path.endsWith('lines.json')) return http.Response('{"lines":[]}', 200, headers: {'content-type': 'application/json'});
      return http.Response('{"features":[]}', 200, headers: {'content-type': 'application/json'});
    }));
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await t.runAsync(loadPlacesIndex);
    await t.pumpWidget(Deps(
      store: AppStore(prefs),
      live: LiveHub(api),
      api: api,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        home: const Scaffold(
          body: SafeArea(
            child: Column(children: [
              SearchField(ix: null, me: (37.97787, 23.74035)),
            ]),
          ),
        ),
      ),
    ));
    await t.enterText(find.byType(TextField), 'Οδός Ζω');
    await t.pump(const Duration(milliseconds: 150));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pump();
    expect(asked, isNotEmpty);
    expect(asked.every((u) => u.queryParameters['lat'] == '37.98' && u.queryParameters['lon'] == '23.74'), isTrue, reason: '$asked');
  });

  testWidgets('the planner place picker sends the user\'s location as bias when available', (t) async {
    const channel = MethodChannel('flutter.baseflow.com/geolocator');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'checkPermission') return 3;
      if (call.method == 'isLocationServiceEnabled') return true;
      if (call.method == 'getLastKnownPosition') {
        return {
          'latitude': 37.97787,
          'longitude': 23.74035,
          'timestamp': DateTime.now().millisecondsSinceEpoch,
          'accuracy': 5.0,
        };
      }
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

    final asked = <Uri>[];
    final api = _api(MockClient((r) async {
      if (r.url.host == 'geocode.haroldpoi.dev') {
        asked.add(r.url);
        return _tachyon([('Οδός Ζωναράδων', 37.9790, 23.7570)]);
      }
      if (r.url.path.endsWith('trips.json')) {
        return http.Response('{"v":"1","s":[],"l":{}}', 200, headers: {'content-type': 'application/json'});
      }
      return http.Response('no', 404);
    }));
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await t.runAsync(loadPlacesIndex);
    await t.pumpWidget(Deps(
      store: AppStore(prefs),
      live: LiveHub(api),
      api: api,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(onPressed: () => askPlace(c, 'Δουλειά'), child: const Text('ask')),
          ),
        ),
      ),
    ));
    await t.tap(find.text('ask'));
    for (var i = 0; i < 50 && find.byType(TextField).evaluate().isEmpty; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump(const Duration(milliseconds: 50));
    }
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Οδός Ζω');
    await t.pump();
    await t.pump(const Duration(milliseconds: 150));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pump();
    expect(asked, isNotEmpty);
    expect(asked.every((u) => u.queryParameters['lat'] == '37.98' && u.queryParameters['lon'] == '23.74'), isTrue, reason: '$asked');
  });
  testWidgets('the area search searches again when the location arrives', (t) async {
    final asked = <Uri>[];
    final api = _api(MockClient((r) async {
      if (r.url.host == 'geocode.haroldpoi.dev') {
        asked.add(r.url);
        final biased = r.url.queryParameters['lat'] == '37.98';
        return _tachyon([(biased ? 'Κολωνάκι' : 'Σύνταγμα', 37.9776, biased ? 23.7418 : 23.7350)]);
      }
      return http.Response('{"features":[]}', 200, headers: {'content-type': 'application/json'});
    }));
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await t.runAsync(loadPlacesIndex);
    Widget wrap((double, double)? me) => Deps(
          store: AppStore(prefs),
          live: LiveHub(api),
          api: api,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: Scaffold(body: AreaSearch(onPin: (_) {}, me: me)),
          ),
        );
    await t.pumpWidget(wrap(null));
    await t.enterText(find.byType(TextField), 'Κολω');
    await t.pump(const Duration(milliseconds: 350));
    await t.pumpAndSettle();
    expect(find.text('Σύνταγμα'), findsOneWidget);
    expect(asked.last.queryParameters['lat'], '${City.athens.centre.$1}');
    await t.pumpWidget(wrap((37.97787, 23.74035)));
    await t.pump(const Duration(milliseconds: 350));
    await t.pumpAndSettle();
    expect(asked.last.queryParameters['lat'], '37.98');
    expect(asked.last.queryParameters['lon'], '23.74');
    expect(find.text('Κολωνάκι'), findsOneWidget);
    expect(find.text('Σύνταγμα'), findsNothing);
  });

  testWidgets('the area search keeps results on jitter inside the same 2-decimal cell', (t) async {
    final asked = <Uri>[];
    final api = _api(MockClient((r) async {
      if (r.url.host == 'geocode.haroldpoi.dev') {
        asked.add(r.url);
        return _tachyon([(r.url.queryParameters['lat'] == '37.98' ? 'Κολωνάκι' : 'Σύνταγμα', 37.9776, 23.7418)]);
      }
      return http.Response('{"features":[]}', 200, headers: {'content-type': 'application/json'});
    }));
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await t.runAsync(loadPlacesIndex);
    Widget wrap((double, double)? me) => Deps(
          store: AppStore(prefs),
          live: LiveHub(api),
          api: api,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: Scaffold(body: AreaSearch(onPin: (_) {}, me: me)),
          ),
        );
    await t.pumpWidget(wrap(null));
    await t.enterText(find.byType(TextField), 'Κολω');
    await t.pump(const Duration(milliseconds: 350));
    await t.pumpAndSettle();
    expect(asked, hasLength(1));
    expect(find.text('Σύνταγμα'), findsOneWidget);

    await t.pumpWidget(wrap((40.70, 22.90))); // outside Athens: effective bias stays city centre
    await t.pump();
    expect(find.text('Σύνταγμα'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 350));
    expect(asked, hasLength(1));

    await t.pumpWidget(wrap((37.97787, 23.74035))); // rounds to 37.98, 23.74
    await t.pump(const Duration(milliseconds: 350));
    await t.pumpAndSettle();
    expect(asked, hasLength(2));
    expect(find.text('Κολωνάκι'), findsOneWidget);

    await t.pumpWidget(wrap((37.9810, 23.7440))); // same 37.98, 23.74 cell
    await t.pump();
    expect(find.text('Κολωνάκι'), findsOneWidget, reason: 'results must not flash/clear on jitter');
    await t.pump(const Duration(milliseconds: 350));
    expect(asked, hasLength(2));
  });

}
