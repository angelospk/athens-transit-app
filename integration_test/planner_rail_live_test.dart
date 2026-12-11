// The Προαστιακός and the tram in the planner, leaving now. Λαρίσης → Αεροδρόμιο: the row shows the planned
// train live from railway.gov.gr (a plate, «+3′» late); the tram T6 from Σύνταγμα shows «~7′ εκτ.» from the STASY
// timetable, never a live plate. The train's steps: «Το τρένο σε … · +3′ καθυστέρηση», when to leave, and that
// it is live from railway.gov.gr.
import 'package:athens_transit/ui/map_sel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

// railway.gov.gr's id of Αθήνα (Λαρίσης) and of the airport, as in assets/suburban.json.
const _athens = '6928c3c150ab5bc72b39d076', _airport = '6928c3c150ab5bc72b39ced8';
const _start = (37.9900, 23.7200), _athensAt = (37.992907, 23.720079), _airportAt = (37.936816, 23.944847), _end = (37.9370, 23.9440);
const _syn = (37.9750, 23.7355), _pik = (37.9330, 23.6950);

Map<String, dynamic> _leg(String kind, String? a, String? b, (double, double) p, (double, double) q, int dep, int arr,
        {String? line, String? mode, String? head, String? run, int? hops, int? dist}) =>
    {
      'kind': kind,
      'from': {'stop': a, 'lat': p.$1, 'lon': p.$2},
      'to': {'stop': b, 'lat': q.$1, 'lon': q.$2},
      'depart_at': dep,
      'arrive_at': arr,
      'shape': [
        [p.$1, p.$2],
        [q.$1, q.$2],
      ],
      'line': ?line,
      'mode': ?mode,
      'headsign': ?head,
      'run': ?run,
      'hops': ?hops,
      'distance_m': ?dist,
    };

String _iso(int s) => DateTime.fromMillisecondsSinceEpoch(s * 1000, isUtc: true).toIso8601String();

