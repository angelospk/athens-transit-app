// The Προαστιακός reads as its corridor, never its code: the planner (/v2/plan) sends a corridor with no label
// («proastiakos:PIRAIR», name «Πειραιάς – Αεροδρόμιο»). Its code stays what the app matches with (a station's
// focus line, the corridors of assets/suburban.json); every word a rider reads is the name: the row's badge, the
// timeline, the route screen's steps, trip focus and the lock-screen card.
import 'dart:convert';
import 'dart:io';

import 'trip_focus_test.dart' show advanceStep, openTripAllSteps;

import 'package:athens_transit/background/trip_bg.dart';
import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/core/rail.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/core/trip_run.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/app_localizations_el.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/plan_rows.dart';
import 'package:athens_transit/ui/route_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/trip_focus.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _ix = TripIndex(v: '', s: [], l: {}, ids: []);
const Pt _a = (37.9900, 23.7200),
    _athens = (37.992907, 23.720079),
    _dpl = (38.0246, 23.8337),
    _airport = (37.936816, 23.944847);
const Pt _syn = (37.9755, 23.7355);

Map<String, dynamic> _leg(
  String kind,
  String? a,
  String? b,
  Pt p,
  Pt q,
  int dep,
  int arr, {
  String? line,
  String? mode,
  String? head,
  int? dist,
}) => {
  'kind': kind,
  'from': {'stop': a, 'lat': p.$1, 'lon': p.$2},
  'to': {'stop': b, 'lat': q.$1, 'lon': q.$2},
  'depart_at': dep,
  'arrive_at': arr,
  'line': ?line,
  'mode': ?mode,
  'headsign': ?head,
  'distance_m': ?dist,
};

// [n]: M3 Σύνταγμα → Δ. Πλακεντίας, a change in the station, then the Προαστιακός to the airport; and the
// Προαστιακός alone from Αθήνα. The corridor as the backend sends it: no label, its name.
PlanResponse _plan(int n, {Map<String, dynamic>? pirair}) => parsePlan({
  'planner': 'motis',
  'lines': {
    'proastiakos:PIRAIR':
        pirair ??
        {
          'id': 'proastiakos:PIRAIR',
          'label': null,
          'name': 'Πειραιάς – Αεροδρόμιο',
          'mode': 'suburban',
          'color': '#7E57C2',
          'text_color': '#FFFFFF',
        },
    'stasy:M3': {
      'id': 'stasy:M3',
      'label': 'M3',
      'mode': 'metro',
      'color': '#0075BF',
      'text_color': '#FFFFFF',
    },
    'oasa:040': {'id': 'oasa:040', 'label': '040', 'mode': 'bus'},
  },
  'stops': {
    'stasy:syn': {'id': 'stasy:syn', 'name': 'Σύνταγμα'},
    'stasy:dpl': {'id': 'stasy:dpl', 'name': 'Δ. Πλακεντίας'},
    'proastiakos:dpl': {
      'id': 'proastiakos:dpl',
      'name': 'Δουκίσσης Πλακεντίας',
    },
    'proastiakos:ath': {'id': 'proastiakos:ath', 'name': 'Αθήνα'},
    'proastiakos:air': {'id': 'proastiakos:air', 'name': 'Αεροδρόμιο'},
  },
  'itineraries': [
    {
      'depart_at': n,
      'arrive_at': n + 3600,
      'duration_s': 3600,
      'legs': [
        _leg(
          'ride',
          'stasy:syn',
          'stasy:dpl',
          _syn,
          _dpl,
          n,
          n + 1200,
          line: 'stasy:M3',
          mode: 'metro',
          head: 'ΑΕΡΟΔΡΟΜΙΟ',
        ),
        _leg(
          'walk',
          'stasy:dpl',
          'proastiakos:dpl',
          _dpl,
          _dpl,
          n + 1200,
          n + 1380,
          dist: 10,
        ),
        _leg(
          'ride',
          'proastiakos:dpl',
          'proastiakos:air',
          _dpl,
          _airport,
          n + 1500,
          n + 3600,
          line: 'proastiakos:PIRAIR',
          mode: 'suburban',
          head: 'Αεροδρόμιο',
        ),
      ],
    },
    {
      'depart_at': n,
      'arrive_at': n + 3600,
      'duration_s': 3600,
      'legs': [
        _leg(
          'walk',
          null,
          'proastiakos:ath',
          _a,
          _athens,
          n,
          n + 300,
          dist: 300,
        ),
        _leg(
          'ride',
          'proastiakos:ath',
          'proastiakos:air',
          _athens,
          _airport,
          n + 600,
          n + 3600,
          line: 'proastiakos:PIRAIR',
          mode: 'suburban',
          head: 'Αεροδρόμιο',
        ),
      ],
    },
  ],
})!;

