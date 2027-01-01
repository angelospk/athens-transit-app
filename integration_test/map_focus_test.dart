// Map-first: home is only the floating bar; a card folds to a thin bar above the navigation bar, a tap on the handle
// moves it one place on, and the open bus stays open. A bus opened from its line sits in the map above its sheet; a line whose
// static comes late does not undo the user's own browsing; rail tracks step aside while stations remain visible while a line or a bus
// is open and come back after, the user's choice untouched.
import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:athens_transit/ui/line_panel.dart';
import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/vehicle_screen.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show timeDilation;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import 'backends.dart';
import 'fixtures.g.dart';
import 'harness.dart';

const _bar = 76.0; // map_screen.dart _barDp: the handle and one row
final _tabNear = find.byKey(const ValueKey('homeTab|Κοντά σου'));

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'map-first sheet, camera framing and quiet rail on a line and its bus',
    (t) async {
      // This scenario exercises the spring even on devices set to remove animations.
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures();
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final releaseLine = Completer<void>();
      final net = athens()
        ..on(r'/static/v1/lines/040\.json$', (_) async {
          await releaseLine.future;
          return json(jsonDecode(fixtures['lines-040']!));
        });
      await startApp(t, net, () async {
        final dpr = t.view.devicePixelRatio;
        final nav = t.view.viewPadding.bottom / dpr;
        final top = t.view.viewPadding.top / dpr + 72; // the search bar's foot
        // The sheet's height over the map's foot (the handle sits at its top).
        double sheetH() =>
            t.getBottomLeft(find.byType(MapLibreMap)).dy -
            t.getTopLeft(find.byKey(const ValueKey('sheetGrip'))).dy;
        Future<void> until(bool Function() ok, String what) async {
          final end = DateTime.now().add(const Duration(seconds: 25));
          while (!ok()) {
            if (DateTime.now().isAfter(end)) throw TestFailure('never: $what');
            await t.pump(const Duration(milliseconds: 200));
          }
        }

        await waitFor(t, find.byType(HomeBar));
        final mapH = t.getSize(find.byType(MapLibreMap)).height;
        final map = t.state<MapScreenState>(find.byType(MapScreen));
        final store = Deps.of(t.element(find.byType(MapScreen))).store;
        await until(() => map.visibleRail != null, 'the map drew its layers');
        expect(
          await map.controller!.getLayerIds(),
          containsAll(['metro-mark', 'tram-mark']),
        );
        expect(map.visibleRail, (true, true, true));
        expect(
          map.visibleTracks,
          isFalse,
          reason: 'stations visible, background tracks hidden on upgrade',
        );
        store.setRail(tracks: true);
        await until(() => map.visibleTracks, 'track switch applied');
        store.setRail(tracks: false);
        await until(
          () => !map.visibleTracks,
          'tracks hidden again without hiding stations',
        );
        expect(map.visibleRail, (true, true, true));

        // Home, folded: only the floating bar, no sheet; «Κοντά σου» opens the sheet half way, the chevron folds it.
        expect(find.byKey(const ValueKey('sheetGrip')), findsNothing);
        await t.tap(_tabNear);
        await idle(t, const Duration(seconds: 1));
        expect(sheetH(), closeTo(mapH * .5, 4));
        await t.tap(find.byKey(const ValueKey('homeCollapseBtn')));
        await idle(t, const Duration(seconds: 1));
        expect(find.byKey(const ValueKey('sheetGrip')), findsNothing);
        expect(find.byKey(const ValueKey('homeBarHandle')), findsOneWidget);

        // A line whose static comes late: the user moves the map meanwhile, and the camera stays where they took it.
        store.setRail(tracks: true);
        await until(() => map.visibleTracks, 'tracks on before selection');
        await openLine(t, '040');
        await t.tap(find.text('Πειραιάς - Σύνταγμα').first);
        await until(
          () =>
              mapSel.value is LineSel &&
              find.byKey(const ValueKey('sheetGrip')).evaluate().isNotEmpty &&
              (sheetH() - mapH * .5).abs() <= 4,
          'the line sheet to settle before the drag',
        );
        expect(find.byType(HomeBar), findsNothing); // a line hides the home bar
        final start = (await map.controller!.queryCameraPosition())!.target;
        await t.timedDragFrom(
          Offset(t.view.physicalSize.width / dpr / 2, mapH * .3),
          const Offset(-120, 40),
          const Duration(milliseconds: 900),
        );
        await idle(t, const Duration(seconds: 1));
        final cam = (await map.controller!.queryCameraPosition())!.target;
        expect(
          cam,
          isNot(start),
          reason: 'the map must actually pan before the response',
        );
        releaseLine.complete();
        await waitFor(t, find.text('→ Σύνταγμα'));
        await idle(t, const Duration(seconds: 2));
        final now = (await map.controller!.queryCameraPosition())!.target;
        expect(
          (now.latitude - cam.latitude).abs() +
              (now.longitude - cam.longitude).abs(),
          lessThan(1e-5),
          reason: 'a late fit moved the map',
        );
        // Station dots stay visible for exploration. Tracks step aside while the line is open.
        await until(() => !map.visibleTracks, 'tracks hidden on line');
        expect(map.visibleRail, (true, true, true));
        expect(store.showTracks, isTrue);
        expect(
          (store.showMetro, store.showTram, store.showRail),
          (true, true, true),
        );
        expect(sheetH(), closeTo(mapH * .5, 4));

        // Its bus: in the map between the search bar and the half sheet.
        await t.tap(find.byKey(const ValueKey('mapAutoFrameBtn')));
        await beat(t);
        expect(store.autoFrame, isTrue);
        await t.tap(await busRow(t, '44548'));
        await waitFor(t, find.textContaining('εδώ τώρα'));
        await idle(t, const Duration(seconds: 2));
        final k = Platform.isAndroid ? dpr : 1;
        Future<void> checkBus() async {
          final bus = map.shownBus('040', '44548')!;
          final q = await map.controller!.toScreenLocation(
            LatLng(bus.$1, bus.$2),
          );
          debugPrint(
            'TRACE map bus x=${q.x / k} y=${q.y / k} visible=$top..${mapH * .5}',
          );
          // Allow for the moving marker between two follow updates.
          expect(q.y / k, inInclusiveRange(top, mapH - sheetH()));
          expect(q.y / k, closeTo((top + mapH * .5) / 2, 60));
          expect(q.x / k, closeTo(t.view.physicalSize.width / dpr / 2, 60));
        }

        expect(map.visibleTracks, isFalse);
        expect(map.visibleRail, (true, true, true));
        await checkBus();
        final visibleMap =
            Offset.zero & (t.getSize(find.byType(MapLibreMap)) * k.toDouble());
        final icons = await map.controller!.queryRenderedFeaturesInRect(
          visibleMap,
          ['veh-bus'],
          null,
        );
        expect(icons.any((feature) => feature['id'] == 'v|040|44548'), isTrue);

        // A short upward drag with no fling returns the bus sheet to half
        // height. Check an intermediate frame here and the spring timing in
        // the deterministic widget test, independent of emulator load.
        final grip = find.byKey(const ValueKey('sheetGrip'));
        final middleHeight = sheetH();
        final drag = await t.startGesture(t.getCenter(grip));
        await drag.moveBy(const Offset(0, -20));
        await drag.moveBy(const Offset(0, -60));
        await t.pump(const Duration(milliseconds: 150));
        final releaseHeight = sheetH();
        expect(releaseHeight, greaterThan(middleHeight + 40));
        await drag.up();
        await t.pump();
        for (var frame = 0; frame < 12 && sheetH() >= releaseHeight; frame++) {
          await t.pump();
        }
        expect(
          sheetH(),
          allOf(greaterThan(middleHeight + 1), lessThan(releaseHeight)),
        );
        await idle(t, const Duration(milliseconds: 500));
        expect(sheetH(), closeTo(middleHeight, 1));
        expect(mapSel.value, isA<BusSel>());

        // Touch the bus sheet away from the handle while it is opening. A
        // stationary touch pauses it, and release finishes opening it.
        final busList = find.descendant(
          of: find.byType(VehiclePanel),
          matching: find.byType(Scrollable),
        );
        Offset insideBusList(double dy) =>
            t.getTopLeft(busList) + Offset(16, dy);
        // Give a slow emulator time to deliver the touch during the 220 ms opening.
        final speed = timeDilation;
        addTearDown(() => timeDilation = speed);
        timeDilation = 5;
        await t.tap(grip);
        // Real frames can arrive late on the emulator. Interrupt the first
        // visible movement instead of sleeping through most of the transition.
        for (
          var frame = 0;
          frame < 12 && sheetH() <= middleHeight + 4;
          frame++
        ) {
          await t.pump();
        }
        final heldHeight = sheetH();
        expect(heldHeight, inExclusiveRange(middleHeight + 4, mapH * .92 - 4));
        final touch = await t.startGesture(insideBusList(12));
        timeDilation = speed;
        await t.pump(const Duration(milliseconds: 250));
        expect(sheetH(), closeTo(heldHeight, 1));
        await touch.up();
        await idle(t, const Duration(seconds: 1));
        expect(sheetH(), closeTo(mapH * .92, 4));

        // Fold the full sheet and reopen it.
        await t.tap(find.byKey(const ValueKey('sheetGrip')));
        await idle(t, const Duration(seconds: 1));
        expect(sheetH(), lessThanOrEqualTo(_bar + nav + 2));
        expect(mapSel.value, isA<BusSel>());
        expect(find.byType(CloseSel), findsOneWidget);
        await t.tap(find.byKey(const ValueKey('sheetGrip')));
        await idle(t, const Duration(seconds: 1));
        expect(sheetH(), closeTo(mapH * .5, 4));

        await t.tap(
          find.descendant(
            of: find.byType(LineButton),
            matching: find.text('040'),
          ),
        );
        await waitFor(t, find.text('→ Σύνταγμα'));
        await idle(t, const Duration(seconds: 2));
        final line = await Deps.of(t.element(find.byType(MapScreen))).api
            .lineStatic('040');
        final shape = line.variants['5512']!.shape;
        for (final p in [shape.first, shape.last]) {
          final pt = await map.controller!.toScreenLocation(LatLng(p.$1, p.$2));
          debugPrint('TRACE map line endpoint x=${pt.x / k} y=${pt.y / k}');
          expect(
            pt.x / k,
            inInclusiveRange(0, t.view.physicalSize.width / dpr),
          );
          expect(pt.y / k, inInclusiveRange(top - 8, mapH * .5));
        }
        // Expand the line's stops for a list longer than the screen. A single
        // pull through its leading edge must hand the rest of the drag to the sheet.
        await t.tap(grip);
        await idle(t, const Duration(seconds: 1));
        final lineList = find.descendant(
          of: find.byType(LinePanel),
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        );
        final scroll = t.state<ScrollableState>(lineList).position;
        final expand = find.text('άνοιξε').first;
        if (expand.evaluate().isNotEmpty) {
          await t.ensureVisible(expand);
          await t.tap(expand);
          await idle(t, const Duration(milliseconds: 400));
        }
        final startPull = t.getCenter(find.byType(LinePanel));
        await t.timedDragFrom(
          startPull,
          const Offset(0, -90),
          const Duration(milliseconds: 600),
        );
        await idle(t, const Duration(milliseconds: 500));
        expect(
          scroll.pixels,
          greaterThan(0),
          reason: 'max offset ${scroll.maxScrollExtent}',
        );
        expect(sheetH(), closeTo(mapH * .92, 4));
        final pull = await t.startGesture(startPull);
        await pull.moveBy(const Offset(0, 25));
        await pull.moveBy(Offset(0, scroll.pixels + mapH * .3));
        await t.pump(const Duration(milliseconds: 150));
        expect(scroll.pixels, 0);
        expect(sheetH(), lessThan(mapH * .92 - 4));
        await pull.up();
        await idle(t, const Duration(seconds: 1));
        expect(sheetH(), closeTo(middleHeight, 4));

        await t.binding.handlePopRoute();
        await waitFor(t, find.textContaining('εδώ τώρα'));
        await idle(t, const Duration(seconds: 2));
        await checkBus(); // the line fit must not shift the next bus focus
        await t.drag(
          find.byKey(const ValueKey('sheetGrip')),
          Offset(0, mapH * .45),
        );
        await idle(t, const Duration(seconds: 1));
        expect(sheetH(), lessThanOrEqualTo(_bar + nav + 2));
        expect(mapSel.value, isA<BusSel>());

        // Closed: home again, the rail back as the user left it.
        await t.tap(find.byType(CloseSel));
        await until(() => map.visibleTracks, 'tracks restored');
        expect(map.visibleRail, (true, true, true));
        expect(mapSel.value, isNull);
        await idle(t, const Duration(seconds: 1));
        expect(
          find.byType(HomeBar),
          findsOneWidget,
        ); // folded as before the line
        expect(find.byKey(const ValueKey('sheetGrip')), findsNothing);
      });
    },
  );
}
