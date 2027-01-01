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

Future<void> _pump(
  WidgetTester t,
  Widget child, {
  Brightness b = Brightness.light,
}) async {
  await t.pumpWidget(
    MaterialApp(
      theme: buildTheme(b),
      locale: greek,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(
        body: Align(alignment: Alignment.bottomCenter, child: child),
      ),
    ),
  );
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
    testWidgets(
      'no city tab: only «Κοντά σου» and «Αγαπημένα» (city is in the menu)',
      (t) async {
        await _pump(t, const HomeBar());
        expect(find.textContaining('Αθήνα'), findsNothing);
        expect(find.byKey(const ValueKey('homeTab|Αγαπημένα')), findsOneWidget);
        expect(find.byKey(const ValueKey('homeTab|Κοντά σου')), findsOneWidget);
        expect(find.byKey(const ValueKey('homeTab|Αθήνα ▾')), findsNothing);
      },
    );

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

    testWidgets(
      'a tap on a tab opens the sheet on it (at 50%); a tap on it again folds',
      (t) async {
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
        expect(
          homeTab.value,
          1,
          reason: 'the last tab is kept for the next drag up',
        );
        expect(_selected(t, 'Αγαπημένα'), isFalse);
        h.dispose();
      },
    );

    testWidgets('the other tab switches and the sheet stays open', (t) async {
      await _pump(t, const HomeBar());
      await t.tap(find.text('Κοντά σου'));
      await t.pumpAndSettle();
      await t.tap(find.text('Αγαπημένα'));
      await t.pumpAndSettle();
      expect(homeOpen.value, isTrue);
      expect(homeTab.value, 1);
    });

    testWidgets(
      'a drag up on the folded bar opens the last tab; a drag down on the open bar folds',
      (t) async {
        homeTab.value = 1;
        await _pump(t, const HomeBar());
        await t.drag(find.byType(HomeBar), const Offset(0, -80));
        await t.pumpAndSettle();
        expect(homeOpen.value, isTrue);
        expect(homeTab.value, 1);
        await t.drag(find.byType(HomeBar), const Offset(0, 80));
        await t.pumpAndSettle();
        expect(homeOpen.value, isFalse);
      },
    );

    testWidgets(
      'a narrow screen keeps 16 dp at each side; no overflow in the dark theme',
      (t) async {
        t.view.physicalSize = const Size(300, 640);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await _pump(t, const HomeBar(), b: Brightness.dark);
        expect(t.takeException(), isNull);
        expect(t.getSize(find.byType(HomeBar)).width, 300 - 32);
      },
    );

    test('back folds the open sheet before it leaves the app', () {
      tapHomeTab(1);
      expect(atHome(), isFalse);
      mapBack();
      expect(homeOpen.value, isFalse);
      expect(atHome(), isTrue);
    });

    test('a line, a stop, a followed trip or a stop fix hide the bar', () {
      expect(showsHomeBar(null, trip: false, fixing: false), isTrue);
      expect(
        showsHomeBar(const LineSel('040'), trip: false, fixing: false),
        isFalse,
      );
      expect(
        showsHomeBar(const StopSel(_stop), trip: false, fixing: false),
        isFalse,
      );
      expect(
        showsHomeBar(const BusSel('040', 'v1'), trip: false, fixing: false),
        isFalse,
      );
      expect(showsHomeBar(null, trip: true, fixing: false), isFalse);
      expect(showsHomeBar(null, trip: false, fixing: true), isFalse);
    });
  });

  group('the map buttons\' capsule', () {
    Widget capsule({
      bool autoFrame = false,
      bool layersOn = false,
      double bearing = 0,
      bool compass = false,
      bool centred = false,
      VoidCallback? onAutoFrame,
      VoidCallback? onLayers,
      VoidCallback? onLocate,
    }) => MapControls(
      autoFrame: autoFrame,
      layersOn: layersOn,
      compass: compass,
      centred: centred,
      bearing: bearing,
      onAutoFrame: onAutoFrame ?? () {},
      onLayers: onLayers ?? () {},
      onLocate: onLocate ?? () {},
      onNorth: () {},
    );

    testWidgets(
      'one capsule, 50×147, holds auto-zoom lock, layers and locate',
      (t) async {
        var auto = 0, layers = 0, locate = 0;
        await _pump(
          t,
          capsule(
            onAutoFrame: () => auto++,
            onLayers: () => layers++,
            onLocate: () => locate++,
          ),
        );
        expect(t.getSize(find.byType(MapControls)), const Size(50, 147));
        final inside = find.descendant(
          of: find.byType(MapControls),
          matching: find.byType(IconButton),
        );
        expect(inside, findsNWidgets(3));
        expect(
          find.byTooltip('Αυτόματο ζουμ: κλειστό — πάτα για να το ανοίξεις'),
          findsOneWidget,
        );
        expect(find.byIcon(Icons.lock_open), findsOneWidget);
        expect(find.byTooltip('Τι δείχνει ο χάρτης'), findsOneWidget);
        expect(find.byTooltip('Πού είμαι'), findsOneWidget);
        expect(find.byKey(const ValueKey('mapNorthBtn')), findsNothing);
        await t.tap(find.byKey(const ValueKey('mapAutoFrameBtn')));
        await t.tap(find.byKey(const ValueKey('mapLayersBtn')));
        await t.tap(find.byKey(const ValueKey('mapLocateBtn')));
        expect((auto, layers, locate), (1, 1, 1));
        expect(find.byType(FloatingActionButton), findsNothing);
      },
    );

    testWidgets(
      'auto-zoom lock shows closed padlock, accent color and toggled semantics when on',
      (t) async {
        final handle = t.ensureSemantics();
        try {
          await _pump(t, capsule(autoFrame: true));
          expect(
            find.byTooltip('Αυτόματο ζουμ: ενεργό — πάτα για να το κλείσεις'),
            findsOneWidget,
          );
          final icon = t.widget<Icon>(find.byIcon(Icons.lock_outline));
          expect(icon.color, isNotNull);
          final sem = t.getSemantics(
            find.byKey(const ValueKey('mapAutoFrameBtn')),
          );
          expect(sem.flagsCollection.isToggled, Tristate.isTrue);
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'mapLayersBtn and mapLocateBtn expose toggle semantics while mapNorthBtn stays non-toggle',
      (t) async {
        final handle = t.ensureSemantics();
        try {
          await _pump(
            t,
            capsule(
              autoFrame: false,
              layersOn: false,
              compass: false,
              bearing: 40,
            ),
          );

          final autoOff = t.getSemantics(
            find.byKey(const ValueKey('mapAutoFrameBtn')),
          );
          final layersOff = t.getSemantics(
            find.byKey(const ValueKey('mapLayersBtn')),
          );
          final locateOff = t.getSemantics(
            find.byKey(const ValueKey('mapLocateBtn')),
          );
          final north = t.getSemantics(
            find.byKey(const ValueKey('mapNorthBtn')),
          );

          expect(autoOff.flagsCollection.isToggled, Tristate.isFalse);
          expect(autoOff.flagsCollection.isSelected, Tristate.isFalse);
          expect(layersOff.flagsCollection.isToggled, Tristate.isFalse);
          expect(layersOff.flagsCollection.isSelected, Tristate.isFalse);
          expect(locateOff.flagsCollection.isToggled, Tristate.isFalse);
          expect(locateOff.flagsCollection.isSelected, Tristate.isFalse);
          expect(north.flagsCollection.isToggled, Tristate.none);

          await _pump(
            t,
            capsule(autoFrame: true, layersOn: true, compass: true),
          );

          final autoOn = t.getSemantics(
            find.byKey(const ValueKey('mapAutoFrameBtn')),
          );
          final layersOn = t.getSemantics(
            find.byKey(const ValueKey('mapLayersBtn')),
          );
          final locateOn = t.getSemantics(
            find.byKey(const ValueKey('mapLocateBtn')),
          );

          expect(autoOn.flagsCollection.isToggled, Tristate.isTrue);
          expect(autoOn.flagsCollection.isSelected, Tristate.isTrue);
          expect(layersOn.flagsCollection.isToggled, Tristate.isTrue);
          expect(layersOn.flagsCollection.isSelected, Tristate.isTrue);
          expect(locateOn.flagsCollection.isToggled, Tristate.isTrue);
          expect(locateOn.flagsCollection.isSelected, Tristate.isTrue);
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'turned and not following the compass: north up joins the capsule (+48) without overflowing small screens',
      (t) async {
        t.view.physicalSize = const Size(320, 568);
        t.view.devicePixelRatio = 1.0;
        addTearDown(t.view.reset);
        await _pump(t, capsule(bearing: 40));
        expect(find.byKey(const ValueKey('mapNorthBtn')), findsOneWidget);
        expect(t.getSize(find.byType(MapControls)), const Size(50, 195));
        expect(t.takeException(), isNull);
        await _pump(t, capsule(bearing: 40, compass: true));
        expect(find.byKey(const ValueKey('mapNorthBtn')), findsNothing);
        expect(find.byTooltip('Σταμάτα την πυξίδα'), findsOneWidget);
      },
    );

    test('direct map taps keep the camera still while search/link/forced selections frame', () {
      expect(shouldFrameSelection(fromMap: true), isFalse);
      expect(shouldFrameSelection(fromMap: false), isTrue);
      expect(shouldFrameSelection(fromMap: true, force: true), isTrue);
      expect(shouldFrameSelection(fromMap: true, autoFrame: true), isTrue);
      expect(shouldFrameSelection(fromMap: false, autoFrame: true), isTrue);
    });

    testWidgets(
      'glass: blurred over the map; plain and opaque when animations are off',
      (t) async {
        await _pump(t, capsule());
        expect(find.byType(BackdropFilter), findsOneWidget);
        await _pump(
          t,
          Builder(
            builder: (c) => MediaQuery(
              data: MediaQuery.of(c).copyWith(disableAnimations: true),
              child: capsule(),
            ),
          ),
        );
        expect(find.byType(BackdropFilter), findsNothing);
      },
    );
  });
}
