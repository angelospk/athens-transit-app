// City names in the search (web parity, round 3): a searched city name suggests switching to it in a
// prominent tile, and the search comes back focused in the new city.
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/search.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppStore> _pump(WidgetTester t, {VoidCallback? onChangeCity}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final api = Api(
    client: MockClient((r) async => http.Response(jsonEncode({'lines': []}), 200)),
    cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
  );
  final store = AppStore(prefs);
  await t.pumpWidget(Deps(
    store: store,
    live: LiveHub(api),
    api: api,
    child: MaterialApp(
      theme: buildTheme(Brightness.light),
      home: Scaffold(body: SafeArea(child: Column(children: [SearchField(ix: null, onChangeCity: onChangeCity)]))),
    ),
  ));
  await t.pump();
  return store;
}

void main() {
  tearDown(() => takeReopenSearchAfterCity());

  test('findCitySuggestions matches other city names, ids and aliases, never the current city', () {
    expect(findCitySuggestions('Πάτρα', City.athens), [City.patras]);
    expect(findCitySuggestions('πατρας', City.athens), [City.patras]);
    expect(findCitySuggestions('SKG', City.athens), [City.thessaloniki]);
    expect(findCitySuggestions('Αθήνα', City.athens), isEmpty);
    expect(findCitySuggestions('', City.athens), isEmpty);
    expect(findCitySuggestions('Σύνταγμα', City.athens), isEmpty);
  });

  testWidgets('a searched city shows a prominent switch tile; tapping it switches city and asks for search back', (t) async {
    final store = await _pump(t);
    await t.tap(find.byType(TextField));
    await t.enterText(find.byType(TextField), 'Πάτρα');
    await t.pump();
    final tile = find.byKey(const ValueKey('searchCity-patras'));
    expect(tile, findsOneWidget);
    expect(find.descendant(of: tile, matching: find.text('Πάτρα')), findsOneWidget);
    expect(find.text('Πόλη · πάτα για αλλαγή πόλης'), findsOneWidget);
    await t.tap(tile);
    await t.pump();
    expect(store.city, City.patras);
    expect(takeReopenSearchAfterCity(), isTrue);
    expect(takeReopenSearchAfterCity(), isFalse);
  });

  testWidgets('the search shows «Πόλη: … · Αλλαγή πόλης» and opens the picker', (t) async {
    var asked = 0;
    await _pump(t, onChangeCity: () => asked++);
    await t.tap(find.byType(TextField));
    await t.pump();
    expect(find.byKey(const ValueKey('searchCityBar')), findsOneWidget);
    expect(find.textContaining('Πόλη: Αθήνα'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('searchCityBar')));
    await t.pump();
    expect(asked, 1);
  });

  testWidgets('after a city switch the new search field opens focused', (t) async {
    openSearchAfterCitySwitch();
    await _pump(t);
    await t.pump();
    expect(FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<TextField>(), isNotNull);
    expect(takeReopenSearchAfterCity(), isFalse);
  });
}
