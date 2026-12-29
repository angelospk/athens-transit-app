// #104: a step of the route screen opens the board of its stop in place (the lines that pass and their next
// minutes, asked again every 30 s while it is open) instead of leaving the route for the stop's screen. The
// board's link is the full stop card, on the map, as a step tap opened it before.
import 'dart:convert';

import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_sel.dart' show PlanEnd, StopSel, mapSel;
import 'package:athens_transit/ui/route_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_cache.dart';

const _now = 1791187852;
const _stopId = '100';
const Pt _start = (37.9755, 23.7355),
    _depot = (37.9810, 23.7310),
    _end = (38.0734, 23.8082);

final PlanEnd _from = (label: 'Σύνταγμα', pts: const [_start]);
final PlanEnd _to = (label: 'Κηφισιά', pts: const [_end]);

// The stop index knows the boarding stop of the ride: its id and its lines.
final _ix = TripIndex.fromJson({
  'v': 'test',
  's': [
    ['ΑΡΧΗ', 37.9810, 23.7310, _stopId],
  ],
  'l': {
    '040': {
      '040-out': [0],
    },
  },
});

const _steps = [
  RouteStep(kind: StepKind.walk, from: '', to: 'ΑΡΧΗ', toAt: _depot, min: 4),
  RouteStep(
    kind: StepKind.bus,
    line: '040',
    from: 'ΑΡΧΗ',
    to: 'ΤΕΛΟΣ',
    toward: 'ΤΕΛΟΣ',
    fromStop: 'oasa:$_stopId',
    fromAt: _depot,
    toAt: (37.9900, 23.7400),
    stops: 3,
    min: 8,
  ),
  RouteStep(
    kind: StepKind.walk,
    from: 'ΤΕΛΟΣ',
    to: '',
    fromAt: (37.9900, 23.7400),
    min: 3,
  ),
];

// A ride, the way out of its station, a street walk and a bus: the way out must keep its station, not
// open the bus's stop because a bus follows it.
const _metroToBus = [
  RouteStep(
    kind: StepKind.metro,
    line: 'M2',
    from: 'ΣΥΝΤΑΓΜΑ',
    to: 'ΟΜΟΝΟΙΑ',
    fromAt: _start,
    toAt: _depot,
    min: 4,
    wait: 2,
  ),
  RouteStep(
    kind: StepKind.walk,
    from: 'ΟΜΟΝΟΙΑ',
    to: 'ΟΜΟΝΟΙΑ',
    fromAt: _depot,
    toAt: _depot,
    min: 2,
    exit: true,
  ),
  RouteStep(kind: StepKind.walk, from: '', to: 'ΑΡΧΗ', toAt: _depot, min: 4),
  RouteStep(
    kind: StepKind.bus,
    line: '040',
    from: 'ΑΡΧΗ',
    to: 'ΤΕΛΟΣ',
    toward: 'ΤΕΛΟΣ',
    fromStop: 'oasa:$_stopId',
    fromAt: _depot,
    toAt: (37.9900, 23.7400),
    stops: 3,
    min: 8,
  ),
];

http.Response _json(Object body) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, Object?> _board() => {
  'stop': {'id': _stopId, 'name': 'ΑΡΧΗ', 'lat': 37.981, 'lon': 23.731},
  'lines': ['040'],
  'arrivals': [
    {
      'line': '040',
      'headsign': 'ΤΕΛΟΣ',
      'vehicle': 'S1',
      'eta_s': 120,
      'at': _now + 120,
      'delay_s': 0,
      'source': 'live',
      'position_at': _now,
    },
  ],
  'usual': [],
  'warming': false,
  'refreshing': false,
  'updated_at': _now,
};

