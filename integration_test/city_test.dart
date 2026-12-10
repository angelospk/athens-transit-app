// A switch of city from the menu: the map starts again in the new city, and its search finds its own lines.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Athens to Patras from the menu: the search finds the lines of Patras', (t) async {
    final net = patras(athens());
    await startApp(t, net, () async {
      await openLine(t, '040');
      await t.tap(find.text('Πειραιάς - Σύνταγμα').first);
      await waitFor(t, find.text('Στάσεις και λεωφορεία τώρα')); // the map draws the line and its buses

      await t.binding.handlePopRoute(); // the line card: back to the search's results (UX v2 5A)
      await idle(t, const Duration(milliseconds: 600));
      await t.binding.handlePopRoute(); // the results: back to the clean map
      await waitFor(t, find.byTooltip('Μενού'));
      await t.tap(find.byTooltip('Μενού'));
      await idle(t, const Duration(seconds: 1));
      await t.tap(find.text('Πόλη').first);
      await idle(t, const Duration(seconds: 1));
      await t.enterText(find.byType(TextField).last, 'Πάτρα');
      await idle(t, const Duration(seconds: 1));
      await t.tap(find.text('Πάτρα').last);
      await idle(t, const Duration(seconds: 3));

      await openLine(t, '609');
      await waitFor(t, find.text('Νοσοκομείο-Πανεπιστήμιο-Κέντρο'));
      expect(find.text('Πειραιάς - Σύνταγμα'), findsNothing);
    });
  });
}
