// #111: a planned trip's detail says «Προλαβαίνεις» when comfortable, or «Οριακά» with the reason,
// the best alternative and «Δες την» when tight (matching the web planner).
import 'dart:io';

import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_sel.dart' show PlanEnd;
import 'package:athens_transit/ui/route_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'plan_test.dart' show leg;

// 08:00 in Athens (EET, UTC+2).
final _base = DateTime.utc(2026, 12, 10, 6, 0).millisecondsSinceEpoch ~/ 1000;
const _ix = TripIndex(v: '', s: [], l: {}, ids: []);
const PlanEnd _from = (label: 'Αρχή', pts: [(38.0, 23.7)]);
const PlanEnd _to = (label: 'Τέλος', pts: [(38.02, 23.7)]);

PlanResponse _plan(List<Map<String, dynamic>> trips) => parsePlan({
      'service_day': '2026-12-10',
      'after': _base,
      'last': false,
      'walk_only': null,
      'sources': [],
      'lines': {
        'oasa:040': {'id': 'oasa:040', 'label': '040', 'mode': 'bus', 'color': '#123456'},
        'stasy:M2': {'id': 'stasy:M2', 'label': 'M2', 'mode': 'metro'},
      },
      'stops': {
        'oasa:100': {'id': 'oasa:100', 'name': 'ΑΡΧΗ'},
        'oasa:102': {'id': 'oasa:102', 'name': 'ΑΛΛΑΓΗ'},
        'stasy:a': {'id': 'stasy:a', 'name': 'Σύνταγμα'},
        'stasy:b': {'id': 'stasy:b', 'name': 'Ελληνικό'},
      },
      'itineraries': trips,
    })!;

Map<String, dynamic> _trip(List<Map<String, dynamic>> legs, int durationS) => {
      'depart_at': legs.first['depart_at'],
      'arrive_at': legs.last['arrive_at'],
      'duration_s': durationS,
      'transfers': 1,
      'walk_m': 300,
      'legs': legs,
    };

// 08:10 → 09:00 (50′), with 4′ to spare at the change.
final _comfortableChange = _trip([
  leg('walk', null, 'oasa:100', _base + 600, _base + 900, dist: 250),
  leg('ride', 'oasa:100', 'oasa:102', _base + 1020, _base + 1800, line: 'oasa:040', mode: 'bus', head: 'ΤΕΛΟΣ', hops: 2),
  leg('walk', 'oasa:102', 'stasy:a', _base + 1800, _base + 1860, dist: 20),
  leg('ride', 'stasy:a', 'stasy:b', _base + 2100, _base + 3000, line: 'stasy:M2', mode: 'metro', head: 'Ελληνικό', hops: 10),
  leg('walk', 'stasy:b', null, _base + 3000, _base + 3600, dist: 0),
], 3000);

// 08:10 → 08:40 (30′), direct.
final _comfortableDirect = _trip([
  leg('ride', 'oasa:100', 'oasa:102', _base + 600, _base + 2400, line: 'oasa:040', mode: 'bus', head: 'ΤΕΛΟΣ', hops: 5),
], 1800);

// 08:00 → 08:40 (40′), leaving now.
final _tightLeaveNow = _trip([
  leg('ride', 'oasa:100', 'oasa:102', _base, _base + 1200, line: 'oasa:040', mode: 'bus', head: 'ΤΕΛΟΣ', hops: 2),
  leg('walk', 'oasa:102', 'stasy:a', _base + 1200, _base + 1260, dist: 20),
  leg('ride', 'stasy:a', 'stasy:b', _base + 1350, _base + 2400, line: 'stasy:M2', mode: 'metro', head: 'Ελληνικό', hops: 10),
], 2400);

// 08:10 → 08:56 (46′), comfortable.
final _alt46 = _trip([
  leg('walk', null, 'oasa:100', _base + 600, _base + 900, dist: 250),
  leg('ride', 'oasa:100', 'oasa:102', _base + 1020, _base + 1800, line: 'oasa:040', mode: 'bus', head: 'ΤΕΛΟΣ', hops: 2),
  leg('walk', 'oasa:102', 'stasy:a', _base + 1800, _base + 1860, dist: 20),
  leg('ride', 'stasy:a', 'stasy:b', _base + 2100, _base + 3180, line: 'stasy:M2', mode: 'metro', head: 'Ελληνικό', hops: 10),
  leg('walk', 'stasy:b', null, _base + 3180, _base + 3360, dist: 0),
], 2760);

// 08:10 → 08:40 (30′), comfortable with the same duration as the tight trip.
final _altSame = _trip([
  leg('walk', null, 'oasa:100', _base + 600, _base + 900, dist: 250),
  leg('ride', 'oasa:100', 'oasa:102', _base + 1020, _base + 1500, line: 'oasa:040', mode: 'bus', head: 'ΤΕΛΟΣ', hops: 2),
  leg('walk', 'oasa:102', 'stasy:a', _base + 1500, _base + 1560, dist: 20),
  leg('ride', 'stasy:a', 'stasy:b', _base + 1800, _base + 2220, line: 'stasy:M2', mode: 'metro', head: 'Ελληνικό', hops: 10),
  leg('walk', 'stasy:b', null, _base + 2220, _base + 2400, dist: 0),
], 1800);

