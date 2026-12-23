import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/core/names.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/menu.dart';
import 'package:athens_transit/ui/planner_screen.dart';
import 'package:athens_transit/ui/search.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Api _offlineApi({City city = City.athens}) => Api(
      city: city,
      client: MockClient((r) async {
        if (r.url.path.endsWith('/trips.json')) {
          return http.Response(
            jsonEncode({'v': '1', 's': [], 't': [], 'p': []}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        throw const SocketException('offline');
      }),
      cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
    );

Widget _wrap(AppStore store, Api api, Widget child) => Deps(
      store: store,
      api: api,
      live: LiveHub(api),
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        locale: greek,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(body: child),
      ),
    );

void main() {
  setUpAll(() {
    setAccents((jsonDecode(File('assets/accents.json').readAsStringSync()) as List).cast<String>());
  });
  tearDownAll(() => setAccents(null));

  group('SavedPlace emoji model', () {
    test('defaults for Home, Work and custom places', () {
      const h = SavedPlace(name: homeName, label: 'Αθήνα', lat: 37.98, lon: 23.73);
      const w = SavedPlace(name: workName, label: 'Μαρούσι', lat: 38.05, lon: 23.80);
      const g = SavedPlace(name: 'Γυμναστήριο', label: 'Παγκράτι', lat: 37.97, lon: 23.75);
      expect(h.displayEmoji, '🏠');
      expect(w.displayEmoji, '💼');
      expect(g.displayEmoji, '📍');
      expect(g.withEmoji('🏋️').displayEmoji, '🏋️');
      expect(g.withEmoji('🏋️').named('Fitness').emoji, '🏋️');
    });

    test('backwards-compatible JSON serialization', () {
      final legacy = SavedPlace.fromJson({'name': homeName, 'label': 'Κέντρο', 'lat': 37.98, 'lon': 23.73});
      expect(legacy.emoji, isNull);
      expect(legacy.displayEmoji, '🏠');
      expect(legacy.toJson().containsKey('emoji'), isFalse);

      final custom = SavedPlace(name: 'Σχολή', label: 'Ζωγράφου', lat: 37.97, lon: 23.78, emoji: '🎓');
      final roundTrip = SavedPlace.fromJson(custom.toJson());
      expect(roundTrip.emoji, '🎓');
      expect(roundTrip.displayEmoji, '🎓');
    });
  });

  testWidgets('savePlaceAt saves the selected emoji and PlacesScreen lets the user change it', (t) async {
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(await SharedPreferences.getInstance());
    final api = _offlineApi();

    await t.pumpWidget(_wrap(
      store,
      api,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => savePlaceAt(context, label: 'Κολωνάκι', lat: 37.978, lon: 23.742),
          child: const Text('Save'),
        ),
      ),
    ));
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('emoji-☕')));
    await t.pumpAndSettle();
    await t.tap(find.text('Σπίτι'));
    await t.pumpAndSettle();
    expect(store.home!.emoji, '☕');

    await t.pumpWidget(_wrap(store, api, const PlacesScreen()));
    await t.pumpAndSettle();
    expect(find.text('☕'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('placeEmoji-Σπίτι')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('emoji-❤️')));
    await t.pumpAndSettle();
    expect(store.home!.emoji, '❤️');
    expect(find.text('❤️'), findsOneWidget);
  });

  testWidgets('SearchField shows saved places on empty focus and matches accent-folded custom names', (t) async {
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(await SharedPreferences.getInstance());
    await store.putPlace(const SavedPlace(name: homeName, label: 'Ερμού 1', lat: 37.975, lon: 23.735));
    await store.putPlace(const SavedPlace(name: 'Γυμναστήριο', label: 'Παγκράτι', lat: 37.968, lon: 23.751, emoji: '🏋️'));
    final api = _offlineApi();

    addTearDown(() => mapSel.value = null);
    await t.pumpWidget(_wrap(store, api, const SearchField(ix: null)));
    await t.pumpAndSettle();

    // Focus with empty query -> saved places show with emojis
    await t.tap(find.byType(TextField));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('savedPlace-Σπίτι')), findsOneWidget);
    expect(find.byKey(const ValueKey('savedPlace-Γυμναστήριο')), findsOneWidget);
    expect(find.text('🏠'), findsOneWidget);
    expect(find.text('🏋️'), findsOneWidget);

    // Accent-folded query matches custom name
    await t.enterText(find.byType(TextField), 'γυμναστηριο');
    await t.pump();
    expect(find.byKey(const ValueKey('savedPlace-Γυμναστήριο')), findsOneWidget);
    expect(find.byKey(const ValueKey('savedPlace-Σπίτι')), findsNothing);

    await t.tap(find.byKey(const ValueKey('savedPlace-Γυμναστήριο')));
    await t.pump();
    final sel = mapSel.value as PlaceSel;
    expect(sel.name, 'Γυμναστήριο');
    expect(sel.at, (37.968, 23.751));
  });

  testWidgets('Planner picker suggests saved places below My Location and matches custom names', (t) async {
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(await SharedPreferences.getInstance());
    await store.putPlace(const SavedPlace(name: workName, label: 'Μαρούσι', lat: 38.05, lon: 23.80));
    await store.putPlace(const SavedPlace(name: 'Καφέ', label: 'Εξάρχεια', lat: 37.986, lon: 23.733, emoji: '☕'));
    final api = _offlineApi();

    await t.pumpWidget(_wrap(store, api, const PlannerScreen()));
    await t.pump();
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pump();

    await t.tap(find.text('Προς'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const ValueKey('plannerSaved-Δουλειά')), findsOneWidget);
    expect(find.byKey(const ValueKey('plannerSaved-Καφέ')), findsOneWidget);
    expect(find.text('☕'), findsOneWidget);
    expect(
      t.getTopLeft(find.text('Η θέση μου')).dy,
      lessThan(t.getTopLeft(find.byKey(const ValueKey('plannerSaved-Δουλειά'))).dy),
    );

    // Typing accent-folded name filters saved places
    final pickerField = find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField));
    await t.enterText(pickerField, 'καφε');
    await t.pump();
    expect(find.byKey(const ValueKey('plannerSaved-Καφέ')), findsOneWidget);
    expect(find.byKey(const ValueKey('plannerSaved-Δουλειά')), findsNothing);

    await t.tap(find.byKey(const ValueKey('plannerSaved-Καφέ')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 350));
    expect(find.text('Καφέ'), findsOneWidget);
  });
}
