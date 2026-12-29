import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/plan_rows.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

const _from = (37.970, 23.730);
const _to = (37.991, 23.751);

Map<String, Object> _trip(String line, String mode, int now) => {
  'depart_at': now + 240,
  'arrive_at': now + 900,
  'duration_s': 660,
  'legs': [
    {
      'kind': 'ride',
      'line': line,
      'mode': mode,
      'depart_at': now + 240,
      'arrive_at': now + 900,
      'from': {'lat': _from.$1, 'lon': _from.$2},
      'to': {'lat': _to.$1, 'lon': _to.$2},
    },
  ],
};

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Athens mode filters reach the server and hide its unfiltered results',
    (t) async {
      final wanted = <String?>[];
      final net = athens()
        ..on(r'trips\.json$', (_) => json({'v': 'e2e', 's': [], 'l': {}}))
        ..on(r'/v2/plan\?', (request) {
          wanted.add(request.url.queryParameters['modes']);
          final now = nowS();
          return json({
            'itineraries': [
              _trip('oasa:040', 'trolley', now),
              _trip('stasy:M2', 'metro', now),
            ],
          });
        });
      await startApp(t, net, () async {
        showPlanner(
          from: (label: 'Αφετηρία', pts: [_from]),
          to: (label: 'Προορισμός', pts: [_to]),
        );
        final rows = find.byType(PlanRow);
        await waitFor(t, find.text('040'));
        expect(rows, findsNWidgets(2));
        expect(wanted.last, isNull);

        Finder chip(String name) => find.byKey(ValueKey('plannerMode-$name'));
        await t.tap(chip('bus'));
        await waitFor(t, find.text('M2'));
        expect(find.text('040'), findsNothing);
        expect(wanted.last, 'metro,tram,suburban');

        await t.tap(chip('tram'));
        await t.pump();
        await t.tap(chip('suburban'));
        await waitFor(t, find.text('M2'));
        expect(wanted.last, 'metro');
        final metro = t.widget<FilterChip>(chip('metro'));
        expect(metro.selected, isTrue);
        expect(metro.onSelected, isNull);
      });
    },
  );
}
