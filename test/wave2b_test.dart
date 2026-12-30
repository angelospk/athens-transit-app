import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/alerts.dart';
import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/nearby.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/alerts_screen.dart';
import 'package:athens_transit/ui/favs_screen.dart';
import 'package:athens_transit/ui/line_panel.dart';
import 'package:athens_transit/ui/search.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemCache extends DiskCache {
  final _map = <String, Object?>{};
  @override
  Future<dynamic> read(String key) async => _map[key];
  @override
  Future<void> write(String key, Object? json) async => _map[key] = json;
  @override
  Future<void> writeBytes(String key, List<int> bytes) async {}
  @override
  Future<void> remove(String key) async => _map.remove(key);
  @override
  Future<List<String>> keys(String prefix) async => [
    for (final k in _map.keys)
      if (k.startsWith(prefix)) k,
  ];
  @override
  Future<Map<String, dynamic>?> readMeta(String key) async => null;
  @override
  Future<void> writeMeta(String key, Map<String, dynamic> meta) async {}
  @override
  Future<void> clear() async => _map.clear();
}

void main() {
  group('Smarter search (Pack 3)', () {
    test('parseSearchQuery extracts mode and direction tokens', () {
      expect(parseSearchQuery('μετρό σύνταγμα'), (
        text: 'σύνταγμα',
        mode: 'metro',
        direction: null,
      ));
      expect(parseSearchQuery('τραμ'), (
        text: '',
        mode: 'tram',
        direction: null,
      ));
      expect(parseSearchQuery('προς πειραιά'), (
        text: '',
        mode: null,
        direction: 'πειραια',
      ));
      expect(parseSearchQuery('040 προς πειραιά'), (
        text: '040',
        mode: null,
        direction: 'πειραια',
      ));
      expect(parseSearchQuery('metro syntagma to piraeus'), (
        text: 'syntagma',
        mode: 'metro',
        direction: 'piraeus',
      ));
      expect(parseSearchQuery('σύνταγμα'), (
        text: 'σύνταγμα',
        mode: null,
        direction: null,
      ));
    });

    test('withinOneEdit handles insertion, deletion, substitution and transposition', () {
      expect(withinOneEdit('συνταγμα', 'συνταγμα'), isTrue);
      expect(withinOneEdit('συνταγμα', 'συνταγμ'), isTrue); // deletion
      expect(withinOneEdit('συνταγμα', 'συνταγμμα'), isTrue); // insertion
      expect(withinOneEdit('συνταγμα', 'συντογμα'), isTrue); // substitution
      expect(withinOneEdit('συνταγμα', 'συντγαμα'), isTrue); // transposition
      expect(withinOneEdit('συνταγμα', 'αβγδεζηθ'), isFalse);
      expect(withinOneEdit('συνταγμα', 'συντ'), isFalse);
    });

    test('stopHits tie-breaks by distM, boosts direction, and falls back to 1-edit typo', () {
      const ix = TripIndex(
        v: 'test',
        s: [
          ('ΑΓ. ΓΕΩΡΓΙΟΣ', 38.05, 23.75), // farther
          ('ΑΓ. ΓΕΩΡΓΙΟΣ', 37.975, 23.735), // nearer to Syntagma
          ('ΣΥΝΤΑΓΜΑ', 37.9755, 23.7348),
          ('ΟΜΟΝΟΙΑ', 37.984, 23.728),
        ],
        ids: ['1', '2', '3', '4'],
        l: {
          '040': {
            'a': [0, 2],
          },
          '049': {
            'a': [1, 3],
          },
        },
        dn: ['ΠΕΙΡΑΙΑΣ', 'ΚΗΦΙΣΙΑ'],
        ds: [
          [0, 1], // index 0 -> ΚΗΦΙΣΙΑ
          [0, 0], // index 1 -> ΠΕΙΡΑΙΑΣ
          [0, 0],
          [0, 1],
        ],
      );

      // Tie-break by distance when near is known
      final byDist = stopHits(ix, 'γεωργιος', near: (37.975, 23.735));
      expect(byDist.first, 1);

      // Direction boost puts the stop pointing toward ΠΕΙΡΑΙΑΣ first
      final byDir = stopHits(ix, 'γεωργιος', direction: 'πειραια');
      expect(byDir.first, 1);

      // 1-edit Damerau-Levenshtein typo fallback (transposition: συντγαμα -> συνταγμα)
      final typo = stopHits(ix, 'συντγαμα');
      expect(typo, [2]);
    });

    test('lineHits boosts direction and supports 1-edit typo fallback', () {
      const lines = [
        LineInfo(id: '040', name: 'ΣΥΝΤΑΓΜΑ - ΠΕΙΡΑΙΑΣ'),
        LineInfo(id: '550', name: 'ΚΗΦΙΣΙΑ - ΦΑΛΗΡΟ'),
      ];
      expect(lineHits(lines, 'συνταγμα', direction: 'πειραια').first.id, '040');
      expect(lineHits(lines, 'κηφισα').first.id, '550'); // missing ι
    });

    testWidgets(
      'search mode filter chips do not mutate persistent store rail flags',
      (t) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final store = AppStore(prefs);
        final api = Api(
          client: MockClient((_) async => http.Response('{"lines": []}', 200)),
          cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
        );
        expect(
          (store.showMetro, store.showTram, store.showRail),
          (true, true, true),
        );
        await t.pumpWidget(
          Deps(
            store: store,
            live: LiveHub(api),
            api: api,
            child: MaterialApp(
              theme: buildTheme(Brightness.light),
              home: const Scaffold(
                body: SafeArea(
                  child: Column(children: [SearchField(ix: null)]),
                ),
              ),
            ),
          ),
        );
        await t.tap(find.byType(TextField));
        await t.pump();
        // Tap Metro chip (2nd chip after Buses)
        await t.tap(find.byType(FilterChip).at(1));
        await t.pump();
        // Persistent map rail layer visibility must remain untouched!
        expect(
          (store.showMetro, store.showTram, store.showRail),
          (true, true, true),
        );
      },
    );
  });

  group('Skeleton loading (Pack 3)', () {
    testWidgets('SkeletonBoard renders static when disableAnimations is true', (
      t,
    ) async {
      await t.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: const Scaffold(body: SkeletonBoard(rows: 3)),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 500));
      expect(find.byType(SkeletonLine), findsWidgets);
    });
  });

  group('Service alerts today (Pack 5)', () {
    test('parseAlerts classifies impact and sortAlertsForUser puts favourites first', () {
      final data = parseAlerts({
        'updated_at': 1700000000,
        'alerts': [
          {
            'id': 'oasa:1',
            'source': 'oasa',
            'title': 'Τροποποίηση γραμμής 550 λόγω έργων',
            'url': 'https://www.oasa.gr/blog/1',
            'published': 1000,
            'lines': ['oasa:550'],
            'stops': [],
          },
          {
            'id': 'oasa:2',
            'source': 'oasa',
            'title': 'Μη εξυπηρέτηση στάσης στη γραμμή 040',
            'url': 'https://www.oasa.gr/blog/2',
            'published': 900,
            'lines': ['oasa:040'],
            'stops': ['oasa:40054'],
          },
          {
            'id': 'at:1',
            'source': 'athenstransport',
            'title': 'Απεργία στα ΜΜΜ',
            'url': 'https://www.athenstransport.com/1',
            'published': 800,
            'urgent': true,
          },
        ],
      });
      expect(data.alerts, hasLength(3));
      expect(data.alerts[0].impact, AlertImpact.diversion);
      expect(data.alerts[1].impact, AlertImpact.stopSkipped);
      expect(data.alerts[2].impact, AlertImpact.strike);

      final sorted = sortAlertsForUser(
        data.alerts,
        favLines: {'040'},
        favStops: const {},
      );
      expect(sorted.map((a) => a.id), ['oasa:2', 'at:1', 'oasa:1']);
    });

    testWidgets(
      'AlertsScreen puts favourite disruption first, expands on tap, and retries on error',
      (t) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final store = AppStore(prefs);
        store.toggleMyLine('040');
        var calls = 0;
        final api = Api(
          client: MockClient((r) async {
            calls++;
            if (calls == 1) return http.Response('err', 500);
            return http.Response(
              jsonEncode({
                'updated_at': 1700000000,
                'alerts': [
                  {
                    'id': 'oasa:other',
                    'source': 'oasa',
                    'title': 'Τροποποίηση γραμμής 550',
                    'url': 'https://www.oasa.gr/blog/other',
                    'published': DateTime.now().millisecondsSinceEpoch ~/ 1000,
                    'lines': ['oasa:550'],
                  },
                  {
                    'id': 'oasa:fav',
                    'source': 'oasa',
                    'title': 'Μη εξυπηρέτηση στάσης στη γραμμή 040',
                    'url': 'https://www.oasa.gr/blog/fav',
                    'published': 1000,
                    'from': '2026-01-01',
                    'until': '2030-12-31',
                    'lines': ['oasa:040'],
                  },
                ],
              }),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
          cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
        );
        await t.pumpWidget(
          Deps(
            store: store,
            live: LiveHub(api),
            api: api,
            child: MaterialApp(
              theme: buildTheme(Brightness.light),
              home: const Scaffold(body: AlertsScreen()),
            ),
          ),
        );
        await t.pumpAndSettle();
        // Error state with Retry button
        expect(find.byKey(const ValueKey('alerts-retry')), findsOneWidget);
        await t.tap(find.byKey(const ValueKey('alerts-retry')));
        await t.pumpAndSettle();

        // Favourite disruption section appears first
        expect(find.text('Για τις γραμμές και στάσεις σου'), findsOneWidget);
        expect(find.text('Δεν σταματά εδώ'), findsOneWidget);
        expect(find.text('Εκτροπή'), findsOneWidget);
        expect(find.text('Άνοιγμα ανακοίνωσης'), findsNothing);

        // 1-tap expansion reveals notice action button
        await t.tap(find.byKey(const ValueKey('alert-oasa:fav')));
        await t.pumpAndSettle();
        expect(find.text('Άνοιγμα ανακοίνωσης'), findsOneWidget);
      },
    );
  });

  group('City capabilities (Pack 5)', () {
    test('cityCapabilities derives accurate badges from City flags', () {
      expect(cityCapabilities(City.athens), [
        CityCapability.liveGps,
        CityCapability.metro,
        CityCapability.routes,
      ]);
      expect(cityCapabilities(City.thessaloniki), [
        CityCapability.liveGps,
        CityCapability.routes,
      ]);
      expect(cityCapabilities(City.drama), [
        CityCapability.timetableOnly,
        CityCapability.routes,
      ]);
    });
  });

  group('Commute routines & retry buttons (Pack 6)', () {
    testWidgets(
      'FavsScreen pins Home and Work routine rows above regular favourites',
      (t) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final store = AppStore(prefs);
        await store.putPlace(
          const SavedPlace(
            name: homeName,
            label: 'Πλατεία Συντάγματος',
            lat: 37.975,
            lon: 23.735,
            approx: false,
          ),
        );
        store.addFav(
          const FavStop(
            name: 'ΟΜΟΝΟΙΑ',
            lat: 37.984,
            lon: 23.728,
            lines: ['040'],
          ),
        );
        final api = Api(
          client: MockClient((_) async => http.Response('{"lines": []}', 200)),
          cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
        );
        await t.pumpWidget(
          Deps(
            store: store,
            live: LiveHub(api),
            api: api,
            child: MaterialApp(
              theme: buildTheme(Brightness.light),
              home: const FavsScreen(),
            ),
          ),
        );
        await t.pump();
        expect(find.byKey(const ValueKey('routine-home')), findsOneWidget);
        expect(find.byKey(const ValueKey('routine-work')), findsOneWidget);
        expect(find.text('Ρουτίνες'), findsOneWidget);
        final homeY = t
            .getTopLeft(find.byKey(const ValueKey('routine-home')))
            .dy;
        final workY = t
            .getTopLeft(find.byKey(const ValueKey('routine-work')))
            .dy;
        final favY = t.getTopLeft(find.text('Ομονοια')).dy;
        expect(homeY, lessThan(workY));
        expect(workY, lessThan(favY));
      },
    );

    testWidgets(
      'LinePanel shows Retry button when static load fails and retries cleanly',
      (t) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final store = AppStore(prefs);
        var calls = 0;
        final api = Api(
          client: MockClient((r) async {
            if (r.url.path.endsWith('040.json')) {
              calls++;
              return http.Response('err', 500);
            }
            return http.Response('{"lines": []}', 200);
          }),
          cache: _MemCache(),
        );
        final scroll = ScrollController();
        addTearDown(scroll.dispose);
        await t.pumpWidget(
          Deps(
            store: store,
            live: LiveHub(api),
            api: api,
            child: MaterialApp(
              theme: buildTheme(Brightness.light),
              home: Scaffold(
                body: LinePanel(line: '040', scroll: scroll),
              ),
            ),
          ),
        );
        await t.pump();
        await t.pump(const Duration(milliseconds: 50));
        expect(find.byKey(const ValueKey('line-retry')), findsOneWidget);
        expect(calls, 1);
        await t.tap(find.byKey(const ValueKey('line-retry')));
        await t.pump();
        await t.pump(const Duration(milliseconds: 50));
        expect(calls, 2);
      },
    );

    testWidgets(
      'StopPanel shows Retry button when offline with no cached arrivals',
      (t) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final store = AppStore(prefs);
        final api = Api(
          client: MockClient(
            (_) async => throw const SocketException('offline'),
          ),
          cache: _MemCache(),
        );
        final scroll = ScrollController();
        addTearDown(scroll.dispose);
        await t.pumpWidget(
          Deps(
            store: store,
            live: LiveHub(api),
            api: api,
            child: MaterialApp(
              theme: buildTheme(Brightness.light),
              home: Scaffold(
                body: StopPanel(
                  stop: const StopRef(
                    name: 'ΣΥΝΤΑΓΜΑ',
                    lat: 37.975,
                    lon: 23.735,
                    lines: ['040'],
                  ),
                  scroll: scroll,
                ),
              ),
            ),
          ),
        );
        await t.pump();
        await t.pump(const Duration(milliseconds: 50));
        expect(find.byKey(const ValueKey('stop-retry')), findsOneWidget);
      },
    );
  });
}
