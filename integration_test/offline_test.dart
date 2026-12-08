// The network drops while a line is open: one line at the bottom says so (#59), the line keeps what it
// showed, and the line goes with the first answer after the network comes back.
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('no network: the line at the bottom, the open line keeps its stops', (t) async {
    final net = athens();
    await startApp(t, net, () async {
      await openLine(t, '040');
      await t.tap(find.text('Πειραιάς - Σύνταγμα').first);
      await waitFor(t, find.text('επόμενη: Πάντειος'));
      const bar = 'Χωρίς δίκτυο · ενημέρωση μόλις επανέλθει';
      expect(find.text(bar), findsNothing);

      net.offline = (_) => true;
      await waitFor(t, find.text(bar), timeout: const Duration(seconds: 60)); // the next poll fails
      expect(find.text('Στάσεις · 37'), findsOneWidget);

      net.offline = (_) => false;
      await waitGone(t, find.text(bar), timeout: const Duration(seconds: 60));
      expect(find.text('επόμενη: Πάντειος'), findsOneWidget);
    });
  });
}
