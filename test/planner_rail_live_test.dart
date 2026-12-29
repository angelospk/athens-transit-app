// The Προαστιακός and the tram in the planner: a planned train found on railway.gov.gr's live board (its station
// by the plan's stop id, name or place; the train by its number or the planned time; late or cancelled), a tram
// or metro departure of the STASY timetable as an estimate (never live), the suburban stations as places, and
// the Προαστιακός in the offline estimates. Then the rows and the route screen that show them.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/core/rail.dart';
import 'package:athens_transit/core/rail_live.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/core/trip.dart';
import 'package:athens_transit/data/api.dart' show Api;
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart' show AppStore;
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/plan_rows.dart';
import 'package:athens_transit/ui/planner_screen.dart';
import 'package:athens_transit/ui/route_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_cache.dart';

final _sub = Suburban.fromJson(
  jsonDecode(File('assets/suburban.json').readAsStringSync())
      as Map<String, dynamic>,
);

// railway.gov.gr ids of assets/suburban.json.
const _athens = '6928c3c150ab5bc72b39d076',
    _airport = '6928c3c150ab5bc72b39ced8',
    _koropi = '6928c3c150ab5bc72b39d006';
const _athensAt = (37.992907, 23.720079), _airportAt = (37.936816, 23.944847);
const _synAt = (37.9750, 23.7355), _pikAt = (37.9330, 23.6950);

DateTime _utc(int s) =>
    DateTime.fromMillisecondsSinceEpoch(s * 1000, isUtc: true);

RailDeparture _dep(
  String train,
  int at, {
  int delay = 0,
  String status = 'scheduled',
  String next = 'Αγ. Ανάργυροι',
}) => RailDeparture(
  train: train,
  next: next,
  scheduled: _utc(at),
  expected: _utc(at + delay * 60),
  platform: null,
  status: status,
  delayMin: delay,
);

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
  String? run,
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
  'run': ?run,
  'distance_m': ?dist,
};

// Leaving at [n]: Αθήνα (Λαρίσης) → Αεροδρόμιο on train 1520 (10′ from now), then the tram T6 from Σύνταγμα (7′).
PlanResponse _plan(int n) => parsePlan({
  'lines': {
    'proastiakos:PIRAIR': {
      'id': 'proastiakos:PIRAIR',
      'mode': 'suburban',
      'color': '#7E57C2',
      'text_color': '#FFFFFF',
    },
    'stasy:T6': {
      'id': 'stasy:T6',
      'label': 'T6',
      'mode': 'tram',
      'color': '#00A651',
      'text_color': '#FFFFFF',
    },
  },
  'stops': {
    'proastiakos:$_athens': {'id': 'proastiakos:$_athens', 'name': 'Αθήνα'},
    'proastiakos:$_airport': {
      'id': 'proastiakos:$_airport',
      'name': 'Αεροδρόμιο',
    },
    'stasy:syn': {'id': 'stasy:syn', 'name': 'ΣΥΝΤΑΓΜΑ'},
    'stasy:pik': {'id': 'stasy:pik', 'name': 'ΠΙΚΡΟΔΑΦΝΗ'},
  },
  'itineraries': [
    {
      'depart_at': n,
      'arrive_at': n + 3600,
      'duration_s': 3600,
      'legs': [
        _leg(
          'walk',
          null,
          'proastiakos:$_athens',
          (37.9900, 23.7200),
          _athensAt,
          n,
          n + 300,
          dist: 300,
        ),
        _leg(
          'ride',
          'proastiakos:$_athens',
          'proastiakos:$_airport',
          _athensAt,
          _airportAt,
          n + 600,
          n + 3600,
          line: 'proastiakos:PIRAIR',
          mode: 'suburban',
          head: 'Αεροδρόμιο',
          run: 'proastiakos:run:1520:2026-12-11',
        ),
      ],
    },
    {
      'depart_at': n + 420,
      'arrive_at': n + 1800,
      'duration_s': 1380,
      'legs': [
        _leg(
          'ride',
          'stasy:syn',
          'stasy:pik',
          _synAt,
          _pikAt,
          n + 420,
          n + 1800,
          line: 'stasy:T6',
          mode: 'tram',
          head: 'ΠΙΚΡΟΔΑΦΝΗ',
        ),
      ],
    },
  ],
})!;

