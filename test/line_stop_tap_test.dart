// The line card's stop list: a stop tap waits for the stop index; when the user picked something else on the map
// meanwhile, the late answer must not replace that newer selection (#38).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/line_panel.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  tearDown(() {
    mapSel.value = null;
    debugLocale = null;
  });

  Future<Completer<void>> openCard(
    WidgetTester t, {
    String line = '040',
    String kind = 'bus',
    Completer<void>? metroGate,
  }) async {
    debugLocale = greek;
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final index = Completer<void>();
    final client = MockClient((r) async {
      const json = {'content-type': 'application/json; charset=utf-8'};
      if (r.url.toString() == metroUrl) {
        await metroGate?.future;
        return http.Response(
          jsonEncode({
            'stations': [
              {
                'name': 'Πειραιάς',
                'lat': 37.9385,
                'lon': 23.632,
                'lines': ['M1', 'M3'],
              },
              {
                'name': 'ΠΕΙΡΑΙΑΣ',
                'lat': 37.9386,
                'lon': 23.632,
                'lines': ['T6'],
              },
            ],
          }),
          200,
          headers: json,
        );
      }
      if (r.url.toString() == tripsUrl) {
        await index.future; // the stop index answers only when the test says so
        return http.Response(
          jsonEncode({'s': [], 'l': {}}),
          200,
          headers: json,
        );
      }
      if (r.url.host == 'transit.haroldpoi.dev')
        return http.Response(
          File('test/fixtures/line-040.json').readAsStringSync(),
          200,
          headers: json,
        );
      if (r.url.path.endsWith('/lines.json')) {
        return http.Response(
          jsonEncode({
            'lines': [
              {
                'id': line,
                'name': 'ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ',
                'name_en': 'PIRAEUS - SYNTAGMA',
                'color': '#153ce0',
                'text_color': '#ffffff',
                'kind': kind,
              },
            ],
          }),
          200,
          headers: json,
        );
      }
      return http.Response(
        File('test/fixtures/lines-040.json')
            .readAsStringSync()
            .replaceFirst('"id": "040"', '"id": "$line"')
            .replaceFirst(
              '37.93843',
              kind == 'suburban' ? '37.9491' : '37.93843',
            )
            .replaceFirst(
              '23.63188',
              kind == 'suburban' ? '23.6437' : '23.63188',
            ),
        200,
        headers: json,
      );
    });
    final api = Api(
      client: client,
      cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
    );
    mapSel.value = LineSel(line, variants: const {'5512'});
    await t.pumpWidget(
      Deps(
        store: AppStore(prefs),
        live: LiveHub(api),
        api: api,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          locale: greek,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: LinePanel(
              line: line,
              variants: const {'5512'},
              scroll: ScrollController(),
            ),
          ),
        ),
      ),
    );
    for (
      var i = 0;
      i < 100 &&
          find.text('${titleCase('ΠΕΙΡΑΙΑΣ')} · αφετηρία').evaluate().isEmpty;
      i++
    ) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await t.pump();
    }
    return index;
  }

  for (final (line, kind, expected) in [
    ('M1', 'metro', ['M1', 'M3']),
    ('Τ6', 'tram', ['T6']),
    ('PIRAIR', 'suburban', ['KIATO', 'PIRAIR']),
    ('M2', 'metro', <String>[]),
    ('M1', 'bus', <String>[]),
  ]) {
    testWidgets('$kind $line selects only a matching station', (t) async {
      final index = await openCard(t, line: line, kind: kind);
      index.complete();
      await t.tap(find.text('${titleCase('ΠΕΙΡΑΙΑΣ')} · αφετηρία').last);
      for (var i = 0; i < 50 && mapSel.value is LineSel; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump();
      }
      if (expected.isEmpty) {
        expect(mapSel.value, isA<StopSel>());
      } else {
        final station = mapSel.value as StationSel;
        expect(station.lines, expected);
        expect(
          station.railId,
          kind == 'suburban' ? '6928c3c150ab5bc72b39cee6' : null,
        );
        expect(station.at, switch (kind) {
          'metro' => (37.9385, 23.632),
          'tram' => (37.9386, 23.632),
          _ => (37.949131, 23.64372),
        });
      }
    });
  }

  testWidgets('a late station lookup preserves a newer map selection', (
    t,
  ) async {
    final gate = Completer<void>();
    final index = await openCard(t, line: 'M1', kind: 'metro', metroGate: gate);
    await t.tap(find.text('${titleCase('ΠΕΙΡΑΙΑΣ')} · αφετηρία').last);
    await t.pump();
    const newer = LineSel('999');
    mapSel.value = newer;
    gate.complete();
    index.complete();
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await t.pump();
    expect(mapSel.value, same(newer));
  });

  testWidgets(
    'a stop tap answered after a newer map selection leaves that selection',
    (t) async {
      final index = await openCard(t);
      await t.tap(find.text('${titleCase('ΠΕΙΡΑΙΑΣ')} · αφετηρία').last);
      await t.pump();
      const newer = LineSel('999');
      mapSel.value =
          newer; // the user opened another line while the index loads
      index.complete();
      for (var i = 0; i < 10; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump();
      }
      expect(mapSel.value, isA<LineSel>());
      expect((mapSel.value as LineSel).line, newer.line);
    },
  );

  testWidgets('a stop tap with nothing newer opens the stop', (t) async {
    final index = await openCard(t);
    await t.tap(find.text('${titleCase('ΠΕΙΡΑΙΑΣ')} · αφετηρία').last);
    await t.pump();
    index.complete();
    for (var i = 0; i < 10 && mapSel.value is! StopSel; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump();
    }
    expect(mapSel.value, isA<StopSel>());
    expect((mapSel.value as StopSel).stop.name, 'ΠΕΙΡΑΙΑΣ');
  });
}
