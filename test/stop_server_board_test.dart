// F2: the stop card wakes the backend's own stop board (/v1/stops/{id}): a short cache, a 2 s retry while the
// backend is warming or refreshing (at most 3 in a row), a 20 s refresh, and the local arrivals as fallback.
import 'dart:async';
import 'dart:convert';

import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/core/eta.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/stop_board.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_cache.dart';

const _nowS = 1791187852;
const _stopId = '40054';
const _loading = 'Φόρτωση αφίξεων…';

Map<String, Object?> _arrival({
  String line = '040',
  String vehicle = 'S1',
  int etaS = 120,
  int nowS = _nowS,
  String source = 'live',
  int? distanceM = 100,
}) => {
  'line': line,
  'headsign': 'ΑΡΧΗ - ΤΕΛΟΣ',
  'variant': 'v1',
  'vehicle': source == 'live' ? vehicle : '',
  'eta_s': etaS,
  'at': nowS + etaS,
  'delay_s': 0,
  'position_at': source == 'live' ? nowS : 0,
  'source': source,
  'trip_id': null,
  'scheduled': null,
  'stops_away': source == 'live' ? 1 : null,
  'distance_m': distanceM,
};

Map<String, Object?> _board({
  List<Map<String, Object?>> arrivals = const [],
  bool warming = false,
  bool refreshing = false,
  int nowS = _nowS,
}) => {
  'stop': {'id': _stopId, 'name': 'ΣΤΑΣΗ', 'lat': 38, 'lon': 23.7},
  'lines': ['040'],
  'arrivals': arrivals,
  'usual': [],
  'warming': warming,
  'refreshing': refreshing,
  'updated_at': nowS,
};

