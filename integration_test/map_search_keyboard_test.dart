// #64 item 15: a tap on the map dismisses the search keyboard.
import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/search.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('tapping the map closes the Android search keyboard', (t) async {
    await startApp(t, athens(), () async {
      final screen = find.byType(MapScreen);
      final search = find.descendant(
        of: find.byType(SearchField),
        matching: find.byType(TextField),
      );
      await waitFor(t, search.hitTestable());
      await waitUntil(
        t,
        () => t.state<MapScreenState>(screen).controller != null,
        'the map to be created',
      );
      await t.tap(search.hitTestable());
      await waitUntil(
        t,
        () => t.view.viewInsets.bottom > 0,
        'the search keyboard to open',
      );
      final input = find.descendant(
        of: search,
        matching: find.byType(EditableText),
      );
      expect(t.widget<EditableText>(input).focusNode.hasFocus, isTrue);

      final chips = find.descendant(
        of: find.byType(SearchField),
        matching: find.byType(FilterChip),
      );
      await waitFor(t, chips);
      final searchBottom = t.getBottomLeft(chips.first).dy;
      final keyboardTop =
          (t.view.physicalSize.height - t.view.viewInsets.bottom) /
          t.view.devicePixelRatio;
      expect(searchBottom, lessThan(keyboardTop));
      final map = find.byType(MapLibreMap);
      final bounds = t.getRect(map);
      final point = Offset(bounds.center.dx, (searchBottom + keyboardTop) / 2);
      final alignment = Alignment(
        0,
        2 * (point.dy - bounds.top) / bounds.height - 1,
      );
      expect(map.hitTestable(at: alignment), findsOneWidget);
      await t.tapAt(point);

      await waitUntil(
        t,
        () => t.view.viewInsets.bottom == 0,
        'the search keyboard to close',
      );
      expect(t.widget<EditableText>(input).focusNode.hasFocus, isFalse);
      expect(chips, findsNothing);
    });
  });
}
