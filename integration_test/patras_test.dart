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
      await waitFor(t, find.textContaining('εδώ τώρα'));
      // The destination has the width of the card: whole, not cut in a word.
      final head = find.text('→ Νοσοκομείο Πανεπιστήμιο Ερμού');
      expect(head, findsOneWidget);
      expect(t.renderObject<RenderParagraph>(head).didExceedMaxLines, isFalse);
      // UX v2 1A: the stops first, then the run (a guess: «~») beside the folded «Δρομολόγιο και όχημα»; a
      // citybus.gr id is no bus number, so no «#» and no «όχημα».
      final sheet = find.ancestor(of: find.textContaining('εδώ τώρα'), matching: find.byType(Scrollable)).first;
      await t.scrollUntilVisible(find.text('~20:05'), 150, scrollable: sheet);
      await beat(t);
      expect(t.getTopLeft(find.textContaining('εδώ τώρα')).dy, lessThan(t.getTopLeft(find.text('~20:05')).dy));
      expect(find.textContaining('#'), findsNothing);
      await t.tap(find.text('Δρομολόγιο και όχημα'));
      await waitFor(t, find.text('Πιθανό δρομολόγιο 20:05'));
      expect(find.textContaining('όχημα '), findsNothing);
      // Patras has no stop alerts: «Είμαι μέσα» alone.
      await t.scrollUntilVisible(find.text('Είμαι μέσα'), 150, scrollable: sheet);
      expect(find.text('Πότε να φύγω'), findsNothing);

      await t.binding.handlePopRoute(); // the phone's back
      await waitFor(t, find.text('επόμενη: Ιατρική'));
      await t.tap(find.text('επόμενη: Ιατρική'));
      await waitFor(t, find.textContaining('εδώ τώρα'));
      final sheet2 = find.ancestor(of: find.textContaining('εδώ τώρα'), matching: find.byType(Scrollable)).first;
      await t.scrollUntilVisible(find.text('Δρομολόγιο και όχημα'), 150, scrollable: sheet2);
      expect(find.text('20:25'), findsWidgets); // a known run: no «~»
      expect(find.text('~20:25'), findsNothing);
    });
  });
}