http.Response _json(Object body) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

// The board of Αθήνα: train 1520 3′ late (or cancelled), and the next one. STASY at ΣΥΝΤΑΓΜΑ: T6 both ways.
MockClient _net(int n, {bool cancelled = false, int delay = 3}) =>
    MockClient((r) async {
      final u = r.url.toString();
      if (u.contains('railway.gov.gr') && u.contains(_athens)) {
        return _json({
          'departures': [
            {
              'trainNumber': '1520',
              'to': 'Αγ. Ανάργυροι',
              'scheduledTime': _utc(n + 600).toIso8601String(),
              'actualTime': _utc(n + 600 + delay * 60).toIso8601String(),
              'status': cancelled ? 'cancelled' : 'delayed',
              'delay': delay,
            },
            {
              'trainNumber': '1522',
              'to': 'Αγ. Ανάργυροι',
              'scheduledTime': _utc(n + 2400).toIso8601String(),
              'status': 'scheduled',
              'delay': 0,
            },
          ],
        });
      }
      if (u.contains('/v1/rail/stasy/departures')) {
        return _json({
          'stop': 'ΣΥΝΤΑΓΜΑ',
          'indicative': false,
          'departures': [
            {'line': 'T6', 'headsign': 'ΠΙΚΡΟΔΑΦΝΗ', 't': '10:07', 'in_s': 400},
            {'line': 'T6', 'headsign': 'ΣΥΝΤΑΓΜΑ', 't': '10:02', 'in_s': 100},
          ],
        });
      }
      return http.Response('', 404);
    });

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 25; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await t.pump();
  }
}

Future<void> _pump(
  WidgetTester t,
  Widget child,
  http.Client client, {
  bool scroll = true,
  int Function()? clockMs,
}) async {
  debugLocale = greek;
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(await SharedPreferences.getInstance());
  final api = Api(client: client, cache: MemoryCache());
  t.view.physicalSize = const Size(1080, 2400);
  t.view.devicePixelRatio = 2.75;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    Deps(
      store: store,
      live: LiveHub(api, clockMs: clockMs),
      api: api,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        locale: greek,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: scroll
            ? Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: child,
                ),
              )
            : child,
      ),
    ),
  );
  await _settle(t);
}

const _ix = TripIndex(v: '', s: [], l: {});

// A cancelled train: the theme's error pill (problemBg / problemFg), never the orange of a delay.
void _expectErrorPill(WidgetTester t) {
  final chip = find.byType(CancelledChip);
  expect(chip, findsOneWidget);
  final box = t.widget<Container>(
    find.descendant(of: chip, matching: find.byType(Container)).first,
  );
  expect((box.decoration! as BoxDecoration).color, Tones.light.problemBg);
  expect(
    t
        .widget<Text>(
          find.descendant(of: chip, matching: find.text('ακυρώθηκε')),
        )
        .style
        ?.color,
    Tones.light.problemFg,
  );
}

int _now() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

