// «Κάτι δεν ισχύει;» on the municipal panels (#120), as the web's MuniReport.
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/muni.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/feedback.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/muni_panel.dart';
import 'package:athens_transit/ui/muni_report.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _municipality = 'Δήμος Χαλανδρίου';
const _source = 'https://www.chalandri.gr/x';

// Every day, all day long, so «next departures» never runs out whatever the clock says.
const _line = MuniLine(
  routes: ['osm:r10'],
  ref: 'Β1',
  name: 'Πολύδροσο – Κοιμητήριο',
  services: [
    MuniService(
      days: [1, 2, 3, 4, 5, 6, 7],
      at: 'Πολύδροσο',
      times: ['23:57', '23:58', '23:59'],
    ),
  ],
);

const _table = MuniTable(
  municipality: _municipality,
  checked: '2026-11-05',
  valid: null,
  source: _source,
  lines: [_line],
);

MuniCard _card({MuniTable? table = _table}) => MuniCard(
  id: 'muni:r10',
  ref: 'Β1',
  name: _line.name,
  municipality: _municipality,
  routes: const [],
  table: table,
  lines: table == null ? const [] : table.lines,
);

Map<String, Object?> _municipal() => {
  'routes': [
    {
      'id': 'osm:r10',
      'ref': 'Β1',
      'name': 'Β1',
      'municipality': _municipality,
      'timetable_url': null,
      'shape': [
        [
          [38.02, 23.80],
          [38.03, 23.81],
        ],
      ],
      'stops': ['n3'],
    },
    {
      'id': 'osm:r20',
      'ref': 'Γ',
      'name': 'Γ',
      'municipality': _municipality,
      'timetable_url': null,
      'shape': [
        [
          [38.02, 23.80],
          [38.03, 23.81],
        ],
      ],
      'stops': ['n3', 'n4'],
    },
  ],
  'stops': {
    'n3': {'name': 'Πλατεία', 'lat': 38.02, 'lon': 23.80},
    'n4': {'name': 'Τέρμα', 'lat': 38.03, 'lon': 23.81},
  },
};

Map<String, Object?> _times() => {
  'v': 1,
  'tables': [
    {
      'municipality': _municipality,
      'checked': '2026-11-05',
      'source': _source,
      'lines': [
        {
          'routes': ['osm:r10'],
          'ref': 'Β1',
          'name': _line.name,
          'services': [
            {
              'days': [1, 2, 3, 4, 5, 6, 7],
              'at': 'Πολύδροσο',
              'times': ['23:57', '23:58', '23:59'],
            },
          ],
        },
      ],
    },
  ],
};

/// Pumps [child] on a fake network; returns what was posted to the feedback endpoint.
Future<List<Map<String, dynamic>>> _pump(
  WidgetTester t,
  Widget child, {
  http.Response Function()? feedback,
  bool timetables = true,
}) async {
  t.view.physicalSize = const Size(1500, 3000);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  PackageInfo.setMockInitialValues(
    appName: 'Στάσεις',
    packageName: 'gr.staseis.app',
    version: '0.3.0',
    buildNumber: '9',
    buildSignature: '',
  );
  SharedPreferences.setMockInitialValues({});
  final posts = <Map<String, dynamic>>[];
  http.Response json(Object body) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
  final client = MockClient((r) async {
    if (r.method == 'POST') {
      posts.add(jsonDecode(r.body) as Map<String, dynamic>);
      return feedback?.call() ?? http.Response('{"ok":true}', 200);
    }
    if (r.url.path.endsWith('/v2/municipal')) return json(_municipal());
    if (r.url.path.endsWith('municipal-times.json')) {
      return json(timetables ? _times() : {'v': 1, 'tables': []});
    }
    return http.Response('{}', 404);
  });
  final store = AppStore(await SharedPreferences.getInstance());
  final api = Api(
    client: client,
    cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
  );
  final live = LiveHub(api);
  addTearDown(live.dispose);
  addTearDown(store.dispose);
  await t.pumpWidget(
    Deps(
      store: store,
      live: live,
      api: api,
      child: MaterialApp(
        locale: debugLocale ?? greek,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: buildTheme(Brightness.light),
        home: Scaffold(body: child),
      ),
    ),
  );
  // The municipal data goes through the disk cache: real file IO and isolates, which fake time does not run.
  // The stop panel spins until it is in.
  for (
    var i = 0;
    i < 300 &&
        (i < 5 || find.byType(CircularProgressIndicator).evaluate().isNotEmpty);
    i++
  ) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await t.pump();
  }
  await t.pumpAndSettle();
  return posts;
}

