// The Προαστιακός and the tram in the planner, leaving now. Λαρίσης → Αεροδρόμιο: the row shows the planned
// train live from railway.gov.gr (a plate, «+3′» late); the tram T6 from Σύνταγμα shows «~7′ εκτ.» from the STASY
// timetable, never a live plate. The train's steps: «Το τρένο σε … · +3′ καθυστέρηση», when to leave, and that
// it is live from railway.gov.gr.
import 'package:athens_transit/ui/map_sel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'harness.dart';
import 'rail_plan.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'the planner: the train live with its delay, the tram estimated, then the train steps',
    (t) async {
      final n = nowS() ~/ 60 * 60 + 60;
      var delay = 3;
      await startApp(t, railPlan(n, delayMinutes: () => delay), () async {
        await openRailPlan(t);
        // The board changes while the row is open. The walk takes five minutes, the train leaves in four.
        delay = -6;
        await t.tap(find.text('από Αθήνα'));
        await waitFor(
          t,
          find.text('Το τρένο φεύγει πριν φτάσεις στην αποβάθρα'),
        );
        expect(
          t
              .widget<FilledButton>(
                find.byKey(const ValueKey('routeFollowTripBtn')),
              )
              .onPressed,
          isNull,
        );
        delay = 3;
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();

        // The train's steps: the planned train live from the board, when to leave for it.
        await t.tap(find.text('από Αθήνα'));
        await waitFor(t, find.textContaining('Το τρένο σε '));
        expect(find.textContaining('+3′ καθυστέρηση'), findsOneWidget);
        expect(find.textContaining('φύγε σε'), findsOneWidget);
        expect(find.text('live από railway.gov.gr'), findsOneWidget);
        await idle(t, const Duration(seconds: 2));

        // The train step's map action opens its station's live board.
        final step = find
            .ancestor(
              of: find.textContaining('Αθήνα → Αεροδρόμιο'),
              matching: find.byType(InkWell),
            )
            .first;
        final card = find
            .descendant(of: step, matching: find.byTooltip('Άνοιξε στον χάρτη'))
            .hitTestable();
        await waitFor(t, card);
        await t.tap(card);
        await waitFor(t, find.text('Σταθμός Προαστιακού'));
        expect((mapSel.value as StationSel?)?.railId, athensRailId);
        await waitFor(
          t,
          find.textContaining('+3′ καθυστέρηση'),
        ); // the board's row of train 1520
        await idle(t, const Duration(seconds: 1));
      });
    },
  );
}
