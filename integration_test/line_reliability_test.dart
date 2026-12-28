// The line card says how many of the line's runs were not seen, from the backend's central file.
import 'dart:convert';

import 'package:flutter/widgets.dart';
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
      final figures = find.text(
        'Δεν φάνηκαν καθημερινές 7% (87/1240) · Σαββατοκύριακα 10% (31/300)',
        findRichText: true,
      );
      // Under the stops, at the end of the card. A drag from the middle of the sheet would land on the
      // pinned direction buttons, and the list grows as its end is built.
      final list = t.state<ScrollableState>(
        find
            .descendant(
              of: find.byType(CustomScrollView).last,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await waitUntil(t, () {
        list.position.jumpTo(list.position.maxScrollExtent);
        return figures.evaluate().isNotEmpty;
      }, 'the reliability figures');
      await waitFor(t, figures.hitTestable());
      expect(
        find.text(
          '29/11–26/12 · 24 πλήρεις μέρες. Μπορεί να έλειπε μόνο το GPS.',
        ),
        findsOneWidget,
      );
    });
  });
}
