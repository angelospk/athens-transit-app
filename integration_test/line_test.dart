// A line opened from the search: its directions, its buses (where they are, how late) and its stops; then
// one of its buses.
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'a line from the search: its directions, its stops and the buses on it',
    (t) async {
      final net = athens();
      await startApp(t, net, () async {
        await openLine(t, '040');
        await t.tap(find.text('Πειραιάς - Σύνταγμα').first);
        // UX v2 2C: one part, the stops with the buses among them; the front bus says how late it runs.
        await waitFor(t, find.text('→ Σύνταγμα'));
        final bus = await busRow(t, '44548');
        expect(
          find.descendant(of: bus, matching: find.text('αργεί 2′')),
          findsOneWidget,
        ); // delay_s 140 in the fixture
        await inLineCard(t, find.textContaining(' · τέρμα'));
        expect(
          find.text('Σε άλλο σκέλος της γραμμής'),
          findsNothing,
        ); // one start: no bus is listed apart
        await busRow(t, '44548');
        expect(find.text('Στάσεις · 37'), findsNothing);

        // The line opens directly from the bus, in the same direction.
        await t.tap(bus);
        await waitFor(t, find.textContaining('εδώ τώρα'));
        expect(find.text('αργεί 2′'), findsOneWidget);
        expect(
          t.getTopLeft(find.text('αργεί 2′')).dy,
          lessThan(t.getTopLeft(find.textContaining('εδώ τώρα')).dy),
        );
        await beat(t);
        await t.tap(
          find.descendant(
            of: find.byType(LineButton),
            matching: find.text('040'),
          ),
        );
        await waitFor(t, find.text('→ Σύνταγμα'));
        expect((mapSel.value as LineSel).variants, {'5512'});
        await beat(t);
        await t.binding.handlePopRoute();
        await waitFor(t, find.textContaining('εδώ τώρα'));
        final sheet = find
            .ancestor(
              of: find.textContaining('εδώ τώρα'),
              matching: find.byType(Scrollable),
            )
            .first;
        await t.scrollUntilVisible(
          find.text('όχημα 44548'),
          150,
          scrollable: sheet,
        );
        expect(find.text('Δρομολόγιο και όχημα'), findsNothing);
        await t.scrollUntilVisible(
          find.text('Είμαι μέσα'),
          150,
          scrollable: sheet,
        );
        expect(find.text('Πότε να φύγω'), findsOneWidget);
      });
    },
  );
}
