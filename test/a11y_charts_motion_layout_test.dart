import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/live_quality.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/muni.dart';
import 'package:athens_transit/core/near_home.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/add_stop_screen.dart';
import 'package:athens_transit/ui/alert_sheet.dart';
import 'package:athens_transit/ui/alerts_screen.dart';
import 'package:athens_transit/ui/follow.dart';
import 'package:athens_transit/ui/help.dart';
import 'package:athens_transit/ui/levels.dart';
import 'package:athens_transit/ui/line_panel.dart';
import 'package:athens_transit/ui/line_speed.dart';
import 'package:athens_transit/ui/lines_picker.dart';
import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/muni_report.dart';
import 'package:athens_transit/ui/planner_screen.dart';
import 'package:athens_transit/ui/quality_pill.dart';
import 'package:athens_transit/ui/ride.dart';
import 'package:athens_transit/ui/search.dart';
import 'package:athens_transit/ui/settings_screen.dart';
import 'package:athens_transit/ui/stats_screen.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _jsonHeaders = {'content-type': 'application/json; charset=utf-8'};

Map<String, dynamic> _dayJson(String date, {double kmh = 18.0, int veh = 24}) {
  final dt = DateTime.parse('${date}T00:00:00Z')
      .subtract(const Duration(hours: 3));
  final t0 = dt.millisecondsSinceEpoch ~/ 1000;
  return {
    'version': 1,
    'date': date,
    'tz': 'Europe/Athens',
    'generated_at': t0 + 86400,
    'first_fix': t0,
    'last_fix': t0 + 86399,
    'fixes': 240,
    'vehicles': veh,
    'lines': 1,
    'by_line': [
      {
        'line': '040',
        'fixes': 120,
        'vehicles': veh,
        'time_s': 3600.0,
        'dist_m': kmh * 1000.0,
      },
    ],
    'hours': [
      for (var h = 0; h < 24; h++)
        {
          'h': h,
          'fixes': 10,
          'vehicles': h == 8 ? veh : 10,
          'lines': 1,
          'dist_m': (h == 8 ? kmh : 14.0) * 1000.0,
          'time_s': 3600.0,
        },
    ],
    'headways': {
      'from_h': 7,
      'to_h': 21,
      'by_line': [
        {
          'line': '040',
          'dir': 0,
          'n': 90,
          'mean_headway_s': 540,
          'median_headway_s': 450,
          'cv_h': 0.75,
          'wait_min': 7.0,
          'ewt_min': 1.0,
          'off_headway_share': 0.2,
          'los': 'D',
        },
      ],
    },
  };
}

Future<(AppStore, Api, LiveHub)> _deps(MockClient client) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final api = Api(
    client: client,
    cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
  );
  return (AppStore(prefs), api, LiveHub(api));
}

Future<void> _settle(WidgetTester t, bool Function() done) async {
  for (var i = 0; i < 150 && !done(); i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await t.pump();
  }
}

Widget _app({
  required Widget child,
  AppStore? store,
  Api? api,
  LiveHub? live,
  Locale locale = english,
  TextScaler textScaler = TextScaler.noScaling,
}) {
  Widget home = MediaQuery(
    data: MediaQueryData(textScaler: textScaler),
    child: child,
  );
  home = MaterialApp(
    theme: buildTheme(Brightness.light),
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    builder: (context, inner) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: textScaler),
      child: inner!,
    ),
    home: Scaffold(body: child),
  );
  if (store != null && api != null && live != null) {
    return Deps(store: store, live: live, api: api, child: home);
  }
  return home;
}