/// Mounts the route screen and returns its live hub (the boarding stop's line data is staged on it).
/// [clock] is the app's clock in seconds: moving it forwards also ages the API's caches.
Future<LiveHub> _mount(
  WidgetTester t,
  int Function() clock,
  List<int> boards, {
  List<RouteStep> steps = _steps,
}) async {
  SharedPreferences.setMockInitialValues({});
  final api = Api(
    client: MockClient((req) async {
      if (req.url.path == '/v1/stops/$_stopId') {
        boards.add(1);
        return _json(_board());
      }
      return http.Response('', 404);
    }),
    cache: MemoryCache(),
    clockMs: () => clock() * 1000,
  );
  final hub = LiveHub(api, clockMs: () => clock() * 1000);
  addTearDown(hub.dispose);
  hub.statics['040'] = LineStatic(
    id: '040',
    variants: {
      '040-out': const Variant(
        headsign: 'ΤΕΛΟΣ',
        direction: 0,
        shape: [(37.981, 23.731), (37.99, 23.74)],
        stops: [_stopId, 'end'],
      ),
    },
    stops: const {
      _stopId: StopInfo(name: 'ΑΡΧΗ', lat: 37.981, lon: 23.731),
      'end': StopInfo(name: 'ΤΕΛΟΣ', lat: 37.99, lon: 23.74),
    },
  );
  final store = AppStore(await SharedPreferences.getInstance());
  addTearDown(store.dispose);
  t.view.physicalSize = const Size(1080, 2600);
  t.view.devicePixelRatio = 2.75;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    Deps(
      api: api,
      live: hub,
      store: store,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: RouteScreen(
          ix: _ix,
          steps: steps,
          from: _from,
          to: _to,
          live: true,
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  return hub;
}

Future<void> _dispose(WidgetTester t) async {
  await t.pumpWidget(const SizedBox.shrink());
  await t.pump();
}

void main() {
  setUp(() => mapSel.value = null);
  tearDown(() => mapSel.value = null);

  testWidgets(
    'a step tap opens its stop\'s board in place, a second tap closes it',
    (t) async {
      var now = _now;
      await _mount(t, () => now, []);
      const board = ValueKey('routeInlineBoard');
      expect(find.byKey(board), findsNothing);
      expect(
        find.byIcon(Icons.expand_more),
        findsOneWidget,
        reason:
            'only the ride step owns the stop dropdown (no double dropdown)',
      );

      await t.tap(find.byKey(const ValueKey('routeStepTap1')));
      await t.pumpAndSettle();
      expect(find.byKey(board), findsOneWidget);
      expect(find.text('Next arrivals'), findsOneWidget);
      expect(find.text('Updates every 30 s'), findsOneWidget);
      expect(find.text('Stop card ›'), findsOneWidget);
      // The lines and their next minutes.
      expect(
        find.descendant(of: find.byKey(board), matching: find.text('040')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byKey(board), matching: find.text('2′')),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.expand_less), findsOneWidget);

      await t.tap(find.byKey(const ValueKey('routeStepTap1')));
      await t.pumpAndSettle();
      expect(find.byKey(board), findsNothing);
      await _dispose(t);
    },
  );

  testWidgets('the open board asks its stop again every 30 s', (t) async {
    var now = _now;
    final boards = <int>[];
    await _mount(t, () => now, boards);
    expect(boards, isEmpty, reason: 'nothing is asked before the board opens');
    await t.tap(find.byKey(const ValueKey('routeStepTap1')));
    await t.pumpAndSettle();
    expect(boards, hasLength(1));
    now += 30;
    await t.pump(const Duration(seconds: 30));
    await t.pumpAndSettle();
    expect(boards, hasLength(2), reason: 'the open board refreshes every 30 s');
    now += 30;
    await t.pump(const Duration(seconds: 30));
    await t.pumpAndSettle();
    expect(boards, hasLength(3));
    await _dispose(t);
  });

  testWidgets(
    'the board\'s link opens the full stop card and its own taps do not close it',
    (t) async {
      var now = _now;
      await _mount(t, () => now, []);
      const board = ValueKey('routeInlineBoard');
      await t.tap(find.byKey(const ValueKey('routeStepTap1')));
      await t.pumpAndSettle();
      // A tap on the board's own text is the board's, not the step's: the step stays open.
      await t.tap(find.text('Updates every 30 s'));
      await t.pumpAndSettle();
      expect(find.byKey(board), findsOneWidget);

      await t.tap(find.byKey(const ValueKey('routeInlineBoardCard')));
      await t.pumpAndSettle();
      final sel = mapSel.value;
      expect(sel, isA<StopSel>(), reason: 'the full stop card, on the map');
      expect((sel! as StopSel).stop.name, 'ΑΡΧΗ');
      expect((sel as StopSel).stop.stopId, _stopId);
      await _dispose(t);
    },
  );

  testWidgets(
    'the boarding walk previews the leg and offers a separate stop-card action',
    (t) async {
      var now = _now;
      await _mount(t, () => now, []);
      await t.tap(find.byKey(const ValueKey('routeStepTap0')));
      await t.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('routeInlineBoard')),
        findsNothing,
        reason: 'no double dropdown on walk step',
      );
      expect(mapSel.value, isNull);
      await t.tap(find.byKey(const ValueKey('routeStepMap0')));
      await t.pumpAndSettle();
      expect(mapSel.value, isA<StopSel>());
      expect((mapSel.value! as StopSel).stop.stopId, _stopId);
      await _dispose(t);
    },
  );

  test(
    'a station step has no stop board: it keeps opening its station on the map',
    () {
      const station = [
        RouteStep(
          kind: StepKind.walk,
          from: '',
          to: 'ΣΥΝΤΑΓΜΑ',
          toAt: _start,
          min: 4,
        ),
        RouteStep(
          kind: StepKind.metro,
          line: 'M3',
          from: 'ΣΥΝΤΑΓΜΑ',
          to: 'ΚΗΦΙΣΙΑ',
          fromAt: _start,
          toAt: _end,
          min: 20,
        ),
      ];
      for (var k = 0; k < station.length; k++) {
        expect(boardOfStep(_ix, station, k), isNull, reason: 'step $k');
      }
      expect(
        boardOfStep(_ix, _steps, 0),
        isNull,
        reason:
            'walk ending at the next ride boarding stop has no duplicate board',
      );
      expect(boardOfStep(_ix, _steps, 1)?.stopId, _stopId);
      expect(
        boardOfStep(_ix, _steps, 2),
        isNull,
        reason: 'the walk to the trip\'s end',
      );
    },
  );

  test('the way out of a station has no card, even when a bus follows it', () {
    // A train, the way out, a street walk and a bus: the way out is still the station's step.
    expect(boardOfStep(_ix, _metroToBus, 0), isNull, reason: 'the ride');
    expect(
      boardOfStep(_ix, _metroToBus, 1),
      isNull,
      reason: 'the way out of the station',
    );
    expect(
      boardOfStep(_ix, _metroToBus, 2),
      isNull,
      reason:
          'walk ending at the next bus boarding stop has no duplicate board',
    );
    expect(
      boardOfStep(_ix, _metroToBus, 3)?.stopId,
      _stopId,
      reason: 'the bus',
    );
    expect(routeStepSel(_metroToBus, 1, ix: _ix, from: _from, to: _to), isNull);
  });

  testWidgets('the way out stays on the trip steps without opening a board', (
    t,
  ) async {
    var now = _now;
    await _mount(t, () => now, [], steps: _metroToBus);
    const board = ValueKey('routeInlineBoard');
    await t.tap(find.byKey(const ValueKey('routeStepTap1')));
    await t.pumpAndSettle();
    expect(find.byKey(board), findsNothing);
    expect(mapSel.value, isNull);
    // The bus after it still opens its own stop's board in place.
    mapSel.value = null;
    final bus = find.byKey(const ValueKey('routeStepTap3'));
    await t.ensureVisible(bus);
    await t.tap(bus);
    await t.pumpAndSettle();
    expect(find.byKey(board), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(board), matching: find.text('040')),
      findsOneWidget,
    );
    await _dispose(t);
  });
}
