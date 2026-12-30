// «Κάτι δεν ισχύει;» (#120): from a municipal stop on the map, the report form filled with what the card shows,
// sent to the feedback endpoint.
import 'dart:convert';

import 'package:athens_transit/core/muni.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a municipal stop: report a wrong timetable', (t) async {
    const municipality = 'Δήμος Χαλανδρίου';
    Map<String, dynamic>? sent;
    final net = athens()
      ..on(
        r'/v2/municipal$',
        (_) => json({
          'routes': [
            {
              'id': 'osm:r10',
              'ref': 'Β1',
              'name': 'Β1',
              'municipality': municipality,
              'timetable_url': null,
              'shape': [
                [
                  [37.975, 23.735],
                  [37.98, 23.74],
                ],
              ],
              'stops': ['n3'],
            },
          ],
          'stops': {
            'n3': {'name': 'Πλατεία', 'lat': 37.975, 'lon': 23.735},
          },
        }),
      )
      ..on(
        r'municipal-times\.json$',
        (_) => json({
          'v': 1,
          'tables': [
            {
              'municipality': municipality,
              'checked': '2026-11-05',
              'source': 'https://www.chalandri.gr/x',
              'lines': [
                {
                  'routes': ['osm:r10'],
                  'ref': 'Β1',
                  'name': 'Πολύδροσο – Κοιμητήριο',
                  'services': [
                    {
                      'days': [1, 2, 3, 4, 5, 6, 7],
                      'at': 'Πολύδροσο',
                      'times': ['23:58', '23:59'],
                    },
                  ],
                },
              ],
            },
          ],
        }),
      )
      ..on(r'script\.google\.com/macros/', (r) {
        sent = jsonDecode((r as http.Request).body) as Map<String, dynamic>;
        return json({'ok': true});
      });

    await startApp(t, net, () async {
      await waitFor(t, find.byTooltip('Μενού'));
      showOnMap(
        const MuniStopSel(
          'n3',
          MuniStop(name: 'Πλατεία', lat: 37.975, lon: 23.735),
        ),
        frame: false,
      );
      final link = find.text('Κάτι δεν ισχύει;');
      await waitFor(t, link);
      await t.ensureVisible(link);
      await beat(t);
      await t.tap(link);
      await waitFor(t, find.text('Δεν πέρασε'));
      await t.tap(find.text('Δεν πέρασε'));
      await idle(t, const Duration(milliseconds: 600));
      final send = find.byKey(const ValueKey('muniReportSend'));
      await t.ensureVisible(send);
      await beat(t);
      await t.tap(send);
      await waitFor(t, find.textContaining('Ευχαριστούμε.'));
      await beat(t);

      expect(sent, isNotNull);
      expect(
        sent!['text'],
        startsWith('[Δημοτικά] $municipality · γραμμή Β1\nΣτάση: Πλατεία\n'),
      );
      expect(sent!['text'], contains('Πρόβλημα: Δεν πέρασε'));
      expect(sent!['page'], 'app/athens/muni');
    });
  });
}