void main() {
  tearDown(() {
    debugLocale = null;
    rootBundle.clear(); // a string cached in one test's fake time never completes in the next
  });

  group('the suburban station of a plan stop', () {
    test('by its id, its name (accents and «Άγιοι» as the board writes them) or within 400 m', () {
      expect(
        railStationFor(_sub, stopId: 'proastiakos:$_athens')?.name,
        'Αθήνα',
      );
      expect(
        railStationFor(_sub, name: 'Άγιοι Ανάργυροι')?.name,
        'Αγ. Ανάργυροι',
      );
      expect(
        railStationFor(_sub, stopId: 'proastiakos:nope', name: 'ΚΟΡΩΠΙ')?.id,
        _koropi,
      );
      expect(
        railStationFor(_sub, at: (37.9150, 23.8960))?.id,
        _koropi,
      ); // ~200 m off
      expect(
        railStationFor(_sub, at: (37.9300, 23.8800)),
        isNull,
      ); // 1.5 km off
    });

    test('the train number of a planned run', () {
      expect(railTrainOf('proastiakos:run:2539:2026-10-28'), '2539');
      expect(railTrainOf('stasy:run:x'), isNull);
      expect(railTrainOf(null), isNull);
    });
  });

  test('the board and trip focus round the same countdown, including now', () {
    final l = lookupAppLocalizations(greek);
    for (final (seconds, expected) in [
      (0, 'τώρα'),
      (44, 'τώρα'),
      (45, '1′'),
      (89, '1′'),
      (90, '2′'),
      (781, '13′'),
    ]) {
      expect(l.countdown(seconds), expected);
      expect(
        l.countdown(seconds, estimated: true),
        seconds < 45 ? expected : '~$expected',
      );
    }
  });

  group('the planned train on the live board', () {
    final now = DateTime.utc(2026, 12, 11, 8);
    final n = now.millisecondsSinceEpoch ~/ 1000;

    test('by its number, late; cancelled, it is still the planned one', () {
      final deps = [
        _dep('1518', n - 600, status: 'completed'),
        _dep('1520', n + 600, delay: 3, status: 'delayed'),
        _dep('1522', n + 2400),
      ];
      final got = pickTrain(
        deps,
        now: now,
        train: '1520',
        plannedAtS: n + 2400,
      )!;
      expect(got.train, '1520');
      expect(railDelayMin(got), 3);
      final off = pickTrain(
        [_dep('1520', n + 600, status: 'cancelled'), _dep('1522', n + 2400)],
        now: now,
        train: '1520',
      )!;
      expect((off.train, off.cancelled), ('1520', true));
      // A completed train is never the one to catch.
      expect(
        pickTrain(
          [_dep('1518', n + 60, status: 'completed')],
          now: now,
          train: '1518',
        ),
        isNull,
      );
    });

    test('a planned number is that train or none: never another near the time, never another day\'s', () {
      // 1520 is not on the board; 1522 leaves 1′ after the planned time: still not the planned train.
      expect(
        pickTrain(
          [_dep('1522', n + 660)],
          now: now,
          train: '1520',
          plannedAtS: n + 600,
        ),
        isNull,
      );
      // Yesterday's 1520 (a board around midnight): 24 h off the planned time, not this run.
      expect(
        pickTrain(
          [_dep('1520', n + 600 - 86400)],
          now: now,
          train: '1520',
          plannedAtS: n + 600,
        ),
        isNull,
      );
      expect(
        pickTrain(
          [_dep('1520', n + 600 + 3600)],
          now: now,
          train: '1520',
          plannedAtS: n + 600,
        )?.train,
        '1520',
      ); // 1 h late
      expect(
        pickTrain([_dep('1520', n + 600)], now: now, train: '1520')?.train,
        '1520',
      ); // no planned time
    });

    test('no number: the train nearest the planned time, at most 10′ off; none further', () {
      final deps = [
        _dep('A', n + 300),
        _dep('B', n + 900),
        _dep('C', n + 2400),
      ];
      expect(pickTrain(deps, now: now, plannedAtS: n + 840)?.train, 'B');
      expect(pickTrain(deps, now: now, plannedAtS: n + 1600), isNull);
    });

    test('no plan time: the first not cancelled there is time to reach, the right way', () {
      final deps = [
        _dep('A', n + 120),
        _dep('B', n + 600, status: 'cancelled'),
        _dep('R', n + 700, next: 'Ρουφ'), // towards Πειραιάς
        _dep('C', n + 900),
      ];
      final way = railWay(_sub, _athens, _airport)!;
      expect(way(deps[3]), isTrue);
      expect(way(deps[2]), isFalse);
      expect(pickTrain(deps, now: now, reachS: 300, way: way)?.train, 'C');
      expect(pickTrain(deps, now: now, reachS: 300)?.train, 'R');
      expect(railWay(_sub, _athens, null), isNull);
    });
  });

  group('the metro and tram timetable (STASY)', () {
    final body = {
      'indicative': true,
      'departures': [
        {
          'line': 'Τ6',
          'headsign': 'ΠΙΚΡΟΔΑΦΝΗ',
          't': '10:07',
          'in_s': 400,
        }, // a Greek Τ
        {'line': 'T6', 'headsign': 'ΣΥΝΤΑΓΜΑ', 't': '10:02', 'in_s': 100},
        {'line': 'T6', 'headsign': 'ΠΙΚΡΟΔΑΦΝΗ', 't': '10:17', 'in_s': 1000},
        {'line': 'T7', 'headsign': 'ΠΙΚΡΟΔΑΦΝΗ', 't': '10:01', 'in_s': 50},
      ],
    };

    test('its line and way, nearest the planned time; else the first there is time to reach', () {
      expect(
        pickStasy(body, line: 'T6', headsign: 'Πικροδάφνη', plannedInS: 420),
        (inS: 400, t: '10:07', indicative: true),
      );
      expect(
        pickStasy(body, line: 'T6', headsign: 'ΠΙΚΡΟΔΑΦΝΗ', reachS: 500)?.inS,
        1000,
      );
      expect(
        pickStasy(body, line: 'T6', reachS: 0)?.inS,
        100,
      ); // no way given: both
      expect(
        pickStasy(body, line: 'T6', headsign: 'ΠΙΚΡΟΔΑΦΝΗ', plannedInS: 2000),
        isNull,
      ); // 16′ off
      expect(pickStasy(body, line: 'M1'), isNull);
      expect(pickStasy(null, line: 'T6'), isNull);
    });

    test('a way the line does not run now: none, never the other way', () {
      final oneWay = {
        'departures': [
          {'line': 'T6', 'headsign': 'ΣΥΝΤΑΓΜΑ', 't': '10:02', 'in_s': 100},
          {'line': 'T7', 'headsign': 'ΠΙΚΡΟΔΑΦΝΗ', 't': '10:01', 'in_s': 50},
        ],
      };
      expect(
        pickStasy(oneWay, line: 'T6', headsign: 'ΠΙΚΡΟΔΑΦΝΗ', reachS: 0),
        isNull,
      );
      expect(
        pickStasy(oneWay, line: 'T6', headsign: 'ΠΙΚΡΟΔΑΦΝΗ', plannedInS: 120),
        isNull,
      );
      // An answer without ways for the line: its departures stand.
      final noWays = {
        'departures': [
          {'line': 'T6', 't': '10:02', 'in_s': 100},
        ],
      };
      expect(
        pickStasy(noWays, line: 'T6', headsign: 'ΠΙΚΡΟΔΑΦΝΗ', reachS: 0)?.inS,
        100,
      );
    });
  });

  group('the Προαστιακός as places and offline estimates', () {
    test('its stations are places with a train, Λαρίσης by name, before a bus stop of the same name', () {
      final ps = suburbanPlaces(_sub);
      final airport = ps.where((p) => p.label == 'Αεροδρόμιο').single;
      expect(airport.kind, PlaceKind.suburban);
      expect(airport.hint, 'Πειραιάς – Αεροδρόμιο');
      expect(searchPlaces(ps, 'λαρισ').first.label, 'Αθήνα (Σταθμός Λαρίσης)');
      const stop = Place(
        label: 'ΚΟΡΩΠΙ',
        pts: [(37.9, 23.9)],
        lines: ['308'],
        kind: PlaceKind.stop,
      );
      expect(
        searchPlaces([stop, ...ps], 'Κορωπί').first.kind,
        PlaceKind.suburban,
      );
    });

    test('a corridor between the two ends, with the train at 45 km/h and a 15′ wait', () {
      final m = suburbanDirect(
        _sub,
        [(37.9910, 23.7210)],
        [(37.9370, 23.9440)],
        900,
      )!;
      expect((m.line, m.from, m.to), ('PIRAIR', 'Αθήνα', 'Αεροδρόμιο'));
      final steps = metroSteps(
        railStations(_sub),
        m,
        from: [(37.9910, 23.7210)],
        to: [(37.9370, 23.9440)],
        suburban: true,
      );
      final ride = steps.where((s) => s.kind == StepKind.metro).single;
      expect((ride.suburban, ride.wait), (true, suburbanWaitMin));
      expect(ride.min, closeTo(26, 2)); // ~19.6 km
      expect(
        suburbanDirect(_sub, [(37.9910, 23.7210)], [(37.9800, 23.7300)], 900),
        isNull,
      ); // no station at the end
    });

    test('a bus to the station, then the train', () {
      final ix = TripIndex(
        v: '',
        s: [('ΑΡΧΗ', 37.9801, 23.7301), ('ΣΤΑΘΜΟΣ', 37.9925, 23.7205)],
        l: {
          '999': {
            '1': [0, 1],
          },
        },
      );
      final c = busSuburban(
        ix,
        _sub,
        [(37.9800, 23.7300)],
        [(37.9370, 23.9440)],
      )!;
      expect(
        (c.bus.line, c.station, c.metroLine, c.metroTo, c.busFirst),
        ('999', 'Αθήνα', 'PIRAIR', 'Αεροδρόμιο', true),
      );
      final steps = comboSteps(
        ix,
        railStations(_sub),
        c,
        from: [(37.9800, 23.7300)],
        to: [(37.9370, 23.9440)],
        suburban: true,
      );
      expect(
        [for (final s in steps) s.kind],
        [StepKind.bus, StepKind.walk, StepKind.metro, StepKind.walk],
      );
      expect(steps[2].suburban, isTrue);
    });
  });

  group('the rows, leaving now', () {
    testWidgets('a Προαστιακός row: the live train with its delay', (t) async {
      final n = _now();
      final r = _plan(n);
      await _pump(
        t,
        PlanRow(it: r.itineraries[0], r: r, ix: _ix, now: true, onTap: () {}),
        _net(n),
      );
      expect(find.byKey(const ValueKey('planTrainLive')), findsOneWidget);
      expect(find.byType(EtaChip), findsOneWidget);
      expect(find.text('+3′'), findsOneWidget);
    });

    testWidgets('a cancelled train says so, its time struck through', (
      t,
    ) async {
      final n = _now();
      final r = _plan(n);
      await _pump(
        t,
        PlanRow(it: r.itineraries[0], r: r, ix: _ix, now: true, onTap: () {}),
        _net(n, cancelled: true),
      );
      expect(find.byKey(const ValueKey('planTrainCancelled')), findsOneWidget);
      expect(find.text('ακυρώθηκε'), findsOneWidget);
      expect(find.byType(EtaChip), findsNothing);
      _expectErrorPill(t); // the error pill, not the orange of a delay
    });

    testWidgets(
      'a tram row: «~7′ εκτ.» from the STASY timetable, never a live plate',
      (t) async {
        final n = _now();
        final r = _plan(n);
        await _pump(
          t,
          PlanRow(it: r.itineraries[1], r: r, ix: _ix, now: true, onTap: () {}),
          _net(n),
        );
        expect(find.byKey(const ValueKey('planStasyEstimate')), findsOneWidget);
        expect(find.text('~7′'), findsOneWidget);
        expect(find.text('εκτ.'), findsOneWidget);
        expect(find.byType(EtaChip), findsNothing);
        expect(
          find.byType(EstimateChip),
          findsOneWidget,
        ); // the dashed capsule, muted
        expect(
          t.widget<Text>(find.text('~7′')).style?.color,
          Tones.light.muted,
        );
      },
    );

    testWidgets('at a later time: the timetable clock, nothing asked', (
      t,
    ) async {
      final n = _now();
      final r = _plan(n);
      var asked = 0;
      await _pump(
        t,
        PlanRow(it: r.itineraries[0], r: r, ix: _ix, now: false, onTap: () {}),
        MockClient((_) async {
          asked++;
          return http.Response('', 404);
        }),
      );
      expect(find.text(planClock(n + 600)), findsOneWidget);
      expect(asked, 0);
    });
  });

  group('the route screen, leaving now', () {
    Widget screen(PlanResponse r, int k) {
      final it = r.itineraries[k];
      return RouteScreen(
        ix: _ix,
        steps: planSteps(it, r, null),
        from: (label: 'Α', pts: const [(37.9900, 23.7200)]),
        to: (label: 'Β', pts: const [_airportAt]),
        live: true,
        itinerary: it,
        planResponse: r,
        timed: (depart: _utc(it.departAt), arrive: _utc(it.arriveAt)),
      );
    }

    testWidgets(
      'a Προαστιακός step shows live timing and explicitly opens its station board',
      (t) async {
        final n = _now();
        final r = _plan(n);
        await _pump(t, screen(r, 0), _net(n), scroll: false);
        expect(find.textContaining('Το τρένο σε '), findsOneWidget);
        expect(find.textContaining('+3′ καθυστέρηση'), findsOneWidget);
        expect(find.textContaining('φύγε σε'), findsOneWidget);
        expect(find.text('live από railway.gov.gr'), findsOneWidget);

        mapSel.value = null;
        expect(
          find.textContaining('PIRAIR'),
          findsNothing,
        ); // the corridor by its name, never its code
        final step = find
            .ancestor(
              of: find.text(
                'Προαστιακός Πειραιάς – Αεροδρόμιο: Αθήνα → Αεροδρόμιο',
              ),
              matching: find.byType(InkWell),
            )
            .first;
        final card = find.descendant(
          of: step,
          matching: find.byTooltip('Άνοιξε στον χάρτη'),
        );
        await t.ensureVisible(card);
        await t.tap(card);
        await _settle(t);
        final sel = mapSel.value;
        expect(sel, isA<StationSel>());
        expect((sel! as StationSel).railId, _athens);
        expect((sel as StationSel).lines, containsAll(['PIRAIR']));
      },
    );

    testWidgets(
      'an unanswered board releases Follow with the scheduled plan after the request timeout',
      (t) async {
        final unanswered = Completer<http.Response>();
        final net = MockClient((_) => unanswered.future);
        await _pump(t, screen(_plan(_now()), 0), net, scroll: false);
        FilledButton follow() =>
            t.widget(find.byKey(const ValueKey('routeFollowTripBtn')));
        expect(follow().onPressed, isNull);
        await t.pump(const Duration(seconds: 16));
        await t.pump();
        expect(
          find.text('Δεν φόρτωσαν οι αναχωρήσεις. Νέα προσπάθεια σε λίγο.'),
          findsOneWidget,
        );
        expect(follow().onPressed, isNotNull);
      },
    );

    testWidgets(
      'a train leaving before the end of the walk cannot be followed',
      (t) async {
        final n = _now();
        await _pump(t, screen(_plan(n), 0), _net(n, delay: -6), scroll: false);
        expect(
          t
              .widget<FilledButton>(
                find.byKey(const ValueKey('routeFollowTripBtn')),
              )
              .onPressed,
          isNull,
        );
        expect(
          find.text('Το τρένο φεύγει πριν φτάσεις στην αποβάθρα'),
          findsOneWidget,
        );
      },
    );

    testWidgets('the walk starts now when the rider has left the plan open', (
      t,
    ) async {
      final n = _now();
      await _pump(
        t,
        screen(_plan(n), 0),
        _net(n),
        scroll: false,
        clockMs: () => (n + 9 * 60) * 1000,
      );
      expect(
        t
            .widget<FilledButton>(
              find.byKey(const ValueKey('routeFollowTripBtn')),
            )
            .onPressed,
        isNull,
      );
      expect(
        find.text('Το τρένο φεύγει πριν φτάσεις στην αποβάθρα'),
        findsOneWidget,
      );
    });

    testWidgets('Follow checks the remaining walk again between board polls', (
      t,
    ) async {
      final n = _now();
      var now = n + 470;
      addTearDown(stopTripFocus);
      await _pump(
        t,
        screen(_plan(n), 0),
        _net(n),
        scroll: false,
        clockMs: () => now * 1000,
      );
      now += 11; // the walk takes 300s, the train leaves in 299s
      await t.tap(find.byKey(const ValueKey('routeFollowTripBtn')));
      await t.pump();
      expect(activeTrip.value, isNull);
      expect(
        find.text('Το τρένο φεύγει πριν φτάσεις στην αποβάθρα'),
        findsOneWidget,
      );
    });

    for (final offset in [0, 180]) {
      testWidgets(
        'Follow drops an expired delay between polls at offset $offset',
        (t) async {
          final n = _now();
          var now = n + offset;
          addTearDown(stopTripFocus);
          await _pump(
            t,
            screen(_plan(n), 0),
            _net(n),
            scroll: false,
            clockMs: () => now * 1000,
          );
          now += 181;
          await t.tap(find.byKey(const ValueKey('routeFollowTripBtn')));
          await t.pump();
          if (offset == 0) {
            expect(activeTrip.value!.plan.rides.single.departAt, n + 600);
          } else {
            expect(activeTrip.value, isNull);
            expect(
              find.text('Το τρένο φεύγει πριν φτάσεις στην αποβάθρα'),
              findsOneWidget,
            );
          }
        },
      );
    }

    testWidgets(
      'starting late keeps all five minutes of walking and the exact train time',
      (t) async {
        final n = _now();
        var now = n + 390;
        addTearDown(stopTripFocus);
        await _pump(
          t,
          screen(_plan(n), 0),
          _net(n),
          scroll: false,
          clockMs: () => now * 1000,
        );
        now += 10;
        await t.tap(find.byKey(const ValueKey('routeFollowTripBtn')));
        final plan = activeTrip.value!.plan;
        expect(plan.departAt, now);
        expect(
          plan.legs.takeWhile((l) => l.kind == 'walk').last.arriveAt,
          now + 300,
        );
        expect(plan.rides.single.departAt, n + 780);
        expect(plan.arriveAt, n + 3780);
      },
    );

    testWidgets('a cancelled planned train is said in the step', (t) async {
      final n = _now();
      await _pump(
        t,
        screen(_plan(n), 0),
        _net(n, cancelled: true),
        scroll: false,
      );
      expect(find.textContaining('ακυρώθηκε'), findsOneWidget);
      expect(find.textContaining('Το τρένο σε '), findsNothing);
      expect(find.byKey(const ValueKey('routeTrainCancelled')), findsOneWidget);
      final follow = t.widget<FilledButton>(
        find.byKey(const ValueKey('routeFollowTripBtn')),
      );
      expect(follow.onPressed, isNull);
      _expectErrorPill(t);
    });

    testWidgets(
      'a train that left over 2′ ago is not «σε 0′»: the plan\'s train, not on the board',
      (t) async {
        final n = _now();
        final left = MockClient((r) async {
          if (r.url.toString().contains('railway.gov.gr')) {
            return _json({
              'departures': [
                {
                  'trainNumber': '1520',
                  'to': 'Αγ. Ανάργυροι',
                  'scheduledTime': _utc(n - 300).toIso8601String(),
                  'status': 'scheduled',
                  'delay': 0,
                },
              ],
            });
          }
          return http.Response('', 404);
        });
        await _pump(t, screen(_plan(n), 0), left, scroll: false);
        expect(find.textContaining('Το τρένο σε '), findsNothing);
        expect(find.textContaining('δεν φαίνεται στον πίνακα'), findsOneWidget);
        expect(find.text('live από railway.gov.gr'), findsNothing);
      },
    );

    testWidgets(
      'the board fails for over 3′: the last train is no longer shown live',
      (t) async {
        final n = _now();
        var clock = n * 1000;
        var down = false;
        final net = _net(n);
        final client = MockClient((r) async {
          if (down) throw http.ClientException('offline');
          return net
              .send(http.Request(r.method, r.url))
              .then(http.Response.fromStream);
        });
        await _pump(
          t,
          screen(_plan(n), 0),
          client,
          scroll: false,
          clockMs: () => clock,
        );
        expect(find.textContaining('Το τρένο σε '), findsOneWidget);
        down = true;
        clock +=
            60 * 1000; // one failed poll a minute later: the last train stays
        await t.pump(const Duration(seconds: 31));
        await _settle(t);
        expect(find.textContaining('Το τρένο σε '), findsOneWidget);
        clock += 3 * 60 * 1000; // 4′ since the last good answer
        await t.pump(const Duration(seconds: 31));
        await _settle(t);
        expect(find.textContaining('Το τρένο σε '), findsNothing);
        expect(
          find.text('Δεν φόρτωσαν οι αναχωρήσεις. Νέα προσπάθεια σε λίγο.'),
          findsOneWidget,
        );
        clock += 5 * 60 * 1000; // the train can no longer be reached, even if the last delay holds
        await t.pump(const Duration(seconds: 31));
        await _settle(t);
        expect(
          t
              .widget<FilledButton>(
                find.byKey(const ValueKey('routeFollowTripBtn')),
              )
              .onPressed,
          isNull,
        );
      },
    );

    testWidgets('a tram step: the next one by the timetable, marked not live', (
      t,
    ) async {
      final n = _now();
      await _pump(t, screen(_plan(n), 1), _net(n), scroll: false);
      expect(find.textContaining('Επόμενο σε ~7′'), findsOneWidget);
      expect(find.byKey(const ValueKey('routeStasyEstimate')), findsOneWidget);
      expect(find.byType(EtaChip), findsNothing);
      expect(find.text('πρόγραμμα ΣΤΑΣΥ, όχι live'), findsOneWidget);
      expect(find.text('live από railway.gov.gr'), findsNothing);
    });
  });

  group('the planner screen', () {
    // Λαρίσης to the airport with no backend planner, no bus and no metro data: the Προαστιακός estimate.
    testWidgets(
      'offline: the Προαστιακός card; a station in the picker with a train',
      (t) async {
        final client = MockClient((r) async {
          final u = r.url.toString();
          if (u.endsWith('trips.json'))
            return _json({'v': '1', 's': [], 'l': {}});
          if (u.endsWith('lines.json')) return http.Response('[]', 200);
          if (u.endsWith('metro.json')) return _json({'stations': []});
          return http.Response('', 404);
        });
        planRequest.value = (
          from: (label: 'Α', pts: [(37.9910, 23.7210)]),
          to: (label: 'Β', pts: [(37.9370, 23.9440)]),
        );
        await _pump(
          t,
          const Scaffold(body: PlannerScreen()),
          client,
          scroll: false,
        );
        expect(find.text('Μετρό, τραμ, προαστιακός'), findsOneWidget);
        expect(find.byKey(const ValueKey('plannerRailCard')), findsOneWidget);
        expect(
          find.text('Προαστιακός Πειραιάς – Αεροδρόμιο: Αθήνα → Αεροδρόμιο'),
          findsOneWidget,
        );

        await t.tap(find.text('Β'));
        await _settle(t);
        await t.enterText(find.byType(TextField), 'Κορωπί');
        await t.pump();
        final row = find.widgetWithText(ListTile, 'Κορωπί');
        // Both the Προαστιακός station and the Κορωπί area (~2.5 km away) show; the station carries the train icon.
        expect(row, findsAtLeastNWidgets(1));
        expect(
          find.descendant(of: row, matching: find.byIcon(Icons.train_outlined)),
          findsOneWidget,
        );
      },
    );
  });
}
