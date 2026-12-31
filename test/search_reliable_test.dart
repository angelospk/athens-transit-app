// Parity with the web's reliable search (athens-transit-map src/lib/search.ts, finder.ts):
// intentional doubled letters survive, and garbage Latin queries find no lines, stops or places.
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/names.dart' show setAccents;
import 'package:athens_transit/core/nearby.dart';
import 'package:athens_transit/core/places_index.dart';
import 'package:athens_transit/core/trip.dart';
import 'package:athens_transit/data/api.dart' show Api;
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart' show LiveHub;
import 'package:athens_transit/data/store.dart' show AppStore;
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/search.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  tearDown(() => debugLocale = null);

  test('garbage Latin queries find no lines or stops; intentional doubles still match', () {
    const lines = [
      LineInfo(id: '040', name: 'ΛΟΦΟΣ ΣΚΟΥΖΕ - ΟΜΟΝΟΙΑ'),
      LineInfo(id: 'Χ95', name: 'ΣΥΝΤΑΓΜΑ - ΑΕΡΟΛ. ΑΘΗΝΩΝ'),
      LineInfo(id: 'B1', name: 'ΖΩΟΔΟΧΟΥ - ΠΡΟΟΔΟΥ'),
    ];
    for (final q in ['foo', 'zzzz', 'qwerty', 'fooo', 'aaaa']) {
      expect(lineHits(lines, q), isEmpty, reason: q);
    }
    expect(lineHits(lines, 'X95').single.id, 'Χ95');

    const ix = TripIndex(
      v: '',
      s: [
        ('ΣΥΝΤΑΓΜΑ', 37.975, 23.735),
        ('ΟΜΟΝΟΙΑ', 37.983, 23.728),
        ('ΠΕΙΡΑΙΑΣ', 37.942, 23.646),
        ('ΚΗΦΙΣΙΑΣ', 38.074, 23.811),
        ('ΖΩΟΔΟΧΟΥ', 37.970, 23.740),
        ('ΠΡΟΟΔΟΥ', 37.960, 23.750),
        ('ΑΛΚΙΝΟΟΥ', 37.965, 23.745),
      ],
      l: {},
    );
    for (final q in ['foo', 'zzzz', 'xyz', 'qwerty', 'fooo', 'aaaa']) {
      expect(stopHits(ix, q), isEmpty, reason: q);
    }
    for (final (q, name) in [
      ('syntgma', 'ΣΥΝΤΑΓΜΑ'),
      ('syntagma', 'ΣΥΝΤΑΓΜΑ'),
      ('syntagmaaa', 'ΣΥΝΤΑΓΜΑ'),
      ('omonoia', 'ΟΜΟΝΟΙΑ'),
      ('peiraias', 'ΠΕΙΡΑΙΑΣ'),
      ('kifissia', 'ΚΗΦΙΣΙΑΣ'),
      ('zoo', 'ΖΩΟΔΟΧΟΥ'),
      ('zoodochou', 'ΖΩΟΔΟΧΟΥ'),
      ('zodochou', 'ΖΩΟΔΟΧΟΥ'),
      ('proodou', 'ΠΡΟΟΔΟΥ'),
      ('alkinoou', 'ΑΛΚΙΝΟΟΥ'),
    ]) {
      final hits = stopHits(ix, q);
      expect(hits, isNotEmpty, reason: q);
      expect(hits.map((k) => ix.s[k].$1), contains(name), reason: q);
    }
  });

  test('nameMatches keeps doubled letters for names and queries', () {
    expect(nameMatches('ΖΩΟΔΟΧΟΥ', 'zoo'), isTrue);
    expect(nameMatches('ΠΡΟΟΔΟΥ', 'proodou'), isTrue);
    expect(nameMatches('ΣΥΝΤΑΓΜΑ', 'syntagmaaa'), isTrue);
    expect(nameMatches('ΛΟΦΟΣ ΣΚΟΥΖΕ', 'foo'), isFalse);
    expect(nameMatches('ΖΩΟΔΟΧΟΥ', 'zzzz'), isFalse);
  });

  test('planner place search keeps doubles and rejects garbage', () {
    const places = [
      Place(label: 'ΖΩΟΔΟΧΟΥ', pts: [(37.97, 23.74)], lines: []),
      Place(label: 'ΠΡΟΟΔΟΥ', pts: [(37.96, 23.75)], lines: []),
      Place(label: 'ΛΟΦΟΣ ΣΚΟΥΖΕ', pts: [(37.98, 23.72)], lines: []),
    ];
    expect(
      searchPlaces(places, 'zoo').map((p) => p.label),
      contains('ΖΩΟΔΟΧΟΥ'),
    );
    expect(
      searchPlaces(places, 'proodou').map((p) => p.label),
      contains('ΠΡΟΟΔΟΥ'),
    );
    expect(searchPlaces(places, 'foo'), isEmpty);
    expect(searchPlaces(places, 'zzzz'), isEmpty);
  });

  test('gazetteer search keeps doubles and rejects garbage', () {
    final idx = PlacesIndex.parse(
      jsonEncode({
        'athens': [
          ['ΖΩΟΔΟΧΟΥ', '', 37.97, 23.74],
          ['ΠΡΟΟΔΟΥ', '', 37.96, 23.75],
          ['ΣΥΝΤΑΓΜΑ', '', 37.975, 23.735],
          ['ΛΟΦΟΣ ΣΚΟΥΖΕ', '', 37.98, 23.72],
        ],
      }),
    );
    expect(idx.search('athens', 'zoo').firstOrNull?.name, 'ΖΩΟΔΟΧΟΥ');
    expect(idx.search('athens', 'proodou').firstOrNull?.name, 'ΠΡΟΟΔΟΥ');
    expect(idx.search('athens', 'syntagma').firstOrNull?.name, 'ΣΥΝΤΑΓΜΑ');
    expect(idx.search('athens', 'foo'), isEmpty);
    expect(idx.search('athens', 'zzzz'), isEmpty);
  });

  testWidgets('garbage query shows one no-result message and no line', (
    t,
  ) async {
    debugLocale = greek;
    setAccents(const []);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final client = MockClient((r) async {
      if (r.url.path.endsWith('lines.json')) {
        return http.Response(
          jsonEncode({
            'lines': [
              {'id': '040', 'name': 'ΛΟΦΟΣ ΣΚΟΥΖΕ - ΟΜΟΝΟΙΑ'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response(
        '{"features": []}',
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    final api = Api(
      client: client,
      cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
    );
    final store = AppStore(prefs);
    await t.runAsync(() => api.lines());
    await t.pumpWidget(
      Deps(
        store: store,
        live: LiveHub(api),
        api: api,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: const Scaffold(
            body: Stack(
              children: [
                SafeArea(child: Column(children: [SearchField(ix: null)])),
              ],
            ),
          ),
        ),
      ),
    );
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await t.pump();
    await t.enterText(find.byType(TextField), 'foo');
    await t.pump();
    expect(find.text('Λοφος Σκουζε - Ομονοια'), findsNothing);
    await t.pump(
      const Duration(milliseconds: 500),
    ); // the places debounce timer runs in fake time
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    ); // the request in real time
    await t.pump();
    expect(find.text('Τίποτα για «foo».'), findsOneWidget);
    expect(find.textContaining('Τίποτα για'), findsOneWidget);
  });
}