// Two trips around now: train 1520 to the airport in 10′, and the tram T6 from Σύνταγμα in 7′.
Map<String, dynamic> _plan(int n) => {
      'service_day': '2026-12-11',
      'after': n,
      'last': false,
      'walk_only': null,
      'sources': [],
      'lines': {
        'proastiakos:PIRAIR': {'id': 'proastiakos:PIRAIR', 'mode': 'suburban', 'color': '#7E57C2', 'text_color': '#FFFFFF'},
        'stasy:T6': {'id': 'stasy:T6', 'label': 'T6', 'mode': 'tram', 'color': '#00A651', 'text_color': '#FFFFFF'},
      },
      'stops': {
        'proastiakos:$_athens': {'id': 'proastiakos:$_athens', 'name': 'Αθήνα'},
        'proastiakos:$_airport': {'id': 'proastiakos:$_airport', 'name': 'Αεροδρόμιο'},
        'stasy:syn': {'id': 'stasy:syn', 'name': 'ΣΥΝΤΑΓΜΑ'},
        'stasy:pik': {'id': 'stasy:pik', 'name': 'ΠΙΚΡΟΔΑΦΝΗ'},
      },
      'itineraries': [
        {
          'depart_at': n,
          'arrive_at': n + 3600,
          'duration_s': 3600,
          'transfers': 0,
          'walk_m': 400,
          'legs': [
            _leg('walk', null, 'proastiakos:$_athens', _start, _athensAt, n, n + 300, dist: 300),
            _leg('ride', 'proastiakos:$_athens', 'proastiakos:$_airport', _athensAt, _airportAt, n + 600, n + 3400,
                line: 'proastiakos:PIRAIR', mode: 'suburban', head: 'Αεροδρόμιο', run: 'proastiakos:run:1520:2026-12-11', hops: 12),
            _leg('walk', 'proastiakos:$_airport', null, _airportAt, _end, n + 3400, n + 3600, dist: 100),
          ],
        },
        {
          'depart_at': n + 120,
          'arrive_at': n + 1800,
          'duration_s': 1680,
          'transfers': 0,
          'walk_m': 300,
          'legs': [
            _leg('walk', null, 'stasy:syn', _start, _syn, n + 120, n + 400, dist: 300),
            _leg('ride', 'stasy:syn', 'stasy:pik', _syn, _pik, n + 420, n + 1800, line: 'stasy:T6', mode: 'tram', head: 'ΠΙΚΡΟΔΑΦΝΗ', hops: 14),
          ],
        },
      ],
    };

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the planner: the train live with its delay, the tram estimated, then the train steps', (t) async {
    final n = nowS() ~/ 60 * 60 + 60;
    final net = athens()
      ..on(r'trips\.json$', (_) => json({'v': 'e2e', 's': [], 'l': {}}))
      ..on(r'metro\.json$', (_) => json({'stations': []}))
      ..on(r'/v2/plan\?', (_) => json(_plan(n)))
      // Train 1520, 3′ late, and the next one; the board gives the next stop.
      ..on('railway\\.gov\\.gr/api/public/stations/$_athens/departures', (_) => json({
            'departures': [
              {'trainNumber': '1520', 'to': 'Αγ. Ανάργυροι', 'scheduledTime': _iso(n + 600), 'actualTime': _iso(n + 780), 'status': 'delayed', 'delay': 3},
              {'trainNumber': '1522', 'to': 'Αγ. Ανάργυροι', 'scheduledTime': _iso(n + 2400), 'actualTime': _iso(n + 2400), 'status': 'scheduled', 'delay': 0},
            ],
          }))
      // The STASY timetable at Σύνταγμα: T6 both ways, built around now.
      ..on(r'/v1/rail/stasy/departures\?', (_) => json({
            'stop': 'ΣΥΝΤΑΓΜΑ',
            'indicative': false,
            'departures': [
              {'line': 'T6', 'headsign': 'ΠΙΚΡΟΔΑΦΝΗ', 't': '10:07', 'in_s': n + 420 - nowS()},
              {'line': 'T6', 'headsign': 'ΣΥΝΤΑΓΜΑ', 't': '10:02', 'in_s': 100},
            ],
          }));
    await startApp(t, net, () async {
      await beat(t);
      showPlanner(from: (label: 'Πλατεία Καραϊσκάκη', pts: [_start]), to: (label: 'Αεροδρόμιο', pts: [_end]));

      // Both rows: the train live (a plate, «+3′»), the tram an estimate of the timetable.
      await waitFor(t, find.text('Επόμενες διαδρομές'));
      await waitFor(t, find.byKey(const ValueKey('planTrainLive')));
      expect(find.text('+3′'), findsOneWidget);
      await waitFor(t, find.byKey(const ValueKey('planStasyEstimate')));
      expect(find.text('εκτ.'), findsOneWidget);
      expect(find.text('από Αθήνα'), findsOneWidget);
      await idle(t, const Duration(seconds: 2));

      // The train's steps: the planned train live from the board, when to leave for it.
      await t.tap(find.text('από Αθήνα'));
      await waitFor(t, find.textContaining('Το τρένο σε '));
      expect(find.textContaining('+3′ καθυστέρηση'), findsOneWidget);
      expect(find.textContaining('φύγε σε'), findsOneWidget);
      expect(find.text('live από railway.gov.gr'), findsOneWidget);
      await idle(t, const Duration(seconds: 2));

      // A tap on the train step opens its station's live board on the map.
      await t.tap(find.textContaining('Αθήνα → Αεροδρόμιο'));
      await waitFor(t, find.text('Σταθμός Προαστιακού'));
      expect((mapSel.value as StationSel?)?.railId, _athens);
      await waitFor(t, find.textContaining('+3′ καθυστέρηση')); // the board's row of train 1520
      await idle(t, const Duration(seconds: 1));
    });
  });
}
