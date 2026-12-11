// WS1 (2026-12-11), the search: what loads after the user typed (the stop index, the lines) joins the results
// at once; a heading over each kind of result when more than one kind has hits; the star of a line result is
// a button; a recent pick has its own ×.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/search.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _ix = TripIndex(v: '', s: [('ΔΟΚΙΜΑΣΤΙΚΗ ΣΤΑΣΗ', 37.98, 23.73)], l: {});

Future<AppStore> _pump(WidgetTester t,
    {required ValueNotifier<TripIndex?> ix, Future<void>? linesWait, Map<String, Object> prefs = const {}}) async {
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
  final api = Api(client: client, cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
  final store = AppStore(p);
  if (linesWait == null) await t.runAsync(() => api.lines()); // the disk cache and the fetch, in real time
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
          child: ValueListenableBuilder(valueListenable: ix, builder: (_, x, _) => Column(children: [SearchField(ix: x)])),
        ),
      ),
    ),
  ));
  await _settle(t);
  return store;
}

Future<void> _settle(WidgetTester t) async {
  for (var k = 0; k < 10; k++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await t.pump();
  }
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
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300))); // the places timer
    await t.pump();
  });

  testWidgets('the lines load after typing: they show at once', (t) async {
    final wait = Completer<void>();
    await _pump(t, ix: ValueNotifier(null), linesWait: wait.future);
    await _type(t, '040');
    expect(find.text('Συνταγμα - Πειραιας'), findsNothing);
    wait.complete();
    await _settle(t);
    expect(find.text('Συνταγμα - Πειραιας'), findsOneWidget);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await t.pump();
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
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await t.pump();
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
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await t.pump();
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
}
