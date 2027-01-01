// UX v2 7A/7C: the planner's timed trips. As rows: when each leaves and arrives, its chain with the walk at
// each end, from where its first ride leaves, and whether its change is comfortable or tight. A quiet button
// beside «Επόμενες διαδρομές» puts the same trips on one time axis; a tap picks a bar, «Βήματα» opens it,
// where the station's own minutes are steps: down to the platform, the change inside, the way out.
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/plan_rows.dart';
import 'package:athens_transit/ui/route_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

const _kifStart = (38.0766, 23.8102),
    _kif = (38.0737, 23.8083),
    _omo = (37.9842, 23.7281),
    _syn = (37.9755, 23.7356),
    _synEnd = (37.97536, 23.735358),
    _pan = (37.9930, 23.7620);

Map<String, dynamic> _leg(
  String kind,
  String? a,
  String? b,
  (double, double) p,
  (double, double) q,
  int dep,
  int arr, {
  String? line,
  String? mode,
  String? head,
  int? hops,
  int? dist,
}) => {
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
  'hops': ?hops,
  'distance_m': ?dist,
};

// Two trips around now: M1 then M2 with 3′ to spare at Ομόνοια; the 550 then M2 with 90 s: tight.
// Ten minutes ahead keeps the comfortable trip's departure clear of the tight threshold while the test runs.
Map<String, dynamic> _plan() {
  final n = (nowS() ~/ 60 + 10) * 60;
  return {
    'service_day': '2026-12-10',
    'after': n,
    'last': false,
    'walk_only': null,
    'sources': [],
    'lines': {
      'stasy:M1': {
        'id': 'stasy:M1',
        'label': 'M1',
        'mode': 'metro',
        'color': '#00A651',
        'text_color': '#FFFFFF',
      },
      'stasy:M2': {
        'id': 'stasy:M2',
        'label': 'M2',
        'mode': 'metro',
        'color': '#ED1C24',
        'text_color': '#FFFFFF',
      },
      'oasa:550': {'id': 'oasa:550', 'label': '550', 'mode': 'bus'},
    },
    'stops': {
      'stasy:k': {'id': 'stasy:k', 'name': 'Κηφισιά'},
      'stasy:o': {'id': 'stasy:o', 'name': 'Ομόνοια'},
      'stasy:s': {'id': 'stasy:s', 'name': 'Σύνταγμα'},
      'oasa:1': {'id': 'oasa:1', 'name': 'ΠΛ. ΚΗΦΙΣΙΑΣ'},
      'oasa:2': {'id': 'oasa:2', 'name': 'ΠΑΝΟΡΜΟΥ'},
    },
    'itineraries': [
      {
        'depart_at': n,
        'arrive_at': n + 3080,
        'duration_s': 3080,
        'transfers': 1,
        'walk_m': 420,
        'legs': [
          _leg('walk', null, 'stasy:k', _kifStart, _kif, n, n + 420, dist: 400),
          _leg(
            'ride',
            'stasy:k',
            'stasy:o',
            _kif,
            _omo,
            n + 480,
            n + 2460,
            line: 'stasy:M1',
            mode: 'metro',
            head: 'ΠΕΙΡΑΙΑΣ',
            hops: 15,
          ),
          _leg(
            'walk',
            'stasy:o',
            'stasy:o',
            _omo,
            _omo,
            n + 2460,
            n + 2580,
            dist: 0,
          ),
          _leg(
            'ride',
            'stasy:o',
            'stasy:s',
            _omo,
            _syn,
            n + 2760,
            n + 2940,
            line: 'stasy:M2',
            mode: 'metro',
            head: 'ΕΛΛΗΝΙΚΟ',
            hops: 2,
          ),
          _leg(
            'walk',
            'stasy:s',
            null,
            _syn,
            _synEnd,
            n + 2940,
            n + 3080,
            dist: 20,
          ),
        ],
      },
      {
        'depart_at': n + 600,
        'arrive_at': n + 3000,
        'duration_s': 2400,
        'transfers': 1,
        'walk_m': 100,
        'legs': [
          _leg(
            'ride',
            'oasa:1',
            'oasa:2',
            _kif,
            _pan,
            n + 600,
            n + 2400,
            line: 'oasa:550',
            mode: 'bus',
            hops: 30,
          ),
          _leg(
            'walk',
            'oasa:2',
            'stasy:o',
            _pan,
            _omo,
            n + 2400,
            n + 2600,
            dist: 100,
          ),
          _leg(
            'ride',
            'stasy:o',
            'stasy:s',
            _omo,
            _syn,
            n + 2690,
            n + 3000,
            line: 'stasy:M2',
            mode: 'metro',
            head: 'ΕΛΛΗΝΙΚΟ',
            hops: 2,
          ),
        ],
      },
    ],
  };
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'the planner: rows, then the timeline, then the steps with the station inside',
    (t) async {
      final net = athens()
        ..on(r'trips\.json$', (_) => json({'v': 'e2e', 's': [], 'l': {}}))
        ..on(r'metro\.json$', (_) => json({'stations': []}))
        ..on(r'/v2/stops/', (_) => json({'arrivals': []}))
        ..on(r'/v2/plan\?', (_) => json(_plan()));
      await startApp(t, net, () async {
        await beat(t);
        showPlanner(
          from: (label: 'Κηφισιά', pts: [_kifStart]),
          to: (label: 'Σύνταγμα', pts: [_synEnd]),
        );

        // 7A: each trip a row; the tight change has the «Οριακά» badge, the comfortable trip none.
        await waitFor(t, find.text('Επόμενες διαδρομές'));
        await waitFor(t, find.text('από Κηφισιά'));
        expect(find.byKey(const ValueKey('planTightBadge')), findsOneWidget);
        expect(find.text('αλλαγή άνετα'), findsNothing);
        expect(find.text('M1'), findsOneWidget);
        final busRow = find.byWidgetPredicate(
          (w) => w is PlanRow && w.it.rides.first.line == 'oasa:550',
        );
        final metroChip = find.descendant(
          of: busRow,
          matching: find.text('M2'),
        );
        // White on M2's #ED1C24 fails WCAG AA (~4.0:1), so badgeTextColor falls back to pure black.
        expect(t.widget<Text>(metroChip).style?.color, const Color(0xFF000000));
        await idle(t, const Duration(seconds: 2));

        // A tight trip's detail: «Οριακά» with the reason, the best alternative and «Δες την».
        await t.tap(find.text('550'));
        await waitFor(t, find.byKey(const ValueKey('plannerTightBox')));
        await waitFor(t, find.text('Οριακά: αλλαγή με 2′ αναμονή'));
        expect(find.text('Οριακά'), findsOneWidget);
        expect(find.textContaining('Πιο άνετη επιλογή:'), findsOneWidget);
        expect(find.textContaining('(+11′'), findsOneWidget);
        await t.tap(find.text('Δες την'));
        await waitFor(
          t,
          find.text('Προλαβαίνεις · φτάνεις 3′ πριν την αλλαγή'),
        );
        await waitGone(t, find.byKey(const ValueKey('plannerTightBox')));
        expect(find.text('Δες την'), findsNothing);
        await idle(t, const Duration(seconds: 1));
        await t.binding.handlePopRoute();
        await waitGone(t, find.byType(RouteScreen));
        await waitFor(t, find.text('από Κηφισιά'));

        // 7C: the M1 trip ranks first, ahead of the timetable-only 550 trip.
        Finder inTimeline(String text) => find.descendant(
          of: find.byType(PlanTimeline),
          matching: find.text(text),
        );
        await t.tap(find.byKey(const ValueKey('planView')));
        await waitFor(t, inTimeline('Πάτα μια μπάρα για να διαλέξεις.'));
        expect(inTimeline('αλλαγή Ομόνοια άνετα'), findsNothing);
        expect(inTimeline('Οριακά'), findsOneWidget);
        expect(inTimeline('Κατέβα: Ομόνοια'), findsOneWidget);
        await t.tap(find.byKey(const ValueKey('bar-1')));
        await waitGone(t, inTimeline('Κατέβα: Ομόνοια'));
        await t.tap(find.byKey(const ValueKey('bar-0')));
        await waitFor(t, inTimeline('Κατέβα: Ομόνοια'));
        expect(
          inTimeline('Οριακά'),
          findsOneWidget,
        ); // only the tight bar's badge remains
        await idle(t, const Duration(seconds: 1));

        // Its steps: down to the platform, the change inside the station, the way out with OSM metro exit,
        // a Google Maps walking button, and the sticky «Ακολούθησε τη διαδρομή» CTA.
        await t.tap(inTimeline('Βήματα'));
        await waitFor(t, find.text('Στην αποβάθρα · σταθμός Κηφισιά'));
        expect(
          find.text('Προλαβαίνεις · φτάνεις 3′ πριν την αλλαγή'),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('plannerTightBox')), findsNothing);
        expect(find.text('Αλλαγή στη M2 · Ομόνοια'), findsOneWidget);
        expect(find.byKey(const ValueKey('routeWalkMaps0')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('routeFollowTripBtn')),
          findsOneWidget,
        );
        // The final 20 m need no street row, but the way out of the station still takes two minutes.
        final steps = find
            .descendant(
              of: find.byType(RouteScreen),
              matching: find.byType(ListView),
            )
            .hitTestable();
        await waitFor(t, steps);
        await t.drag(steps, const Offset(0, -350));
        await t.pumpAndSettle();
        await waitFor(t, find.text('Έξοδος από τον σταθμό Σύνταγμα'));
        final exit = find.byKey(const ValueKey('routeStepExit5'));
        final label = find.text('Έξοδος: Πλατεία Συντάγματος');
        await waitFor(t, label);
        expect(label, findsOneWidget);
        expect(find.descendant(of: exit, matching: label), findsOneWidget);
        expect(
          find.descendant(of: exit, matching: find.byTooltip('Ανελκυστήρας')),
          findsOneWidget,
        );
        expect(find.text('Περπάτα ως τον προορισμό'), findsNothing);
        await idle(t, const Duration(seconds: 2));

        // Enter Trip Focus Mode on the distraction-free map.
        await t.tap(find.byKey(const ValueKey('routeFollowTripBtn')));
        await waitFor(t, find.byKey(const ValueKey('tripFocusCard')));
        await t.pumpAndSettle();
        expect(find.byKey(const ValueKey('tripWalkMapsBtn')), findsOneWidget);
        await idle(t, const Duration(seconds: 2));

        // Preview the upcoming steps and see the focus card update.
        await t.tap(find.byKey(const ValueKey('tripNextStep')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('tripNextStep')));
        await t.pumpAndSettle();
        await idle(t, const Duration(seconds: 1));

        // Open «Όλα τα βήματα» sheet, then close it and exit Trip Focus Mode cleanly.
        await openTripAllSteps(t);
        await waitFor(t, find.byKey(const ValueKey('tripStep0')));
        await idle(t, const Duration(seconds: 1));
        await t.tap(find.byKey(const ValueKey('tripStep0')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('tripStopBtn')));
        await waitFor(t, find.text('Κοντά σου'));
        await idle(t, const Duration(seconds: 1));
      });
    },
  );
}
