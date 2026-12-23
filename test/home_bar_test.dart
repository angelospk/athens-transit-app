// The home map's floating bar («Κοντά σου», «Αγαπημένα», as iOS Find My) and the map buttons' capsule.
import 'dart:ui' show Tristate;

import 'package:athens_transit/ui/stop_screen.dart' show StopRef;
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _stop = StopRef(name: 'ΣΥΝΤΑΓΜΑ', lat: 37.97, lon: 23.73, lines: ['040']);

Future<void> _pump(WidgetTester t, Widget child, {Brightness b = Brightness.light}) async {
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(b),
    locale: greek,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    home: Scaffold(body: Align(alignment: Alignment.bottomCenter, child: child)),
  ));
  await t.pumpAndSettle();
}

bool _selected(WidgetTester t, String label) {
  final s = t.getSemantics(find.byKey(ValueKey('homeTab|$label')));
  return s.flagsCollection.isSelected == Tristate.isTrue;
}

void main() {
  setUp(() {
    mapSel.value = null;
    activeTrip.value = null;
    homeTab.value = 0;
    homeOpen.value = false;
  });

  group('the home bar', () {
    testWidgets('no city tab: only «Κοντά σου» and «Αγαπημένα» (city is in the menu)', (t) async {
      await _pump(t, const HomeBar());
      expect(find.textContaining('Αθήνα'), findsNothing);
      expect(find.byKey(const ValueKey('homeTab|Αγαπημένα')), findsOneWidget);
      expect(find.byKey(const ValueKey('homeTab|Κοντά σου')), findsOneWidget);
      expect(find.byKey(const ValueKey('homeTab|Αθήνα ▾')), findsNothing);
    });

    testWidgets('folded: the bar with its handle, no tab selected', (t) async {
      final h = t.ensureSemantics();
      await _pump(t, const HomeBar());
      expect(find.text('Κοντά σου'), findsOneWidget);
      expect(find.text('Αγαπημένα'), findsOneWidget);
      expect(find.byKey(const ValueKey('homeBarHandle')), findsOneWidget);
      expect(_selected(t, 'Κοντά σου'), isFalse);
      expect(_selected(t, 'Αγαπημένα'), isFalse);
      expect(t.getSize(find.byType(HomeBar)), const Size(300, 76));
      h.dispose();
    });

    testWidgets('a tap on a tab opens the sheet on it (at 50%); a tap on it again folds', (t) async {
      final h = t.ensureSemantics();
      await _pump(t, const HomeBar());
      await t.tap(find.text('Αγαπημένα'));
      await t.pumpAndSettle();
      expect(homeOpen.value, isTrue);
      expect(homeTab.value, 1);
      expect(sheetExtentFor(null), .5);
      expect(_selected(t, 'Αγαπημένα'), isTrue);
      expect(_selected(t, 'Κοντά σου'), isFalse);
      // Open: no handle, a little lower (66 dp).
      expect(find.byKey(const ValueKey('homeBarHandle')), findsNothing);
      expect(t.getSize(find.byType(HomeBar)).height, 66);

      await t.tap(find.text('Αγαπημένα'));
      await t.pumpAndSettle();
      expect(homeOpen.value, isFalse);
      expect(homeTab.value, 1, reason: 'the last tab is kept for the next drag up');
      expect(_selected(t, 'Αγαπημένα'), isFalse);
      h.dispose();
    });

    testWidgets('the other tab switches and the sheet stays open', (t) async {
      await _pump(t, const HomeBar());
      await t.tap(find.text('Κοντά σου'));
      await t.pumpAndSettle();
      await t.tap(find.text('Αγαπημένα'));
      await t.pumpAndSettle();
      expect(homeOpen.value, isTrue);
      expect(homeTab.value, 1);
    });

    testWidgets('a drag up on the folded bar opens the last tab; a drag down on the open bar folds', (t) async {
      homeTab.value = 1;
      await _pump(t, const HomeBar());
      await t.drag(find.byType(HomeBar), const Offset(0, -80));
      await t.pumpAndSettle();
      expect(homeOpen.value, isTrue);
      expect(homeTab.value, 1);
      await t.drag(find.byType(HomeBar), const Offset(0, 80));
      await t.pumpAndSettle();
      expect(homeOpen.value, isFalse);
    });

    testWidgets('a narrow screen keeps 16 dp at each side; no overflow in the dark theme', (t) async {
      t.view.physicalSize = const Size(300, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await _pump(t, const HomeBar(), b: Brightness.dark);
      expect(t.takeException(), isNull);
      expect(t.getSize(find.byType(HomeBar)).width, 300 - 32);
    });

    test('back folds the open sheet before it leaves the app', () {
      tapHomeTab(1);
      expect(atHome(), isFalse);
      mapBack();
      expect(homeOpen.value, isFalse);
      expect(atHome(), isTrue);
    });

    test('a line, a stop, a followed trip or a stop fix hide the bar', () {
      expect(showsHomeBar(null, trip: false, fixing: false), isTrue);
      expect(showsHomeBar(const LineSel('040'), trip: false, fixing: false), isFalse);
      expect(showsHomeBar(const StopSel(_stop), trip: false, fixing: false), isFalse);
      expect(showsHomeBar(const BusSel('040', 'v1'), trip: false, fixing: false), isFalse);
      expect(showsHomeBar(null, trip: true, fixing: false), isFalse);
      expect(showsHomeBar(null, trip: false, fixing: true), isFalse);
    });
  });

  group('the map buttons\' capsule', () {
    Widget capsule({double bearing = 0, bool compass = false, VoidCallback? onLayers, VoidCallback? onLocate}) => MapControls(
          layersOn: false,
          compass: compass,
          centred: false,
          bearing: bearing,
          onLayers: onLayers ?? () {},
          onLocate: onLocate ?? () {},
          onNorth: () {},
        );

    testWidgets('one capsule, 50×98, holds layers and locate', (t) async {
      var layers = 0, locate = 0;
      await _pump(t, capsule(onLayers: () => layers++, onLocate: () => locate++));
      expect(t.getSize(find.byType(MapControls)), const Size(50, 98));
      final inside = find.descendant(of: find.byType(MapControls), matching: find.byType(IconButton));
      expect(inside, findsNWidgets(2));
      expect(find.byTooltip('Τι δείχνει ο χάρτης'), findsOneWidget);
      expect(find.byTooltip('Πού είμαι'), findsOneWidget);
      expect(find.byKey(const ValueKey('mapNorthBtn')), findsNothing);
      await t.tap(find.byKey(const ValueKey('mapLayersBtn')));
      await t.tap(find.byKey(const ValueKey('mapLocateBtn')));
      expect((layers, locate), (1, 1));
      expect(find.byType(FloatingActionButton), findsNothing);
    });

    testWidgets('turned and not following the compass: north up joins the capsule (+48)', (t) async {
      await _pump(t, capsule(bearing: 40));
      expect(find.byKey(const ValueKey('mapNorthBtn')), findsOneWidget);
      expect(t.getSize(find.byType(MapControls)), const Size(50, 146));
      await _pump(t, capsule(bearing: 40, compass: true));
      expect(find.byKey(const ValueKey('mapNorthBtn')), findsNothing);
      expect(find.byTooltip('Σταμάτα την πυξίδα'), findsOneWidget);
    });

    testWidgets('Explore mode adds a lock button with an active state', (t) async {
      var locked = false;
      await _pump(
        t,
        StatefulBuilder(
          builder: (context, setState) => MapControls(
            layersOn: false,
            compass: false,
            centred: false,
            bearing: 0,
            zoomLocked: locked,
            onLayers: () {},
            onLocate: () {},
            onNorth: () {},
            onZoomLock: () => setState(() => locked = !locked),
          ),
        ),
      );
      expect(t.getSize(find.byType(MapControls)), const Size(50, 146));
      expect(find.byKey(const ValueKey('mapZoomLockBtn')), findsOneWidget);
      expect(find.byTooltip('Κλείδωμα ζουμ'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('mapZoomLockBtn')));
      await t.pump();
      expect(find.byTooltip('Ελεύθερη εξερεύνηση'), findsOneWidget);
      expect(t.widget<IconButton>(find.byKey(const ValueKey('mapZoomLockBtn'))).icon, isA<Icon>());
    });

    test('Explore mode only blocks camera framing for selection cards', () {
      expect(shouldFrameSelection(const BusSel('040', 'v1'), zoomLocked: true), isFalse);
      expect(shouldFrameSelection(const LineSel('040'), zoomLocked: true), isFalse);
      expect(shouldFrameSelection(const StopSel(_stop), zoomLocked: true), isTrue);
      expect(shouldFrameSelection(const StationSel('Σύνταγμα', (37.97, 23.73)), zoomLocked: true), isTrue);
      expect(shouldFrameSelection(const BusSel('040', 'v1'), zoomLocked: true, force: true), isTrue);
    });

    testWidgets('glass: blurred over the map; plain and opaque when animations are off', (t) async {
      await _pump(t, capsule());
      expect(find.byType(BackdropFilter), findsOneWidget);
      await _pump(
        t,
        Builder(
          builder: (c) => MediaQuery(data: MediaQuery.of(c).copyWith(disableAnimations: true), child: capsule()),
        ),
      );
      expect(find.byType(BackdropFilter), findsNothing);
    });
  });
}
