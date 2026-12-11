// The direction row of a nearby stop on a narrow phone: one line, cut with an ellipsis, read out whole.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:athens_transit/core/names.dart';
import 'package:athens_transit/core/near_home.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_screen.dart' show NearPlaceTile, TowardsLine, WayArrow;
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(WidgetTester t, Widget child, {double width = 360}) async {
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(Brightness.light),
    locale: greek,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    home: Scaffold(body: Align(alignment: Alignment.topLeft, child: SizedBox(width: width, child: child))),
  ));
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
    expect(find.textContaining('προς Σύνταγμα, Γλυφάδα'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_forward_rounded), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^προς Σύνταγμα, Γλυφάδα Άγιος Γεώργιος')), findsOneWidget);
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
      expect(find.textContaining('50 μ. ΒΑ · 060, 025'), findsOneWidget);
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
}
