// A citybus.gr bus whose run the backend matched from the timetable says «πιθανό δρομολόγιο» on its card;
// a bus whose own run code names the run says «δρομολόγιο» (staseis-rt #200, contract rev 27).
import 'package:athens_transit/core/city.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('bus card: a guessed run reads «πιθανό δρομολόγιο», a known one «δρομολόγιο»', (t) async {
    final net = patras();
    await startApp(t, net, city: City.patras, () async {
      await openLine(t, '609');
      await t.tap(find.text('Νοσοκομείο-Πανεπιστήμιο-Κέντρο').first);
      await waitFor(t, find.text('επόμενη: ΟΣΕ'));

      await t.tap(find.text('επόμενη: ΟΣΕ'));
      await waitFor(t, find.text('πιθανό δρομολόγιο 20:05 ΤΕΡΜΑ ΝΟΣΟΚΟΜΕΙΟ → ΟΣΕ'));

      await t.binding.handlePopRoute(); // the phone's back
      await waitFor(t, find.text('επόμενη: Ιατρική'));
      await t.tap(find.text('επόμενη: Ιατρική'));
      await waitFor(t, find.text('δρομολόγιο 20:25 ΤΕΡΜΑ ΝΟΣΟΚΟΜΕΙΟ → ΟΣΕ'));
      expect(find.textContaining('πιθανό'), findsNothing);
    });
  });
}
