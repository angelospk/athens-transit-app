// Volos uses the same timed plan → route → follow → arrival flow as Athens.
// Both a direct bus and a transfer remain usable when the network drops after following.
import 'package:athens_transit/background/trip_bg.dart';
import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/core/trip_run.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/plan_rows.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'harness.dart';

const _a = (39.366, 22.946), _b = (39.373, 22.955), _c = (39.383, 22.970);
const _names = ['ΔΗΜΑΡΧΕΙΟ', 'ΑΛΛΑΓΗ', 'ΤΕΡΜΑ'];
const _points = [_a, _b, _c];

Map<String, dynamic> _ride(int from, int to, int dep, int arr, String line) => {
  'kind': 'ride',
  'from': {
    'stop': 'vol:${from + 1}',
    'lat': _points[from].$1,
    'lon': _points[from].$2,
  },
  'to': {'stop': 'vol:${to + 1}', 'lat': _points[to].$1, 'lon': _points[to].$2},
  'depart_at': dep,
  'arrive_at': arr,
  'shape': [
    [_points[from].$1, _points[from].$2],
    [_points[to].$1, _points[to].$2],
  ],
  'line': 'vol:$line',
  'mode': 'bus',
  'headsign': _names[to],
  'hops': to - from,
};

Map<String, dynamic> _plan() {
  // The trip ticks in real time. Leave time to finish both routes manually
  // before GPS or the timetable can board a bus.
  final n = nowS() + const Duration(minutes: 15).inSeconds;
  return {
    'service_day': '2026-12-12',
    'after': n,
    'last': false,
    'walk_only': null,
    'sources': [],
    'lines': {
      for (final l in ['1', '2'])
        'vol:$l': {'id': 'vol:$l', 'label': l, 'mode': 'bus'},
    },
    'stops': {
      for (var i = 0; i < _names.length; i++)
        'vol:${i + 1}': {'id': 'vol:${i + 1}', 'name': _names[i]},
    },
    'itineraries': [
      {
        'depart_at': n,
        'arrive_at': n + 600,
        'duration_s': 600,
        'transfers': 0,
        'walk_m': 0,
        'legs': [_ride(0, 2, n, n + 600, '1')],
      },
      {
        'depart_at': n + 60,
        'arrive_at': n + 900,
        'duration_s': 840,
        'transfers': 1,
        'walk_m': 0,
        'legs': [
          _ride(0, 1, n + 60, n + 360, '1'),
          _ride(1, 2, n + 540, n + 900, '2'),
        ],
      },
    ],
  };
}

