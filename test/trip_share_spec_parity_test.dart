// Parity with web 0962857: the Telegram trip share carries the trip link (?from=&to=&fn=&tn= on the city's
// page) and each ride's departure time, as the bot lists them.
import 'dart:io';

import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/core/route_steps.dart';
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

const Pt _a = (37.975512, 23.735549),
    _b = (37.9842, 23.7287),
    _c = (38.0734, 23.8082);
final PlanEnd _from = (label: 'Σύνταγμα', pts: const [_a]);
final PlanEnd _to = (label: 'Κηφισιά', pts: const [_c]);
const _ix = TripIndex(v: '', s: [], l: {}, ids: []);

int _epoch(int h, int m) =>
    DateTime.utc(2026, 12, 18, h, m).millisecondsSinceEpoch ~/ 1000;

final _depart = DateTime.utc(2026, 12, 18, 6, 2); // 08:02 Athens (EET)
final _arrive = DateTime.utc(2026, 12, 18, 6, 37); // 08:37 Athens

final _steps = [
  RouteStep(kind: StepKind.walk, from: '', to: 'Σύνταγμα', toAt: _a, min: 3),
  RouteStep(
    kind: StepKind.bus,
    line: '040',
    from: 'Σύνταγμα',
    to: 'Ομόνοια',
    toward: 'Ομόνοια',
    fromAt: _a,
    toAt: _b,
    stops: 2,
    min: 6,
    departAt: _epoch(6, 12),
  ),
  RouteStep(
    kind: StepKind.metro,
    line: 'M1',
    from: 'Ομόνοια',
    to: 'Κηφισιά',
    toward: 'Κηφισιά',
    fromAt: _b,
    toAt: _c,
    min: 20,
    wait: 4,
    departAt: _epoch(6, 20),
  ),
  RouteStep(kind: StepKind.walk, from: 'Κηφισιά', to: '', fromAt: _c, min: 2),
];

final _itinerary = Itinerary(
  departAt: _depart.millisecondsSinceEpoch ~/ 1000,
  arriveAt: _arrive.millisecondsSinceEpoch ~/ 1000,
  durationS: 35 * 60,
  transfers: 1,
  walkM: 250,
  legs: [
    PlanLeg(
      kind: 'walk',
      departAt: _epoch(6, 2),
      arriveAt: _epoch(6, 5),
      fromAt: _a,
      toAt: _a,
    ),
    PlanLeg(
      kind: 'ride',
      line: 'oasa:040',
      mode: 'bus',
      headsign: 'Ομόνοια',
      departAt: _epoch(6, 12),
      arriveAt: _epoch(6, 18),
      hops: 2,
      fromStop: 'oasa:1',
      toStop: 'oasa:2',
      fromAt: _a,
      toAt: _b,
    ),
    PlanLeg(
      kind: 'walk',
      departAt: _epoch(6, 18),
      arriveAt: _epoch(6, 20),
      fromAt: _b,
      toAt: _b,
    ),
    PlanLeg(
      kind: 'ride',
      line: 'stasy:M1',
      mode: 'metro',
      headsign: 'Κηφισιά',
      departAt: _epoch(6, 20),
      arriveAt: _epoch(6, 40),
      hops: 5,
      fromStop: 'stasy:1',
      toStop: 'stasy:2',
      fromAt: _b,
      toAt: _c,
    ),
    PlanLeg(
      kind: 'walk',
      departAt: _epoch(6, 40),
      arriveAt: _epoch(6, 42),
      fromAt: _c,
      toAt: _c,
    ),
  ],
);

Future<void> _pump(
  WidgetTester t, {
  City city = City.athens,
  List<RouteStep>? steps,
}) async {
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(await SharedPreferences.getInstance(), city: city);
  final api = Api(
    client: MockClient((_) async => http.Response('', 404)),
    cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
  );
  final live = LiveHub(api);
  addTearDown(live.dispose);
  addTearDown(store.dispose);
  t.view.physicalSize = const Size(1080, 2600);
  t.view.devicePixelRatio = 2.75;
  addTearDown(t.view.reset);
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
        home: RouteScreen(
          ix: _ix,
          steps: steps ?? _steps,
          from: _from,
          to: _to,
          live: false,
          timed: (depart: _depart, arrive: _arrive),
          itinerary: _itinerary,
        ),
      ),
    ),
  );
}

