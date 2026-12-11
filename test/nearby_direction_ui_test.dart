// The direction row of a nearby stop on a narrow phone: one line, cut with an ellipsis, read out whole.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:athens_transit/core/names.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_screen.dart' show TowardsLine, WayArrow;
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
}
