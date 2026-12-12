// The Προαστιακός and the tram in the planner, leaving now. Λαρίσης → Αεροδρόμιο: the row shows the planned
// train live from railway.gov.gr (a plate, «+3′» late); the tram T6 from Σύνταγμα shows «~7′ εκτ.» from the STASY
// timetable, never a live plate. The train's steps: «Το τρένο σε … · +3′ καθυστέρηση», when to leave, and that
// it is live from railway.gov.gr.
import 'package:athens_transit/ui/map_sel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'harness.dart';
import 'rail_plan.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the planner: the train live with its delay, the tram estimated, then the train steps', (t) async {
    final n = nowS() ~/ 60 * 60 + 60;
    await startApp(t, railPlan(n), () async {
      await openRailPlan(t);
      // The train's steps: the planned train live from the board, when to leave for it.
      await t.tap(find.text('από Αθήνα'));
      await waitFor(t, find.textContaining('Το τρένο σε '));
      expect(find.textContaining('+3′ καθυστέρηση'), findsOneWidget);
      expect(find.textContaining('φύγε σε'), findsOneWidget);
      expect(find.text('live από railway.gov.gr'), findsOneWidget);
      await idle(t, const Duration(seconds: 2));

      // A tap on the train step opens its station's live board on the map.
      await t.tap(find.textContaining('Αθήνα → Αεροδρόμιο'));
      await waitFor(t, find.text('Σταθμός Προαστιακού'));
      expect((mapSel.value as StationSel?)?.railId, athensRailId);
      await waitFor(t, find.textContaining('+3′ καθυστέρηση')); // the board's row of train 1520
      await idle(t, const Duration(seconds: 1));
    });
  });
}
