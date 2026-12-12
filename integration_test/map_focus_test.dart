// Map-first: home is only the floating bar; a card folds to a thin bar above the navigation bar, a tap on the handle
// moves it one place on, and the open bus stays open. A bus opened from its line sits in the map above its sheet; a line whose
// static comes late does not undo the user's own browsing; metro, tram and suburban step aside while a line or a bus
// is open and come back after, the user's choice untouched.
import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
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

  testWidgets('map-first sheet, camera framing and quiet rail on a line and its bus', (t) async {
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
      double sheetH() => t.getBottomLeft(find.byType(MapLibreMap)).dy - t.getTopLeft(find.byKey(const ValueKey('sheetGrip'))).dy;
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
      expect(map.visibleRail, (true, true, true));
      expect(map.visibleTracks, isFalse, reason: 'stations visible, background tracks hidden on upgrade');
      store.setRail(tracks: true);
      await until(() => map.visibleTracks, 'track switch applied');
      store.setRail(tracks: false);
      await until(() => !map.visibleTracks, 'tracks hidden again without hiding stations');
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
      await openLine(t, '040');
      await t.tap(find.text('Πειραιάς - Σύνταγμα').first);
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byType(HomeBar), findsNothing); // a line hides the home bar
      final start = map.controller!.cameraPosition!.target;
      await t.timedDragFrom(Offset(t.view.physicalSize.width / dpr / 2, mapH * .3), const Offset(-120, 40), const Duration(milliseconds: 900));
      await idle(t, const Duration(seconds: 1));
      final cam = map.controller!.cameraPosition!.target;
      expect(cam, isNot(start), reason: 'the map must actually pan before the response');
      releaseLine.complete();
      await waitFor(t, find.text('→ Σύνταγμα'));
      await idle(t, const Duration(seconds: 2));
      final now = map.controller!.cameraPosition!.target;
      expect((now.latitude - cam.latitude).abs() + (now.longitude - cam.longitude).abs(), lessThan(1e-5), reason: 'a late fit moved the map');
      // The line reads alone: rail steps aside; the user's choice is kept.
      await until(() => map.visibleRail == (false, false, false), 'rail stepped aside');
      expect((store.showMetro, store.showTram, store.showRail), (true, true, true));
      expect(sheetH(), closeTo(mapH * .5, 4));

      // Its bus: in the map between the search bar and the half sheet.
      await t.tap(await busRow(t, '44548'));
      await waitFor(t, find.textContaining('εδώ τώρα'));
      await idle(t, const Duration(seconds: 2));
      final k = Platform.isAndroid ? dpr : 1;
      Future<void> checkBus() async {
        final bus = map.shownBus('040', '44548')!;
        final q = await map.controller!.toScreenLocation(LatLng(bus.$1, bus.$2));
        debugPrint('TRACE map bus x=${q.x / k} y=${q.y / k} visible=$top..${mapH * .5}');
        // Allow for the moving marker between two follow updates.
        expect(q.y / k, inInclusiveRange(top, mapH - sheetH()));
        expect(q.y / k, closeTo((top + mapH * .5) / 2, 60));
        expect(q.x / k, closeTo(t.view.physicalSize.width / dpr / 2, 60));
      }
      await checkBus();

      // Map-first with the bus open: the handle opens it all, then folds it to the bar; the bus stays open.
      await t.tap(find.byKey(const ValueKey('sheetGrip')));
      await idle(t, const Duration(seconds: 1));
      expect(sheetH(), closeTo(mapH * .92, 4));
      await t.tap(find.byKey(const ValueKey('sheetGrip')));
      await idle(t, const Duration(seconds: 1));
      expect(sheetH(), lessThanOrEqualTo(_bar + nav + 2));
      expect(mapSel.value, isA<BusSel>());
      expect(find.byType(CloseSel), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('sheetGrip')));
      await idle(t, const Duration(seconds: 1));
      expect(sheetH(), closeTo(mapH * .5, 4));

      await t.tap(find.descendant(of: find.byType(LineButton), matching: find.text('040')));
      await waitFor(t, find.text('→ Σύνταγμα'));
      await idle(t, const Duration(seconds: 2));
      final line = await Deps.of(t.element(find.byType(MapScreen))).api.lineStatic('040');
      final shape = line.variants['5512']!.shape;
      for (final p in [shape.first, shape.last]) {
        final pt = await map.controller!.toScreenLocation(LatLng(p.$1, p.$2));
        debugPrint('TRACE map line endpoint x=${pt.x / k} y=${pt.y / k}');
        expect(pt.x / k, inInclusiveRange(0, t.view.physicalSize.width / dpr));
        expect(pt.y / k, inInclusiveRange(top - 8, mapH * .5));
      }
      await t.binding.handlePopRoute();
      await waitFor(t, find.textContaining('εδώ τώρα'));
      await idle(t, const Duration(seconds: 2));
      await checkBus(); // the line fit must not shift the next bus focus
      await t.drag(find.byKey(const ValueKey('sheetGrip')), Offset(0, mapH * .45));
      await idle(t, const Duration(seconds: 1));
      expect(sheetH(), lessThanOrEqualTo(_bar + nav + 2));
      expect(mapSel.value, isA<BusSel>());

      // Closed: home again, the rail back as the user left it.
      await t.tap(find.byType(CloseSel));
      await until(() => map.visibleRail == (true, true, true), 'rail came back');
      expect(mapSel.value, isNull);
      await idle(t, const Duration(seconds: 1));
      expect(find.byType(HomeBar), findsOneWidget); // folded as before the line
      expect(find.byKey(const ValueKey('sheetGrip')), findsNothing);
    });
  });
}
