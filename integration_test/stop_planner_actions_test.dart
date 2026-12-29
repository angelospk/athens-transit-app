import 'package:athens_transit/core/muni.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/planner_screen.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'map stop and station cards open the planner with the selected end',
    (t) async {
      final net = athens()
        ..on(r'trips\.json$', (_) => json({'v': 'e2e', 's': [], 'l': {}}));
      const bus = StopSel(
        StopRef(name: 'Πλατεία', lat: 37.975, lon: 23.735, lines: ['040']),
      );
      const station = StationSel(
        'Σύνταγμα',
        (37.9756, 23.7356),
        lines: ['M2', 'M3'],
      );
      const muni = MuniStopSel(
        'muni-1',
        MuniStop(name: 'Δημαρχείο', lat: 37.98, lon: 23.73),
      );
      await startApp(t, net, () async {
        for (final (selection, label) in [
          (bus, 'Πλατεία'),
          (station, 'Σύνταγμα'),
          (muni, 'Δημαρχείο'),
        ]) {
          for (final (action, field) in [
            ('Πώς πάω εκεί', 'Προς'),
            ('Ταξίδι από εδώ', 'Από'),
          ]) {
            showOnMap(selection, frame: false);
            final button = find.text(action).hitTestable();
            await waitFor(t, button);
            await t.tap(button);
            await waitFor(t, find.byType(PlannerScreen));
            expect(mapSel.value, isNull);
            final tile = find
                .ancestor(of: find.text(field), matching: find.byType(InkWell))
                .first;
            expect(
              find.descendant(of: tile, matching: find.text(label)),
              findsOneWidget,
            );
            if (selection == station) {
              expect(
                find.descendant(of: tile, matching: find.text('M2 · M3')),
                findsOneWidget,
              );
            }
            navKey.currentState!.pop();
            await waitGone(t, find.byType(PlannerScreen));
          }
        }
      });
    },
  );
}
