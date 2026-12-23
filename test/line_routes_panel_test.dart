// UX v2 2E and 2D: a line of several routes from several starts. A few (Heraklion 31: three) are drawn as
// lines that join, each start a button; many (Heraklion 50: thirteen) are a list «Διάλεξε διαδρομή».
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/levels.dart';
import 'package:athens_transit/core/live_quality.dart';
import 'package:athens_transit/ui/line_panel.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pump(WidgetTester t, String line, {Set<String>? variants, List<Map<String, dynamic>> vehicles = const [], Object? quality, City city = City.heraklion}) async {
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
    if (p.contains('/v2/lines/') && quality != null) return http.Response(jsonEncode(quality), 200, headers: head);
    if (p.endsWith('/v1/lines/$line')) return http.Response(jsonEncode({'line': line, 'updated_at': 0, 'next_update_at': 0, 'vehicles': vehicles}), 200, headers: head);
    return http.Response('{}', 404);
  });
  final api = Api(client: client, cache: DiskCache(dir: Directory.systemTemp.createTempSync()), city: city);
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

Future<void> _until(WidgetTester t, Finder f) async {
  for (var i = 0; i < 100 && f.evaluate().isEmpty; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await t.pump();
  }
}

// A bus of route 23029 (Λιμάνι → ΙΚΑ) standing at one of its stops, heading to the next; its fix is fresh.
Map<String, dynamic> _bus(String id, double lat, double lon, String next) =>
    {'id': id, 'line': '31', 'lat': lat, 'lon': lon, 'position_at': DateTime.now().millisecondsSinceEpoch ~/ 1000, 'variant': '23029', 'next_stop_id': next};

final _front = _bus('h1', 35.3193009, 25.099555, '3101'); // at Διομήδη, the last stop next

