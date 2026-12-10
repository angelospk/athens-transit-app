// UX v2 2E and 2D: a line of several routes from several starts. A few (Heraklion 31: three) are drawn as
// lines that join, each start a button; many (Heraklion 50: thirteen) are a list «Διάλεξε διαδρομή».
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/line_panel.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pump(WidgetTester t, String line, {Set<String>? variants, List<Map<String, dynamic>> vehicles = const []}) async {
  t.view.physicalSize = const Size(1080, 2400);
  t.view.devicePixelRatio = 2.75;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  const head = {'content-type': 'application/json; charset=utf-8'};
  final client = MockClient((r) async {
    final p = r.url.path;
    if (p.endsWith('/lines/$line.json')) return http.Response(File('test/fixtures/her-lines-$line.json').readAsStringSync(), 200, headers: head);
    if (p.endsWith('/lines.json')) return http.Response(File('test/fixtures/her-lines.json').readAsStringSync(), 200, headers: head);
    if (p.endsWith('/v1/lines/$line')) return http.Response(jsonEncode({'line': line, 'updated_at': 0, 'next_update_at': 0, 'vehicles': vehicles}), 200, headers: head);
    return http.Response('{}', 404);
  });
  final api = Api(client: client, cache: DiskCache(dir: Directory.systemTemp.createTempSync()), city: City.heraklion);
  await t.pumpWidget(Deps(
    store: AppStore(prefs),
    live: LiveHub(api),
    api: api,
    child: MaterialApp(
      theme: buildTheme(Brightness.light),
      home: Scaffold(body: LinePanel(line: line, variants: variants, scroll: ScrollController())),
    ),
  ));
  for (var i = 0; i < 100 && find.textContaining('αφετηρ').evaluate().isEmpty && find.textContaining('Διάλεξε').evaluate().isEmpty; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await t.pump();
  }
}

void main() {
  tearDown(() => mapSel.value = null);

  testWidgets('Heraklion 31: three starts drawn as routes that join; a tap picks one', (t) async {
    await _pump(t, '31');
    expect(find.text('3 αφετηρίες · πάτα μία για τη διαδρομή της'), findsOneWidget);
    for (final s in ['Αεροδρομιο', 'Λιμανι', 'Καλλιθεα']) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
    expect(find.textContaining('Κεντρικος Σταθμος'), findsWidgets); // where they join
    await t.tap(find.text('Λιμανι'));
    await t.pump();
    expect(mapSel.value, isA<LineSel>());
    expect((mapSel.value as LineSel).variants, {'23029'});
  });

  // No route picked: the list holds the longest route's stops; a bus still on another start's branch (the port's
  // 0022, before the join) is listed apart, never dropped, and the card does not say there is no bus.
  testWidgets('Heraklion 31, no route picked: a bus on another branch is listed apart', (t) async {
    await _pump(t, '31', vehicles: [
      {'id': 'h1', 'line': '31', 'lat': 35.34, 'lon': 25.14, 'position_at': 0, 'variant': '23029', 'next_stop_id': '0022'},
    ]);
    for (var i = 0; i < 50 && find.text('Σε άλλο σκέλος της γραμμής').evaluate().isEmpty; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await t.pump();
    }
    expect(find.text('Σε άλλο σκέλος της γραμμής'), findsOneWidget);
    expect(find.text('Κανένα λεωφορείο με GPS τώρα.'), findsNothing);
  });

  testWidgets('Heraklion 31 with Λιμάνι picked: its own stops', (t) async {
    await _pump(t, '31', variants: {'23029'});
    expect(find.text('Από Λιμανι'), findsOneWidget);
    expect(find.text('21 στάσεις'), findsOneWidget);
    expect(find.textContaining('· αφετηρία'), findsOneWidget);
    expect(find.textContaining('Λιμανι · αφετηρία'), findsOneWidget);
    // A tap on the picked start again: all routes.
    await t.tap(find.text('Λιμανι'));
    await t.pump();
    expect((mapSel.value as LineSel).variants, {'21029', '23029', '33032'});
  });

  testWidgets('Heraklion 12: four routes (two variants of one route are one), drawn', (t) async {
    await _pump(t, '12');
    expect(find.text('4 αφετηρίες · πάτα μία για τη διαδρομή της'), findsOneWidget);
    expect(find.text('Καλλιθεα – Κατσαμπα'), findsOneWidget);
    expect(find.text('Καλλιθεα – Αλλικαρνασος'), findsOneWidget);
  });

  testWidgets('Heraklion 50: thirteen routes are a list', (t) async {
    await _pump(t, '50');
    expect(find.text('Διάλεξε διαδρομή (13)'), findsOneWidget);
    expect(find.text('Όλες οι διαδρομές'), findsOneWidget);
    expect(find.textContaining('αφετηρίες'), findsNothing);
  });
}
