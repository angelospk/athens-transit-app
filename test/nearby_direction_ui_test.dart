// The direction row of a nearby stop on a narrow phone: one line, cut with an ellipsis, read out whole.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:athens_transit/core/names.dart';
import 'package:athens_transit/core/near_home.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/map_screen.dart' show NearPlaceTile, PlacePanel, TowardsLine, WayArrow;
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

// The app's Deps (a line badge reads the store's colours), offline.
Future<Widget> _deps(Widget home) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final api = Api(client: MockClient((_) async => throw const SocketException('offline')), cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
  return Deps(
    store: AppStore(prefs),
    live: LiveHub(api),
    api: api,
    child: MaterialApp(
      theme: buildTheme(Brightness.light),
      locale: greek,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(body: home),
    ),
  );
}

Future<void> _pump(WidgetTester t, Widget child, {double width = 360}) async {
  await t.pumpWidget(await _deps(Align(alignment: Alignment.topLeft, child: SizedBox(width: width, child: child))));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() => setAccents((jsonDecode(File('assets/accents.json').readAsStringSync()) as List).cast<String>()));
  tearDownAll(() => setAccents(null));

  testWidgets('«→ προς …»: title case, one line, no overflow at 200 dp, the whole text for a screen reader', (t) async {
    final h = t.ensureSemantics();
    await _pump(
      t,
      const TowardsLine(['ΣΥΝΤΑΓΜΑ', 'ΓΛΥΦΑΔΑ ΑΓΙΟΣ ΓΕΩΡΓΙΟΣ ΠΛΑΤΕΙΑ ΚΑΤΩ ΒΟΥΛΑΣ'], style: TextStyle(fontSize: 13)),
      width: 200,
    );
    expect(t.takeException(), isNull);
    expect(find.textContaining('προς Σύνταγμα · Γλυφάδα'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_forward_rounded), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^προς Σύνταγμα · Γλυφάδα Άγιος Γεώργιος')), findsOneWidget);
    h.dispose();
  });

  testWidgets('the way arrow turns to the bearing and says nothing itself', (t) async {
    await _pump(t, const WayArrow(45));
    final rot = t.widget<Transform>(find.descendant(of: find.byType(WayArrow), matching: find.byType(Transform)));
    expect(rot.transform.getRotation().entry(1, 0), closeTo(sin(pi / 4), 1e-9));
    expect(find.byIcon(Icons.navigation_rounded), findsOneWidget);
  });

  group('«Στάσεις κοντά» rows of every mode', () {
    tearDown(() => mapSel.value = null);
    const bus = NearPlace(
        kind: NearKind.bus, name: 'ΚΟΛΩΝΑΚΙ', lat: 37.9776, lon: 23.7418, distM: 45, lines: ['060', '025'], bearingDeg: 45, towards: ['ΣΥΝΤΑΓΜΑ']);
    const metro = NearPlace(
        kind: NearKind.metro, name: 'ΕΥΑΓΓΕΛΙΣΜΟΣ', lat: 37.976, lon: 23.747, distM: 520, lines: ['M3'], bearingDeg: 130, names: ['ΕΥΑΓΓΕΛΙΣΜΟΣ']);
    const tram = NearPlace(kind: NearKind.tram, name: 'ΣΥΝΤΑΓΜΑ', lat: 37.9745, lon: 23.7335, distM: 760, lines: ['T6'], bearingDeg: 245);
    const rail = NearPlace(
        kind: NearKind.rail, name: 'Ρουφ', lat: 37.9736, lon: 23.704, distM: 870, lines: ['PIRAIR'], bearingDeg: 265, railId: 'r1');
    const names = {'PIRAIR': 'Πειραιάς – Αεροδρόμιο'};

    Future<void> rows(WidgetTester t) => _pump(
        t,
        const Column(children: [
          NearPlaceTile(place: bus, ix: null, corridorNames: names),
          NearPlaceTile(place: metro, ix: null, corridorNames: names),
          NearPlaceTile(place: tram, ix: null, corridorNames: names),
          NearPlaceTile(place: rail, ix: null, corridorNames: names),
        ]),
        width: 280);

    testWidgets('each its icon, way, compass point and lines; «→ προς …» for the bus stop alone', (t) async {
      await rows(t);
      expect(t.takeException(), isNull);
      for (final i in [Icons.directions_bus_outlined, Icons.subway_outlined, Icons.tram_outlined, Icons.train_outlined]) {
        expect(find.byIcon(i), findsOneWidget);
      }
      expect(find.byType(WayArrow), findsNWidgets(4));
      expect(find.textContaining('50 μ. ΒΑ'), findsOneWidget);
      expect(find.textContaining('060, 025'), findsNothing); // badges now, not a comma list
      expect(find.text('060'), findsOneWidget);
      expect(find.text('025'), findsOneWidget);
      expect(find.textContaining('520 μ. ΝΑ · σταθμός μετρό'), findsOneWidget);
      expect(find.textContaining('760 μ. ΝΔ · στάση τραμ'), findsOneWidget);
      expect(find.textContaining('870 μ. Δ · σταθμός προαστιακού'), findsOneWidget);
      expect(find.text('M3'), findsOneWidget);
      expect(find.text('T6'), findsOneWidget);
      expect(find.text('Πειραιάς – Αεροδρόμιο'), findsOneWidget);
      expect(find.byType(TowardsLine), findsOneWidget);
      expect(find.textContaining('προς Σύνταγμα'), findsOneWidget);
    });

    testWidgets('a tap opens the stop, or the station with its lines and suburban id', (t) async {
      await rows(t);
      await t.tap(find.text('Κολωνάκι'));
      final stop = mapSel.value as StopSel;
      expect(stop.stop.name, 'ΚΟΛΩΝΑΚΙ');
      expect(stop.stop.lines, ['060', '025']);
      await t.tap(find.text('Ευαγγελισμός'));
      final m = mapSel.value as StationSel;
      expect((m.name, m.railId), ('ΕΥΑΓΓΕΛΙΣΜΟΣ', null));
      expect(m.lines, ['M3']);
      await t.tap(find.text('Ρουφ'));
      final r = mapSel.value as StationSel;
      expect((r.name, r.at, r.railId), ('Ρουφ', (37.9736, 23.704), 'r1'));
      expect(r.lines, ['PIRAIR']);
    });
  });

  group('a bus stop\'s lines as badges', () {
    const many = NearPlace(
        kind: NearKind.bus,
        name: 'ΠΛΑΤΕΙΑ ΑΜΕΡΙΚΗΣ ΚΑΙ ΠΟΛΥ ΜΑΚΡΥ ΟΝΟΜΑ ΣΤΑΣΗΣ',
        lat: 37.99,
        lon: 23.74,
        distM: 1250,
        lines: ['A10', '054', '608', 'B9', '022', 'X14', '224'],
        bearingDeg: 300,
        towards: ['ΑΓΙΟΣ ΙΩΑΝΝΗΣ ΡΕΝΤΗΣ ΠΛΑΤΕΙΑ ΕΙΡΗΝΗΣ', 'ΓΑΛΑΤΣΙ']);

    for (final w in [200.0, 280.0, 360.0]) {
      testWidgets('four badges and «+3», no overflow at $w dp', (t) async {
        await _pump(t, const NearPlaceTile(place: many, ix: null), width: w);
        expect(t.takeException(), isNull);
        for (final l in ['A10', '054', '608', 'B9']) {
          expect(find.text(l), findsOneWidget, reason: l);
        }
        for (final l in ['022', 'X14', '224']) {
          expect(find.text(l), findsNothing, reason: l);
        }
        expect(find.text('+3'), findsOneWidget);
        expect(find.byType(WayArrow), findsOneWidget);
        expect(find.byType(TowardsLine), findsOneWidget);
      });
    }

    testWidgets('four lines or fewer: no «+N»', (t) async {
      const four = NearPlace(kind: NearKind.bus, name: 'Α', lat: 37.99, lon: 23.74, distM: 80, lines: ['A10', '054', '608', 'B9']);
      await _pump(t, const NearPlaceTile(place: four, ix: null), width: 200);
      expect(t.takeException(), isNull);
      expect(find.textContaining('+'), findsNothing);
    });
  });

  group('«Στάσεις κοντά» mode filter', () {
    Pt north(double m) => (37.98 + m / 111195, 23.73);
    const at = (37.98, 23.73);
    final ix = TripIndex(v: 't', s: [('ΣΤΑΣΗ Α', north(50).$1, north(50).$2), ('ΣΤΑΣΗ Β', north(150).$1, north(150).$2)], l: {
      '040': {'v': [0, 1]},
    });
    final metro = Station(name: 'ΣΥΝΤΑΓΜΑ', lat: north(300).$1, lon: north(300).$2, lines: const ['M2']);
    final rail = Station(name: 'ΡΟΥΦ', lat: north(700).$1, lon: north(700).$2, lines: const ['PIRAIR'], railId: 'r1');

    Future<void> panel(WidgetTester t, List<Station> stations) async {
      await t.pumpWidget(await _deps(SizedBox(
        width: 360,
        child: PlacePanel(name: 'Πλατεία', at: at, me: null, ix: ix, stations: stations, corridorNames: const {}, scroll: ScrollController()),
      )));
      await t.pumpAndSettle();
    }

    Finder row(String kind) => find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('placeStop|$kind|'));

    testWidgets('chips for the modes there only; a chip shows its mode, «Όλα» all again', (t) async {
      await panel(t, [metro, rail]);
      expect(t.takeException(), isNull);
      expect(find.byKey(const ValueKey('placeModes')), findsOneWidget);
      expect(find.text('Όλα'), findsOneWidget);
      expect(find.text('Λεωφορεία'), findsOneWidget);
      expect(find.text('Μετρό'), findsOneWidget);
      expect(find.text('Προαστιακός'), findsOneWidget);
      expect(find.text('Τραμ'), findsNothing); // no tram here
      expect(row('bus'), findsNWidgets(2));
      expect(row('metro'), findsOneWidget);
      expect(row('rail'), findsOneWidget);

      await t.ensureVisible(find.byKey(const ValueKey('placeMode|metro')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('placeMode|metro')));
      await t.pumpAndSettle();
      expect(row('bus'), findsNothing);
      expect(row('metro'), findsOneWidget);
      expect(row('rail'), findsNothing);
      expect(t.widget<ChoiceChip>(find.byKey(const ValueKey('placeMode|metro'))).selected, isTrue);

      await t.ensureVisible(find.byKey(const ValueKey('placeMode|bus')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('placeMode|bus')));
      await t.pumpAndSettle();
      expect(row('bus'), findsNWidgets(2));
      expect(row('metro'), findsNothing);

      await t.ensureVisible(find.byKey(const ValueKey('placeMode|all')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('placeMode|all')));
      await t.pumpAndSettle();
      expect(row('bus'), findsNWidgets(2));
      expect(row('metro'), findsOneWidget);
      expect(row('rail'), findsOneWidget);
      expect(find.byKey(const ValueKey('placePlanTo')), findsOneWidget);
    });

    testWidgets('one mode only: no chips', (t) async {
      await panel(t, const []);
      expect(t.takeException(), isNull);
      expect(find.byKey(const ValueKey('placeModes')), findsNothing);
      expect(find.byType(ChoiceChip), findsNothing);
      expect(row('bus'), findsNWidgets(2));
    });
  });
}
