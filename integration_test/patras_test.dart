// A citybus.gr bus whose run the backend matched from the timetable says «Πιθανό δρομολόγιο» on its card;
// a bus whose own run code names the run says «Δρομολόγιο» (staseis-rt #200, contract rev 27). The run sits
// below the stops; a citybus.gr vehicle id is a trip slot: not shown.
import 'package:athens_transit/core/city.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'bus card: a guessed run reads «πιθανό δρομολόγιο», a known one «δρομολόγιο»',
    (t) async {
      final net = patras();
      await startApp(t, net, city: City.patras, () async {
        await openLine(t, '609');
        await t.tap(find.text('Νοσοκομείο-Πανεπιστήμιο-Κέντρο').first);
        await t.tap(await busRow(t, '1617832623270052493')); // before ΟΣΕ
        await waitFor(t, find.textContaining('εδώ τώρα'));
        // The destination has the width of the card: whole, not cut in a word.
        final head = find.text('→ Νοσοκομείο Πανεπιστήμιο Ερμού');
        expect(head, findsOneWidget);
        expect(
          t.renderObject<RenderParagraph>(head).didExceedMaxLines,
          isFalse,
        );
        // Show the run once. A citybus.gr id is a slot, so it is hidden.
        final sheet = find
            .ancestor(
              of: find.textContaining('εδώ τώρα'),
              matching: find.byType(Scrollable),
            )
            .first;
        final guess = find.text('Πιθανό δρομολόγιο 20:05');
        await t.scrollUntilVisible(guess, 150, scrollable: sheet);
        await beat(t);
        expect(
          t.getTopLeft(find.textContaining('εδώ τώρα')).dy,
          lessThan(t.getTopLeft(guess).dy),
        );
        expect(find.textContaining('#'), findsNothing);
        expect(find.textContaining('όχημα '), findsNothing);
        // The buttons last.
        await t.scrollUntilVisible(
          find.text('Είμαι μέσα'),
          150,
          scrollable: sheet,
        );
        expect(find.text('Πότε να φύγω'), findsOneWidget);

        await t.binding.handlePopRoute(); // the phone's back
        await t.tap(
          await busRow(t, '20261208_6091_0100000_20_25'),
        ); // before Ιατρική
        await waitFor(t, find.textContaining('εδώ τώρα'));
        final sheet2 = find
            .ancestor(
              of: find.textContaining('εδώ τώρα'),
              matching: find.byType(Scrollable),
            )
            .first;
        await t.scrollUntilVisible(
          find.text('Δρομολόγιο 20:25'),
          150,
          scrollable: sheet2,
        );
        expect(find.text('Δρομολόγιο 20:25'), findsOneWidget);
        expect(find.text('~20:25'), findsNothing);
      });
    },
  );
}
