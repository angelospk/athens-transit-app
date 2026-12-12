// The service has selected one live alert. Its shortcut returns to the stop and can end that alert.
import 'package:athens_transit/background/service.dart';
import 'package:athens_transit/core/rules.dart';
import 'package:athens_transit/main.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('the active alert opens its own stop and can be stopped on the map', (t) async {
    final net = athens()..on(r'trips\.json$', (_) => json({'v': 'e2e', 's': [], 'l': {}}));
    await startApp(t, net, () async {
      final store = t.widget<CityRoot>(find.byType(CityRoot)).store;
      final alert = Rule(
        id: 'delta', line: '040', variant: '5512', stopIndex: 14, stopId: '380107', stopName: 'ΔΕΛΤΑ',
        mode: AlertMode.minutes, n: 5, days: 0, startMin: 0, endMin: 0, untilS: nowS() + 1800,
      );
      store.putRule(alert);
      final shortcut = find.byKey(const ValueKey('liveAlert'));
      expect(shortcut, findsNothing);
      AlertService.live.value = (id: alert.id, kind: LiveKind.alert);
      await idle(t, const Duration(seconds: 2));
      expect(shortcut.hitTestable(), findsOneWidget);
      await t.tap(shortcut);
      await waitFor(t, find.text('Δες στον χάρτη'));
      expect(find.text('Δέλτα'), findsOneWidget);
      await t.tap(find.text('Δες στον χάρτη'));
      await waitGone(t, find.text('Δες στον χάρτη'));
      await waitFor(t, find.text('Δέλτα'));
      expect((mapSel.value as StopSel).stop.name, alert.stopName);
      await t.binding.handlePopRoute();
      await waitFor(t, shortcut.hitTestable());
      await t.tap(shortcut);
      await waitFor(t, find.text('Σταμάτα'));
      await t.tap(find.text('Σταμάτα'));
      await waitGone(t, shortcut);
      expect(await AlertService.stoppedNow(), {alert.id});
    });
  });
}