StopRailPainter _rail(WidgetTester t, Finder row) => t
    .widget<CustomPaint>(find.descendant(of: find.ancestor(of: row, matching: find.byType(Stack)).first, matching: find.byWidgetPredicate((w) => w is CustomPaint && w.painter is StopRailPainter)))
    .painter! as StopRailPainter;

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

  testWidgets('QualityPill sits collapsed below the live stops list in LinePanel', (t) async {
    await _pump(t, '31', city: City.thessaloniki, variants: {'23029'});
    t.view.physicalSize = const Size(1080, 8000);
    await t.pump();
    await _until(t, find.byKey(const ValueKey('qualityDisclosure')));
    final stopsHeader = find.text('Στάσεις και λεωφορεία τώρα');
    final disclosure = find.byKey(const ValueKey('qualityDisclosure'));
    expect(stopsHeader, findsOneWidget);
    expect(disclosure, findsOneWidget);
    expect(t.getTopLeft(disclosure).dy, greaterThan(t.getBottomLeft(stopsHeader).dy));
    expect(find.text('Στατιστικά'), findsNothing);
    expect(find.textContaining('Προχθές'), findsNothing);
  });

  // UX v2 2C: one rail in one colour runs behind every row, from the first stop's middle to the last one's; the
  // folded stops keep it, with dots. A bus sits on it as a 26 px disc in its live level's fill; a gap well over the
  // usual is said loudly in red, beside its minutes.
  testWidgets('the stop rail: one colour, ends at the first and last stop, a bus disc in its level, a big gap loud', (t) async {
    await _pump(t, '31', city: City.thessaloniki, variants: {'23029'}, vehicles: [
      _front,
      _bus('h2', 35.3374924, 25.13024, '0114'), // at Αγίου Μηνά, 18′ behind the bus ahead
    ], quality: {
      'line': 'her:31',
      'vehicles': [
        {'id': 'her:h1', 'quality': {'level': 'normal', 'basis': 'headway', 'gap_s': 300, 'bunched': false, 'early': false}},
        {'id': 'her:h2', 'quality': {'level': 'much_worse', 'basis': 'headway', 'gap_s': 1080, 'usual_headway_s': 600, 'bunched': false, 'early': false}},
      ],
      'segments': <Object>[],
      'sources': [{'state': 'ok'}],
    });
    t.view.physicalSize = const Size(1080, 8000); // tall: the whole folded list is built, both buses in it
    final gap = find.text('18′ κενό από το επόμενο');
    await _until(t, gap);
    expect(gap, findsOneWidget);
    expect(t.widget<Text>(gap).style!.color, const Color(0xFFC92A2A)); // much_worse (web --lvt-much)
    expect(t.widget<Text>(gap).style!.fontWeight, FontWeight.w800);
    expect(find.descendant(of: find.byKey(const ValueKey('bus-h2')), matching: gap), findsOneWidget);

    final disc = t.widget<Container>(find.byKey(const ValueKey('bus-mark-h2')));
    final deco = disc.decoration! as BoxDecoration;
    expect(deco.color, levelFill(QualityLevel.muchWorse));
    expect(deco.shape, BoxShape.circle);
    expect(t.getSize(find.byKey(const ValueKey('bus-mark-h2'))), const Size(26, 26));
    expect((t.widget<Container>(find.byKey(const ValueKey('bus-mark-h1'))).decoration! as BoxDecoration).color, levelFill(QualityLevel.normal));

    final rails = [for (final w in t.widgetList<CustomPaint>(find.byWidgetPredicate((w) => w is CustomPaint && w.painter is StopRailPainter))) w.painter! as StopRailPainter];
    expect(rails.length, greaterThan(8));
    expect(rails.map((r) => r.color).toSet(), hasLength(1)); // one rail, one colour
    final first = _rail(t, find.textContaining('· αφετηρία'));
    expect((first.top, first.bottom), (false, true));
    final last = _rail(t, find.textContaining('· τέρμα'));
    expect((last.top, last.bottom), (true, false));
    final bus = _rail(t, find.byKey(const ValueKey('bus-mark-h2')));
    expect((bus.top, bus.bottom), (true, true));
    expect(rails.where((r) => r.dots && r.top && r.bottom), isNotEmpty); // the folded stops: the rail runs through
    expect(t.takeException(), isNull);
  });

  // No levels (an older backend, a city without them): the bus ahead left more than 15′ before; the estimate says so
  // loudly, in the late colour.
  testWidgets('the stop rail without levels: an estimated gap of 15′ or more is loud', (t) async {
    await _pump(t, '31', variants: {'23029'}, vehicles: [
      _front,
      _bus('h2', 35.34099608740013, 25.138825882838052, '0110'), // still at the port, 5 km behind
    ]);
    final gap = find.textContaining('κενό από το επόμενο');
    await _until(t, gap);
    expect(gap, findsOneWidget);
    expect(t.widget<Text>(gap).style!.color, Tones.light.late);
    expect(t.widget<Text>(gap).style!.fontWeight, FontWeight.w800);
    // No level: the disc is the grey of «unknown».
    expect((t.widget<Container>(find.byKey(const ValueKey('bus-mark-h2'))).decoration! as BoxDecoration).color, levelFill(QualityLevel.unknown));
  });

  // UX v2 2D: a route with buses on it now ends in a small live pill (a bus icon and the count), the same for
  // «Όλες οι διαδρομές».
  testWidgets('Heraklion 50: the routes with buses now end in a live pill', (t) async {
    await _pump(t, '50', vehicles: [
      {'id': 'h9', 'line': '50', 'lat': 35.33, 'lon': 25.13, 'position_at': 0, 'variant': '0062', 'next_stop_id': '0131'},
    ]);
    final one = find.text('1 λεωφορείο');
    await _until(t, one);
    expect(one, findsNWidgets(2)); // all routes, and the school run it is on
    for (final e in one.evaluate()) {
      final pill = find.ancestor(of: find.byWidget(e.widget), matching: find.byType(Row)).first;
      expect(find.descendant(of: pill, matching: find.byIcon(Icons.directions_bus)), findsOneWidget);
    }
  });
}
