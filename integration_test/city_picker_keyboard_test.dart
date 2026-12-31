// #64 item 11: a Greek city filter and selection with the Android IME visible.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'κ filters the city picker and a matching city opens with the keyboard up',
    (t) async {
      await startApp(t, heraklion(athens()), () async {
        final filter = await openCityPicker(t);
        final input = find.descendant(
          of: filter,
          matching: find.byType(EditableText),
        );
        final focusNode = t.widget<EditableText>(input).focusNode;
        final list = find.ancestor(of: filter, matching: find.byType(ListView));
        final firstCity = find
            .descendant(of: list, matching: find.byType(ListTile))
            .first;
        String? firstCityName() =>
            (t.widget<ListTile>(firstCity).title as Text).data;
        final agrinio = find.widgetWithText(ListTile, 'Αγρίνιο');
        expect(firstCityName(), 'Αγρίνιο');

        await t.tap(filter.hitTestable());
        await waitUntil(
          t,
          () => focusNode.hasFocus,
          'the city filter to take focus',
        );
        await waitUntil(
          t,
          () => t.view.viewInsets.bottom > 0,
          'the city filter keyboard to open',
        );

        await t.enterText(filter, 'κ');
        final heraklion = find.widgetWithText(ListTile, 'Ηράκλειο');
        await waitFor(t, heraklion);
        expect(agrinio, findsNothing);
        expect(firstCityName(), 'Ηράκλειο');
        await t.ensureVisible(heraklion);
        await waitFor(t, heraklion.hitTestable());
        final keyboardTop =
            (t.view.physicalSize.height - t.view.viewInsets.bottom) /
            t.view.devicePixelRatio;
        expect(t.view.viewInsets.bottom, greaterThan(0));
        expect(t.getCenter(heraklion).dy, lessThan(keyboardTop));
        expect(focusNode.hasFocus, isTrue);
        await t.tap(heraklion.hitTestable());

        await waitGone(t, filter);
        await waitFor(
          t,
          find.byWidgetPredicate(
            (w) =>
                w is TextField &&
                w.decoration?.hintText == 'Στάση, γραμμή ή μέρος · Ηράκλειο',
          ),
        );
        await waitForMap(t);
      });
    },
  );
}
