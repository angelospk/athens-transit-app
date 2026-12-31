// UX v2 2E and 2D: a citybus line of several routes to one end. Heraklion 31 (three starts) draws its routes
// joining at the bus station; a start is a button and the stops below are its route's, with its buses.
// Heraklion 12 (four routes) the same; 50 (thirteen school runs) is a list «Διάλεξε διαδρομή».
import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/core/nearby.dart' show fold;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

// A text by its letters, whatever its accents (the app puts them back on the operator's capitals).
Finder named(String s) =>
    find.byWidgetPredicate((w) => w is Text && fold(w.data ?? '') == fold(s));

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('routes that join, then a list of many', (t) async {
    final net = heraklion();
    await startApp(t, net, city: City.heraklion, () async {
      await openLine(t, '31');
      await t.tap(named('Ι.Κ.Α.').first);
      await waitFor(t, find.text('3 αφετηρίες · πάτα μία για τη διαδρομή της'));
      expect(named('Λιμανι'), findsOneWidget);
      await idle(t, const Duration(seconds: 2));

      // The port: its route alone, its two buses among its stops.
      await t.tap(named('Λιμανι'));
      await idle(t, const Duration(seconds: 1));
      await inLineCard(t, named('Από Λιμανι'));
      expect(find.text('21 στάσεις'), findsOneWidget);
      await busRow(t, 'h1');
      await busRow(t, 'h2');
      expect(
        find.byKey(const ValueKey('bus-h3')),
        findsNothing,
      ); // the airport's bus is on another route
      await idle(t, const Duration(seconds: 2));

      await t.binding.handlePopRoute();
      await idle(t, const Duration(milliseconds: 600));
      expect(
        mapSel.value,
        isNull,
      ); // Another Back from home would exit Android.
      await openLine(t, '12');
      await t.tap(named('ΕΛ.ΜΕ.ΠΑ. (ΕΛΛΗΝΙΚΟ ΜΕΣΟΓΕΙΑΚΟ ΠΑΝΕΠΙΣΤΗΜΙΟ)').first);
      await waitFor(t, find.text('4 αφετηρίες · πάτα μία για τη διαδρομή της'));
      await t.tap(find.byKey(const ValueKey('sheetGrip')));
      await idle(t, const Duration(milliseconds: 600));
      final start = named('Καλλιθεα – Κατσαμπα');
      await Scrollable.ensureVisible(t.element(start), alignment: .6);
      await waitFor(t, start.hitTestable());
      await t.tap(start);
      await idle(t, const Duration(seconds: 1));
      // Selecting the route returns the sheet to half height. Reveal its heading.
      await t.tap(find.byKey(const ValueKey('sheetGrip')));
      await idle(t, const Duration(milliseconds: 600));
      await inLineCard(t, named('Από Καλλιθεα – Κατσαμπα'));
      await idle(t, const Duration(seconds: 2));

      await t.binding.handlePopRoute();
      await idle(t, const Duration(milliseconds: 600));
      expect(
        mapSel.value,
        isNull,
      ); // Another Back from home would exit Android.
      await openLine(t, '50');
      await t.tap(named('ΣΧΟΛΙΚΟ').first);
      await inLineCard(t, find.text('Διάλεξε διαδρομή (13)'));
      await idle(t, const Duration(seconds: 2));
      await t.tap(await inLineCard(t, named('Φιλελληνων').first));
      await idle(t, const Duration(seconds: 1));
      await inLineCard(t, find.textContaining(' · αφετηρία'));
      await idle(t, const Duration(seconds: 2));
    });
  });
}
