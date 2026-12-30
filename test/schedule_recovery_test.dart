import 'dart:async';
import 'dart:convert';

import 'package:athens_transit/core/athens_time.dart';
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

Map<String, dynamic> _schedule(String departure) => {
  'directions': [
    {
      'direction': 0,
      'headsign': 'END',
      'departures': [
        {'t': departure},
      ],
    },
  ],
};

LineStatic _route(String line) => LineStatic(
  id: line,
  stops: const {
    'here': StopInfo(name: 'STOP', lat: 38, lon: 23.7),
    'end': StopInfo(name: 'END', lat: 38.01, lon: 23.7),
  },
  variants: const {
    'out': Variant(
      headsign: 'END',
      direction: 0,
      shape: [],
      stops: ['here', 'end'],
    ),
  },
);

http.Response _json(Object body) => http.Response(jsonEncode(body), 200);

void main() {
  test('an offline disk hit retries on recovery, with one request shared by callers', () async {
    final now = DateTime.utc(2026, 12, 18, 8);
    final day = athensDay(now);
    final answers = Completer<http.Response>();
    var hits = 0;
    var connected = false;
    final api = Api(
      cache: MemoryCache(),
      clockMs: () => now.millisecondsSinceEpoch,
      client: MockClient((r) async {
        if (!r.url.path.endsWith('/schedule')) return _json({});
        hits++;
        if (!connected) throw http.ClientException('offline', r.url);
        return answers.future;
      }),
    );
    final saved = _schedule('10:20');
    await api.writeSaved('sched_040_$day', saved);
    expect(await api.cachedSchedule('040'), saved);
    expect(await api.cachedSchedule('040'), saved);
    expect(api.net.value, isFalse);
    expect(hits, 1);

    connected = true;
    await api.status();
    final a = api.cachedSchedule('040');
    final b = api.cachedSchedule('040');
    expect(b, same(a));
    final fresh = _schedule('10:25');
    answers.complete(_json(fresh));
    expect(await a, fresh);
    expect(await api.cachedSchedule('040'), fresh);
    expect(hits, 2);
  });

  test(
    'a failed reconnect attempt respects backoff during partial connectivity',
    () async {
      var now = DateTime.utc(2026, 12, 18, 8);
      var hits = 0;
      final api = Api(
        cache: MemoryCache(),
        clockMs: () => now.millisecondsSinceEpoch,
        client: MockClient((r) async {
          if (!r.url.path.endsWith('/schedule')) return _json({});
          hits++;
          throw http.ClientException('schedule host unreachable', r.url);
        }),
      );

      expect(await api.cachedSchedule('040'), isNull);
      for (var i = 0; i < 4; i++) {
        await api.status();
        expect(await api.cachedSchedule('040'), isNull);
      }
      expect(hits, 2);
      now = now.add(const Duration(seconds: 30));
      expect(await api.cachedSchedule('040'), isNull);
      expect(hits, 3);
    },
  );

  test('a successful schedule is kept for 60 s, then refreshed', () async {
    var now = DateTime.utc(2026, 12, 18, 8);
    var hits = 0;
    final api = Api(
      cache: MemoryCache(),
      clockMs: () => now.millisecondsSinceEpoch,
      client: MockClient((r) async {
        if (!r.url.path.endsWith('/schedule')) return _json({});
        hits++;
        return _json(_schedule(hits == 1 ? '10:20' : '10:25'));
      }),
    );
    final first = await api.cachedSchedule('040');
    expect(hits, 1);
    now = now.add(const Duration(seconds: 59));
    expect(await api.cachedSchedule('040'), same(first));
    expect(hits, 1, reason: 'still inside the 60 s TTL');
    now = now.add(const Duration(seconds: 1));
    final second = await api.cachedSchedule('040');
    expect(hits, 2, reason: 'refreshed at 60 s');
    expect(second, isNot(same(first)));
    expect(second, _schedule('10:25'));
  });

  test('a stop preserves today through 503, drops explicit expiry and keeps the service day past midnight', () async {
    var now = DateTime.utc(2026, 12, 18, 21, 28);
    Map<String, dynamic> schedule = _schedule('23:55');
    var status = 200;
    var hits = 0;
    final api = Api(
      cache: MemoryCache(),
      clockMs: () => now.millisecondsSinceEpoch,
      client: MockClient((r) async {
        if (r.url.path.endsWith('/schedule')) {
          hits++;
          return http.Response(jsonEncode(schedule), status);
        }
        return http.Response('{}', 404);
      }),
    );
    final hub = LiveHub(api, clockMs: () => now.millisecondsSinceEpoch);
    addTearDown(hub.dispose);
    hub.statics['040'] = _route('040');
    final board = StopBoard(
      hub,
      name: 'STOP',
      lat: 38,
      lon: 23.7,
      selected: ['040'],
    );

    await board.load();
    expect(board.planned.single.etas, [27 * 60]);

    now = now.add(const Duration(minutes: 10));
    status = 503;
    await board.load();
    expect(board.planned.single.etas, [17 * 60]);

    now = now.add(const Duration(seconds: 30));
    status = 200;
    schedule = {'date': athensDay(now), 'expired': true};
    await board.load();
    expect(board.planned, isEmpty);

    now = now.add(const Duration(minutes: 10));
    schedule = _schedule(
      '24:20',
    ); // Undated responses still belong to the day they were fetched.
    await board.load();
    expect(board.planned, hasLength(1));

    now = DateTime.utc(2026, 12, 18, 22);
    expect(board.planned.single.etas, [20 * 60]);
    schedule = {'date': athensDay(now), ..._schedule('00:20')};
    await board.load();
    expect(board.planned.single.etas, [20 * 60]);
    expect(hits, 5);
  });

  test('a partial set of empty GPS tiles cannot confirm no buses', () async {
    final now = DateTime.utc(2026, 12, 18, 8).millisecondsSinceEpoch;
    final tiles = <String>{};
    var complete = false;
    final api = Api(
      cache: MemoryCache(),
      tileTtlMs: 0,
      client: MockClient((r) async {
        final path = r.url.path;
        if (path.contains('/vehicles/tiles/')) {
          tiles.add(path);
          if (!complete && path == tiles.first) return http.Response('{}', 503);
          return _json({
            'updated_at': now ~/ 1000,
            'next_update_at': now ~/ 1000 + 30,
            'vehicles': [],
          });
        }
        return http.Response('{}', 404);
      }),
    );
    final hub = LiveHub(api, clockMs: () => now);
    addTearDown(hub.dispose);
    hub.statics['040'] = _route('040');
    final board = StopBoard(
      hub,
      name: 'STOP',
      lat: 38,
      lon: 23.7,
      selected: ['040'],
    );
    await board.load();
    expect(tiles, hasLength(9));
    expect(api.net.value, isTrue);
    expect(board.displayArrivals, isEmpty);
    expect(board.hasLiveCoverage, isFalse);
    expect(board.hasArrivalCoverage, isFalse);

    complete = true;
    await board.load();
    expect(board.hasLiveCoverage, isTrue);
    expect(
      board.hasArrivalCoverage,
      isFalse,
    ); // Today's timetable is still unavailable.
  });

  testWidgets(
    'open stop detail shows its timetable on the first refresh after reconnect',
    (t) async {
      final now = DateTime.utc(2026, 12, 18, 8);
      var connected = false;
      var hits = 0;
      final api = Api(
        cache: MemoryCache(),
        clockMs: () => now.millisecondsSinceEpoch,
        client: MockClient((r) async {
          if (r.url.path.endsWith('/schedule')) {
            hits++;
            if (connected) return _json(_schedule('10:20'));
          } else if (connected) {
            return http.Response('{}', 404);
          }
          throw http.ClientException('offline', r.url);
        }),
      );
      final hub = LiveHub(api, clockMs: () => now.millisecondsSinceEpoch);
      addTearDown(hub.dispose);
      hub.statics['040'] = _route('040');
      SharedPreferences.setMockInitialValues({});
      final store = AppStore(await SharedPreferences.getInstance());
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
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
            home: Scaffold(
              body: StopPanel(
                stop: const StopRef(
                  name: 'STOP',
                  lat: 38,
                  lon: 23.7,
                  lines: ['040'],
                ),
                scroll: scroll,
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('No arrival data'), findsOneWidget);
      expect(hits, 1);

      connected = true;
      await t.pump(const Duration(seconds: 30));
      await t.pumpAndSettle();
      expect(hits, 2);
      expect(find.text('→ End'), findsOneWidget);
    },
  );
}