http.Response _json(Object body) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  tearDown(() => debugLocale = null);

  test('ServerArrival.toArrival drops arrivals more than 60 s past at and keeps the edge at 0', () {
    ServerArrival at(int at) => ServerArrival(
      line: '040', variant: 'v1', headsign: 'H', vehicle: 'V', etaS: 0, at: at, source: 'live', stopsAway: 1, distanceM: 10,
    );
    expect(at(1000 - 61).toArrival(1000), isNull);
    final edge = at(1000 - 60).toArrival(1000);
    expect(edge, isNotNull);
    expect(edge!.etaS, 0);
    expect(at(1000 + 30).toArrival(1000)!.etaS, 30);
    expect(ServerArrival(line: '040', variant: 'v1', headsign: 'H', vehicle: '', etaS: 0, at: 2000, source: 'schedule').toArrival(1000), isNull);
  });

  test('parseServerStopBoard reads distance_m; atStop needs one stop left within 50 m', () {
    final board = parseServerStopBoard(_board(arrivals: [
      _arrival(vehicle: 'A', distanceM: 50),
      _arrival(vehicle: 'B', distanceM: 51),
      _arrival(vehicle: 'C', distanceM: null),
      _arrival(vehicle: 'E', distanceM: 10),
    ]))!;
    final byVehicle = {for (final a in board.arrivals) a.vehicle: a};
    expect([byVehicle['A']!.distanceM, byVehicle['B']!.distanceM, byVehicle['C']!.distanceM, byVehicle['E']!.distanceM], [50, 51, null, 10]);
    expect(byVehicle['A']!.toArrival(_nowS)!.atStop, isTrue);
    expect(byVehicle['B']!.toArrival(_nowS)!.atStop, isFalse);
    expect(byVehicle['C']!.toArrival(_nowS)!.atStop, isFalse);
    expect(byVehicle['E']!.toArrival(_nowS)!.atStop, isTrue);
  });

  test('mergeArrivals keeps the server distance_m and atStop for a matching local bus', () {
    Arrival a(String id, {int? distanceM}) => Arrival(
      line: '040', variant: 'v1', headsign: 'H', vehicleId: id, etaS: 100, stopsLeft: 1, delayS: null, positionAt: 1000, distanceM: distanceM,
    );
    final merged = mergeArrivals([a('S1', distanceM: 20)], [a('S1'), a('S2')]);
    final s1 = merged.firstWhere((x) => x.vehicleId == 'S1');
    expect(s1.distanceM, 20);
    expect(s1.atStop, isTrue);
    expect(merged.firstWhere((x) => x.vehicleId == 'S2').atStop, isFalse);
  });

  testWidgets('stopBoard times out after 10 s and returns null', (t) async {
    final client = MockClient((_) => Completer<http.Response>().future);
    final api = Api(client: client, cache: MemoryCache(), clockMs: () => _nowS * 1000);
    var done = false;
    final pending = api.stopBoard(_stopId).then((b) {
      done = true;
      return b;
    });
    await t.pump(const Duration(seconds: 9));
    expect(done, isFalse, reason: 'still waiting at 9 s');
    await t.pump(const Duration(seconds: 1));
    expect(await pending, isNull);
  });

  test('stopBoard parses live arrivals and caches a settled board for 15 s; pending boards are not cached', () async {
    var clock = 1000000;
    var calls = 0;
    final client = MockClient((r) async {
      if (r.url.path.endsWith('/v1/stops/$_stopId')) {
        calls++;
        if (calls == 1) {
          return _json(_board(arrivals: [_arrival(), _arrival(source: 'schedule')]));
        }
        if (calls == 2) return _json(_board(warming: true));
        return _json(_board(refreshing: true));
      }
      return http.Response('', 404);
    });
    final api = Api(client: client, cache: MemoryCache(), clockMs: () => clock);

    final first = await api.stopBoard(_stopId);
    expect(first, isNotNull);
    expect(first!.arrivals, hasLength(2));
    expect(first.arrivals.first.line, '040');
    expect(first.arrivals.first.vehicle, 'S1');
    expect(first.arrivals.first.etaS, 120);
    expect(first.arrivals.first.at, _nowS + 120);
    expect(first.warming, isFalse);
    expect(first.refreshing, isFalse);
    expect(first.updatedAt, _nowS);
    expect(calls, 1);

    clock += 14999;
    await api.stopBoard(_stopId);
    expect(calls, 1, reason: 'a settled board is served from cache for 15 s');

    clock += 1;
    final warming = await api.stopBoard(_stopId);
    expect(calls, 2);
    expect(warming!.warming, isTrue);
    final refreshing = await api.stopBoard(_stopId);
    expect(calls, 3, reason: 'a warming board has TTL 0');
    expect(refreshing!.refreshing, isTrue);
    await api.stopBoard(_stopId);
    expect(calls, 4, reason: 'a refreshing board has TTL 0');
  });

  test('stopBoard returns null on a failed or malformed answer and does not cache it', () async {
    var calls = 0;
    final client = MockClient((r) async {
      calls++;
      if (calls == 1) return http.Response('', 503);
      if (calls == 2) return _json({'nope': true});
      return _json(_board(arrivals: [_arrival()]));
    });
    final api = Api(client: client, cache: MemoryCache(), clockMs: () => 1000000);
    expect(await api.stopBoard(_stopId), isNull);
    expect(await api.stopBoard(_stopId), isNull);
    expect(await api.stopBoard(_stopId), isNotNull);
    expect(calls, 3);
  });

  test('StopBoard merges the server board with local arrivals, dedupes the same bus and stays empty when offline', () async {
    const now = 10000;
    final api = Api(
      client: MockClient((r) async {
        if (r.url.path.endsWith('/trips.json')) {
          return _json({
            's': [
              ['ΣΤΑΣΗ', 38.0, 23.7, _stopId],
            ],
            'l': {
              '040': {'v1': [0, 1]},
            },
            'v': 't',
          });
        }
        if (r.url.path.endsWith('/v1/stops/$_stopId')) {
          return _json(_board(
            arrivals: [
              _arrival(vehicle: 'S1', etaS: 180, nowS: now),
              _arrival(vehicle: 'S3', etaS: 240, nowS: now),
            ],
            nowS: now,
          ));
        }
        return http.Response('', 404);
      }),
      cache: MemoryCache(),
    );
    final hub = LiveHub(api, clockMs: () => now * 1000);
    addTearDown(hub.dispose);
    hub.statics['040'] = LineStatic(id: '040', variants: {
      'v1': const Variant(headsign: 'ΑΡΧΗ - ΤΕΛΟΣ', direction: 0, shape: [(38, 23.7), (38.01, 23.7)], stops: [_stopId, 'end']),
    }, stops: const {
      _stopId: StopInfo(name: 'ΣΤΑΣΗ', lat: 38, lon: 23.7),
      'end': StopInfo(name: 'ΤΕΛΟΣ', lat: 38.01, lon: 23.7),
    });
    hub.lives['040'] = LineLive(line: '040', updatedAt: now, nextUpdateAt: now + 30, vehicles: const [
      Vehicle(id: 'S1', lat: 38, lon: 23.7, positionAt: now, variant: 'v1', nextStopId: _stopId, alongM: 0),
      Vehicle(id: 'S2', lat: 38, lon: 23.7, positionAt: now, variant: 'v1', nextStopId: _stopId, alongM: 0),
    ]);
    final board = StopBoard(hub, name: 'ΣΤΑΣΗ', lat: 38, lon: 23.7, selected: ['040'], stopId: _stopId);
    await board.load();
    expect(board.lines, ['040']);
    final vehicles = board.arrivals.map((a) => a.vehicleId).toList();
    expect(vehicles, ['S2', 'S1', 'S3'], reason: 'server S1 wins over the same local bus; S3 and local S2 stay');
    expect(board.arrivals.firstWhere((a) => a.vehicleId == 'S1').etaS, 180);
    hub.offline.add('040');
    expect(board.arrivals, isEmpty, reason: 'offline never counts down stale fixes');
  });

  group('StopPanel server board', () {
    Future<Api> pump(
      WidgetTester t,
      MockClient client, {
      int Function()? clockMs,
      List<String> myLines = const [],
      LineStatic? lineStatic,
      LineLive? lineLive,
    }) async {
      debugLocale = greek;
      addTearDown(() => debugLocale = null);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = AppStore(prefs, city: City.athens);
      for (final l in myLines) {
        store.toggleMyLine(l);
      }
      final api = Api(client: client, cache: MemoryCache(), clockMs: clockMs);
      final hub = LiveHub(api, clockMs: clockMs);
      if (lineStatic != null) hub.statics['040'] = lineStatic;
      if (lineLive != null) hub.lives['040'] = lineLive;
      addTearDown(hub.dispose);
      await t.binding.setSurfaceSize(const Size(400, 1200));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(Deps(
        store: store,
        live: hub,
        api: api,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          locale: greek,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: StopPanel(
              stop: const StopRef(name: 'ΣΤΑΣΗ', lat: 38, lon: 23.7, lines: ['040'], stopId: _stopId),
              scroll: ScrollController(),
            ),
          ),
        ),
      ));
      await t.pump();
      await t.pump();
      return api;
    }

    MockClient serverBoard(Future<http.Response> Function(int call) answer, List<int> calls) => MockClient((r) async {
      if (r.url.path.endsWith('/v1/stops/$_stopId')) {
        calls.add(calls.length + 1);
        return answer(calls.length);
      }
      return http.Response('', 404);
    });

    testWidgets('shows a server OASA arrival that the local line poll has not matched', (t) async {
      final calls = <int>[];
      await pump(
        t,
        serverBoard(
          (n) async => _json(_board(arrivals: [_arrival()])),
          calls,
        ),
        clockMs: () => _nowS * 1000,
      );
      expect(calls, [1]);
      expect(find.byType(ArrivalRow), findsOneWidget);
      expect(find.text('2′'), findsOneWidget);
    });

    testWidgets('shows «στη στάση» for a live arrival at the stop (next stop, within 50 m)', (t) async {
      final calls = <int>[];
      await pump(
        t,
        serverBoard(
          (n) async => _json(_board(arrivals: [_arrival(etaS: 120, distanceM: 30)])),
          calls,
        ),
        clockMs: () => _nowS * 1000,
      );
      expect(calls, [1]);
      expect(find.byType(ArrivalRow), findsOneWidget);
      expect(find.text('στη στάση'), findsOneWidget);
      expect(find.text('2′'), findsNothing);
    });

    testWidgets('ArrivalRow renders «at the stop» once in English BoardPlate with word sizing and no overflow', (t) async {
      t.view.physicalSize = const Size(360, 800);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final api = Api(client: MockClient((_) async => http.Response('', 404)), cache: MemoryCache(), clockMs: () => _nowS * 1000);
      final live = LiveHub(api, clockMs: () => _nowS * 1000);
      addTearDown(live.dispose);
      const arrival = Arrival(
        line: '040',
        variant: 'v1',
        headsign: 'ΣΥΝΤΑΓΜΑ',
        vehicleId: 'B1',
        etaS: 120,
        stopsLeft: 1,
        delayS: 0,
        positionAt: _nowS,
        distanceM: 30,
      );
      await t.pumpWidget(
        Deps(
          store: AppStore(prefs),
          live: live,
          api: api,
          child: MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: buildTheme(Brightness.light),
            home: const Scaffold(
              body: Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: ArrivalRow(first: arrival, big: true),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('at the stop'), findsOneWidget);
      expect(find.text('on time'), findsOneWidget);
      final plateText = t.widget<Text>(find.descendant(of: find.byType(BoardPlate), matching: find.text('at the stop')));
      expect(plateText.style!.fontSize, 19);
    });

    testWidgets('falls back to local arrivals when the server board fails', (t) async {
      final calls = <int>[];
      final st = LineStatic.fromJson({
        'id': '040',
        'variants': {
          'v1': {'headsign': 'ΑΡΧΗ - ΤΕΛΟΣ', 'direction': 0, 'shape': [[38, 23.7], [38.01, 23.7]], 'stops': [_stopId, 'end']},
        },
        'stops': {
          _stopId: {'name': 'ΣΤΑΣΗ', 'lat': 38, 'lon': 23.7},
          'end': {'name': 'ΤΕΛΟΣ', 'lat': 38.01, 'lon': 23.7},
        },
      });
      final live = LineLive.fromJson({
        'line': '040',
        'updated_at': _nowS,
        'vehicles': [
          {'id': 'L1', 'lat': 38, 'lon': 23.7, 'position_at': _nowS, 'variant': 'v1', 'next_stop_id': _stopId, 'speed': 4.2},
        ],
      });
      await pump(
        t,
        serverBoard((n) async => http.Response('', 503), calls),
        clockMs: () => _nowS * 1000,
        myLines: const ['040'],
        lineStatic: st,
        lineLive: live,
      );
      expect(calls, [1]);
      expect(find.byType(ArrivalRow), findsOneWidget);
      expect(find.text(_loading), findsNothing);
    });

    testWidgets('warming with no arrivals shows the loading indicator instead of the empty note', (t) async {
      final calls = <int>[];
      await pump(
        t,
        serverBoard((n) async => _json(_board(warming: true)), calls),
        clockMs: () => _nowS * 1000,
      );
      expect(calls, [1]);
      expect(find.text(_loading), findsOneWidget);
      expect(find.text('Κανένα λεωφορείο με GPS δεν έρχεται τώρα.'), findsNothing);
    });

    testWidgets('warming retries in 2 s and recovers; three quick retries then 20 s', (t) async {
      final calls = <int>[];
      var clock = _nowS * 1000;
      await pump(
        t,
        serverBoard(
          (n) async => n <= 2 ? _json(_board(warming: true)) : _json(_board(arrivals: [_arrival()])),
          calls,
        ),
        clockMs: () => clock,
      );
      expect(calls, [1]);
      expect(find.text(_loading), findsOneWidget);
      clock += 2000;
      await t.pump(const Duration(seconds: 2));
      await t.pump();
      expect(calls, [1, 2]);
      expect(find.text(_loading), findsOneWidget);
      clock += 2000;
      await t.pump(const Duration(seconds: 2));
      await t.pump();
      expect(calls, [1, 2, 3]);
      expect(find.byType(ArrivalRow), findsOneWidget);
      expect(find.text('2′'), findsOneWidget);
    });

    testWidgets('warming stops quick retries after 3 in a row and waits 20 s', (t) async {
      final calls = <int>[];
      var clock = _nowS * 1000;
      await pump(
        t,
        serverBoard((n) async => _json(_board(warming: true)), calls),
        clockMs: () => clock,
      );
      expect(calls, [1]);
      for (var k = 0; k < 3; k++) {
        clock += 2000;
        await t.pump(const Duration(seconds: 2));
        await t.pump();
      }
      expect(calls, [1, 2, 3, 4]);
      clock += 2000;
      await t.pump(const Duration(seconds: 2));
      await t.pump();
      expect(calls, [1, 2, 3, 4], reason: 'no fourth quick retry');
      clock += 17000;
      await t.pump(const Duration(seconds: 17));
      await t.pump();
      expect(calls, [1, 2, 3, 4]);
      clock += 1000;
      await t.pump(const Duration(seconds: 1));
      await t.pump();
      expect(calls, [1, 2, 3, 4, 5], reason: 'normal 20 s interval resumes');
    });

    testWidgets('a settled board refreshes every 20 s', (t) async {
      final calls = <int>[];
      var clock = _nowS * 1000;
      await pump(
        t,
        serverBoard(
          (n) async => _json(_board(arrivals: [_arrival(etaS: n == 1 ? 120 : 300, nowS: clock ~/ 1000)])),
          calls,
        ),
        clockMs: () => clock,
      );
      expect(calls, [1]);
      clock += 19000;
      await t.pump(const Duration(seconds: 19));
      await t.pump();
      expect(calls, [1]);
      clock += 1000;
      await t.pump(const Duration(seconds: 1));
      await t.pump();
      expect(calls, [1, 2]);
      expect(find.text('5′'), findsOneWidget);
    });
  });
}
