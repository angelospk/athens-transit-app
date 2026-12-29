// A tapped step of the route screen opens what the step is about: a station's step (the walk to it, the way in,
// the train, a change, the way out) opens that station for the trip (its line and way, the entrance or exit),
// never a bus stop; a bus step its stop; the walk to the end the place. Σύνταγμα → Αεροδρόμιο by M3 and the
// Προαστιακός from Δουκίσσης Πλακεντίας.
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/metro_exits.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/rail.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/route_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _sub = Suburban.fromJson(
  jsonDecode(File('assets/suburban.json').readAsStringSync())
      as Map<String, dynamic>,
);
final _exits = MetroExits.parse(
  File('assets/metro_exits.json').readAsStringSync(),
);

// railway.gov.gr ids of assets/suburban.json.
const _plakentias = '6928c3c050ab5bc72b39cdca',
    _airport = '6928c3c150ab5bc72b39ced8';

const _ix = TripIndex(v: '', s: [], l: {}, ids: []);
const Pt _start = (
  37.9770,
  23.7375,
); // east of Σύνταγμα: the Μεγάλη Βρεταννία side
const Pt _syn = (37.9755, 23.7355),
    _dpl = (38.0246, 23.8337),
    _air = (37.936816, 23.944847),
    _end = (37.9370, 23.9460);
final PlanEnd _from = (label: 'Ξενοδοχείο', pts: const [_start]);
final PlanEnd _to = (label: 'Αφίξεις', pts: const [_end]);

const _trip = [
  RouteStep(kind: StepKind.walk, from: '', to: 'ΣΥΝΤΑΓΜΑ', toAt: _syn, min: 4),
  RouteStep(
    kind: StepKind.walk,
    from: 'ΣΥΝΤΑΓΜΑ',
    to: 'ΣΥΝΤΑΓΜΑ',
    fromAt: _syn,
    toAt: _syn,
    min: 1,
    entry: true,
  ),
  RouteStep(
    kind: StepKind.metro,
    line: 'M3',
    from: 'ΣΥΝΤΑΓΜΑ',
    to: 'Δ. ΠΛΑΚΕΝΤΙΑΣ',
    toward: 'Δ. ΠΛΑΚΕΝΤΙΑΣ',
    fromAt: _syn,
    toAt: _dpl,
    min: 20,
    wait: 2,
  ),
  RouteStep(
    kind: StepKind.walk,
    from: 'Δ. ΠΛΑΚΕΝΤΙΑΣ',
    to: 'Δ. ΠΛΑΚΕΝΤΙΑΣ',
    line: 'PIRAIR',
    fromAt: _dpl,
    toAt: _dpl,
    min: 3,
    change: true,
  ),
  RouteStep(
    kind: StepKind.metro,
    line: 'PIRAIR',
    from: 'Δουκίσσης Πλακεντίας',
    to: 'Αεροδρόμιο',
    toward: 'Αεροδρόμιο',
    fromAt: _dpl,
    toAt: _air,
    min: 20,
    suburban: true,
    fromStop: 'proastiakos:$_plakentias',
    toStop: 'proastiakos:$_airport',
  ),
  RouteStep(
    kind: StepKind.walk,
    from: 'Αεροδρόμιο',
    to: '',
    fromAt: _air,
    min: 3,
  ),
];

StationSel _station(MapSel? s) {
  expect(
    s,
    isA<StationSel>(),
    reason: 'a station step opens its station, never a bus stop',
  );
  final st = s! as StationSel;
  expect(st.fromTrip, isTrue);
  return st;
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 20; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await t.pump();
  }
}

