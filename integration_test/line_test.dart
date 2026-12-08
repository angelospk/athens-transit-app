// A line opened from the search: its directions, its buses (where they are, how late) and its stops; then
// one of its buses.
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
      await waitFor(t, find.text('επόμενη: Πάντειος'));
      expect(find.text('→ Σύνταγμα'), findsOneWidget);
      expect(find.text('αργεί 2′'), findsOneWidget); // delay_s 140 in the fixture
      expect(find.text('Στάσεις · 37'), findsOneWidget);

      // Its bus: how late in the line under the header, its number (an OASA bus number) under «Περισσότερα».
      await t.tap(find.text('επόμενη: Πάντειος'));
      await waitFor(t, find.text('όχημα 44548'));
      expect(find.text('αργεί 2′'), findsOneWidget);
      expect(t.getTopLeft(find.text('αργεί 2′')).dy, lessThan(t.getTopLeft(find.textContaining('στην επόμενη στάση')).dy));
    });
  });
}
