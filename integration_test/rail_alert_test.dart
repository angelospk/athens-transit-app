import 'package:athens_transit/background/service.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'harness.dart';
import 'rail_plan.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('arm and cancel the next T6 at Syntagma', (t) async {
    await startApp(t, railPlan(nowS(), delayMinutes: () => 0), () async {
      await beat(t);
      mapSel.value = const StationSel(
        'ΣΥΝΤΑΓΜΑ',
        (37.975, 23.735),
        lines: ['T6'],
      );
      final bell = find.byIcon(Icons.notifications_none).first;
      await waitFor(t, bell);
      await AlertService.init(Deps.of(t.element(bell)).store, onOpen: (_) {});
      await t.tap(bell);
      await waitFor(t, find.byKey(const ValueKey('railLead5')));
      await t.tap(find.byKey(const ValueKey('railLead5')).last);
      final armed = find.byIcon(Icons.notifications_active);
      await waitFor(t, armed);
      await t.tap(armed);
      final cancel = find.byKey(const ValueKey('cancelRailAlert'));
      await waitFor(t, cancel);
      await t.tap(cancel);
      await beat(t);
      expect(armed, findsNothing);
    });
  });
}
