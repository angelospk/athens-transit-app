// WS1 (2026-12-11), the search: what loads after the user typed (the stop index, the lines) joins the results
// at once; a heading over each kind of result when more than one kind has hits; the star of a line result is
// a button; a recent pick has its own ×.
import 'dart:async';
import 'dart:convert';

import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/search.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_cache.dart';

const _ix = TripIndex(v: '', s: [('ΔΟΚΙΜΑΣΤΙΚΗ ΣΤΑΣΗ', 37.98, 23.73)], l: {});

Future<AppStore> _pump(WidgetTester t,
    {required ValueNotifier<TripIndex?> ix, City city = City.athens, Future<void>? linesWait, Map<String, Object> prefs = const {}}) async {
  debugLocale = greek;
  SharedPreferences.setMockInitialValues(prefs);
  final p = await SharedPreferences.getInstance();
  final client = MockClient((r) async {
    if (r.url.path.endsWith('lines.json')) {
      await linesWait;
      return http.Response.bytes(
          utf8.encode(jsonEncode({
            'lines': [
              {'id': '040', 'name': 'ΣΥΝΤΑΓΜΑ - ΠΕΙΡΑΙΑΣ'},
              {'id': '999', 'name': 'ΔΟΚΙΜΑΣΤΙΚΗ ΓΡΑΜΜΗ'},
            ],
          })),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }
    return http.Response('{"features": []}', 200);
  });
  final api = Api(client: client, cache: MemoryCache(), city: city);
  final store = AppStore(p, city: city);
  await t.pumpWidget(Deps(
    store: store,
    live: LiveHub(api),
    api: api,
    child: MaterialApp(
      theme: buildTheme(Brightness.light),
      locale: greek,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(
        body: SafeArea(
          child: ValueListenableBuilder(valueListenable: ix, builder: (_, x, _) => Column(children: [Flexible(child: SearchField(ix: x))])),
        ),
      ),
    ),
  ));
  await t.pump();
  return store;
}

Future<void> _type(WidgetTester t, String q) async {
  await t.tap(find.byType(TextField));
  await t.enterText(find.byType(TextField), q);
  await t.pump();
}

void main() {
  tearDown(() => debugLocale = null);

  testWidgets('the stop index loads after typing: its stops show at once, no new keystroke', (t) async {
    final ix = ValueNotifier<TripIndex?>(null);
    await _pump(t, ix: ix);
    await _type(t, 'δοκιμαστικη στ');
    expect(find.textContaining('Δοκιμαστικη Σταση'), findsNothing);
    ix.value = _ix; // trips.json is in
    await t.pump();
    expect(find.textContaining('Δοκιμαστικη Σταση'), findsOneWidget);
  });

  testWidgets('the lines load after typing: they show at once', (t) async {
    final wait = Completer<void>();
    await _pump(t, ix: ValueNotifier(null), linesWait: wait.future);
    await _type(t, '040');
    expect(find.text('Συνταγμα - Πειραιας'), findsNothing);
    wait.complete();
    await t.pump();
    expect(find.text('Συνταγμα - Πειραιας'), findsOneWidget);
  });

  testWidgets('lines and stops together: a heading over each; one kind alone: none', (t) async {
    await _pump(t, ix: ValueNotifier(_ix));
    await _type(t, 'δοκιμαστικη');
    expect(find.textContaining('Δοκιμαστικη Γραμμη'), findsOneWidget);
    expect(find.textContaining('Δοκιμαστικη Σταση'), findsOneWidget);
    expect(find.text('Γραμμές'), findsOneWidget);
    expect(find.text('Στάσεις'), findsOneWidget);
    expect(t.getTopLeft(find.text('Γραμμές')).dy, lessThan(t.getTopLeft(find.textContaining('Δοκιμαστικη Γραμμη')).dy));
    expect(t.getTopLeft(find.text('Στάσεις')).dy, lessThan(t.getTopLeft(find.textContaining('Δοκιμαστικη Σταση')).dy));
    expect(t.getTopLeft(find.text('Στάσεις')).dy, greaterThan(t.getTopLeft(find.textContaining('Δοκιμαστικη Γραμμη')).dy));
    await _type(t, '040');
    expect(find.text('Συνταγμα - Πειραιας'), findsOneWidget);
    expect(find.text('Γραμμές'), findsNothing);
  });

  testWidgets('the star of a line result adds it to «Οι γραμμές μου» and takes it out again', (t) async {
    final store = await _pump(t, ix: ValueNotifier(null));
    await _type(t, '040');
    expect(store.myLines, isNot(contains('040')));
    await t.tap(find.byTooltip('Στις γραμμές μου'));
    await t.pump();
    expect(store.myLines, contains('040'));
    expect(find.byIcon(Icons.star), findsOneWidget);
    expect(find.text('Συνταγμα - Πειραιας'), findsOneWidget); // the results stay open
    await t.tap(find.byTooltip('Βγάλε από τις γραμμές μου'));
    await t.pump();
    expect(store.myLines, isNot(contains('040')));
    expect(find.byIcon(Icons.star_outline), findsOneWidget);
  });

  testWidgets('× on a recent pick removes it, from the list and for good', (t) async {
    Map<String, Object?> place(String n) => {'k': 'place', 'n': n, 'd': '', 'a': 37.9, 'o': 23.7, 'ls': <String>[]};
    final store = await _pump(t, ix: ValueNotifier(null), prefs: {
      'search.recent.athens': jsonEncode([place('Πρώτο μέρος'), place('Δεύτερο μέρος')]),
    });
    await t.tap(find.byType(TextField));
    await t.pump();
    expect(find.text('Πρώτο μέρος'), findsOneWidget);
    expect(find.byTooltip('Αφαίρεση από τα πρόσφατα'), findsNWidgets(2));
    await t.tap(find.byTooltip('Αφαίρεση από τα πρόσφατα').first);
    await t.pump();
    expect(find.text('Πρώτο μέρος'), findsNothing);
    expect(find.text('Δεύτερο μέρος'), findsOneWidget);
    final kept = jsonDecode(store.prefs.getString('search.recent.athens')!) as List;
    expect([for (final x in kept) (x as Map)['n']], ['Δεύτερο μέρος']);
  });

  // Both poles have the same latitude and the same line. Only the direction tells them apart.
  for (final city in [City.athens, City.thessaloniki]) {
    testWidgets('${city.id}: same-name poles reopen separately with their current direction after reload', (t) async {
      final (lat, lon) = city == City.athens ? (37.98, 23.73) : (40.63, 22.95);
      final key = 'search.recent.${city.id}';
      const name = 'ΔΟΚΙΜΑΣΤΙΚΗ ΣΤΑΣΗ';
      final ix = ValueNotifier<TripIndex?>(TripIndex(
        v: 'first',
        s: [(name, lat, lon), (name, lat, lon + .0007)],
        ids: const ['s-west', 's-east'],
        l: const {'025': {'a': [0, 1]}},
        dn: const ['ΜΟΥΣΕΙΟ', 'ΚΕΝΤΡΟ'],
        ds: const [[null, 0], [null, 1]],
      ));
      final store = await _pump(t, ix: ix, city: city);
      for (final toward in ['προς ΜΟΥΣΕΙΟ', 'προς ΚΕΝΤΡΟ']) {
        await _type(t, 'δοκιμαστικη στ');
        await t.tap(find.text(toward));
        await t.pump();
        expect((mapSel.value as StopSel).stop.lon, toward == 'προς ΜΟΥΣΕΙΟ' ? lon : lon + .0007);
        mapSel.value = null;
        await t.pump();
      }
      final saved = store.prefs.getString(key)!;
      expect((jsonDecode(saved) as List).length, 2);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump();
      ix.value = null; // fresh process: the trip index has not arrived yet
      final reloaded = await _pump(t, ix: ix, city: city, prefs: {key: saved});
      await _type(t, '');
      expect(find.byType(TowardRow), findsNothing);
      ix.value = TripIndex(
        v: 'next',
        s: [(name, lat, lon + .0007), (name, lat, lon + .0001)],
        ids: const ['s-east', 's-west'], // order, position and destination changed
        l: const {'025': {'a': [0, 1]}},
        dn: const ['ΛΙΜΑΝΙ', 'ΚΕΝΤΡΟ'],
        ds: const [[null, 1], [null, 0]],
      );
      await t.pump();
      expect(find.text('προς ΜΟΥΣΕΙΟ'), findsNothing);
      expect(find.text('προς ΚΕΝΤΡΟ'), findsOneWidget);
      expect(find.text('προς ΛΙΜΑΝΙ'), findsOneWidget);
      expect(find.textContaining('s-west'), findsNothing);
      await t.tap(find.text('προς ΛΙΜΑΝΙ'));
      await t.pump();
      expect((mapSel.value as StopSel).stop.lon, lon + .0001);
      mapSel.value = null;
      await t.pump();
      await _type(t, '');
      expect(find.byTooltip('Αφαίρεση από τα πρόσφατα'), findsNWidgets(2)); // no third row after the move
      await t.tap(find.byTooltip('Αφαίρεση από τα πρόσφατα').first);
      await t.pump();
      expect(find.text('προς ΛΙΜΑΝΙ'), findsNothing);
      expect((jsonDecode(reloaded.prefs.getString(key)!) as List).length, 1);
      await t.tap(find.text('προς ΚΕΝΤΡΟ'));
      await t.pump();
      expect((mapSel.value as StopSel).stop.lon, lon + .0007);
      mapSel.value = null;
      await t.pump();
    });
  }

  testWidgets('legacy stop history without ids keeps both coordinates and never borrows a nearby direction', (t) async {
    const key = 'search.recent.athens';
    const name = 'ΔΟΚΙΜΑΣΤΙΚΗ ΣΤΑΣΗ';
    Map<String, Object> old(double lon) => {'k': 'stop', 'n': name, 'a': 37.98, 'o': lon, 'ls': ['025'], 'd': '025'};
    final ix = ValueNotifier<TripIndex?>(const TripIndex(
      v: 'no-ids',
      s: [(name, 37.98, 23.73), (name, 37.98, 23.7302)],
      l: {'025': {'a': [0, 1]}},
      dn: ['ΚΕΝΤΡΟ'],
      ds: [[], [null, 0]],
    ));
    final store = await _pump(t, ix: ix, prefs: {key: jsonEncode([old(23.73), old(23.7302)])});
    await _type(t, '');
    expect(find.text('προς ΚΕΝΤΡΟ'), findsOneWidget);
    expect(find.byType(TowardRow), findsOneWidget);
    await t.tap(find.byTooltip('Αφαίρεση από τα πρόσφατα').last);
    await t.pump();
    expect((jsonDecode(store.prefs.getString(key)!) as List).single['o'], 23.73);
    expect(find.byType(TowardRow), findsNothing);
    await t.tap(find.text('025'));
    await t.pump();
    expect((mapSel.value as StopSel).stop.lon, 23.73);
    mapSel.value = null;
    await t.pump();
  });

  testWidgets('a missing stop id is not silently rebound, deleted or guessed from the other pole', (t) async {
    const key = 'search.recent.athens';
    const name = 'ΔΟΚΙΜΑΣΤΙΚΗ ΣΤΑΣΗ';
    final ix = ValueNotifier<TripIndex?>(const TripIndex(
      v: 'partial',
      s: [(name, 37.98, 23.73)],
      ids: ['other'],
      l: {},
      dn: ['ΚΕΝΤΡΟ'],
      ds: [[null, 0]],
    ));
    final store = await _pump(t, ix: ix, prefs: {
      key: jsonEncode([
        {'k': 'stop', 'n': name, 'a': 37.98, 'o': 23.73, 'sid': 'original'},
        {'k': 'place', 'n': 'Μέρος', 'a': 37.98, 'o': 23.73},
      ]),
    });
    await _type(t, '');
    expect(find.byType(TowardRow), findsNothing);
    expect(find.byTooltip('Αφαίρεση από τα πρόσφατα'), findsOneWidget);
    await t.tap(find.byTooltip('Αφαίρεση από τα πρόσφατα'));
    await t.pump();
    expect((jsonDecode(store.prefs.getString(key)!) as List).single['sid'], 'original');
    ix.value = const TripIndex(
      v: 'restored',
      s: [(name, 37.98, 23.731)],
      ids: ['original'],
      l: {},
      dn: ['ΛΙΜΑΝΙ'],
      ds: [[null, 0]],
    );
    await t.pump();
    expect(find.text('προς ΛΙΜΑΝΙ'), findsOneWidget);
  });
}
