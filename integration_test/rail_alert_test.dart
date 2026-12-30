import 'package:athens_transit/background/service.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:athens_transit/l10n/l10n.dart';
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
      final row = find.ancestor(
        of: find.text('10:07'),
        matching: find.byType(Row),
      );
      Finder bellWith(IconData icon) =>
          find.descendant(of: row, matching: find.byIcon(icon));
      await waitFor(t, row);
      final bell = bellWith(Icons.notifications_none);
      await waitFor(t, bell);
      await AlertService.init(Deps.of(t.element(bell)).store, onOpen: (_) {});
      // Stub only the system notification question. Schedule and cancel on Android.
      final messenger = t.binding.defaultBinaryMessenger;
      const permissions = MethodChannel('flutter_foreground_task/methods');
      messenger.setMockMethodCallHandler(permissions, (call) async {
        if (call.method == 'checkNotificationPermission' ||
            call.method == 'requestNotificationPermission')
          return 0;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(permissions, null));
      final later = find.text(t.element(bell).l10n.serviceExactAlarmLater);
      final exact = await AlertService.exactAllowed();
      await t.tap(bell);
      await waitFor(t, find.byKey(const ValueKey('railLead5')));
      await t.tap(find.byKey(const ValueKey('railLead5')).last);
      if (!exact) {
        await waitFor(t, later);
        await t.tap(later);
      }
      final armed = bellWith(Icons.notifications_active);
      await waitFor(t, armed);
      await t.tap(armed);
      final cancel = find.byKey(const ValueKey('cancelRailAlert'));
      await waitFor(t, cancel);
      await t.tap(cancel);
      await waitFor(t, bell);
      expect(armed, findsNothing);
    });
  });
}