FakeNet _volos() => FakeNet()
  ..on(r'/metro\.json$', (_) => json({'lines': [], 'stations': []}))
  ..on(
    r'trips-volos\.json$',
    (_) => json({
      'v': 'e2e',
      's': [
        for (var i = 0; i < _names.length; i++)
          [_names[i], _points[i].$1, _points[i].$2],
      ],
      'ids': ['1', '2', '3'],
      'l': {
        '1': {
          'v1': [0, 1, 2],
        },
        '2': {
          'v2': [1, 2],
        },
      },
    }),
  )
  ..on(
    r'/vol/static/v1/lines\.json$',
    (_) => json({
      'lines': [
        {'id': '1', 'name': 'ΔΗΜΑΡΧΕΙΟ - ΤΕΡΜΑ'},
        {'id': '2', 'name': 'ΑΛΛΑΓΗ - ΤΕΡΜΑ'},
      ],
    }),
  )
  ..on(r'/vol/static/v1/lines/[12]\.json$', (r) {
    final l = r.url.pathSegments.last.replaceAll('.json', '');
    return json({
      'id': l,
      'stops': {
        for (var i = 0; i < _names.length; i++)
          '${i + 1}': {
            'name': _names[i],
            'lat': _points[i].$1,
            'lon': _points[i].$2,
          },
      },
      'variants': {
        'v$l': {
          'direction': 0,
          'headsign': 'ΤΕΡΜΑ',
          'stops': l == '1' ? ['1', '2', '3'] : ['2', '3'],
          'shape': [
            for (final p in _points) [p.$1, p.$2],
          ],
        },
      },
    });
  })
  ..on(r'/vol/v1/lines/[12]/schedule', (_) => json({}, 404))
  ..on(
    r'/vol/v1/lines/[12]$',
    (r) => json({
      'line': r.url.pathSegments.last,
      'updated_at': nowS(),
      'next_update_at': nowS() + 30,
      'vehicles': [],
    }),
  )
  ..on(
    r'/vol/v1/vehicles/tiles/\d+/\d+/\d+$',
    (_) => json({
      'updated_at': nowS(),
      'next_update_at': nowS() + 30,
      'vehicles': [],
    }),
  )
  ..on(r'/vol/v2/stops/vol%3A[12]$', (_) => json({'arrivals': []}))
  ..on(r'/vol/v2/plan\?', (_) => json(_plan()));

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Volos direct and transfer plans follow through to arrival offline',
    (t) async {
      final net = _volos();
      await startApp(t, net, () async {
        final ops = RecordingTripOps();
        TripBg.attach(ops, city: () => 'volos');
        addTearDown(TripBg.detach);
        final l = lookupAppLocalizations(greek);
        final card = find.byKey(const ValueKey('tripFocusCard'));
        final sheet = find.byType(BottomSheet);
        final sheetScroll = find.descendant(
          of: sheet,
          matching: find.byType(Scrollable),
        );
        final advance = find.byKey(const ValueKey('tripAdvanceBtn'));
        for (final chosen in [0, 1]) {
          net.offline = (_) => false;
          showPlanner(
            from: (label: 'Δημαρχείο', pts: [_a]),
            to: (label: 'Τέρμα', pts: [_c]),
          );
          await waitFor(t, find.byType(PlanRow));
          expect(find.byType(PlanRow), findsNWidgets(2));
          final row = find.byType(PlanRow).at(chosen);
          await t.ensureVisible(row);
          await t.tap(row);
          await waitFor(t, find.byKey(const ValueKey('routeFollowTripBtn')));
          expect(find.textContaining('Κατέβα:'), findsWidgets);
          expect(
            find.textContaining('Έξοδος:'),
            findsNothing,
            reason: 'buses have no metro exit',
          );
          await t.tap(find.byKey(const ValueKey('routeFollowTripBtn')));
          await waitFor(t, card);
          final trip = activeTrip.value!;
          expect(
            trip.steps.where((s) => s.line != null).map((s) => s.line),
            chosen == 0 ? ['1'] : ['1', '2'],
          );
          await TripBg.pending;
          expect(ops.lines, contains('1'));
          net.offline = (_) => true;
          expect((trip.run.leg, trip.run.phase), (0, TripPhase.wait));
          if (chosen == 1) {
            // Foreground ticks reload the saved run, even while the rider stays put.
            final initial = trip.run.toJson();
            final next = find
                .byKey(const ValueKey('tripNextStep'))
                .hitTestable();
            final back = find
                .byKey(const ValueKey('tripPreviewBack'))
                .hitTestable();
            await waitFor(t, next);
            await t.tap(next);
            await waitFor(t, back);
            expect(find.text(l.tripStepOf(2, 2)), findsOneWidget);
            expect(
              trip.run.toJson(),
              initial,
              reason: 'preview leaves the active run unchanged',
            );
            final saved = await readSavedTrip();
            expect(saved?.id, trip.id);
            expect(
              saved?.run.toJson(),
              initial,
              reason: 'preview leaves the saved run unchanged',
            );
            await t.tap(back);
            await waitGone(t, find.byKey(const ValueKey('tripPreviewBack')));
            expect(find.text(l.tripStepOf(1, 2)), findsOneWidget);
          }
          // Manual confirmation is available when GPS or live vehicles are unavailable.
          final stages = [
            (0, TripPhase.ride),
            if (chosen == 1) ...[(1, TripPhase.wait), (1, TripPhase.ride)],
            (chosen, TripPhase.arrived),
          ];
          for (final stage in stages) {
            await openTripAllSteps(t);
            await t.pumpAndSettle();
            await t.scrollUntilVisible(advance, 120, scrollable: sheetScroll);
            final visibleAdvance = advance.hitTestable();
            await waitFor(t, visibleAdvance);
            await t.tap(visibleAdvance);
            await waitGone(t, sheet);
            await waitFor(t, switch (stage.$2) {
              TripPhase.ride => find.byKey(const ValueKey('tripProgressBtn')),
              TripPhase.wait => find.byKey(const ValueKey('tripBoardBtn')),
              TripPhase.arrived => find.text(l.tripArrived),
              TripPhase.walk => throw StateError(
                'The Volos fixture contains only bus legs',
              ),
            });
            expect((trip.run.leg, trip.run.phase), stage);
          }
          expect(trip.arrived, isTrue);
          debugPrint(
            'TRACE Volos option=$chosen arrived=${trip.arrived} lines=${trip.steps.map((s) => s.line).toList()}',
          );
          await t.tap(find.byKey(const ValueKey('tripStopBtn')));
          await waitGone(t, card);
        }
        await TripBg.pending;
        expect(net.missing, isEmpty);
      }, city: City.volos);
    },
  );
}
