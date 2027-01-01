// «Ρυθμίσεις» in five groups (#27): from the menu, the groups in order, a setting changed, and «Διαγραφή όλων»
// asks before it deletes.
import 'package:athens_transit/ui/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    '«Ρυθμίσεις»: five groups; Σκούρο darkens the app; the delete asks first',
    (t) async {
      await startApp(t, athens(), () async {
        await waitFor(t, find.byTooltip('Μενού'));
        await t.tap(find.byTooltip('Μενού'));
        await idle(t, const Duration(seconds: 1));
        await t.tap(find.text('Ρυθμίσεις'));
        await waitFor(t, find.text('Εμφάνιση και γλώσσα'));
        final list = find
            .descendant(
              of: find.byType(SettingsScreen),
              matching: find.byType(Scrollable),
            )
            .first;

        // The theme: the dark one at once.
        await t.tap(
          find.descendant(
            of: find.byKey(const ValueKey('settingsTheme')),
            matching: find.text('Σκούρο'),
          ),
        );
        await waitUntil(
          t,
          () =>
              Theme.of(t.element(find.text('Θέμα'))).brightness ==
              Brightness.dark,
          'dark theme',
        );
        await beat(t);

        // The groups in order, down to «Δεδομένα».
        var above = double.negativeInfinity;
        for (final title in [
          'Εμφάνιση και γλώσσα',
          'Μετακινήσεις',
          'Χάρτης',
          'Ειδοποιήσεις',
          'Δεδομένα',
        ]) {
          final header = find.text(title);
          await t.scrollUntilVisible(header, 200, scrollable: list);
          await t.ensureVisible(header);
          await idle(t, const Duration(milliseconds: 300));
          final y =
              t.getTopLeft(header).dy +
              t
                  .state<ScrollableState>(list)
                  .position
                  .pixels; // in the list, not on screen
          expect(y, greaterThan(above), reason: '$title out of order');
          above = y;
          await beat(t);
        }

        // The live card switch, off and on.
        final live = find.byKey(const ValueKey('settingsLiveCard'));
        await t.ensureVisible(live);
        final was = t.widget<SwitchListTile>(live).value;
        await t.tap(live);
        await idle(t, const Duration(milliseconds: 400));
        expect(t.widget<SwitchListTile>(live).value, !was);
        await beat(t);

        // «Διαγραφή όλων» asks; Άκυρο keeps the dark theme.
        final del = find.byKey(const ValueKey('settingsDeleteAll'));
        await t.ensureVisible(del);
        await idle(t, const Duration(milliseconds: 300));
        await t.tap(del);
        await waitFor(t, find.text('Διαγραφή όλων των δεδομένων;'));
        await t.tap(find.text('Άκυρο'));
        await waitGone(t, find.text('Διαγραφή όλων των δεδομένων;'));
        expect(
          Theme.of(t.element(find.text('Δεδομένα'))).brightness,
          Brightness.dark,
        );

        // Back to Ανοιχτό for the light look.
        await t.scrollUntilVisible(
          find.text('Εμφάνιση και γλώσσα'),
          -400,
          scrollable: list,
        );
        await idle(t, const Duration(milliseconds: 300));
        await t.tap(
          find.descendant(
            of: find.byKey(const ValueKey('settingsTheme')),
            matching: find.text('Ανοιχτό'),
          ),
        );
        await waitUntil(
          t,
          () =>
              Theme.of(t.element(find.text('Θέμα'))).brightness ==
              Brightness.light,
          'light theme',
        );
        await beat(t);
      });
    },
  );
}
