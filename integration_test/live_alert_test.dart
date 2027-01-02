// The service has selected one live alert. Its shortcut returns to the stop and can end that alert.
import 'package:athens_transit/background/service.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/rules.dart';
import 'package:athens_transit/core/tglink.dart';
import 'package:athens_transit/main.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'the active alert opens its own stop and can be stopped on the map',
    (t) async {
      final trips = {
        'v': '2026-11-18-closed-400507',
        's': [
          for (var i = 0; i < 15; i++) ['Stop $i', 38.0, 23.7],
        ],
        'l': {
          '040': {'5512': List.generate(15, (i) => i)},
        },
      };
      final net = athens()..on(r'trips\.json$', (_) => json(trips));
      await startApp(t, net, () async {
        final store = t.widget<CityRoot>(find.byType(CityRoot)).store;
        final alert = Rule(
          id: 'delta',
          line: '040',
          variant: '5512',
          stopIndex: 14,
          stopId: '380107',
          stopName: 'ΔΕΛΤΑ',
          mode: AlertMode.minutes,
          n: 5,
          days: 0,
          startMin: 0,
          endMin: 0,
          untilS: nowS() + 1800,
        );
        store.putRule(alert);
        // Android watches locally. Check the same saved rule can go to the iOS push server.
        final index = TripIndex.fromJson(trips);
        final payload = encodeRule(index, store.rules.single)!;
        expect(decodeAlert(index, payload).lines.single.variants.single, (
          id: '5512',
          i: 14,
        ));
        final shortcut = find.byKey(const ValueKey('liveAlert'));
        expect(shortcut, findsNothing);
        AlertService.live.value = (id: alert.id, kind: LiveKind.alert);
        await idle(t, const Duration(seconds: 2));
        expect(shortcut.hitTestable(), findsOneWidget);
        await t.tap(shortcut);
        final viewOnMap = find.text('Δες στον χάρτη').hitTestable();
        await waitFor(t, viewOnMap);
        expect(find.text('Δέλτα'), findsOneWidget);
        await t.tap(viewOnMap);
        await waitGone(t, find.text('Δες στον χάρτη'));
        await waitFor(t, find.text('Δέλτα'));
        expect((mapSel.value as StopSel).stop.name, alert.stopName);
        await t.binding.handlePopRoute();
        await waitFor(t, shortcut.hitTestable());
        await t.tap(shortcut);
        final stop = find.text('Σταμάτα').hitTestable();
        await waitFor(t, stop);
        await t.tap(stop);
        await waitGone(t, shortcut);
        expect(await AlertService.stoppedNow(), {alert.id});
      });
    },
  );
}
