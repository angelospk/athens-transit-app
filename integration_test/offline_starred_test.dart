// #59: a star alone must save a line, even before its card has ever opened.
import 'package:athens_transit/core/athens_time.dart';
import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'a never-opened starred line has its direction and timetable offline',
    (t) async {
      final savedDates = <String>{};
      final net = athens()
        ..on(r'trips\.json$', (_) => json({'v': 'offline', 's': [], 'l': {}}))
        ..on(r'/lines/040/schedule\?date=', (r) {
          final date = r.url.queryParameters['date']!;
          savedDates.add(date);
          return json({
            'date': date,
            'directions': [
              {
                'headsign': 'ΣΥΝΤΑΓΜΑ',
                'departures': [
                  {'t': '19:43'},
                  {'t': '24:10', 'seen': true},
                  {'t': '24:20', 'seen': false},
                ],
              },
            ],
          });
        });
      await startApp(t, net, () async {
        await waitFor(t, find.byType(HomeBar));
        final d = Deps.of(t.element(find.byType(MapScreen)));
        d.store.toggleMyLine('040');
        final end = DateTime.now().add(const Duration(seconds: 15));
        while ((await d.api.savedKeys('sched_040_')).length < 8) {
          if (DateTime.now().isAfter(end)) {
            throw TestFailure('No eight-day pack: ${net.missing}');
          }
          await t.pump(const Duration(milliseconds: 200));
        }
        final today = athensWall(DateTime.now().toUtc());
        expect(savedDates, {
          for (var offset = 0; offset < 8; offset++)
            DateTime.utc(
              today.year,
              today.month,
              today.day + offset,
            ).toIso8601String().substring(0, 10),
        });
        net.offline = (_) => true;
        mapSel.value = const LineSel('040', variants: {'5512'});
        await waitFor(t, find.text('→ Σύνταγμα'));
        await inLineCard(t, find.text('Κλεισόβης'));
        await t.tap(find.text('Δρομολόγια').first);
        await waitFor(t, find.text('19:43'));
        expect(find.textContaining('έγιναν 1 από 1 ως τώρα'), findsOneWidget);
        expect(net.asked.any((u) => u.endsWith('/lines/040/schedule')), isTrue);
      });
    },
  );
}
