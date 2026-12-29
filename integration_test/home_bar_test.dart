// The home map as iOS Find My: only a floating bar of two tabs at first; a tab opens the sheet half way, the open
// tab, the chevron or back fold it; a drag up opens the last tab. A line hides the bar; closing it brings the map
// back as it was. The map buttons sit in one capsule under the search field.
import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import 'backends.dart';
import 'harness.dart';

final _near = find.byKey(const ValueKey('homeTab|Κοντά σου'));
final _favs = find.byKey(const ValueKey('homeTab|Αγαπημένα'));
final _grip = find.byKey(const ValueKey('sheetGrip'));

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the home bar folds and opens the sheet; a line hides it', (
    t,
  ) async {
    await startApp(t, athens(), () async {
      await waitFor(t, find.byType(HomeBar));
      final mapH = t.getSize(find.byType(MapLibreMap)).height;
      double sheetH() =>
          t.getBottomLeft(find.byType(MapLibreMap)).dy - t.getTopLeft(_grip).dy;
      Future<void> settle() => idle(t, const Duration(milliseconds: 900));

      // Folded: the bar alone over the map, centred above the safe area; the capsule under the search field.
      expect(_grip, findsNothing);
      expect(find.byKey(const ValueKey('homeBarHandle')), findsOneWidget);
      final bar = t.getRect(find.byKey(const ValueKey('homeBar')));
      final w = t.view.physicalSize.width / t.view.devicePixelRatio;
      expect(bar.width, 300);
      expect(bar.center.dx, closeTo(w / 2, 1));
      final lock = find.byKey(const ValueKey('mapAutoFrameBtn'));
      expect(lock.hitTestable(), findsOneWidget);
      final store = Deps.of(t.element(lock)).store;
      final trigger = mapFrameTrigger.value;
      expect(store.autoFrame, isFalse);
      await t.tap(lock);
      await beat(t);
      expect(store.autoFrame, isTrue);
      expect(mapFrameTrigger.value, trigger);
      await t.tap(lock);
      await beat(t);
      expect(store.autoFrame, isFalse);
      expect(t.getSize(find.byType(MapControls)), const Size(50, 147));
      expect(t.getTopRight(find.byType(MapControls)).dx, closeTo(w - 16, 1));
      await beat(t);

      // «Κοντά σου»: the sheet half way, its title over the list; the capsule still shows above it.
      await t.tap(_near);
      await settle();
      expect(homeOpen.value, isTrue);
      expect(sheetH(), closeTo(mapH * .5, 4));
      expect(find.byKey(const ValueKey('homeCollapseBtn')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('mapLocateBtn')).hitTestable(),
        findsOneWidget,
      );
      await beat(t);

      // «Αγαπημένα»: the other list at the same height; a tap on it again folds.
      await t.tap(_favs);
      await settle();
      expect(homeTab.value, 1);
      expect(sheetH(), closeTo(mapH * .5, 4));
      await t.tap(_favs);
      await settle();
      expect(_grip, findsNothing);

      // A drag up on the folded bar: the last tab again; back folds it.
      await t.drag(find.byType(HomeBar), const Offset(0, -120));
      await settle();
      expect((homeOpen.value, homeTab.value), (true, 1));
      expect(sheetH(), closeTo(mapH * .5, 4));
      await t.binding.handlePopRoute();
      await settle();
      expect(homeOpen.value, isFalse);
      expect(_grip, findsNothing);

      // «Κοντά σου» open, then a line from the search: the bar hides under the line's sheet.
      await t.tap(_near);
      await settle();
      final search = find.byType(EditableText).last;
      await t.tap(search);
      await t.pump(const Duration(milliseconds: 500));
      await beat(t);
      await t.enterText(search, '040');
      await idle(t, const Duration(seconds: 2));
      await t.tap(find.text('Πειραιάς - Σύνταγμα').first);
      await waitFor(t, find.text('→ Σύνταγμα'));
      await settle();
      expect(find.byKey(const ValueKey('lineFitRoute')), findsNothing);
      expect(find.byType(HomeBar), findsNothing);
      expect(sheetH(), closeTo(mapH * .5, 4));
      await beat(t);

      // Closed: «Κοντά σου» open again, as before the line.
      await t.tap(find.byType(CloseSel));
      await settle();
      expect(mapSel.value, isNull);
      expect(find.byType(HomeBar), findsOneWidget);
      expect(homeOpen.value, isTrue);
      expect(sheetH(), closeTo(mapH * .5, 4));
      expect(find.byKey(const ValueKey('homeCollapseBtn')), findsOneWidget);
    });
  });
}
