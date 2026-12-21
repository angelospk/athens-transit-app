// #58 and #64: starring a bus's line changes the order at every stop it serves.
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/vehicle_screen.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

const _first = StopRef(
  name: 'ΠΑΝΤΕΙΟΣ',
  lat: 37.95895,
  lon: 23.71989,
  lines: ['040', '054'],
  stopId: '60810',
);
const _second = StopRef(
  name: 'ΓΕΦΥΡΑ',
  lat: 37.96042,
  lon: 23.72169,
  lines: ['040', '054'],
  stopId: '60811',
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a bus card star puts its later arrival ahead at two stops', (
    t,
  ) async {
    final net = athens()
      ..on(r'/v1/stops/(60810|60811)$', (_) {
        final now = nowS();
        return json({
          'updated_at': now,
          'arrivals': [
            for (final (line, id, variant, headsign, eta) in [
              ('054', 'earlier', 'out', 'ΠΕΡΙΣΣΟΣ - ΑΚΑΔΗΜΙΑ', 20),
              ('040', '44548', '5512', 'ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ', 240),
            ])
              {
                'line': line,
                'vehicle': id,
                'variant': variant,
                'headsign': headsign,
                'at': now + eta,
                'eta_s': eta,
                'position_at': now,
                'source': 'live',
              },
          ],
        });
      })
      ..on(r'/schedule$', (_) => json({'directions': []}));

    await startApp(t, net, () async {
      final rows = find.descendant(
        of: find.byType(StopPanel),
        matching: find.byType(ArrivalRow),
      );
      Finder row(String line) => find.descendant(
        of: find.byType(StopPanel),
        matching: find.byWidgetPredicate(
          (w) => w is ArrivalRow && w.first.line == line,
        ),
      );

      Future<void> checkOrder(
        String first,
        String second, {
        required bool starred,
      }) async {
        await waitFor(t, row('054'));
        await waitFor(t, row('040'));
        expect(t.widgetList<ArrivalRow>(rows).map((w) => w.first.line), [
          first,
          second,
        ]);
        expect(
          t.widget<ArrivalRow>(row('054')).first.etaS,
          lessThan(t.widget<ArrivalRow>(row('040')).first.etaS),
        );
        expect(
          find.text('Οι γραμμές σου'),
          starred ? findsOneWidget : findsNothing,
        );
      }

      mapSel.value = const StopSel(_first);
      await checkOrder('054', '040', starred: false);
      await t.ensureVisible(row('040'));
      await waitFor(t, row('040').hitTestable());
      await t.tap(row('040'));
      final star = find
          .descendant(
            of: find.byType(VehiclePanel),
            matching: find.byTooltip('Στις γραμμές μου'),
          )
          .hitTestable();
      await waitFor(t, star);
      await t.tap(star);
      await waitFor(t, find.byTooltip('Βγάλε από τις γραμμές μου'));

      await t.binding.handlePopRoute();
      await checkOrder('040', '054', starred: true);
      expect(
        t.widget<StopPanel>(find.byType(StopPanel)).stop.stopId,
        _first.stopId,
      );

      mapSel.value = const StopSel(_second);
      await checkOrder('040', '054', starred: true);
      expect(
        t.widget<StopPanel>(find.byType(StopPanel)).stop.stopId,
        _second.stopId,
      );
    });
  });
}
