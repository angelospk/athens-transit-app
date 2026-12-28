// The line card says how many of the line's runs were not seen, from the backend's central file.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'fixtures.g.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the runs of a line that were not seen, weekdays and weekends', (
    t,
  ) async {
    final net = athens()
      ..on(
        r'/stats/v1/reliability\.json$',
        (_) => json(jsonDecode(fixtures['reliability-v1']!)),
      );
    await startApp(t, net, () async {
      await openLine(t, '040');
      await t.tap(find.text('Πειραιάς - Σύνταγμα').first);
      await waitFor(t, find.text('→ Σύνταγμα'));
      await inLineCard(
        t,
        find.text(
          'Δεν φάνηκαν καθημερινές 7% (87/1240) · Σαββατοκύριακα 10% (31/300)',
          findRichText: true,
        ),
      );
      expect(
        find.text(
          '29/11–26/12 · 24 πλήρεις μέρες. Μπορεί να έλειπε μόνο το GPS.',
        ),
        findsOneWidget,
      );
    });
  });
}