Future<void> _pump(WidgetTester t, Widget child, {double width = 1080}) async {
  debugLocale = greek;
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(await SharedPreferences.getInstance());
  final api = Api(
    client: MockClient((_) async => http.Response('', 404)),
    cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
  );
  t.view.physicalSize = Size(width, 2400);
  t.view.devicePixelRatio = 2.75;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    Deps(
      store: store,
      live: LiveHub(api),
      api: api,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        locale: greek,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: child,
      ),
    ),
  );
  await t.pump();
}

void main() {
  tearDown(() {
    debugLocale = null;
    stopTripFocus();
    mapSel.value = null;
  });

  group('the line\'s words', () {
    final r = _plan(0);

    test('lineLabel stays the short id; lineDisplay is the rider\'s name', () {
      expect(r.lineLabel('proastiakos:PIRAIR'), 'PIRAIR');
      expect(r.lineDisplay('proastiakos:PIRAIR'), 'Πειραιάς – Αεροδρόμιο');
      expect(
        (r.lineLabel('stasy:M3'), r.lineDisplay('stasy:M3')),
        ('M3', 'M3'),
      );
      expect(
        (r.lineLabel('oasa:040'), r.lineDisplay('oasa:040')),
        ('040', '040'),
      );
    });

    test(
      'no name sent: a known corridor by its code; an unknown line by its code',
      () {
        final bare = _plan(
          0,
          pirair: {'id': 'proastiakos:PIRAIR', 'mode': 'suburban'},
        );
        expect(bare.lineDisplay('proastiakos:PIRAIR'), 'Πειραιάς – Αεροδρόμιο');
        expect(bare.lineDisplay('proastiakos:KIATO'), 'Πειραιάς – Κιάτο');
        expect(bare.lineDisplay('proastiakos:CHALKIDA'), 'Αθήνα – Χαλκίδα');
        expect(bare.lineDisplay('proastiakos:XYZ'), 'XYZ');
        final empty = _plan(
          0,
          pirair: {
            'id': 'proastiakos:PIRAIR',
            'label': '',
            'name': '',
            'mode': 'suburban',
          },
        );
        expect(
          empty.lineDisplay('proastiakos:PIRAIR'),
          'Πειραιάς – Αεροδρόμιο',
        );
      },
    );

    test('suburbanCorridorName: the three corridors of assets/suburban.json, nothing else', () {
      final sub = Suburban.fromJson(
        jsonDecode(File('assets/suburban.json').readAsStringSync())
            as Map<String, dynamic>,
      );
      expect(sub.corridors.keys.toSet(), {'PIRAIR', 'KIATO', 'CHALKIDA'});
      for (final c in sub.corridors.values) {
        expect(suburbanCorridorName(c.id), c.name, reason: c.id);
      }
      expect(suburbanCorridorName('M3'), isNull);
      expect(suburbanCorridorName(null), isNull);
    });

    test(
      'the steps keep the code to match with and carry the name to show',
      () {
        final steps = planSteps(r.itineraries[0], r, null);
        final change = steps.singleWhere((s) => s.change);
        final train = steps.singleWhere((s) => s.suburban);
        expect(
          (change.line, change.lineName),
          ('PIRAIR', 'Πειραιάς – Αεροδρόμιο'),
        );
        expect(
          (train.line, train.lineName),
          ('PIRAIR', 'Πειραιάς – Αεροδρόμιο'),
        );
        final m3 = steps.singleWhere(
          (s) => s.kind == StepKind.metro && !s.suburban,
        );
        expect((m3.line, m3.lineName), ('M3', null));
        expect(stepLineName(train), 'Πειραιάς – Αεροδρόμιο');
        // A step saved before names (or planned offline): by its code.
        expect(
          stepLineName(
            const RouteStep(
              kind: StepKind.metro,
              line: 'KIATO',
              from: 'a',
              to: 'b',
              min: 1,
              suburban: true,
            ),
          ),
          'Πειραιάς – Κιάτο',
        );
        expect(
          stepLineName(
            const RouteStep(
              kind: StepKind.bus,
              line: '040',
              from: 'a',
              to: 'b',
              min: 1,
            ),
          ),
          '040',
        );
      },
    );

    test('a saved trip keeps the name', () {
      final train = planSteps(
        r.itineraries[0],
        r,
        null,
      ).singleWhere((s) => s.suburban);
      expect(stepFromJson(stepToJson(train)).lineName, 'Πειραιάς – Αεροδρόμιο');
    });

    test('the timeline\'s bar: the name when it fits, else «Προαστιακός»; a bus by its badge', () {
      final ride = r.itineraries[1].rides.single;
      expect(
        planBarLabel(r, ride, 'Προαστιακός', (_) => true),
        'Πειραιάς – Αεροδρόμιο',
      );
      expect(planBarLabel(r, ride, 'Προαστιακός', (_) => false), 'Προαστιακός');
      final m3 = r.itineraries[0].rides.first;
      expect(planBarLabel(r, m3, 'Προαστιακός', (_) => false), 'M3');
    });

    test('in a trip sentence: «Προαστιακό Πειραιάς – Αεροδρόμιο»; other lines as they are', () {
      final l = AppLocalizationsEl();
      expect(tripLine(l, 'PIRAIR'), 'Προαστιακό Πειραιάς – Αεροδρόμιο');
      expect(tripLine(l, '040'), '040');
      expect(tripLine(l, 'M3'), 'M3');
      expect(
        l.tripWaitFor(tripLine(l, 'KIATO')),
        'Περιμένεις το Προαστιακό Πειραιάς – Κιάτο',
      );
    });
  });

  group('on screen', () {
    testWidgets('the row: the corridor\'s name on its badge, never «PIRAIR»', (
      t,
    ) async {
      final r = _plan(DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600);
      await _pump(
        t,
        Scaffold(
          body: ListView(
            children: [
              for (final it in r.itineraries)
                PlanRow(it: it, r: r, ix: _ix, now: false, onTap: () {}),
            ],
          ),
        ),
      );
      expect(find.textContaining('PIRAIR'), findsNothing);
      expect(find.text('Πειραιάς – Αεροδρόμιο'), findsNWidgets(2));
      expect(find.text('M3'), findsOneWidget);
    });

    testWidgets(
      'a narrow chip: the long name ends in an ellipsis, nothing overflows',
      (t) async {
        final r = _plan(DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600);
        await _pump(
          t,
          Scaffold(
            body: Center(
              child: SizedBox(
                width: 150,
                child: Builder(
                  builder: (c) =>
                      planRideChip(c, r, r.itineraries[0].rides.last),
                ),
              ),
            ),
          ),
          width: 600,
        );
        expect(t.takeException(), isNull);
        final name = t.widget<Text>(find.text('Πειραιάς – Αεροδρόμιο'));
        expect((name.maxLines, name.overflow), (1, TextOverflow.ellipsis));
      },
    );

    testWidgets(
      'the timeline: the picked trip\'s badge by name, the bars painted without the code',
      (t) async {
        final r = _plan(DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600);
        await _pump(
          t,
          Scaffold(
            body: SingleChildScrollView(
              child: PlanTimeline(
                its: [r.itineraries[1]],
                r: r,
                onOpen: (_) {},
              ),
            ),
          ),
        );
        expect(t.takeException(), isNull);
        expect(find.textContaining('PIRAIR'), findsNothing);
        expect(find.text('Πειραιάς – Αεροδρόμιο'), findsOneWidget);
      },
    );

    testWidgets(
      'the route screen: «Αλλαγή στη Πειραιάς – Αεροδρόμιο», «Προαστιακός Πειραιάς – Αεροδρόμιο: …»',
      (t) async {
        final n = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
        final r = _plan(n);
        final it = r.itineraries[0];
        await _pump(
          t,
          RouteScreen(
            ix: _ix,
            steps: planSteps(it, r, null),
            from: (label: 'Α', pts: const [_syn]),
            to: (label: 'Β', pts: const [_airport]),
            live: false,
            itinerary: it,
            planResponse: r,
            timed: (
              depart: DateTime.fromMillisecondsSinceEpoch(it.departAt * 1000),
              arrive: DateTime.fromMillisecondsSinceEpoch(it.arriveAt * 1000),
            ),
          ),
        );
        expect(find.textContaining('PIRAIR'), findsNothing);
        expect(
          find.text('Αλλαγή στη Πειραιάς – Αεροδρόμιο · Δ. Πλακεντίας'),
          findsOneWidget,
        );
        expect(
          find.text(
            'Προαστιακός Πειραιάς – Αεροδρόμιο: Δουκίσσης Πλακεντίας → Αεροδρόμιο',
          ),
          findsOneWidget,
        );
        expect(find.text('Μετρό M3: Σύνταγμα → Δ. Πλακεντίας'), findsOneWidget);
      },
    );

    testWidgets('trip focus: the card and every step without the code', (
      t,
    ) async {
      final r = _plan(100000);
      final it = r.itineraries[1];
      final trip = ActiveTrip(
        from: (label: 'Α', pts: const [_a]),
        to: (label: 'Β', pts: const [_airport]),
        steps: planSteps(it, r, null),
        planResponse: r,
        nowS: it.departAt,
      );
      await _pump(
        t,
        Scaffold(
          body: Stack(
            children: [
              Positioned.fill(
                child: TripFocusOverlay(
                  trip: trip,
                  onFocusPoint: (_) {},
                  onFitTrip: () {},
                  onStop: () {},
                  locate: () async => null,
                  nowS: () => 100000,
                ),
              ),
            ],
          ),
        ),
      );
      // Walking to the station: next step is the station entry; advancing past entry reaches the train wait.
      expect(find.textContaining('PIRAIR'), findsNothing);
      await advanceStep(t);
      await t.pump();
      await advanceStep(t);
      await t.pump();
      expect(find.textContaining('PIRAIR'), findsNothing);
      expect(
        find.text('Περιμένεις το Προαστιακό Πειραιάς – Αεροδρόμιο'),
        findsOneWidget,
      );
      // All-steps drawer lists the Προαστιακός step by its corridor name, never its code.
      await openTripAllSteps(t);
      await t.pumpAndSettle();
      expect(find.textContaining('PIRAIR'), findsNothing);
      expect(
        find.textContaining('Προαστιακός Πειραιάς – Αεροδρόμιο'),
        findsOneWidget,
      );
    });

    test('the lock-screen card: the train by name', () {
      final r = _plan(1000);
      final steps = planSteps(r.itineraries[1], r, null);
      final rideLeg = steps.indexWhere((s) => s.kind != StepKind.walk);
      final trip = SavedTrip(
        id: 's',
        city: 'athens',
        from: (label: 'Α', pts: const [_a]),
        to: (label: 'Β', pts: const [_airport]),
        steps: steps,
        startS: 1000,
        run: TripRun(leg: rideLeg, phase: TripPhase.wait),
      );
      final l = AppLocalizationsEl();
      final wait = tripCardText(l, trip, trip.run, const TripTick(now: 1100));
      expect(
        wait.title,
        contains('Περιμένεις το Προαστιακό Πειραιάς – Αεροδρόμιο'),
      );
      final walk = tripCardText(
        l,
        trip,
        const TripRun(leg: 0, phase: TripPhase.walk),
        const TripTick(now: 1000),
      );
      expect('${walk.title} ${walk.text}', isNot(contains('PIRAIR')));
    });
  });
}
