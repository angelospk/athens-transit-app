// A citybus.gr bus whose run the backend matched from the timetable says «Πιθανό δρομολόγιο» on its card;
// a bus whose own run code names the run says «Δρομολόγιο» (staseis-rt #200, contract rev 27). The run sits
// under the header, before the stops, as on the web; a citybus.gr vehicle id is a trip slot: not shown.
import 'package:athens_transit/core/city.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
      await waitFor(t, find.text('Πιθανό δρομολόγιο 20:05'));
      // The destination has the width of the card: whole, not cut in a word.
      final head = find.text('→ Νοσοκομείο Πανεπιστήμιο Ερμού');
      expect(head, findsOneWidget);
      expect(t.renderObject<RenderParagraph>(head).didExceedMaxLines, isFalse);
      // The run comes before the minutes and the stops.
      expect(t.getTopLeft(find.text('Πιθανό δρομολόγιο 20:05')).dy, lessThan(t.getTopLeft(find.textContaining('στην επόμενη στάση')).dy));
      expect(find.textContaining('όχημα'), findsNothing);
      // The stops are their own part, not inside the bus's «Περισσότερα».
      final sheet = find.ancestor(of: find.text('Πιθανό δρομολόγιο 20:05'), matching: find.byType(Scrollable)).first;
      await t.scrollUntilVisible(find.text('Επόμενες στάσεις'), 150, scrollable: sheet);
      await beat(t);
      expect(find.descendant(of: find.byType(ExpansionTile), matching: find.text('Επόμενες στάσεις')), findsNothing);

      await t.binding.handlePopRoute(); // the phone's back
      await waitFor(t, find.text('επόμενη: Ιατρική'));
      await t.tap(find.text('επόμενη: Ιατρική'));
      await waitFor(t, find.text('Δρομολόγιο 20:25'));
      expect(find.textContaining('Πιθανό'), findsNothing);
    });
  });
}
