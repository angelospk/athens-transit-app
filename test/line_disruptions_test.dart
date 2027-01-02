// Web parity (#191): the line card shows the active /v2/alerts notices for the line,
// one short row each (impact label, dates) that expands to the full title, the diversion
// note and the official HTTPS notice link.
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/alerts.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/disruption_rows.dart';
import 'package:athens_transit/ui/line_panel.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_cache.dart';

final _noon = DateTime.utc(2026, 12, 24, 10); // 12:00 in Athens

Map<String, Object?> _alert({
  required String id,
  required String title,
  String url = 'https://www.oasa.gr/blog/notice',
  String? from,
  String? until,
  List<String> lines = const [],
}) => {
  'id': id,
  'source': 'oasa',
  'title': title,
  'url': url,
  'published': _noon.millisecondsSinceEpoch ~/ 1000,
  'from': from,
  'until': until,
  'lines': lines,
  'stops': <String>[],
  'modes': <String>['bus'],
  'urgent': false,
};

Future<void> _pumpLine(
  WidgetTester t,
  List<Map<String, Object?>> alerts, {
  int failAlerts = 0,
  bool wait = true,
  List<int>? alertCallsLog,
}) async {
  debugLocale = greek;
  t.view.physicalSize = const Size(1080, 3000);
  t.view.devicePixelRatio = 2.5;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  var alertCalls = 0;
  final client = MockClient((r) async {
    final p = r.url.path;
    final headers = {'content-type': 'application/json; charset=utf-8'};
    if (p.endsWith('/v2/alerts')) {
      alertCalls++;
      alertCallsLog?[0] = alertCalls;
      if (alertCalls <= failAlerts) {
        return http.Response('unavailable', 503);
      }
      return http.Response(
        jsonEncode({
          'updated_at': _noon.millisecondsSinceEpoch ~/ 1000,
          'alerts': alerts,
        }),
        200,
        headers: headers,
      );
    }
    if (p.endsWith('/lines.json')) {
      return http.Response(
        File('test/fixtures/lines.json').readAsStringSync(),
        200,
        headers: headers,
      );
    }
    if (p.endsWith('/lines/040.json')) {
      return http.Response(
        File('test/fixtures/lines-040.json').readAsStringSync(),
        200,
        headers: headers,
      );
    }
    return http.Response(
      File('test/fixtures/line-040.json').readAsStringSync(),
      200,
      headers: headers,
    );
  });
  final api = Api(client: client, cache: MemoryCache());
  mapSel.value = const LineSel('040');
  await t.pumpWidget(
    Deps(
      store: AppStore(prefs),
      live: LiveHub(api, clockMs: () => _noon.millisecondsSinceEpoch),
      api: api,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        locale: greek,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: LinePanel(line: '040', scroll: ScrollController()),
        ),
      ),
    ),
  );
  if (wait) {
    for (
      var i = 0;
      i < 100 && find.byType(DisruptionRows).evaluate().isEmpty;
      i++
    ) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump();
    }
  }
}

void main() {
  tearDown(() {
    mapSel.value = null;
    debugLocale = null;
  });

  testWidgets(
    'line card shows active notices for the line only, and expands to the full title and notice',
    (t) async {
      final longTitle = 'Εκτροπή της γραμμής 040 λόγω έργων στον Πειραιά';
      await _pumpLine(t, [
        _alert(
          id: 'oasa:1',
          title: longTitle,
          from: '2026-12-24',
          until: '2026-12-25',
          lines: ['oasa:040'],
        ),
        _alert(
          id: 'oasa:2',
          title: 'Ανακοίνωση χωρίς ασφαλή σύνδεσμο',
          url: 'http://www.oasa.gr/blog/2',
          from: '2026-12-24',
          lines: ['oasa:040'],
        ),
        _alert(
          id: 'oasa:other',
          title: 'Άλλη γραμμή',
          from: '2026-12-24',
          lines: ['oasa:550'],
        ),
        _alert(
          id: 'oasa:expired',
          title: 'Παλιά ανακοίνωση',
          from: '2026-12-20',
          until: '2026-12-21',
          lines: ['oasa:040'],
        ),
      ]);

      final row = find.byKey(const ValueKey('alert-row-oasa:1'));
      expect(row, findsOneWidget);
      expect(find.byKey(const ValueKey('alert-row-oasa:other')), findsNothing);
      expect(
        find.byKey(const ValueKey('alert-row-oasa:expired')),
        findsNothing,
      );
      expect(find.textContaining('Εκτροπή'), findsWidgets);
      expect(find.textContaining('24/12–25/12'), findsOneWidget);
      expect(find.text(longTitle), findsNothing);

      await t.tap(row);
      await t.pump();
      expect(find.text(longTitle), findsOneWidget);
      expect(find.byKey(const ValueKey('alert-open-oasa:1')), findsOneWidget);
      expect(find.text('Άνοιγμα ανακοίνωσης'), findsOneWidget);
      expect(find.textContaining('κανονική διαδρομή'), findsOneWidget);

      final httpRow = find.byKey(const ValueKey('alert-row-oasa:2'));
      expect(httpRow, findsOneWidget);
      await t.tap(httpRow);
      await t.pump();
      expect(find.text('Ανακοίνωση χωρίς ασφαλή σύνδεσμο'), findsOneWidget);
      expect(find.byKey(const ValueKey('alert-open-oasa:2')), findsNothing);
    },
  );

  testWidgets(
    'notices retry after a failed alerts request on the next refresh',
    (t) async {
      final calls = [0];
      await _pumpLine(
        t,
        [
          _alert(
            id: 'oasa:retry',
            title: 'Εκτροπή μετά από αποτυχία δικτύου',
            from: '2026-12-24',
            lines: ['oasa:040'],
          ),
        ],
        failAlerts: 2,
        wait: false,
        alertCallsLog: calls,
      );
      for (var i = 0; i < 20 && calls[0] < 2; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump();
      }
      expect(calls[0], 2);
      expect(find.byType(DisruptionRows), findsNothing);

      await t.pump(const Duration(seconds: 31));
      for (
        var i = 0;
        i < 100 && find.byType(DisruptionRows).evaluate().isEmpty;
        i++
      ) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump();
      }
      expect(calls[0], greaterThanOrEqualTo(3));
      expect(find.byType(DisruptionRows), findsOneWidget);
    },
  );

  testWidgets('stop card rows name the lines the notice applies to', (t) async {
    debugLocale = greek;
    final alert = alertsForTest();
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        locale: greek,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: DisruptionRows(
            alerts: [alert],
            lines: const ['040', 'oasa:550', '999'],
          ),
        ),
      ),
    );
    await t.pump();
    expect(find.text('Εκτροπή 040, 550 · 24/12'), findsOneWidget);
  });
}

ServiceAlert alertsForTest() => ServiceAlert.fromJson({
  'id': 'multi',
  'source': 'oasa',
  'title': 'Εκτροπή γραμμών',
  'url': 'https://www.oasa.gr/blog/multi',
  'published': _noon.millisecondsSinceEpoch ~/ 1000,
  'from': '2026-12-24',
  'until': '2026-12-24',
  'lines': ['oasa:040', 'oasa:550'],
  'stops': <String>[],
});