// 08:10 → 08:40 (30′), with 1′ to spare at the change.
final _tightChange = _trip([
  leg('ride', 'oasa:100', 'oasa:102', _base + 600, _base + 1200, line: 'oasa:040', mode: 'bus', head: 'ΤΕΛΟΣ', hops: 2),
  leg('walk', 'oasa:102', 'stasy:a', _base + 1200, _base + 1260, dist: 20),
  leg('ride', 'stasy:a', 'stasy:b', _base + 1320, _base + 2400, line: 'stasy:M2', mode: 'metro', head: 'Ελληνικό', hops: 10),
], 1800);

Future<void> _pump(WidgetTester t, RouteScreen screen, {required int nowS}) async {
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(await SharedPreferences.getInstance());
  final api = Api(
    client: MockClient((_) async => http.Response('', 404)),
    cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
    clockMs: () => nowS * 1000,
  );
  final live = LiveHub(api, clockMs: () => nowS * 1000);
  addTearDown(live.dispose);
  addTearDown(store.dispose);
  debugLocale = greek;
  addTearDown(() => debugLocale = null);
  t.view.physicalSize = const Size(1080, 2600);
  t.view.devicePixelRatio = 2.75;
  addTearDown(t.view.reset);
  await t.pumpWidget(Deps(
    store: store,
    live: live,
    api: api,
    child: MaterialApp(
      theme: buildTheme(Brightness.light),
      locale: greek,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: screen,
    ),
  ));
  await t.pump();
}

RouteScreen _screen(PlanResponse r, Itinerary it, {Itinerary? alternative, VoidCallback? onAlternative}) => RouteScreen(
      ix: _ix,
      steps: planSteps(it, r, null),
      from: _from,
      to: _to,
      live: false,
      itinerary: it,
      planResponse: r,
      alternative: alternative,
      onAlternative: onAlternative,
      timed: (
        depart: DateTime.fromMillisecondsSinceEpoch(it.departAt * 1000, isUtc: true),
        arrive: DateTime.fromMillisecondsSinceEpoch(it.arriveAt * 1000, isUtc: true),
      ),
    );

void main() {
  testWidgets('a comfortable trip with a change says «Προλαβαίνεις» and shows no tight box', (t) async {
    final r = _plan([_comfortableChange]);
    await _pump(t, _screen(r, r.itineraries.single), nowS: _base);
    expect(find.text('Προλαβαίνεις · φτάνεις 4′ πριν την αλλαγή'), findsOneWidget);
    expect(find.byKey(const ValueKey('plannerTightBox')), findsNothing);
    expect(find.text('Δες την'), findsNothing);
  });

  testWidgets('a comfortable direct trip says «Προλαβαίνεις» and shows no tight box', (t) async {
    final r = _plan([_comfortableDirect]);
    await _pump(t, _screen(r, r.itineraries.single), nowS: _base);
    expect(find.text('Προλαβαίνεις'), findsOneWidget);
    expect(find.byKey(const ValueKey('plannerTightBox')), findsNothing);
    expect(find.text('Δες την'), findsNothing);
  });

  testWidgets('a tight trip leaves now: the box names the reason and the alternative, and «Δες την» opens it', (t) async {
    final r = _plan([_tightLeaveNow, _alt46]);
    final tight = r.itineraries.first, alt = r.itineraries.last;
    var opened = 0;
    await _pump(t, _screen(r, tight, alternative: alt, onAlternative: () => opened++), nowS: _base);
    expect(find.text('Οριακά'), findsOneWidget);
    expect(find.byKey(const ValueKey('plannerTightBox')), findsOneWidget);
    expect(find.text('Οριακά: ξεκίνα τώρα'), findsOneWidget);
    expect(find.text('Πιο άνετη επιλογή: 08:10 → 08:56 · 46′ (+6′)'), findsOneWidget);
    await t.tap(find.text('Δες την'));
    expect(opened, 1);
  });

  testWidgets('a tight change names its wait, and shows no alternative action when there is none', (t) async {
    final r = _plan([_tightChange]);
    await _pump(t, _screen(r, r.itineraries.single), nowS: _base);
    expect(find.text('Οριακά'), findsOneWidget);
    expect(find.text('Οριακά: αλλαγή με 1′ αναμονή'), findsOneWidget);
    expect(find.text('Δες την'), findsNothing);
  });

  testWidgets('an alternative of the same duration says «ίδια διάρκεια»', (t) async {
    final r = _plan([_tightChange, _altSame]);
    await _pump(t, _screen(r, r.itineraries.first, alternative: r.itineraries.last, onAlternative: () {}), nowS: _base);
    expect(find.text('Πιο άνετη επιλογή: 08:10 → 08:40 · 30′ · ίδια διάρκεια'), findsOneWidget);
    expect(find.text('Δες την'), findsOneWidget);
  });
}