void main() {
  tearDown(() {
    debugLocale = null;
    homeOpen.value = false;
    homeTab.value = 0;
  });

  group(
    'Requirement 1 & 2: Chart semantics, data tables, and non-color encoding',
    () {
      testWidgets(
        'AccessibleChartFrame exposes semantic summary and toggles data table',
        (t) async {
          final sem = t.ensureSemantics();
          await t.pumpWidget(
            _app(
              child: const AccessibleChartFrame(
                tableKey: ValueKey('testTableBtn'),
                summary: 'Hourly speed summary 12 to 22 km/h',
                columns: ['Hour', 'Speed'],
                rows: [
                  ['08:00', '18.5 km/h'],
                  ['09:00', '21.0 km/h'],
                ],
                child: SizedBox(height: 60),
              ),
            ),
          );
          await t.pumpAndSettle();

          expect(
            find.bySemanticsLabel('Hourly speed summary 12 to 22 km/h'),
            findsOneWidget,
          );
          expect(find.text('18.5 km/h'), findsNothing);

          await t.tap(find.byKey(const ValueKey('testTableBtn')));
          await t.pumpAndSettle();
          expect(find.text('08:00'), findsOneWidget);
          expect(find.text('18.5 km/h'), findsOneWidget);
          expect(find.text('21.0 km/h'), findsOneWidget);

          await t.tap(find.byKey(const ValueKey('testTableBtn')));
          await t.pumpAndSettle();
          expect(find.text('18.5 km/h'), findsNothing);
          sem.dispose();
        },
      );

      testWidgets(
        'StatsScreen trends charts expose AccessibleChartFrame and hatched weekend bars',
        (t) async {
          debugLocale = english;
          final client = MockClient((r) async {
            if (r.url.path.endsWith('/index.json')) {
              return http.Response(
                jsonEncode({
                  'days': ['2026-10-09', '2026-10-10', '2026-10-11'],
                }),
                200,
                headers: _jsonHeaders,
              );
            }
            if (r.url.path.endsWith('/2026-10-09.json')) {
              return http.Response(
                jsonEncode(_dayJson('2026-10-09', kmh: 19.2, veh: 42)),
                200,
                headers: _jsonHeaders,
              );
            }
            if (r.url.path.endsWith('/2026-10-10.json')) {
              return http.Response(
                jsonEncode(_dayJson('2026-10-10', kmh: 22.4, veh: 26)),
                200,
                headers: _jsonHeaders,
              );
            }
            if (r.url.path.endsWith('/2026-10-11.json')) {
              return http.Response(
                jsonEncode(_dayJson('2026-10-11', kmh: 21.0, veh: 24)),
                200,
                headers: _jsonHeaders,
              );
            }
            if (r.url.path.endsWith('/stats')) {
              return http.Response(
                jsonEncode(_dayJson('2026-10-11')),
                200,
                headers: _jsonHeaders,
              );
            }
            return http.Response('', 404);
          });
          final (store, api, live) = await _deps(client);
          await t.pumpWidget(
            _app(
              store: store,
              api: api,
              live: live,
              child: const StatsScreen(),
            ),
          );
          await t.pump();

          // Switch to Trends tab.
          await t.tap(find.text('Trends'));
          await t.pump();
          await t.pump(const Duration(milliseconds: 500));
          await _settle(
            t,
            () => find.byType(AccessibleChartFrame).evaluate().isNotEmpty,
          );
          await t.pumpAndSettle();

          // Expand hourly speed table and verify exact value.
          await t.ensureVisible(
            find.byKey(const ValueKey('statsSpeedTableBtn')),
          );
          await t.pumpAndSettle();
          await t.tap(find.byKey(const ValueKey('statsSpeedTableBtn')));
          await t.pumpAndSettle();
          expect(find.text('08:00'), findsOneWidget);
          expect(find.textContaining('km/h'), findsWidgets);

          // Scroll to weekday/weekend buses chart and verify hatched bars + data table.
          await t.scrollUntilVisible(
            find.byKey(const ValueKey('statsBusesTableBtn')),
            200,
            scrollable: find.byType(Scrollable).last,
          );
          await t.pumpAndSettle();
          final hatchedBars = t
              .widgetList<PatternBar>(find.byType(PatternBar))
              .where((b) => b.hatched)
              .length;
          expect(hatchedBars, greaterThanOrEqualTo(24));
          await t.tap(find.byKey(const ValueKey('statsBusesTableBtn')));
          await t.pumpAndSettle();
          expect(find.text('42'), findsOneWidget);
        },
      );

      testWidgets(
        'showLineSpeed exposes AccessibleChartFrame and hatched weekend bars',
        (t) async {
          debugLocale = english;
          final client = MockClient((r) async {
            if (r.url.path.endsWith('/index.json')) {
              return http.Response(
                jsonEncode({
                  'days': ['2026-10-09', '2026-10-10'],
                }),
                200,
                headers: _jsonHeaders,
              );
            }
            if (r.url.path.endsWith('/2026-10-09.json')) {
              return http.Response(
                jsonEncode(_dayJson('2026-10-09', kmh: 16.5)),
                200,
                headers: _jsonHeaders,
              );
            }
            if (r.url.path.endsWith('/2026-10-10.json')) {
              return http.Response(
                jsonEncode(_dayJson('2026-10-10', kmh: 23.0)),
                200,
                headers: _jsonHeaders,
              );
            }
            return http.Response('', 404);
          });
          final (store, api, live) = await _deps(client);
          const vehicle = Vehicle(
            id: 'v1',
            line: '040',
            lat: 37.97,
            lon: 23.73,
            positionAt: 1700000000,
            speed: 5.0,
            pathSpeeds: [4.0, 5.0, 6.0, 7.0],
          );
          await t.pumpWidget(
            _app(
              store: store,
              api: api,
              live: live,
              child: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () =>
                      showLineSpeed(context, line: '040', vehicle: vehicle),
                  child: const Text('open'),
                ),
              ),
            ),
          );
          await t.tap(find.text('open'));
          await t.pump();
          await t.pump(const Duration(milliseconds: 500));
          await _settle(
            t,
            () => find.byType(AccessibleChartFrame).evaluate().length >= 2,
          );
          await t.pumpAndSettle();

          expect(find.byType(AccessibleChartFrame), findsNWidgets(2));
          expect(
            t
                .widgetList<PatternBar>(find.byType(PatternBar))
                .where((b) => b.hatched),
            isNotEmpty,
          );

          await t.ensureVisible(
            find.byKey(const ValueKey('lineSpeedAheadTableBtn')),
          );
          await t.pumpAndSettle();
          await t.tap(find.byKey(const ValueKey('lineSpeedAheadTableBtn')));
          await t.pumpAndSettle();
          expect(find.text('0–200 m'), findsOneWidget);
          expect(find.text('14 km/h'), findsOneWidget);

          await t.ensureVisible(
            find.byKey(const ValueKey('lineSpeedHistoryTableBtn')),
          );
          await t.pumpAndSettle();
          await t.tap(find.byKey(const ValueKey('lineSpeedHistoryTableBtn')));
          await t.pumpAndSettle();
          expect(find.text('16.5 km/h'), findsOneWidget);
          expect(find.text('23.0 km/h'), findsOneWidget);
        },
      );

      testWidgets(
        'QualityPill 7-day chart exposes AccessibleChartFrame with expandable table',
        (t) async {
          debugLocale = english;
          final dayRe = RegExp(r'/days/(\d{4}-\d{2}-\d{2})\.json$');
          final client = MockClient((r) async {
            final m = dayRe.firstMatch(r.url.path);
            if (m != null) {
              return http.Response(
                jsonEncode(_dayJson(m[1]!)),
                200,
                headers: _jsonHeaders,
              );
            }
            if (r.url.path.endsWith('/schedule')) {
              return http.Response(
                jsonEncode({
                  'directions': [
                    {
                      'direction': 0,
                      'headsign': 'ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ',
                      'departures': [],
                    },
                    {
                      'direction': 1,
                      'headsign': 'ΣΥΝΤΑΓΜΑ - ΠΕΙΡΑΙΑΣ',
                      'departures': [],
                    },
                  ],
                }),
                200,
                headers: _jsonHeaders,
              );
            }
            return http.Response('', 404);
          });
          final (store, api, live) = await _deps(client);
          await t.pumpWidget(
            _app(
              store: store,
              api: api,
              live: live,
              child: const SingleChildScrollView(
                child: QualityPill(
                  line: '040',
                  headsign: 'ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ',
                ),
              ),
            ),
          );
          await _settle(
            t,
            () => find
                .byKey(const ValueKey('qualityDisclosure'))
                .evaluate()
                .isNotEmpty,
          );

          await t.tap(find.byKey(const ValueKey('qualityDisclosure')));
          await t.pump();
          await _settle(
            t,
            () => find
                .byKey(const ValueKey('qualityChartTableBtn'))
                .evaluate()
                .isNotEmpty,
          );

          expect(find.byType(AccessibleChartFrame), findsOneWidget);
          await t.tap(find.byKey(const ValueKey('qualityChartTableBtn')));
          await t.pumpAndSettle();
          expect(find.text('7′'), findsWidgets);
        },
      );

      testWidgets(
        'LevelLegend shows a round dot in the map ring colour for each level',
        (t) async {
          await t.pumpWidget(_app(child: const LevelLegend()));
          await t.pumpAndSettle();

          for (final level in QualityLevel.values) {
            final dot = t.widget<Container>(
              find.byKey(ValueKey('levelDot-${level.name}')),
            );
            final box = dot.decoration! as BoxDecoration;
            expect(box.shape, BoxShape.circle);
            expect(box.color, levelFill(level));
          }
        },
      );
    },
  );

  group('Requirement 3: Reduce Motion gating', () {
    test('shouldGlideFrame skips 100 ms vehiclesOnly frames when motionReduced is true and skips all when paused', () {
      expect(
        shouldGlideFrame(
          vehiclesOnly: true,
          motionReduced: false,
          paused: false,
          shown: true,
          busy: false,
          vehiclesShown: 5,
          smoothMax: 40,
        ),
        isTrue,
      );
      expect(
        shouldGlideFrame(
          vehiclesOnly: true,
          motionReduced: true,
          paused: false,
          shown: true,
          busy: false,
          vehiclesShown: 5,
          smoothMax: 40,
        ),
        isFalse,
      );
      expect(
        shouldGlideFrame(
          vehiclesOnly: false,
          motionReduced: true,
          paused: false,
          shown: true,
          busy: false,
          vehiclesShown: 5,
          smoothMax: 40,
        ),
        isTrue,
      );
      expect(
        shouldGlideFrame(
          vehiclesOnly: false,
          motionReduced: false,
          paused: true,
          shown: true,
          busy: false,
          vehiclesShown: 5,
          smoothMax: 40,
        ),
        isFalse,
      );
    });
  });

  group('Requirement 4: Fluid layout at 200% text scale on 320 dp viewport', () {
    testWidgets(
      'AlertSheet leave-now bar, JoinShape, HomeBar, and WalkPill have zero overflow at 2.0x on 320dp',
      (t) async {
        t.view.physicalSize = const Size(320, 800);
        t.view.devicePixelRatio = 1.0;
        addTearDown(t.view.reset);

        final st = LineStatic.fromJson(
          jsonDecode(File('test/fixtures/lines-040.json').readAsStringSync())
              as Map<String, dynamic>,
        );
        final vid = st.variants.keys.first;
        final sid = st.variants[vid]!.stops[10];
        final info = st.stops[sid]!;
        final client = MockClient((_) async => http.Response('', 503));
        final (store, api, live) = await _deps(client);

        // 1. AlertSheet in leave-now mode with walk bar rendered
        await t.pumpWidget(
          _app(
            store: store,
            api: api,
            live: live,
            textScaler: const TextScaler.linear(2.0),
            child: SingleChildScrollView(
              child: AlertSheet(
                stop: StopRef(
                  name: info.name,
                  lat: info.lat,
                  lon: info.lon,
                  lines: const ['040'],
                ),
                line: '040',
                variantId: vid,
                st: st,
                stopIndex: 10,
                etaS: 900,
                leave: true,
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        // Trigger walk fallback so the leave-now bar (_bar) and ChoiceChips render.
        await t.ensureVisible(find.text('Use my location'));
        await t.pumpAndSettle();
        await t.tap(find.text('Use my location'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(find.textContaining('walk'), findsWidgets);

        // 2. JoinShape (_StartPick) in line_panel.dart
        await t.pumpWidget(
          _app(
            textScaler: const TextScaler.linear(2.0),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: JoinShape(
                names: const ['ΑΦΕΤΗΡΙΑ ΠΕΙΡΑΙΑΣ', 'ΑΦΕΤΗΡΙΑ ΝΕΟ ΦΑΛΗΡΟ'],
                picked: 0,
                join: 'ΣΥΓΓΡΟΥ ΦΙΞ',
                end: 'ΣΥΝΤΑΓΜΑ',
                color: Colors.blue,
                onPick: (_) {},
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(
          t.getSize(find.byType(JoinShape)).height,
          greaterThan(46.0 * 2 + 36),
        );

        // 3. HomeBar folded & open
        homeOpen.value = false;
        await t.pumpWidget(
          _app(
            textScaler: const TextScaler.linear(2.0),
            child: const Center(child: HomeBar()),
          ),
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(
          t.getSize(find.byType(HomeBar)).height,
          greaterThanOrEqualTo(76),
        );

        homeOpen.value = true;
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(
          t.getSize(find.byType(HomeBar)).height,
          greaterThanOrEqualTo(66),
        );

        // 4. WalkPill
        await t.pumpWidget(
          _app(
            textScaler: const TextScaler.linear(2.0),
            child: const Center(
              child: WalkPill(
                place: NearPlace(
                  kind: NearKind.bus,
                  name: 'ΣΥΝΤΑΓΜΑ',
                  lat: 37.97,
                  lon: 23.73,
                  distM: 320,
                  lines: ['040'],
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(
          t.getSize(find.byType(WalkPill)).height,
          greaterThanOrEqualTo(48),
        );
      },
    );

    testWidgets(
      'ResponsiveLabelValueRow and ScaledMinWidthBox adapt to 2.0x text scale',
      (t) async {
        t.view.physicalSize = const Size(400, 600);
        t.view.devicePixelRatio = 1.0;
        addTearDown(t.view.reset);

        // 1.0x on standard width: horizontal layout, label beside value
        await t.pumpWidget(
          _app(
            textScaler: TextScaler.noScaling,
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                children: [
                  ResponsiveLabelValueRow(
                    labelWidth: 92,
                    label: Text('Municipality'),
                    value: Text('Chalandri'),
                  ),
                  ScaledMinWidthBox(
                    minWidth: 30,
                    referenceFontSize: 18,
                    child: Text('5′', style: TextStyle(fontSize: 18)),
                  ),
                ],
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(
          t.getTopLeft(find.text('Municipality')).dy,
          equals(t.getTopLeft(find.text('Chalandri')).dy),
        );
        expect(
          t.getTopLeft(find.text('Chalandri')).dx,
          greaterThan(t.getTopLeft(find.text('Municipality')).dx),
        );
        expect(
          t.getSize(find.byType(ScaledMinWidthBox)).width,
          greaterThanOrEqualTo(30),
        );

        // 2.0x text scale: stacked label-above-value and scaled min width
        await t.pumpWidget(
          _app(
            textScaler: const TextScaler.linear(2.0),
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                children: [
                  ResponsiveLabelValueRow(
                    labelWidth: 92,
                    label: Text('Municipality'),
                    value: Text('Chalandri'),
                  ),
                  ScaledMinWidthBox(
                    minWidth: 30,
                    referenceFontSize: 18,
                    child: Text('5′', style: TextStyle(fontSize: 18)),
                  ),
                ],
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(
          t.getTopLeft(find.text('Chalandri')).dy,
          greaterThanOrEqualTo(t.getBottomLeft(find.text('Municipality')).dy),
        );
        expect(
          t.getSize(find.byType(ScaledMinWidthBox)).width,
          greaterThanOrEqualTo(60),
        );
      },
    );

    testWidgets(
      'AlertsScreen renders full diversion note and date range at 2.0x on 320dp (EN & EL)',
      (t) async {
        t.view.physicalSize = const Size(320, 800);
        t.view.devicePixelRatio = 1.0;
        addTearDown(t.view.reset);

        for (final (locale, expectedNote) in [
          (
            english,
            'The map shows the normal route: OASA does not provide diversion geometry.',
          ),
          (
            greek,
            'Ο χάρτης δείχνει την κανονική διαδρομή: ο ΟΑΣΑ δεν δίνει γεωμετρία εκτροπής.',
          ),
        ]) {
          final client = MockClient((r) async {
            return http.Response(
              jsonEncode({
                'updated_at': 1700000000,
                'alerts': [
                  {
                    'id': 'oasa:div1',
                    'source': 'oasa',
                    'title': 'Τροποποίηση γραμμής 040 λόγω έργων στο κέντρο',
                    'url': 'https://www.oasa.gr/blog/div1',
                    'published': 1000,
                    'from': '2026-01-01',
                    'until': '2030-12-31',
                    'lines': ['oasa:040'],
                  },
                ],
              }),
              200,
              headers: _jsonHeaders,
            );
          });
          final (store, api, live) = await _deps(client);
          addTearDown(live.dispose);
          addTearDown(store.dispose);

          await t.pumpWidget(
            KeyedSubtree(
              key: ValueKey(locale),
              child: _app(
                store: store,
                api: api,
                live: live,
                locale: locale,
                textScaler: const TextScaler.linear(2.0),
                child: const AlertsScreen(),
              ),
            ),
          );
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);

          final cardFinder = find.byKey(const ValueKey('alert-oasa:div1'));
          expect(cardFinder, findsOneWidget);
          expect(t.getSize(cardFinder).height, greaterThanOrEqualTo(48));

          final dateFinder = find.textContaining('2026-01-01');
          expect(dateFinder, findsOneWidget);
          final dateWidget = t.widget<Text>(dateFinder);
          expect(dateWidget.maxLines, isNull);
          expect(dateWidget.overflow, isNot(TextOverflow.ellipsis));

          await t.tap(cardFinder);
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);

          final noteFinder = find.text(expectedNote);
          expect(noteFinder, findsOneWidget);
          final noteWidget = t.widget<Text>(noteFinder);
          expect(noteWidget.maxLines, isNull);
          expect(noteWidget.overflow, isNot(TextOverflow.ellipsis));
        }
      },
    );

    testWidgets(
      'SettingsScreen walk stepper and segmented buttons have zero overflow at 2.0x on 320dp (EN & EL)',
      (t) async {
        t.view.physicalSize = const Size(320, 800);
        t.view.devicePixelRatio = 1.0;
        addTearDown(t.view.reset);

        for (final locale in [english, greek]) {
          final client = MockClient((_) async => http.Response('', 503));
          final (store, api, live) = await _deps(client);
          addTearDown(live.dispose);
          addTearDown(store.dispose);
          store.setWalkMin(12);

          await t.pumpWidget(
            KeyedSubtree(
              key: ValueKey(locale),
              child: _app(
                store: store,
                api: api,
                live: live,
                locale: locale,
                textScaler: const TextScaler.linear(2.0),
                child: const SettingsScreen(),
              ),
            ),
          );
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);

          // Segmented buttons in Look group: labels must wrap cleanly (no maxLines: 1 / softWrap: false).
          for (final segKey in const [
            ValueKey('settingsTheme'),
            ValueKey('settingsLanguage'),
          ]) {
            final texts = t.widgetList<Text>(
              find.descendant(
                of: find.byKey(segKey),
                matching: find.byType(Text),
              ),
            );
            expect(texts, isNotEmpty);
            for (final text in texts) {
              expect(text.maxLines, isNull);
              expect(text.softWrap, isNot(isFalse));
            }
          }

          // Scroll to walk-time stepper and planner view segments.
          await t.scrollUntilVisible(
            find.byKey(const ValueKey('settingsWalk')),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);

          final walkRow = find.byKey(const ValueKey('settingsWalk'));
          final readoutBox = find.descendant(
            of: walkRow,
            matching: find.byType(ScaledMinWidthBox),
          );
          expect(readoutBox, findsOneWidget);
          expect(t.getSize(readoutBox).width, greaterThanOrEqualTo(60));
          expect(
            find.descendant(of: walkRow, matching: find.text('12′')),
            findsOneWidget,
          );

          // Stepper reflows below the walk title on 320dp at 2.0x.
          final walkTitle = find.descendant(
            of: walkRow,
            matching: find.text(lookupAppLocalizations(locale).settingsWalk),
          );
          expect(
            t.getTopLeft(readoutBox).dy,
            greaterThanOrEqualTo(t.getBottomLeft(walkTitle).dy),
          );

          // Stepper buttons preserve 48x48dp touch targets.
          for (final btn
              in find
                  .descendant(of: walkRow, matching: find.byType(IconButton))
                  .evaluate()) {
            final size = btn.size!;
            expect(size.width, greaterThanOrEqualTo(48));
            expect(size.height, greaterThanOrEqualTo(48));
          }

          await t.scrollUntilVisible(
            find.byKey(const ValueKey('settingsPlanView')),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);

          for (final text in t.widgetList<Text>(
            find.descendant(
              of: find.byKey(const ValueKey('settingsPlanView')),
              matching: find.byType(Text),
            ),
          )) {
            expect(text.maxLines, isNull);
            expect(text.softWrap, isNot(isFalse));
          }
        }
      },
    );

    testWidgets(
      '_MuniReportForm stacks labels above values with zero overflow at 2.0x on 320dp (EN & EL)',
      (t) async {
        t.view.physicalSize = const Size(320, 800);
        t.view.devicePixelRatio = 1.0;
        addTearDown(t.view.reset);

        const line1 = MuniLine(
          routes: ['osm:r10'],
          ref: 'Β1',
          name: 'Πολύδροσο – Κοιμητήριο',
          services: [
            MuniService(
              days: [1, 2, 3, 4, 5, 6, 7],
              at: 'Πολύδροσο',
              times: ['23:57', '23:58'],
            ),
          ],
        );
        const line2 = MuniLine(
          routes: ['osm:r20'],
          ref: 'Γ',
          name: 'Κέντρο – Πλατεία',
          services: [],
        );
        const table = MuniTable(
          municipality: 'Δήμος Χαλανδρίου',
          checked: '2026-11-05',
          valid: null,
          source: 'https://www.chalandri.gr/x',
          lines: [line1, line2],
        );
        const items = <MuniReportItem>[
          (table: table, line: line1, shown: ['23:57 · 23:58 (από Πολύδροσο)']),
          (table: table, line: line2, shown: []),
        ];

        for (final locale in [english, greek]) {
          final l10n = lookupAppLocalizations(locale);
          final client = MockClient((_) async => http.Response('', 503));
          final (store, api, live) = await _deps(client);
          addTearDown(live.dispose);
          addTearDown(store.dispose);

          await t.pumpWidget(
            KeyedSubtree(
              key: ValueKey(locale),
              child: _app(
                store: store,
                api: api,
                live: live,
                locale: locale,
                textScaler: const TextScaler.linear(2.0),
                child: const MuniReportLink(
                  items: items,
                  stop: 'Πλατεία Χαλανδρίου',
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);

          await t.tap(find.text(l10n.muniReportLink));
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);

          // Verify labels stack cleanly above values at 2.0x text scale.
          final muniLabel = find.text(l10n.muniReportMunicipality);
          final muniValue = find.text('Χαλανδρίου');
          expect(muniLabel, findsOneWidget);
          expect(muniValue, findsOneWidget);
          expect(
            t.getTopLeft(muniValue).dy,
            greaterThanOrEqualTo(t.getBottomLeft(muniLabel).dy),
          );

          final stopLabel = find.text(l10n.muniReportStop);
          final stopValue = find.text('Πλατεία Χαλανδρίου');
          expect(stopLabel, findsOneWidget);
          expect(stopValue, findsOneWidget);
          expect(
            t.getTopLeft(stopValue).dy,
            greaterThanOrEqualTo(t.getBottomLeft(stopLabel).dy),
          );

          final shownLabel = find.text(l10n.muniReportShown);
          final shownValue = find.text('23:57 · 23:58 (από Πολύδροσο)');
          expect(shownLabel, findsOneWidget);
          expect(shownValue, findsOneWidget);
          expect(
            t.getTopLeft(shownValue).dy,
            greaterThanOrEqualTo(t.getBottomLeft(shownLabel).dy),
          );
        }
      },
    );

    testWidgets(
      'fullWidthButtonStyle and ScaledSquareBox keep baseline size at 1.0x and expand at 2.0x on 320dp',
      (t) async {
        t.view.physicalSize = const Size(320, 800);
        t.view.devicePixelRatio = 1.0;
        addTearDown(t.view.reset);

        // 1.0x baseline
        await t.pumpWidget(
          _app(
            textScaler: TextScaler.noScaling,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FilledButton(
                    style: fullWidthButtonStyle(minHeight: 52),
                    onPressed: () {},
                    child: const Text('Tell me when to leave'),
                  ),
                  const SizedBox(height: 12),
                  const ScaledSquareBox(
                    minSize: 32,
                    referenceFontSize: 20,
                    child: Text('🏠', style: TextStyle(fontSize: 20)),
                  ),
                ],
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(
          t.getSize(find.byType(FilledButton)).height,
          greaterThanOrEqualTo(52),
        );
        expect(t.getSize(find.byType(ScaledSquareBox)), const Size(32, 32));

        // 2.0x text scale on 320dp width
        await t.pumpWidget(
          _app(
            textScaler: const TextScaler.linear(2.0),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FilledButton(
                    style: fullWidthButtonStyle(minHeight: 52),
                    onPressed: () {},
                    child: const Text('Tell me when to leave'),
                  ),
                  const SizedBox(height: 12),
                  const ScaledSquareBox(
                    minSize: 32,
                    referenceFontSize: 20,
                    child: Text('🏠', style: TextStyle(fontSize: 20)),
                  ),
                ],
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(t.getSize(find.byType(FilledButton)).height, greaterThan(52));
        final sq = t.getSize(find.byType(ScaledSquareBox));
        expect(sq.width, greaterThanOrEqualTo(64));
        expect(sq.height, greaterThanOrEqualTo(64));
      },
    );

    testWidgets(
      'Primary FilledButtons in AlertSheet, AddStopScreen, FollowButton, and pickLines expand at 2.0x on 320dp',
      (t) async {
        t.view.physicalSize = const Size(320, 800);
        t.view.devicePixelRatio = 1.0;
        addTearDown(t.view.reset);

        final st = LineStatic.fromJson(
          jsonDecode(File('test/fixtures/lines-040.json').readAsStringSync())
              as Map<String, dynamic>,
        );
        final vid = st.variants.keys.first;
        final sid = st.variants[vid]!.stops[10];
        final info = st.stops[sid]!;

        final client = MockClient((r) async {
          if (r.url.path.endsWith('/trips.json')) {
            return http.Response(
              jsonEncode({'v': '1', 's': [], 't': [], 'p': []}),
              200,
              headers: _jsonHeaders,
            );
          }
          return http.Response('', 503);
        });
        final (store, api, live) = await _deps(client);
        addTearDown(live.dispose);
        addTearDown(store.dispose);

        // 1. AlertSheet primary FilledButton ("Tell me when to leave")
        await t.pumpWidget(
          _app(
            store: store,
            api: api,
            live: live,
            textScaler: const TextScaler.linear(2.0),
            child: SingleChildScrollView(
              child: AlertSheet(
                stop: StopRef(
                  name: info.name,
                  lat: info.lat,
                  lon: info.lon,
                  lines: const ['040'],
                ),
                line: '040',
                variantId: vid,
                st: st,
                stopIndex: 10,
                etaS: 900,
                leave: true,
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        final alertBtn = find.widgetWithText(
          FilledButton,
          lookupAppLocalizations(english).alertLeaveButton,
        );
        expect(alertBtn, findsOneWidget);
        expect(t.getSize(alertBtn).height, greaterThan(52));

        // 2. AddStopScreen primary FilledButton ("Pick a stop first")
        await t.pumpWidget(
          _app(
            store: store,
            api: api,
            live: live,
            textScaler: const TextScaler.linear(2.0),
            child: const AddStopScreen(),
          ),
        );
        await _settle(
          t,
          () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
        );
        await t.pumpAndSettle();
        final addStopBtn = find.byType(FilledButton);
        await t.scrollUntilVisible(
          addStopBtn,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(addStopBtn, findsOneWidget);
        expect(t.getSize(addStopBtn).height, greaterThan(52));

        // 3. FollowButton ("Tell me when to get off")
        const busStep = RouteStep(
          kind: StepKind.bus,
          line: '040',
          variant: 'v0',
          from: 'ΠΕΙΡΑΙΑΣ',
          to: 'ΣΥΝΤΑΓΜΑ',
          i: 0,
          j: 10,
          stops: 10,
          min: 20,
        );
        await t.pumpWidget(
          _app(
            store: store,
            api: api,
            live: live,
            textScaler: const TextScaler.linear(2.0),
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: FollowButton(steps: [busStep], bus: busStep),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        final followBtn = find.widgetWithText(
          FilledButton,
          lookupAppLocalizations(english).followButton,
        );
        expect(followBtn, findsOneWidget);
        expect(t.getSize(followBtn).height, greaterThan(48));

        // 4. pickLines save FilledButton
        await t.pumpWidget(
          _app(
            store: store,
            api: api,
            live: live,
            textScaler: const TextScaler.linear(2.0),
            child: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () =>
                    pickLines(context, const ['040', '550', 'Α5'], {'040'}),
                child: const Text('Open picker'),
              ),
            ),
          ),
        );
        await t.tap(find.text('Open picker'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        final pickerSaveBtn = find.widgetWithText(
          FilledButton,
          lookupAppLocalizations(english).commonSave,
        );
        expect(pickerSaveBtn, findsOneWidget);
        expect(t.getSize(pickerSaveBtn).height, greaterThanOrEqualTo(48));
        await t.tap(pickerSaveBtn);
        await t.pumpAndSettle();
      },
    );

    testWidgets(
      'ride.dart confirmation bottom sheet scrolls and keeps OK tappable at 2.0x on 320x520 viewport',
      (t) async {
        t.view.physicalSize = const Size(320, 520);
        t.view.devicePixelRatio = 1.0;
        addTearDown(t.view.reset);

        final client = MockClient((_) async => http.Response('', 503));
        final (store, api, live) = await _deps(client);
        addTearDown(live.dispose);
        addTearDown(store.dispose);

        var closed = false;
        await t.pumpWidget(
          _app(
            store: store,
            api: api,
            live: live,
            textScaler: const TextScaler.linear(2.0),
            child: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  await showRideConfirmationSheet(
                    context,
                    line: '040',
                    stopName: 'ΠΛΑΤΕΙΑ ΣΥΝΤΑΓΜΑΤΟΣ ΚΕΝΤΡΟ ΑΘΗΝΑΣ',
                    stopsLeft: 4,
                    etaS: 480,
                    hasPermission: true,
                  );
                  closed = true;
                },
                child: const Text('Show ride sheet'),
              ),
            ),
          ),
        );
        await t.tap(find.text('Show ride sheet'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);

        // Must be inside a SingleChildScrollView so tall scaled text scrolls instead of overflowing.
        expect(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(SingleChildScrollView),
          ),
          findsOneWidget,
        );
        final okBtn = find.widgetWithText(
          FilledButton,
          lookupAppLocalizations(english).commonOk,
        );
        expect(okBtn, findsOneWidget);
        expect(t.getSize(okBtn).height, greaterThanOrEqualTo(48));

        await t.ensureVisible(okBtn);
        await t.pumpAndSettle();
        await t.tap(okBtn);
        await t.pumpAndSettle();
        expect(closed, isTrue);
      },
    );

    testWidgets(
      'Saved-place emoji containers scale cleanly in SearchField and PlannerScreen at 2.0x on 320dp',
      (t) async {
        t.view.physicalSize = const Size(320, 800);
        t.view.devicePixelRatio = 1.0;
        addTearDown(t.view.reset);
        addTearDown(() => mapSel.value = null);

        final client = MockClient((r) async {
          if (r.url.path.endsWith('/trips.json')) {
            return http.Response(
              jsonEncode({'v': '1', 's': [], 't': [], 'p': []}),
              200,
              headers: _jsonHeaders,
            );
          }
          return http.Response('', 503);
        });
        final (store, api, live) = await _deps(client);
        addTearDown(live.dispose);
        addTearDown(store.dispose);
        await store.putPlace(
          const SavedPlace(
            name: homeName,
            label: 'Ερμού 1',
            lat: 37.975,
            lon: 23.735,
          ),
        );

        // 1. SearchField savedRow
        await t.pumpWidget(
          _app(
            store: store,
            api: api,
            live: live,
            textScaler: const TextScaler.linear(2.0),
            child: const SearchField(ix: null),
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.byType(TextField));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);

        final searchSaved = find.byKey(const ValueKey('savedPlace-Σπίτι'));
        expect(searchSaved, findsOneWidget);
        final searchEmojiBox = find.descendant(
          of: searchSaved,
          matching: find.byType(ScaledSquareBox),
        );
        expect(searchEmojiBox, findsOneWidget);
        // 20dp emoji scales to 40dp at 2.0x; ListTile leading permits up to 56dp height and >= 64dp width.
        expect(t.getSize(searchEmojiBox).width, greaterThanOrEqualTo(64));
        expect(t.getSize(searchEmojiBox).height, greaterThanOrEqualTo(40));

        // 2. PlannerScreen plannerSaved-*
        await t.pumpWidget(
          _app(
            store: store,
            api: api,
            live: live,
            textScaler: const TextScaler.linear(2.0),
            child: const PlannerScreen(),
          ),
        );
        await t.pump();
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await t.pump();
        expect(t.takeException(), isNull);

        await t.tap(find.text(lookupAppLocalizations(english).plannerTo));
        await t.pump();
        await t.pump(const Duration(milliseconds: 350));
        expect(t.takeException(), isNull);

        final plannerSaved = find.byKey(const ValueKey('plannerSaved-Σπίτι'));
        expect(plannerSaved, findsOneWidget);
        final plannerEmojiBox = find.descendant(
          of: plannerSaved,
          matching: find.byType(ScaledSquareBox),
        );
        expect(plannerEmojiBox, findsOneWidget);
        expect(t.getSize(plannerEmojiBox).width, greaterThanOrEqualTo(64));
        expect(t.getSize(plannerEmojiBox).height, greaterThanOrEqualTo(40));
      },
    );

    testWidgets(
      'placeRow keeps ListTile at 1.0x on 400dp and stacks actions below wrapped title at 2.0x on 320dp',
      (t) async {
        addTearDown(t.view.reset);
        addTearDown(() => mapSel.value = null);

        final client = MockClient((r) async {
          if (r.url.path.contains('/api')) {
            return http.Response(
              jsonEncode({
                'features': [
                  {
                    'properties': {
                      'name': 'Syntagma Metro Station',
                      'street': 'Amalias Avenue',
                      'city': 'Athens',
                    },
                    'geometry': {
                      'coordinates': [23.7348, 37.9755],
                    },
                  },
                ],
              }),
              200,
              headers: _jsonHeaders,
            );
          }
          return http.Response('', 503);
        });
        final (store, api, live) = await _deps(client);
        addTearDown(live.dispose);
        addTearDown(store.dispose);
        final l10n = lookupAppLocalizations(english);

        // 1. Standard width (400dp) at 1.0x: preserves single-row ListTile
        t.view.physicalSize = const Size(400, 800);
        t.view.devicePixelRatio = 1.0;

        await t.pumpWidget(
          _app(
            store: store,
            api: api,
            live: live,
            textScaler: TextScaler.noScaling,
            child: const SearchField(ix: null),
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.byType(TextField));
        await t.enterText(find.byType(TextField), 'Syntagma');
        await t.pump(const Duration(milliseconds: 350));
        await _settle(t, () => find.byType(PlaceTitle).evaluate().isNotEmpty);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);

        expect(find.byType(PlaceTitle), findsOneWidget);
        expect(t.widget<PlaceTitle>(find.byType(PlaceTitle)).maxLines, 1);
        expect(
          find.ancestor(
            of: find.byType(PlaceTitle),
            matching: find.byType(ListTile),
          ),
          findsOneWidget,
        );

        // 2. Narrow width (320dp) at 2.0x: switches to stacked layout with 3-line PlaceTitle
        //    and all three 48dp IconButtons positioned cleanly below the title.
        t.view.physicalSize = const Size(320, 800);
        t.view.devicePixelRatio = 1.0;

        await t.pumpWidget(
          KeyedSubtree(
            key: const ValueKey('stackedSearch'),
            child: _app(
              store: store,
              api: api,
              live: live,
              textScaler: const TextScaler.linear(2.0),
              child: const SearchField(ix: null),
            ),
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.byType(TextField));
        await t.enterText(find.byType(TextField), 'Syntagma');
        await t.pump(const Duration(milliseconds: 350));
        await _settle(t, () => find.byType(PlaceTitle).evaluate().isNotEmpty);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);

        final placeTitleFinder = find.byType(PlaceTitle);
        expect(placeTitleFinder, findsOneWidget);
        expect(t.widget<PlaceTitle>(placeTitleFinder).maxLines, 3);
        expect(
          find.ancestor(of: placeTitleFinder, matching: find.byType(ListTile)),
          findsNothing,
        );

        final fillBtn = find.ancestor(
          of: find.byTooltip(l10n.searchComplete),
          matching: find.byType(IconButton),
        );
        final walkBtn = find.ancestor(
          of: find.byTooltip(l10n.routeWalkMapsTip),
          matching: find.byType(IconButton),
        );
        final dirBtn = find.ancestor(
          of: find.byTooltip(l10n.mapPlanToPlace),
          matching: find.byType(IconButton),
        );
        expect(fillBtn, findsOneWidget);
        expect(walkBtn, findsOneWidget);
        expect(dirBtn, findsOneWidget);

        final titleBottom = t.getBottomLeft(placeTitleFinder).dy;
        for (final btn in [fillBtn, walkBtn, dirBtn]) {
          expect(t.getTopLeft(btn).dy, greaterThanOrEqualTo(titleBottom));
          final size = t.getSize(btn);
          expect(size.width, greaterThanOrEqualTo(48));
          expect(size.height, greaterThanOrEqualTo(48));
        }

        // Action buttons are separate from the primary row InkWell (no nested interactive ancestors).
        expect(
          find.ancestor(of: fillBtn, matching: find.byType(InkWell)),
          findsNothing,
        );

        // Tapping Fill in works in one tap.
        await t.tap(fillBtn);
        await t.pumpAndSettle();
        expect(
          t.widget<TextField>(find.byType(TextField)).controller?.text,
          'Syntagma Metro Station',
        );
      },
    );
  });
}
