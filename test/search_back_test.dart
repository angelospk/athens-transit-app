// Search and back (phone test 2026-12-04): with results open, back closes the search and the keyboard and
// leaves the map as it was; the menu button turns into a back arrow meanwhile.
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/search.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pump(WidgetTester t, {Widget? drawer}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final client = MockClient((r) async {
    if (r.url.path.endsWith('lines.json')) {
      return http.Response(jsonEncode({'lines': [{'id': '040', 'name': 'ΣΥΝΤΑΓΜΑ - ΠΕΙΡΑΙΑΣ'}]}), 200, headers: {'content-type': 'application/json; charset=utf-8'});
    }
    return http.Response('{"features": []}', 200);
  });
  final api = Api(client: client, cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
  await t.runAsync(() => api.lines());
  await t.pumpWidget(Deps(
    store: AppStore(prefs),
    live: LiveHub(api),
    api: api,
    child: MaterialApp(
      theme: buildTheme(Brightness.light),
      home: Scaffold(
        drawer: drawer,
        body: SafeArea(child: Column(children: [SearchField(ix: null, leading: IconButton(icon: const Icon(Icons.menu), onPressed: () {}))])),
      ),
    ),
  ));
  await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  await t.pump();
}

bool _focused() => FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<TextField>() != null;

void main() {
  testWidgets('back closes open results and the keyboard once; with nothing open it does nothing', (t) async {
    await _pump(t);
    expect(searchOpen.value, isFalse);
    expect(closeSearchIfOpen(), isFalse);

    await t.tap(find.byType(TextField));
    await t.enterText(find.byType(TextField), '040');
    await t.pump();
    expect(find.text('Συνταγμα - Πειραιας'), findsOneWidget);
    expect(searchOpen.value, isTrue);

    expect(closeSearchIfOpen(), isTrue);
    await t.pump();
    expect(find.text('Συνταγμα - Πειραιας'), findsNothing);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    expect(_focused(), isFalse);
    expect(searchOpen.value, isFalse);
    expect(closeSearchIfOpen(), isFalse);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500))); // the places timer
  });

  testWidgets('a focused empty field counts as open too and shows close button', (t) async {
    await _pump(t);
    await t.tap(find.byType(TextField));
    await t.pump();
    expect(searchOpen.value, isTrue);
    expect(find.byIcon(Icons.close), findsOneWidget);
    expect(closeSearchIfOpen(), isTrue);
    await t.pump();
    expect(_focused(), isFalse);
    expect(searchOpen.value, isFalse);
  });

  testWidgets('dragging the results handle dismisses search', (t) async {
    await _pump(t);
    await t.tap(find.byType(TextField));
    await t.enterText(find.byType(TextField), '040');
    await t.pump();
    expect(find.byKey(const ValueKey('searchDragHandle')), findsOneWidget);
    await t.fling(find.byKey(const ValueKey('searchDragHandle')), const Offset(0, 100), 500);
    await t.pump();
    expect(searchOpen.value, isFalse);
    expect(find.text('Συνταγμα - Πειραιας'), findsNothing);
  });

  testWidgets('while searching the menu button is a back arrow, and it closes the search', (t) async {
    await _pump(t);
    expect(find.byIcon(Icons.menu), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back), findsNothing);
    await t.tap(find.byType(TextField));
    await t.enterText(find.byType(TextField), '040');
    await t.pump();
    expect(find.byIcon(Icons.menu), findsNothing);
    await t.tap(find.byIcon(Icons.arrow_back));
    await t.pump();
    expect(find.text('Συνταγμα - Πειραιας'), findsNothing);
    expect(_focused(), isFalse);
    expect(find.byIcon(Icons.menu), findsOneWidget);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
  });

  testWidgets('back closes the open menu before the search behind it, then the search', (t) async {
    await _pump(t, drawer: const Drawer(child: Text('ΜΕΝΟΥ')));
    await t.tap(find.byType(TextField));
    await t.enterText(find.byType(TextField), '040');
    await t.pump();
    expect(searchOpen.value, isTrue);
    final scaffold = t.state<ScaffoldState>(find.byType(Scaffold));
    scaffold.openDrawer();
    await t.pumpAndSettle();
    expect(scaffold.isDrawerOpen, isTrue);

    phoneBack(scaffold); // 1: the menu goes, the search stays
    await t.pumpAndSettle();
    expect(scaffold.isDrawerOpen, isFalse);
    expect(searchOpen.value, isTrue);
    expect(find.text('Συνταγμα - Πειραιας'), findsOneWidget);

    phoneBack(scaffold); // 2: the search
    await t.pump();
    expect(searchOpen.value, isFalse);
    expect(find.text('Συνταγμα - Πειραιας'), findsNothing);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
  });

  // UX v2 (5A, Harold 2026-12-10): one back per step. Results → a pick's card (its name stays in the field) → back:
  // the same results, no keyboard → back: the clean map. «Πρόσφατα» before typing; × closes the pick's card too.
  testWidgets('a pick: back from its card brings the same results back, then the clean map', (t) async {
    await _pump(t);
    mapSel.value = null;
    await t.tap(find.byType(TextField));
    await t.enterText(find.byType(TextField), '040');
    await t.pump();
    await t.tap(find.text('Συνταγμα - Πειραιας'));
    await t.pump();
    expect(mapSel.value, isA<LineSel>());
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, 'Συνταγμα - Πειραιας'); // the pick's name stays
    expect(find.byType(ListTile), findsNothing); // no results over the card
    expect(searchOpen.value, isFalse); // so back goes to the card first
    expect(backLabel(), 'Αναζήτηση');

    phoneBack(null); // 4 → 3: the results of «040», no keyboard
    await t.pump();
    expect(mapSel.value, isNull);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, '040');
    expect(find.text('Συνταγμα - Πειραιας'), findsOneWidget);
    expect(_focused(), isFalse);
    expect(searchOpen.value, isTrue);

    phoneBack(null); // 3 → 1: the clean map
    await t.pump();
    expect(searchOpen.value, isFalse);
    expect(find.text('Συνταγμα - Πειραιας'), findsNothing);

    // «Πρόσφατα» before typing, and a tap there opens it again.
    await t.tap(find.byType(TextField));
    await t.pump();
    expect(find.text('Πρόσφατα'), findsOneWidget);
    await t.tap(find.text('Συνταγμα - Πειραιας'));
    await t.pump();
    expect(mapSel.value, isA<LineSel>());

    // × on a pick: the field empties and the card closes.
    await t.tap(find.byIcon(Icons.close));
    await t.pump();
    expect(mapSel.value, isNull);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    expect(searchOpen.value, isFalse);
    expect(canMapBack(), isFalse);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
  });
}
