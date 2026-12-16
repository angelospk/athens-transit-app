// #62/#64: exercise city filtering and stats without sending a notification.
import 'package:athens_transit/core/athens_time.dart';

import 'package:athens_transit/core/rules.dart';
import 'package:athens_transit/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'same line in two cities keeps separate alerts and Thessaloniki stats',
    (t) async {
      final now = athensWall(DateTime.now().toUtc());
      final dates = [
        for (final n in [2, 1])
          DateTime.utc(
            now.year,
            now.month,
            now.day - n,
          ).toIso8601String().substring(0, 10),
      ];
      // Trends ignore partial days, including the outage in stats_day.json.
      Map<String, dynamic> day(String date) {
        final wall = DateTime.parse('${date}T00:00:00Z');
        return {
          'version': 1,
          'tz': 'Europe/Athens',
          'date': date,
          'first_fix': athensInstant(wall).millisecondsSinceEpoch ~/ 1000,
          'last_fix':
              athensInstant(wall.add(const Duration(hours: 23, minutes: 59)))
                  .millisecondsSinceEpoch ~/
              1000,
          'vehicles': 317,
          'lines': 1,
          'fixes': 2400,
          'by_line': [],
          'hours': [
            for (var h = 0; h < 24; h++)
              {
                'h': h,
                'fixes': 100,
                'vehicles': 30,
                'lines': 1,
                'dist_m': 4000,
                'time_s': 900,
              },
          ],
        };
      }

      final net = athens()
        ..on(r'/thessaloniki/latest\.json$', (_) => json(day(dates.last)))
        ..on(r'/thessaloniki/index\.json$', (_) => json({'days': dates}))
        ..on(
          r'/thessaloniki/days/',
          (r) => json(day(r.url.pathSegments.last.split('.').first)),
        );
      await startApp(t, net, () async {
        final store = t.widget<CityRoot>(find.byType(CityRoot)).store;
        final rule = Rule(
          id: 'ath',
          line: '10',
          variant: 'v',
          stopIndex: 1,
          stopId: 's',
          stopName: 'Σύνταγμα',
          mode: AlertMode.minutes,
          n: 5,
          days: 0,
          startMin: 0,
          endMin: 0,
          untilS: nowS() + 1800,
        );
        store.putRule(rule);
        store.putRule(
          rule.copyWith(id: 'skg', city: 'thessaloniki', stopName: 'Καμάρα'),
        );
        Future<void> menu(String name) async {
          await waitFor(t, find.byTooltip('Μενού'));
          await t.tap(find.byTooltip('Μενού'));
          await idle(t, const Duration(seconds: 1));
          await waitFor(t, find.text(name));
          await t.tap(find.text(name).first);
          await idle(t, const Duration(seconds: 1));
        }

        Future<void> city(String name) async {
          await menu('Πόλη');
          await t.tap(find.text(name).last);
          await idle(t, const Duration(seconds: 3));
        }

        Future<void> alerts(String here, String away) async {
          await menu('Ειδοποιήσεις');
          await waitFor(t, find.textContaining(here));
          expect(find.textContaining(away), findsNothing);
          await t.binding.handlePopRoute();
          await idle(t, const Duration(seconds: 1));
        }

        await city('Θεσσαλονίκη');
        await alerts('Καμάρα', 'Σύνταγμα');
        await menu('Στατιστικά');
        await waitFor(t, find.text('317'));
        await t.tap(find.text('Τάσεις'));
        await waitFor(t, find.text('Οι τελευταίες 2 πλήρεις μέρες'));
        await t.binding.handlePopRoute();
        await idle(t, const Duration(seconds: 1));
        await city('Αθήνα');
        await alerts('Σύνταγμα', 'Καμάρα');
        expect(store.rules, hasLength(2));
      });
    },
  );
}
