// A line opened from the search: its directions, its buses (where they are, how late) and its stops; then
// one of its buses.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a line from the search: its directions, its stops and the buses on it', (t) async {
    final net = athens();
    await startApp(t, net, () async {
      await openLine(t, '040');
      await t.tap(find.text('Πειραιάς - Σύνταγμα').first);
      // UX v2 2C: one part, the stops with the buses among them; the front bus says how late it runs.
      await waitFor(t, find.text('→ Σύνταγμα'));
      final bus = await busRow(t, '44548');
      expect(find.descendant(of: bus, matching: find.text('αργεί 2′')), findsOneWidget); // delay_s 140 in the fixture
      await inLineCard(t, find.textContaining(' · τέρμα'));
      expect(find.text('Σε άλλο σκέλος της γραμμής'), findsNothing); // one start: no bus is listed apart
      await busRow(t, '44548');
      expect(find.text('Στάσεις · 37'), findsNothing);

      // Its bus (UX v2 1A): how late in the one line under the header, then its next stops; its number (an
      // OASA bus number) folded under «Δρομολόγιο και όχημα».
      await t.tap(bus);
      await waitFor(t, find.textContaining('εδώ τώρα'));
      expect(find.text('αργεί 2′'), findsOneWidget);
      expect(t.getTopLeft(find.text('αργεί 2′')).dy, lessThan(t.getTopLeft(find.textContaining('εδώ τώρα')).dy));
      final sheet = find.ancestor(of: find.textContaining('εδώ τώρα'), matching: find.byType(Scrollable)).first;
      await t.scrollUntilVisible(find.text('Δρομολόγιο και όχημα'), 150, scrollable: sheet);
      expect(find.text('όχημα 44548'), findsNothing);
      await t.tap(find.text('Δρομολόγιο και όχημα'));
      await waitFor(t, find.text('όχημα 44548'));
      await t.scrollUntilVisible(find.text('Είμαι μέσα'), 150, scrollable: sheet);
      expect(find.text('Πότε να φύγω'), findsOneWidget);
    });
  });
}