Future<Map<String, Object?>> _share(
  WidgetTester t, {
  City city = City.athens,
  List<RouteStep>? steps,
}) async {
  debugLocale = greek;
  addTearDown(() => debugLocale = null);
  final prevLaunch = tripShareLauncher;
  final prevReq = tripTelegramRequester;
  Map<String, Object?>? sentTrip;
  String? sentCity;
  tripTelegramRequester = (trip, c) async {
    sentTrip = trip;
    sentCity = c;
    return 't0123456789abcdef0123';
  };
  tripShareLauncher = (_) async => true;
  addTearDown(() {
    tripShareLauncher = prevLaunch;
    tripTelegramRequester = prevReq;
  });
  await _pump(t, city: city, steps: steps);
  await t.pump();
  await t.tap(find.byKey(const ValueKey('routeShareTelegram')));
  await t.pumpAndSettle();
  expect(sentTrip, isNotNull);
  expect(sentCity, city.id);
  await t.pumpWidget(const SizedBox.shrink());
  return sentTrip!;
}

void main() {
  testWidgets(
    'the trip share payload carries the trip link and each ride departure',
    (t) async {
      final trip = await _share(t);
      final url = trip['url'];
      expect(url, isA<String>(), reason: 'web 0962857 sends the trip link');
      final u = Uri.parse(url as String);
      expect(u.scheme, 'https');
      expect(u.host, 'staseis.gr');
      expect(u.pathSegments, ['athens']);
      expect(u.queryParameters, {
        'from': '37.97551,23.73555',
        'fn': 'Σύνταγμα',
        'to': '38.0734,23.8082',
        'tn': 'Κηφισιά',
      });
      final rides = trip['rides'] as List;
      expect([for (final r in rides) (r as Map)['at']], ['08:12', '08:20']);
    },
  );

  testWidgets('a delayed train shares its current step departure', (t) async {
    final steps = [
      _steps.first,
      RouteStep(
        kind: StepKind.bus,
        line: '040',
        from: 'Σύνταγμα',
        to: 'Ομόνοια',
        toward: 'Ομόνοια',
        fromAt: _a,
        toAt: _b,
        stops: 2,
        min: 6,
        departAt: _epoch(6, 18),
      ),
      _steps[2],
      _steps[3],
    ];
    final trip = await _share(t, steps: steps);
    final rides = (trip['rides'] as List).cast<Map<String, Object?>>();
    expect(rides.first['at'], '08:18');
  });

  testWidgets('the trip link uses the open city', (t) async {
    final trip = await _share(t, city: City.thessaloniki);
    final u = Uri.parse(trip['url'] as String);
    expect(u.pathSegments, ['thessaloniki']);
    expect(u.queryParameters['from'], '37.97551,23.73555');
    expect(u.queryParameters['to'], '38.0734,23.8082');
  });

  testWidgets(
    'the plain Telegram fallback carries the trip link and ride times',
    (t) async {
      debugLocale = greek;
      addTearDown(() => debugLocale = null);
      final prevLaunch = tripShareLauncher;
      final prevReq = tripTelegramRequester;
      final shared = <Uri>[];
      tripTelegramRequester = (_, _) async => null;
      tripShareLauncher = (url) async {
        shared.add(url);
        return true;
      };
      addTearDown(() {
        tripShareLauncher = prevLaunch;
        tripTelegramRequester = prevReq;
      });
      await _pump(t);
      await t.pump();
      await t.tap(find.byKey(const ValueKey('routeShareTelegram')));
      await t.pumpAndSettle();
      final link = shared.single;
      expect(link.host, 't.me');
      expect(link.path, '/share/url');
      final tripUrl = Uri.parse(link.queryParameters['url']!);
      expect(tripUrl.host, 'staseis.gr');
      expect(tripUrl.pathSegments, ['athens']);
      expect(tripUrl.queryParameters, {
        'from': '37.97551,23.73555',
        'fn': 'Σύνταγμα',
        'to': '38.0734,23.8082',
        'tn': 'Κηφισιά',
      });
      final text = link.queryParameters['text']!;
      expect(text, contains('08:12 040 προς Ομόνοια: Σύνταγμα → Ομόνοια'));
      expect(text, contains('08:20 Μετρό M1 προς Κηφισιά: Ομόνοια → Κηφισιά'));
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