void main() {
  setUp(() => setMetroExitsForTest(_exits));
  tearDown(() {
    setMetroExitsForTest(null);
    mapSel.value = null;
    tripDraw.value = null;
    debugLocale = null;
    rootBundle.clear();
  });

  group('routeStepSel', () {
    MapSel? sel(int k) => routeStepSel(
      _trip,
      k,
      ix: _ix,
      from: _from,
      to: _to,
      exits: _exits,
      sub: _sub,
    );

    test('the walk to Σύνταγμα, its way in and M3: the metro station, M3 toward Δ. Πλακεντίας, the entrance', () {
      for (final k in [0, 1, 2]) {
        final st = _station(sel(k));
        expect(
          (st.name, st.railId, st.focusLine, st.focusToward),
          ('ΣΥΝΤΑΓΜΑ', null, 'M3', 'Δ. ΠΛΑΚΕΝΤΙΑΣ'),
          reason: 'step $k',
        );
        expect(
          st.focusExit,
          'Μεγάλη Βρεταννία',
          reason: 'step $k: the entrance nearest to where the trip starts',
        );
        expect(st.focusExitAt, isNotNull);
      }
    });

    test('the change at Δ. Πλακεντίας and the Προαστιακός: the suburban station with its board, PIRAIR', () {
      for (final k in [3, 4]) {
        final st = _station(sel(k));
        expect(
          (st.railId, st.focusLine, st.focusToward),
          (_plakentias, 'PIRAIR', 'Αεροδρόμιο'),
          reason: 'step $k',
        );
        expect(st.name, 'Δουκίσσης Πλακεντίας');
        expect(st.lines, contains('PIRAIR'));
      }
    });

    test('without the suburban list the change still opens a station, not a bus stop', () {
      final st = _station(
        routeStepSel(_trip, 3, ix: _ix, from: _from, to: _to),
      );
      expect(
        (st.name, st.railId, st.focusLine),
        ('Δ. ΠΛΑΚΕΝΤΙΑΣ', null, 'PIRAIR'),
      );
    });

    test(
      'the walk to the trip\'s end: the place, with the trip on the map',
      () {
        final s = sel(5);
        expect(s, isA<PlaceSel>());
        final p = s! as PlaceSel;
        expect((p.name, p.at), ('Αφίξεις', _end));
      },
    );

    test('a bus step and the walk to its stop still open the stop', () {
      const a = (37.9810, 23.7310), b = (37.9900, 23.7400);
      const bus = [
        RouteStep(kind: StepKind.walk, from: '', to: 'ΑΡΧΗ', toAt: a, min: 4),
        RouteStep(
          kind: StepKind.bus,
          line: '040',
          from: 'ΑΡΧΗ',
          to: 'ΤΕΛΟΣ',
          fromAt: a,
          toAt: b,
          min: 12,
        ),
        RouteStep(
          kind: StepKind.walk,
          from: 'ΤΕΛΟΣ',
          to: '',
          fromAt: b,
          min: 3,
        ),
      ];
      for (final k in [0, 1]) {
        final s = routeStepSel(bus, k, ix: _ix, from: _from, to: _to);
        expect(s, isA<StopSel>(), reason: 'step $k');
        expect((s! as StopSel).stop.name, 'ΑΡΧΗ');
      }
      expect(
        routeStepSel(bus, 2, ix: _ix, from: _from, to: _to),
        isA<PlaceSel>(),
      );
    });

    test('the way out of the last station has no card to open', () {
      const out = [
        RouteStep(
          kind: StepKind.metro,
          line: 'M3',
          from: 'ΣΥΝΤΑΓΜΑ',
          to: 'Δ. ΠΛΑΚΕΝΤΙΑΣ',
          fromAt: _syn,
          toAt: _dpl,
          min: 20,
        ),
        RouteStep(
          kind: StepKind.walk,
          from: 'Δ. ΠΛΑΚΕΝΤΙΑΣ',
          to: 'Δ. ΠΛΑΚΕΝΤΙΑΣ',
          fromAt: _dpl,
          toAt: _dpl,
          min: 2,
          exit: true,
        ),
        RouteStep(
          kind: StepKind.walk,
          from: 'Δ. ΠΛΑΚΕΝΤΙΑΣ',
          to: '',
          fromAt: _dpl,
          min: 3,
        ),
      ];
      expect(
        routeStepSel(out, 1, ix: _ix, from: _from, to: _to, exits: _exits),
        isNull,
      );
    });

    test(
      'same-name stations at different places keep the tapped station\'s lines',
      () {
        const metroAt = (38.0200, 23.8100),
            tramAt = (37.9400, 23.7100),
            endAt = (37.9500, 23.7200);
        const steps = [
          RouteStep(
            kind: StepKind.metro,
            line: 'T6',
            from: 'Κέντρο',
            to: 'Πικροδάφνη',
            fromAt: tramAt,
            toAt: endAt,
            min: 10,
          ),
        ];
        final st = _station(
          routeStepSel(
            steps,
            0,
            ix: _ix,
            from: (label: 'a', pts: const [tramAt]),
            to: (label: 'b', pts: const [endAt]),
            stations: const [
              (name: 'ΚΕΝΤΡΟ', lat: 38.0200, lon: 23.8100, lines: ['M3']),
              (name: 'Κέντρο', lat: 37.9400, lon: 23.7100, lines: ['T6']),
            ],
          ),
        );
        expect(st.at, tramAt);
        expect(st.lines, ['T6']);
        expect(metroAt, isNot(tramAt));
      },
    );
  });

  testWidgets(
    'route screen: the explicit map action opens the station for its step',
    (t) async {
      debugLocale = greek;
      SharedPreferences.setMockInitialValues({});
      final store = AppStore(await SharedPreferences.getInstance());
      final api = Api(
        client: MockClient((_) async => http.Response('', 404)),
        cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
      );
      t.view.physicalSize = const Size(1080, 2600);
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
            home: RouteScreen(
              ix: _ix,
              steps: _trip,
              from: _from,
              to: _to,
              live: false,
            ),
          ),
        ),
      );
      await t.pump();

      Future<MapSel?> tap(Finder f) async {
        mapSel.value = null;
        await t.scrollUntilVisible(
          f,
          120,
          scrollable: find.byType(Scrollable).first,
        );
        await t.tap(f);
        await _settle(t);
        return mapSel.value;
      }

      expect(
        find.textContaining('Περπάτα ως τον σταθμό'),
        findsOneWidget,
      ); // not «ως τη στάση»
      for (final k in [0, 1, 2]) {
        final st = _station(await tap(find.byKey(ValueKey('routeStepMap$k'))));
        expect((st.focusLine, st.focusExit), ('M3', 'Μεγάλη Βρεταννία'));
      }
      // A rider reads the corridor's name, never its code; the station still opens on the code's corridor.
      expect(find.textContaining('PIRAIR'), findsNothing);
      for (final k in [3, 4]) {
        final st = _station(await tap(find.byKey(ValueKey('routeStepMap$k'))));
        expect((st.railId, st.focusLine), (_plakentias, 'PIRAIR'));
      }
      expect(
        await tap(find.byKey(const ValueKey('routeStepMap5'))),
        isA<PlaceSel>(),
      );
    },
  );
}
