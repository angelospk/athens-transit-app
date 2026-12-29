// Parity with web afe7ee3 / 6c61133: the line card's rider stop shows the same arrival range, «~N′» and
// «στην αφετηρία» state as the stop card, from the stop's server board, gated to Athens.
import 'dart:convert';

import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/line_panel.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_cache.dart';

const _nowS = 1798322400; // the fixture's updated_at
const _stopId = '590023';

final _line = {
  'id': '171',
  'variants': {
    '3897': {
      'headsign': 'ΒΑΡΚΙΖΑ',
      'direction': 0,
      'stops': [_stopId, '590024', '590025'],
    },
  },
  'stops': {
    _stopId: {'name': 'ΣΤ. ΑΡΓΥΡΟΥΠΟΛΗ', 'lat': 37.90289, 'lon': 23.74566},
    '590024': {'name': 'ΔΗΜΑΡΧΕΙΟ', 'lat': 37.90600, 'lon': 23.74800},
    '590025': {'name': 'ΒΑΡΚΙΖΑ', 'lat': 37.91000, 'lon': 23.75200},
  },
};

Map<String, Object?> _row({
  required int etaS,
  int? lowS,
  int? highS,
  bool waiting = false,
}) => {
  'line': '171',
  'headsign': 'ΒΑΡΚΙΖΑ',
  'variant': '3897',
  'vehicle': 'V1',
  'eta_s': etaS,
  'at': _nowS + etaS,
  'delay_s': 0,
  'position_at': _nowS - 10,
  'source': 'live',
  'trip_id': 'T1',
  'scheduled': _nowS + etaS,
  'stops_away': 4,
  'distance_m': 1200,
  if (lowS != null) 'at_low': _nowS + lowS,
  if (highS != null) 'at_high': _nowS + highS,
  if (waiting) 'waiting': true,
};

Map<String, Object?> _board(Map<String, Object?> row) => {
  'stop': {
    'id': _stopId,
    'name': 'ΣΤ. ΑΡΓΥΡΟΥΠΟΛΗ',
    'lat': 37.90289,
    'lon': 23.74566,
    'code': '1234',
  },
  'lines': ['171'],
  'updated_at': _nowS,
  'warming': false,
  'arrivals': [row],
};

Future<void> _settle(WidgetTester t, bool Function() done) async {
  for (var i = 0; i < 80 && !done(); i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await t.pump();
  }
}

Future<void> _pump(
  WidgetTester t, {
  required Map<String, Object?> board,
  City city = City.athens,
  bool cachedBoard = false,
}) async {
  debugLocale = greek;
  t.view.physicalSize = const Size(1080, 3000);
  t.view.devicePixelRatio = 2.5;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final cache = MemoryCache();
  if (cachedBoard) await cache.write('stop_$_stopId', board);
  final client = MockClient((r) async {
    const json = {'content-type': 'application/json; charset=utf-8'};
    final path = r.url.path;
    if (path.endsWith('/lines.json')) {
      return http.Response(
        jsonEncode({
          'lines': [
            {
              'id': '171',
              'name': 'ΑΡΓΥΡΟΥΠΟΛΗ - ΒΑΡΚΙΖΑ',
              'color': '#153ce0',
              'text_color': '#ffffff',
              'kind': 'bus',
            },
          ],
        }),
        200,
        headers: json,
      );
    }
    if (path.endsWith('/lines/171.json'))
      return http.Response(jsonEncode(_line), 200, headers: json);
    if (path == '/v1/lines/171') {
      return http.Response(
        jsonEncode({
          'line': 'oasa:171',
          'updated_at': _nowS,
          'next_update_at': _nowS + 30,
          'vehicles': [],
        }),
        200,
        headers: json,
      );
    }
    if (path == '/v1/stops/$_stopId')
      return cachedBoard
          ? http.Response('', 503, headers: json)
          : http.Response(jsonEncode(board), 200, headers: json);
    if (path.endsWith('/quality')) {
      return http.Response(
        jsonEncode({
          'line': 'oasa:171',
          'vehicles': [],
          'segments': <Object>[],
          'sources': <Object>[],
        }),
        200,
        headers: json,
      );
    }
    return http.Response('', 404);
  });
  final api = Api(
    client: client,
    cache: cache,
    city: city,
    clockMs: () => _nowS * 1000,
  );
  final live = LiveHub(api, clockMs: () => _nowS * 1000);
  addTearDown(live.dispose);
  final store = AppStore(prefs, city: city);
  addTearDown(store.dispose);
  await t.pumpWidget(
    Deps(
      store: store,
      live: live,
      api: api,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        locale: greek,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: LinePanel(
            line: '171',
            variants: const {'3897'},
            from: const StopRef(
              name: 'ΣΤ. ΑΡΓΥΡΟΥΠΟΛΗ',
              lat: 37.90289,
              lon: 23.74566,
              lines: ['171'],
              stopId: _stopId,
            ),
            scroll: ScrollController(),
          ),
        ),
      ),
    ),
  );
  await t.pump();
}

void main() {
  tearDown(() {
    mapSel.value = null;
    debugLocale = null;
  });

  testWidgets('the rider stop shows the measured range and its spoken label', (
    t,
  ) async {
    final semantics = t.ensureSemantics();
    try {
      await _pump(t, board: _board(_row(etaS: 300, lowS: 200, highS: 415)));
      await _settle(t, () => find.text('3–7′').evaluate().isNotEmpty);
      expect(find.text('3–7′'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('σε 3 έως 7 λεπτά')), findsOneWidget);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets(
    'a bus waiting at its first stop says ~12′ and «στην αφετηρία», spoken',
    (t) async {
      final semantics = t.ensureSemantics();
      try {
        await _pump(
          t,
          board: _board(_row(etaS: 720, lowS: 600, highS: 900, waiting: true)),
        );
        await _settle(
          t,
          () => find.text('στην αφετηρία').evaluate().isNotEmpty,
        );
        expect(find.text('~12′'), findsOneWidget);
        expect(find.text('στην αφετηρία'), findsOneWidget);
        expect(
          find.bySemanticsLabel(RegExp('περίπου 12 λεπτά')),
          findsOneWidget,
        );
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets(
    'outside Athens the range fields are ignored and the plain minute stays',
    (t) async {
      await _pump(
        t,
        city: City.thessaloniki,
        board: _board(_row(etaS: 300, lowS: 200, highS: 415, waiting: true)),
      );
      await _settle(t, () => find.text('5′').evaluate().isNotEmpty);
      expect(find.text('5′'), findsOneWidget);
      expect(find.text('3–7′'), findsNothing);
      expect(find.text('στην αφετηρία'), findsNothing);
    },
  );

  testWidgets('a cached board does not replace the current line arrivals', (
    t,
  ) async {
    await _pump(
      t,
      cachedBoard: true,
      board: _board(_row(etaS: 300, lowS: 200, highS: 415, waiting: true)),
    );
    await _settle(t, () => find.text('ΣΤ. ΑΡΓΥΡΟΥΠΟΛΗ').evaluate().isNotEmpty);
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await t.pump();
    expect(find.text('~5′'), findsNothing);
    expect(find.text('3–7′'), findsNothing);
    expect(find.text('στην αφετηρία'), findsNothing);
  });
}
