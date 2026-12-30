import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/muni.dart';
import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/line_panel.dart';
import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/muni_panel.dart';
import 'package:athens_transit/ui/plan_rows.dart';
import 'package:athens_transit/ui/route_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_cache.dart';

const Pt _p1 = (37.980, 23.730);
const Pt _p2 = (37.985, 23.735);
const Pt _p3 = (37.990, 23.740);

Future<({Api api, LiveHub hub, AppStore store})> _deps({
  http.Client? client,
}) async {
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(await SharedPreferences.getInstance());
  final api = Api(
    client: client ?? MockClient((_) async => http.Response('', 404)),
    cache: MemoryCache(),
  );
  final hub = LiveHub(api);
  addTearDown(hub.dispose);
  addTearDown(store.dispose);
  return (api: api, hub: hub, store: store);
}

Widget _app({
  required Api api,
  required LiveHub hub,
  required AppStore store,
  required Widget child,
  Locale locale = greek,
}) => Deps(
  api: api,
  live: hub,
  store: store,
  child: MaterialApp(
    theme: buildTheme(Brightness.light),
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    home: Scaffold(body: child),
  ),
);

void main() {
  tearDown(() {
    mapSel.value = null;
    tripDraw.value = null;
    tripPreviewLeg.value = null;
    debugLocale = null;
  });

  testWidgets(
    'Pack A: compact bus steps drop duplicate line/stop and show status on transfer leg',
    (t) async {
      debugLocale = greek;
      final d = await _deps();
      final depart = DateTime.now().add(const Duration(minutes: 15));
      const steps = [
        RouteStep(kind: StepKind.walk, from: '', to: 'ΑΡΧΗ', toAt: _p1, min: 3),
        RouteStep(
          kind: StepKind.bus,
          line: '040',
          from: 'ΑΡΧΗ',
          to: 'ΜΕΣΗ',
          toward: 'ΜΕΣΗ',
          fromAt: _p1,
          toAt: _p2,
          stops: 2,
          min: 6,
        ),
        RouteStep(
          kind: StepKind.bus,
          line: '550',
          from: 'ΜΕΣΗ',
          to: 'ΤΕΛΟΣ',
          toward: 'ΤΕΛΟΣ',
          fromAt: _p2,
          toAt: _p3,
          stops: 4,
          min: 10,
          wait: 4,
        ),
      ];
      final plan = parsePlan({
        'lines': {
          'oasa:040': {'id': 'oasa:040', 'label': '040', 'mode': 'bus'},
          'oasa:550': {'id': 'oasa:550', 'label': '550', 'mode': 'bus'},
        },
        'stops': {
          'oasa:1': {'id': 'oasa:1', 'name': 'ΑΡΧΗ'},
          'oasa:2': {'id': 'oasa:2', 'name': 'ΜΕΣΗ'},
          'oasa:3': {'id': 'oasa:3', 'name': 'ΤΕΛΟΣ'},
        },
        'itineraries': [
          {
            'depart_at': depart.millisecondsSinceEpoch ~/ 1000,
            'arrive_at': depart.millisecondsSinceEpoch ~/ 1000 + 1380,
            'duration_s': 1380,
            'transfers': 1,
            'legs': [
              {
                'kind': 'walk',
                'from': {'stop': null, 'lat': _p1.$1, 'lon': _p1.$2},
                'to': {'stop': 'oasa:1', 'lat': _p1.$1, 'lon': _p1.$2},
                'depart_at': 1000,
                'arrive_at': 1180,
                'distance_m': 200,
              },
              {
                'kind': 'ride',
                'line': 'oasa:040',
                'mode': 'bus',
                'headsign': 'ΜΕΣΗ',
                'from': {'stop': 'oasa:1', 'lat': _p1.$1, 'lon': _p1.$2},
                'to': {'stop': 'oasa:2', 'lat': _p2.$1, 'lon': _p2.$2},
                'depart_at': 1180,
                'arrive_at': 1540,
                'hops': 2,
              },
              {
                'kind': 'ride',
                'line': 'oasa:550',
                'mode': 'bus',
                'headsign': 'ΤΕΛΟΣ',
                'from': {'stop': 'oasa:2', 'lat': _p2.$1, 'lon': _p2.$2},
                'to': {'stop': 'oasa:3', 'lat': _p3.$1, 'lon': _p3.$2},
                'depart_at': 1780,
                'arrive_at': 2380,
                'hops': 4,
              },
            ],
          },
        ],
      })!;
      final draw = planDraw(plan.itineraries.single, plan);
      await t.pumpWidget(
        _app(
          api: d.api,
          hub: d.hub,
          store: d.store,
          child: RouteScreen(
            ix: const TripIndex(v: '', s: [], l: {}, ids: []),
            steps: steps,
            from: (label: 'ΑΡΧΗ', pts: const [_p1]),
            to: (label: 'ΤΕΛΟΣ', pts: const [_p3]),
            live: false,
            draw: draw,
            timed: (
              depart: depart,
              arrive: depart.add(const Duration(minutes: 23)),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();

      // No SwitchListTile clutter at top or bottom.
      expect(find.byType(SwitchListTile), findsNothing);
      // Compact primary button shows start time + follow.
      expect(
        find.text('Ξεκίνα στις ${RouteScreen.hm(depart)} · Ακολούθησε'),
        findsOneWidget,
      );
      // Bus step omits "Ανέβα στο 040" and uses "προς Μεση" beside LineBadge.
      expect(find.textContaining('Ανέβα στο 040'), findsNothing);
      expect(find.text('προς Μεση'), findsOneWidget);
      expect(find.text('προς Τελος'), findsOneWidget);
      // Boarding stop subtitle is omitted on bus 1 because preceding walk ended at ΑΡΧΗ.
      expect(find.text('Στάση: Αρχη'), findsNothing);
      // Both bus legs show arrival status chip («Πρόγρ.» when not live).
      expect(find.text('Πρόγρ.'), findsNWidgets(2));
      // Tapping bus step 1 highlights its leg on the map.
      await t.tap(find.byKey(const ValueKey('routeStepTap1')));
      await t.pumpAndSettle();
      expect(tripPreviewLeg.value, tripLegForStep(draw, steps[1]));
      // Tapping again closes inline board and clears leg highlight.
      await t.tap(find.byKey(const ValueKey('routeStepTap1')));
      await t.pumpAndSettle();
      expect(tripPreviewLeg.value, isNull);
    },
  );

  testWidgets(
    'Pack B: PlanRow shows «Καλύτερη επιλογή» badge when best is true',
    (t) async {
      debugLocale = greek;
      final d = await _deps();
      final dep = d.hub.nowS + 600;
      final plan = parsePlan({
        'lines': {
          'oasa:52': {'id': 'oasa:52', 'label': '52', 'mode': 'bus'},
        },
        'stops': {
          'oasa:1': {'id': 'oasa:1', 'name': 'ΑΡΧΗ'},
          'oasa:2': {'id': 'oasa:2', 'name': 'ΤΕΛΟΣ'},
        },
        'itineraries': [
          {
            'depart_at': dep,
            'arrive_at': dep + 1800,
            'duration_s': 1800,
            'transfers': 0,
            'legs': [
              {
                'kind': 'ride',
                'line': 'oasa:52',
                'mode': 'bus',
                'from': {'stop': 'oasa:1', 'lat': _p1.$1, 'lon': _p1.$2},
                'to': {'stop': 'oasa:2', 'lat': _p2.$1, 'lon': _p2.$2},
                'depart_at': dep,
                'arrive_at': dep + 1800,
                'hops': 10,
              },
            ],
          },
        ],
      })!;
      await t.pumpWidget(
        _app(
          api: d.api,
          hub: d.hub,
          store: d.store,
          child: PlanRow(
            it: plan.itineraries.single,
            r: plan,
            ix: null,
            now: false,
            best: true,
            onTap: () {},
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('planBestBadge')), findsOneWidget);
      expect(find.text('Καλύτερη επιλογή'), findsOneWidget);
    },
  );

  testWidgets(
    'Pack C: AreaSearch lets riders save a search result directly as Home',
    (t) async {
      debugLocale = greek;
      final client = MockClient((r) async {
        if (r.url.path.contains('/api')) {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'features': [
                  {
                    'type': 'Feature',
                    'geometry': {
                      'type': 'Point',
                      'coordinates': [23.738, 38.001],
                    },
                    'properties': {'name': 'Κυψέλη', 'city': 'Αθήνα'},
                  },
                ],
              }),
            ),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('', 404);
      });
      final d = await _deps(client: client);
      await t.pumpWidget(
        _app(
          api: d.api,
          hub: d.hub,
          store: d.store,
          child: AreaSearch(onPin: (_) {}),
        ),
      );
      await t.enterText(find.byType(TextField), 'Κυψέλη');
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      final btn = find.byKey(const ValueKey('areaSaveHome-Κυψέλη'));
      expect(btn, findsOneWidget);
      await t.tap(btn);
      await t.pumpAndSettle();
      expect(d.store.home?.label, 'Κυψέλη');
      expect(find.text('Αποθηκεύτηκε ως σπίτι: Κυψέλη'), findsOneWidget);
    },
  );

  testWidgets(
    'Pack C: LinePanel and MuniPanel omit old lineFitRoute header button',
    (t) async {
      debugLocale = greek;
      final client = MockClient((r) async {
        if (r.url.host == 'transit.haroldpoi.dev') {
          return http.Response(
            File('test/fixtures/line-040.json').readAsStringSync(),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (r.url.path.endsWith('/lines.json')) {
          return http.Response(
            jsonEncode({
              'lines': [
                {
                  'id': '040',
                  'name': 'ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ',
                  'color': '#153ce0',
                  'text_color': '#ffffff',
                  'kind': 'bus',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response(
          File('test/fixtures/lines-040.json').readAsStringSync(),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      SharedPreferences.setMockInitialValues({});
      final store = AppStore(await SharedPreferences.getInstance());
      final api = Api(
        client: client,
        cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
      );
      final hub = LiveHub(api);
      addTearDown(hub.dispose);
      addTearDown(store.dispose);

      await t.pumpWidget(
        _app(
          api: api,
          hub: hub,
          store: store,
          child: LinePanel(line: '040', scroll: ScrollController()),
        ),
      );
      await t.pump();
      expect(find.byKey(const ValueKey('lineFitRoute')), findsNothing);
      expect(find.byIcon(Icons.map_outlined), findsNothing);
      expect(find.byIcon(Icons.map), findsNothing);

      const card = MuniCard(
        id: 'm1',
        municipality: 'Χαλάνδρι',
        ref: '1',
        name: 'Δημοτική Γραμμή 1',
        routes: [],
        table: null,
        lines: [],
      );
      await t.pumpWidget(
        _app(
          api: api,
          hub: hub,
          store: store,
          child: MuniPanel(card: card, scroll: ScrollController()),
        ),
      );
      await t.pump();
      expect(find.byKey(const ValueKey('lineFitRoute')), findsNothing);
      expect(find.byIcon(Icons.map_outlined), findsNothing);
      expect(find.byIcon(Icons.map), findsNothing);
    },
  );
}