Widget _linePanel(MuniCard card) =>
    MuniPanel(card: card, scroll: ScrollController());

Widget _stopPanel() => MuniStopPanel(
  id: 'n3',
  stop: const MuniStop(name: 'Πλατεία', lat: 38.02, lon: 23.80),
  scroll: ScrollController(),
);

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.scrollUntilVisible(f, 120, scrollable: find.byType(Scrollable).last);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

final _link = find.text('Κάτι δεν ισχύει;');
Finder get _send => find.byKey(const ValueKey('muniReportSend'));
bool _enabled(WidgetTester t) =>
    t.widget<FilledButton>(_send).onPressed != null;

Future<void> _open(WidgetTester t) => _tap(t, _link);

void main() {
  setUp(() => debugLocale = greek);
  tearDown(() => debugLocale = null);

  test('the report text, as the web\'s reportText', () {
    final s = muniReportText(
      (table: _table, line: _line, shown: ['08:50 · 10:50 από Πολύδροσο']),
      stop: 'Πλατεία',
      at: DateTime.utc(2026, 11, 9, 6, 30),
      kind: MuniReportKind.otherTime,
      details: '  Πέρασε 09:10  ',
    );
    expect(s.split('\n'), [
      '[Δημοτικά] Δήμος Χαλανδρίου · γραμμή Β1',
      'Στάση: Πλατεία',
      'Ώρες που έδειξε: 08:50 · 10:50 από Πολύδροσο',
      'Πότε: 2026-11-09 08:30',
      'Ωράριο: χωρίς ημερομηνία, ελέγχθηκε 2026-11-05, πηγή $_source',
      'Πρόβλημα: Πέρασε άλλη ώρα',
      'Πέρασε 09:10',
    ]);
  });

  test(
    'without a stop, times or details; never longer than the endpoint takes',
    () {
      final item = (table: _table, line: _line, shown: <String>[]);
      final at = DateTime.utc(2026, 11, 9, 6, 30);
      final s = muniReportText(
        item,
        stop: null,
        at: at,
        kind: MuniReportKind.noShow,
        details: '',
      );
      expect(s, isNot(contains('Στάση:')));
      expect(s, contains('Ώρες που έδειξε: —'));
      expect(s, endsWith('Πρόβλημα: Δεν πέρασε'));
      final long = muniReportText(
        item,
        stop: null,
        at: at,
        kind: MuniReportKind.other,
        details: 'α' * maxText,
      );
      expect(long.length, maxText);
    },
  );

  testWidgets('line panel: the link only under a checked timetable', (t) async {
    await _pump(t, _linePanel(_card(table: null)));
    expect(_link, findsNothing);
    await _pump(t, _linePanel(_card()));
    await t.scrollUntilVisible(_link, 120);
    expect(_link, findsOneWidget);
  });

  testWidgets('stop panel: the link when a line here has a checked timetable', (
    t,
  ) async {
    await _pump(t, _stopPanel());
    await t.scrollUntilVisible(_link, 120);
    expect(_link, findsOneWidget);
  });

  testWidgets('stop panel: no link without any timetable', (t) async {
    await _pump(t, _stopPanel(), timetables: false);
    expect(find.text('Χωρίς ελεγμένο ωράριο'), findsNWidgets(2));
    expect(_link, findsNothing);
  });

  testWidgets(
    'line report: prefilled, a reason needed, sent to the feedback endpoint, thanks',
    (t) async {
      final posts = await _pump(t, _linePanel(_card()));
      await _open(t);
      expect(find.text('Χαλανδρίου'), findsOneWidget);
      expect(find.text('Β1 · Πολύδροσο – Κοιμητήριο'), findsOneWidget);
      expect(find.text('23:57 · 23:58 · 23:59 από Πολύδροσο'), findsWidgets);
      expect(find.text('Στάση'), findsNothing);
      expect(_enabled(t), isFalse);
      await _tap(t, find.text('Δεν πέρασε'));
      expect(_enabled(t), isTrue);
      await t.enterText(find.byType(TextField), 'Περίμενα μισή ώρα');
      await t.pump();
      await _tap(t, _send);
      final text = posts.single['text'] as String;
      expect(text, startsWith('[Δημοτικά] Δήμος Χαλανδρίου · γραμμή Β1\n'));
      expect(
        text,
        contains('Ώρες που έδειξε: 23:57 · 23:58 · 23:59 από Πολύδροσο\n'),
      );
      expect(text, contains('Πρόβλημα: Δεν πέρασε\n'));
      expect(text, endsWith('Περίμενα μισή ώρα'));
      expect(posts.single['version'], '0.3.0+9');
      expect(posts.single['page'], 'app/athens/muni');
      expect(
        find.text(
          'Ευχαριστούμε. Θα ελέγξουμε το ωράριο με την πηγή του δήμου.',
        ),
        findsOneWidget,
      );
      await _tap(t, find.text('Κλείσιμο'));
      expect(_send, findsNothing);
    },
  );

  testWidgets('stop report: the stop goes along; «Άλλο» needs details', (
    t,
  ) async {
    final posts = await _pump(t, _stopPanel());
    await _open(t);
    await _tap(t, find.text('Άλλο'));
    expect(_enabled(t), isFalse);
    await t.enterText(find.byType(TextField), 'Η στάση μεταφέρθηκε');
    await t.pump();
    await _tap(t, _send);
    final text = posts.single['text'] as String;
    expect(text, contains('γραμμή Β1\nΣτάση: Πλατεία\n'));
    // The panel shows two departures a row, so the report says two.
    expect(text, contains('Ώρες που έδειξε: 23:57 · 23:58 από Πολύδροσο\n'));
    expect(text, contains('Πρόβλημα: Άλλο\nΗ στάση μεταφέρθηκε'));
  });

  testWidgets(
    'a failed send says so, keeps what was written and can be sent again',
    (t) async {
      var fail = true;
      final posts = await _pump(
        t,
        _linePanel(_card()),
        feedback: () =>
            fail ? http.Response('', 500) : http.Response('{"ok":true}', 200),
      );
      await _open(t);
      await _tap(t, find.text('Δεν κυκλοφορεί πια'));
      await t.enterText(find.byType(TextField), 'Καιρό τώρα');
      await t.pump();
      await _tap(t, _send);
      expect(find.text('Δεν στάλθηκε. Δοκίμασε ξανά.'), findsOneWidget);
      expect(find.text('Καιρό τώρα'), findsOneWidget);
      fail = false;
      await _tap(t, _send);
      expect(posts, hasLength(2));
      expect(find.textContaining('Ευχαριστούμε'), findsOneWidget);
    },
  );

  testWidgets(
    'English copy on screen; the report itself stays Greek for who checks it',
    (t) async {
      debugLocale = english;
      final posts = await _pump(t, _linePanel(_card()));
      await _tap(t, find.text('Something wrong?'));
      await _tap(t, find.text('It didn’t come'));
      await _tap(t, _send);
      expect(posts.single['text'], contains('Πρόβλημα: Δεν πέρασε'));
      expect(posts.single['text'], contains(' από Πολύδροσο'));
    },
  );
}
