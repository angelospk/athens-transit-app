import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:athens_transit/core/eta_accuracy.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/muni.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/core/rules.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/app_update.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/main.dart';
import 'package:athens_transit/ui/about.dart';
import 'package:athens_transit/ui/add_stop_screen.dart';
import 'package:athens_transit/ui/alert_sheet.dart';
import 'package:athens_transit/ui/alerts_screen.dart';
import 'package:athens_transit/ui/eta_accuracy.dart';
import 'package:athens_transit/ui/favs_screen.dart';
import 'package:athens_transit/ui/follow.dart';
import 'package:athens_transit/ui/help.dart';
import 'package:athens_transit/ui/line_panel.dart';
import 'package:athens_transit/ui/line_speed.dart';
import 'package:athens_transit/ui/map_load_status.dart';
import 'package:athens_transit/ui/map_screen.dart' show HomeHeader;
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/menu.dart';
import 'package:athens_transit/ui/muni_panel.dart';
import 'package:athens_transit/ui/muni_report.dart';
import 'package:athens_transit/ui/planner_screen.dart';
import 'package:athens_transit/ui/rule_edit.dart';
import 'package:athens_transit/ui/rules_screen.dart';
import 'package:athens_transit/ui/search.dart';
import 'package:athens_transit/ui/settings_screen.dart';
import 'package:athens_transit/ui/station_panel.dart';
import 'package:athens_transit/ui/stats_screen.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/update_prompt.dart';
import 'package:athens_transit/ui/vehicle_screen.dart';
import 'package:athens_transit/ui/welcome.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_cache.dart';

bool _hasFlag(SemanticsNode node, SemanticsFlag flag) {
  final data = node.getSemanticsData();
  return switch (flag) {
    SemanticsFlag.isLiveRegion => data.flagsCollection.isLiveRegion,
    SemanticsFlag.isHeader => data.flagsCollection.isHeader,
    _ => false,
  };
}

bool _hasFlagOrAncestor(SemanticsNode node, SemanticsFlag flag) {
  SemanticsNode? cur = node;
  while (cur != null) {
    if (_hasFlag(cur, flag)) return true;
    cur = cur.parent;
  }
  return false;
}

Future<({Api api, LiveHub live, AppStore store})> _makeDeps({
  MockClientHandler? handler,
  int Function()? clockMs,
  Map<String, Object> prefsValues = const {},
}) async {
  SharedPreferences.setMockInitialValues(prefsValues);
  final prefs = await SharedPreferences.getInstance();
  final api = Api(
    client: MockClient(handler ?? (_) async => http.Response('{}', 404)),
    cache: MemoryCache(),
  );
  final live = LiveHub(api, clockMs: clockMs);
  final store = AppStore(prefs);
  return (api: api, live: live, store: store);
}

Widget _app({
  required Api api,
  required LiveHub live,
  required AppStore store,
  required Widget home,
  bool accessibleNavigation = false,
  TransitionBuilder? builder,
}) => Deps(
  store: store,
  live: live,
  api: api,
  child: MediaQuery(
    data: MediaQueryData(accessibleNavigation: accessibleNavigation),
    child: MaterialApp(
      theme: buildTheme(Brightness.light),
      locale: greek,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: builder,
      home: home,
    ),
  ),
);

void main() {
  setUp(mapLoadStatus.reset);
  tearDown(mapLoadStatus.reset);

  group('Shared widgets: LiveStatus and SectionHeading', () {
    testWidgets('LiveStatus exposes SemanticsFlag.isLiveRegion', (t) async {
      final handle = t.ensureSemantics();
      try {
        await t.pumpWidget(
          MaterialApp(
            theme: buildTheme(Brightness.light),
            home: const Scaffold(
              body: Column(
                children: [
                  LiveStatus(child: Text('Status update')),
                  LiveStatus(
                    label: 'Stable spoken status',
                    child: Text('Visual ticking text'),
                  ),
                ],
              ),
            ),
          ),
        );

        final textNode = t.getSemantics(find.text('Status update'));
        expect(
          _hasFlagOrAncestor(textNode, SemanticsFlag.isLiveRegion),
          isTrue,
        );

        final stableNode = t.getSemantics(
          find.bySemanticsLabel('Stable spoken status'),
        );
        expect(_hasFlag(stableNode, SemanticsFlag.isLiveRegion), isTrue);
      } finally {
        handle.dispose();
      }
    });

    testWidgets(
      'LiveStatus.text and LiveStatus.loading expose SemanticsFlag.isLiveRegion',
      (t) async {
        final handle = t.ensureSemantics();
        try {
          await t.pumpWidget(
            MaterialApp(
              theme: buildTheme(Brightness.light),
              home: Scaffold(
                body: Column(
                  children: [
                    LiveStatus.text(
                      'Saved message',
                      style: Ds.bodyStrong,
                      textAlign: TextAlign.center,
                    ),
                    LiveStatus.loading(label: 'Loading items'),
                  ],
                ),
              ),
            ),
          );

          final textFinder = find.text('Saved message');
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(textFinder),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );
          final textWidget = t.widget<Text>(textFinder);
          expect(textWidget.style, Ds.bodyStrong);
          expect(textWidget.textAlign, TextAlign.center);

          final spinnerFinder = find.byType(CircularProgressIndicator);
          expect(
            t.widget<CircularProgressIndicator>(spinnerFinder).semanticsLabel,
            'Loading items',
          );
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(spinnerFinder),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'SkeletonBoard exposes SemanticsFlag.isLiveRegion by default and supports liveRegion: false',
      (t) async {
        final handle = t.ensureSemantics();
        try {
          await t.pumpWidget(
            MaterialApp(
              theme: buildTheme(Brightness.light),
              locale: greek,
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: const Scaffold(
                body: Column(
                  children: [
                    SkeletonBoard(rows: 2, label: 'Live skeleton'),
                    SkeletonBoard(
                      rows: 2,
                      label: 'Quiet skeleton',
                      liveRegion: false,
                    ),
                  ],
                ),
              ),
            ),
          );

          final liveNode = t.getSemantics(
            find.bySemanticsLabel('Live skeleton'),
          );
          expect(_hasFlag(liveNode, SemanticsFlag.isLiveRegion), isTrue);

          final quietNode = t.getSemantics(
            find.bySemanticsLabel('Quiet skeleton'),
          );
          expect(
            _hasFlagOrAncestor(quietNode, SemanticsFlag.isLiveRegion),
            isFalse,
          );
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'SectionHeading exposes SemanticsFlag.isHeader with Ds.title, Ds.titleLg, and titleLarge',
      (t) async {
        final handle = t.ensureSemantics();
        try {
          await t.pumpWidget(
            MaterialApp(
              theme: buildTheme(Brightness.light),
              home: Builder(
                builder: (context) => Scaffold(
                  body: Column(
                    children: [
                      const SectionHeading('Default Ds.title'),
                      const SectionHeading('Large title', style: Ds.titleLg),
                      SectionHeading(
                        'Theme titleLarge',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );

          for (final label in [
            'Default Ds.title',
            'Large title',
            'Theme titleLarge',
          ]) {
            final node = t.getSemantics(find.text(label));
            expect(
              _hasFlagOrAncestor(node, SemanticsFlag.isHeader),
              isTrue,
              reason: '$label should expose header semantics',
            );
          }

          final defaultText = t.widget<Text>(find.text('Default Ds.title'));
          expect(defaultText.style, Ds.title);
          final largeText = t.widget<Text>(find.text('Large title'));
          expect(largeText.style, Ds.titleLg);
        } finally {
          handle.dispose();
        }
      },
    );
  });

  group('NetBar live-region semantics', () {
    testWidgets(
      'announces offline, back-online, vehicle-loading, and map-load-failed while keeping mapLoadRetry outside live region',
      (t) async {
        final handle = t.ensureSemantics();
        final deps = await _makeDeps();
        try {
          await t.pumpWidget(
            _app(
              api: deps.api,
              live: deps.live,
              store: deps.store,
              builder: (_, child) => NetBar(child: child!),
              home: const Scaffold(body: Text('app')),
            ),
          );
          await t.pump();

          // 1. Offline
          deps.api.net.value = false;
          await t.pump();
          final offlineFinder = find.text(
            'Χωρίς δίκτυο · ενημέρωση μόλις επανέλθει',
          );
          expect(offlineFinder, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(offlineFinder),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );

          // 2. Back online (2s default)
          deps.api.net.value = true;
          await t.pump();
          final backFinder = find.text('Συνδέθηκε · ενημέρωση…');
          expect(backFinder, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(backFinder),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );
          await t.pump(const Duration(seconds: 2));
          expect(backFinder, findsNothing);

          // 3. Vehicle loading
          mapLoadStatus.start();
          await t.pump(const Duration(milliseconds: 400));
          final loadingFinder = find.text('Φορτώνουμε τα οχήματα…');
          expect(loadingFinder, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(loadingFinder),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );

          // 4. Map load failed + retry button excluded from live region
          mapLoadStatus.fail();
          await t.pumpAndSettle();
          final failedFinder = find.text('Δεν φορτώθηκαν τα οχήματα ·');
          expect(failedFinder, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(failedFinder),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );

          final retryFinder = find.byKey(const ValueKey('mapLoadRetry'));
          expect(retryFinder, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(retryFinder),
              SemanticsFlag.isLiveRegion,
            ),
            isFalse,
            reason: 'mapLoadRetry must stay outside LiveStatus',
          );
        } finally {
          deps.live.dispose();
          handle.dispose();
        }
      },
    );

    testWidgets(
      'isolates 1-minute offline clock refresh so LiveStatus label stays stable across minute ticks',
      (t) async {
        final handle = t.ensureSemantics();
        const dataAt = 1796387520; // 2026-12-04 12:32 UTC = 14:32 Athens
        var nowS = dataAt + 180; // 3 minutes later
        final deps = await _makeDeps(clockMs: () => nowS * 1000);
        deps.live.markOk(dataAt: dataAt);
        try {
          await t.pumpWidget(
            _app(
              api: deps.api,
              live: deps.live,
              store: deps.store,
              builder: (_, child) => NetBar(child: child!),
              home: const Scaffold(body: Text('app')),
            ),
          );
          await t.pump();

          deps.api.net.value = false;
          await t.pump();

          expect(
            find.text('Χωρίς σύνδεση · δεδομένα 14:32 · πριν 3′'),
            findsOneWidget,
          );
          final liveStatusFinder = find.byType(LiveStatus);
          expect(liveStatusFinder, findsOneWidget);
          final initialNode = t.getSemantics(liveStatusFinder);
          expect(_hasFlag(initialNode, SemanticsFlag.isLiveRegion), isTrue);
          expect(initialNode.label, 'Χωρίς σύνδεση · δεδομένα 14:32');

          // Advance 1 minute and notify LiveHub.
          nowS += 60;
          deps.live.markOk(dataAt: dataAt);
          await t.pump();

          // Visual text updates to 4′, but live-region semantics label stays unchanged.
          expect(
            find.text('Χωρίς σύνδεση · δεδομένα 14:32 · πριν 4′'),
            findsOneWidget,
          );
          final afterTickNode = t.getSemantics(liveStatusFinder);
          expect(_hasFlag(afterTickNode, SemanticsFlag.isLiveRegion), isTrue);
          expect(afterTickNode.label, 'Χωρίς σύνδεση · δεδομένα 14:32');
        } finally {
          deps.live.dispose();
          handle.dispose();
        }
      },
    );

    testWidgets(
      'extends back-online display duration to 3.5s when accessibleNavigation is true',
      (t) async {
        final handle = t.ensureSemantics();
        final deps = await _makeDeps();
        try {
          await t.pumpWidget(
            _app(
              api: deps.api,
              live: deps.live,
              store: deps.store,
              accessibleNavigation: true,
              builder: (_, child) => NetBar(child: child!),
              home: const Scaffold(body: Text('app')),
            ),
          );
          await t.pump();

          deps.api.net.value = false;
          await t.pump();
          deps.api.net.value = true;
          await t.pump();

          final backFinder = find.text('Συνδέθηκε · ενημέρωση…');
          expect(backFinder, findsOneWidget);

          // Still visible past the standard 2s timeout.
          await t.pump(const Duration(milliseconds: 2500));
          expect(backFinder, findsOneWidget);

          // Dismissed once 3.5s elapses.
          await t.pump(const Duration(milliseconds: 1100));
          expect(backFinder, findsNothing);
        } finally {
          deps.live.dispose();
          handle.dispose();
        }
      },
    );
  });

  group('Updated screens expose heading and live-status semantics', () {
    testWidgets('UpdatePromptSheet exposes header semantics', (t) async {
      final handle = t.ensureSemantics();
      try {
        await t.pumpWidget(
          MaterialApp(
            theme: buildTheme(Brightness.light),
            locale: greek,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Scaffold(
              body: UpdatePromptSheet(
                update: const AppUpdate(
                  installedVersion: '0.3.0',
                  availableVersion: '0.4.0',
                  notes: ['Βελτιώσεις προσβασιμότητας'],
                  storeUrl: 'https://play.google.com/store/apps/details?id=gr.staseis.app',
                  kind: AppUpdateKind.android,
                ),
                onUpdate: () {},
                onLater: () {},
              ),
            ),
          ),
        );

        final headings = find.byType(SectionHeading);
        expect(headings, findsNWidgets(2));
        for (final element in headings.evaluate()) {
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(find.byWidget(element.widget)),
              SemanticsFlag.isHeader,
            ),
            isTrue,
          );
        }
      } finally {
        handle.dispose();
      }
    });

    testWidgets('SettingsScreen and FavsScreen expose SectionHeading headers', (
      t,
    ) async {
      final handle = t.ensureSemantics();
      final deps = await _makeDeps();
      try {
        await t.pumpWidget(
          _app(
            api: deps.api,
            live: deps.live,
            store: deps.store,
            home: const Scaffold(body: SettingsScreen()),
          ),
        );
        await t.pumpAndSettle();

        expect(find.byType(SectionHeading), findsWidgets);
        for (final element in find.byType(SectionHeading).evaluate()) {
          final node = t.getSemantics(find.byWidget(element.widget));
          expect(_hasFlagOrAncestor(node, SemanticsFlag.isHeader), isTrue);
        }

        await t.pumpWidget(
          _app(
            api: deps.api,
            live: deps.live,
            store: deps.store,
            home: const FavsScreen(),
          ),
        );
        await t.pumpAndSettle();

        expect(find.byType(SectionHeading), findsNWidgets(3));
        for (final element in find.byType(SectionHeading).evaluate()) {
          final node = t.getSemantics(find.byWidget(element.widget));
          expect(_hasFlagOrAncestor(node, SemanticsFlag.isHeader), isTrue);
        }
      } finally {
        deps.live.dispose();
        handle.dispose();
      }
    });

    testWidgets('AlertsScreen exposes section headers when alerts are loaded', (
      t,
    ) async {
      final handle = t.ensureSemantics();
      final deps = await _makeDeps(
        handler: (req) async {
          if (req.url.path.contains('alerts')) {
            return http.Response(
              jsonEncode({
                'alerts': [
                  {
                    'id': 'a1',
                    'title': 'Τροποποίηση γραμμής 040',
                    'lines': ['040'],
                    'impact': 'diversion',
                  },
                  {
                    'id': 'a2',
                    'title': 'Γενική ανακοίνωση',
                    'lines': ['X95'],
                    'impact': 'general',
                  },
                ],
              }),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          return http.Response('{}', 404);
        },
      );
      deps.store.toggleMyLine('040');
      try {
        await t.pumpWidget(
          _app(
            api: deps.api,
            live: deps.live,
            store: deps.store,
            home: const Scaffold(body: AlertsScreen()),
          ),
        );
        await t.pumpAndSettle();

        expect(find.byType(SectionHeading), findsNWidgets(2));
        for (final element in find.byType(SectionHeading).evaluate()) {
          final node = t.getSemantics(find.byWidget(element.widget));
          expect(_hasFlagOrAncestor(node, SemanticsFlag.isHeader), isTrue);
        }
      } finally {
        deps.live.dispose();
        handle.dispose();
      }
    });

    testWidgets(
      'showMapHelp exposes heading semantics for legend and data titles',
      (t) async {
        final handle = t.ensureSemantics();
        final deps = await _makeDeps();
        try {
          await t.pumpWidget(
            _app(
              api: deps.api,
              live: deps.live,
              store: deps.store,
              home: Builder(
                builder: (context) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () => showMapHelp(context),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          );
          await t.tap(find.text('open'));
          await t.pumpAndSettle();

          expect(find.byType(SectionHeading), findsAtLeastNWidgets(2));
          for (final element in find.byType(SectionHeading).evaluate()) {
            final node = t.getSemantics(find.byWidget(element.widget));
            expect(_hasFlagOrAncestor(node, SemanticsFlag.isHeader), isTrue);
          }
        } finally {
          deps.live.dispose();
          handle.dispose();
        }
      },
    );

    testWidgets('showLineSpeed exposes heading semantics', (t) async {
      final handle = t.ensureSemantics();
      final deps = await _makeDeps(
        handler: (_) async => http.Response('[]', 200),
      );
      try {
        await t.pumpWidget(
          _app(
            api: deps.api,
            live: deps.live,
            store: deps.store,
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => showLineSpeed(
                    context,
                    line: '040',
                    vehicle: const Vehicle(
                      id: 'v1',
                      line: '040',
                      variant: '1',
                      lat: 37.98,
                      lon: 23.73,
                      positionAt: 1796400000,
                      speed: 5.0,
                      pathSpeeds: [5.0, 6.0, 4.0],
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        );
        await t.tap(find.text('open'));
        await t.pumpAndSettle();

        expect(find.byType(SectionHeading), findsAtLeastNWidgets(2));
        for (final element in find.byType(SectionHeading).evaluate()) {
          final node = t.getSemantics(find.byWidget(element.widget));
          expect(_hasFlagOrAncestor(node, SemanticsFlag.isHeader), isTrue);
        }
      } finally {
        deps.live.dispose();
        handle.dispose();
      }
    });

    testWidgets('StatsScreen exposes heading semantics on yesterday tab', (
      t,
    ) async {
      final handle = t.ensureSemantics();
      final dayJson = File('test/fixtures/stats_day.json').readAsStringSync();
      final deps = await _makeDeps(
        handler: (req) async {
          if (req.url.path.endsWith('index.json')) {
            return http.Response(
              jsonEncode({'days': const <String>[]}),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          if (req.url.path.contains('stats')) {
            return http.Response(
              dayJson,
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          return http.Response('{}', 404);
        },
      );
      try {
        await t.pumpWidget(
          _app(
            api: deps.api,
            live: deps.live,
            store: deps.store,
            home: const StatsScreen(),
          ),
        );
        await t.pump();
        await t.pump(const Duration(milliseconds: 50));

        expect(find.byType(SectionHeading), findsAtLeastNWidgets(2));
        for (final element in find.byType(SectionHeading).evaluate()) {
          final node = t.getSemantics(find.byWidget(element.widget));
          expect(_hasFlagOrAncestor(node, SemanticsFlag.isHeader), isTrue);
        }
      } finally {
        deps.live.dispose();
        handle.dispose();
      }
    });

    testWidgets(
      'StopPanel exposes heading semantics and LiveStatus for error state while keeping stop-retry outside',
      (t) async {
        final handle = t.ensureSemantics();
        final deps = await _makeDeps(
          handler: (_) async => http.Response('error', 500),
        );
        final scroll = ScrollController();
        try {
          await t.pumpWidget(
            _app(
              api: deps.api,
              live: deps.live,
              store: deps.store,
              home: Scaffold(
                body: StopPanel(
                  stop: const StopRef(
                    name: 'ΣΥΝΤΑΓΜΑ',
                    lat: 37.9755,
                    lon: 23.7348,
                    lines: ['040'],
                  ),
                  scroll: scroll,
                ),
              ),
            ),
          );
          await t.pump();
          await t.pump(const Duration(milliseconds: 50));

          final headings = find.byType(SectionHeading);
          expect(headings, findsAtLeastNWidgets(1));
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(headings.first),
              SemanticsFlag.isHeader,
            ),
            isTrue,
          );
          expect(find.byType(LiveStatus), findsOneWidget);
          expect(
            _hasFlag(
              t.getSemantics(find.byType(LiveStatus)),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );
          final retry = find.byKey(const ValueKey('stop-retry'));
          if (retry.evaluate().isNotEmpty) {
            expect(
              _hasFlagOrAncestor(
                t.getSemantics(retry),
                SemanticsFlag.isLiveRegion,
              ),
              isFalse,
            );
          }
        } finally {
          scroll.dispose();
          deps.live.dispose();
          handle.dispose();
        }
      },
    );

    testWidgets(
      'LinePanel exposes LiveStatus on load error and keeps line-retry outside live region',
      (t) async {
        final handle = t.ensureSemantics();
        final deps = await _makeDeps(
          handler: (_) async => http.Response('error', 500),
        );
        final scroll = ScrollController();
        try {
          await t.pumpWidget(
            _app(
              api: deps.api,
              live: deps.live,
              store: deps.store,
              home: Scaffold(
                body: LinePanel(line: '040', scroll: scroll),
              ),
            ),
          );
          await t.pump();
          await t.pump(const Duration(milliseconds: 50));

          final liveStatus = find.byType(LiveStatus);
          expect(liveStatus, findsOneWidget);
          expect(
            _hasFlag(t.getSemantics(liveStatus), SemanticsFlag.isLiveRegion),
            isTrue,
          );
          final retry = find.byKey(const ValueKey('line-retry'));
          expect(retry, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(retry),
              SemanticsFlag.isLiveRegion,
            ),
            isFalse,
          );
        } finally {
          scroll.dispose();
          deps.live.dispose();
          handle.dispose();
        }
      },
    );

    testWidgets('StationPanel exposes SectionHeading for station title', (
      t,
    ) async {
      final handle = t.ensureSemantics();
      final deps = await _makeDeps(
        handler: (_) async => http.Response('{"departures":[]}', 200),
      );
      final scroll = ScrollController();
      try {
        await t.pumpWidget(
          _app(
            api: deps.api,
            live: deps.live,
            store: deps.store,
            home: Scaffold(
              body: StationPanel(
                sel: const StationSel(
                  'ΣΥΝΤΑΓΜΑ',
                  (37.9755, 23.7348),
                  lines: ['M2', 'M3'],
                ),
                ix: null,
                scroll: scroll,
              ),
            ),
          ),
        );
        await t.pump();
        await t.pump(const Duration(milliseconds: 50));

        final headings = find.byType(SectionHeading);
        expect(headings, findsAtLeastNWidgets(1));
        expect(
          _hasFlagOrAncestor(
            t.getSemantics(headings.first),
            SemanticsFlag.isHeader,
          ),
          isTrue,
        );
      } finally {
        scroll.dispose();
        deps.live.dispose();
        handle.dispose();
      }
    });

    testWidgets(
      'SearchField exposes LiveStatus for offline/empty search status',
      (t) async {
        final handle = t.ensureSemantics();
        final deps = await _makeDeps(
          handler: (_) async => http.Response('error', 500),
        );
        try {
          await t.pumpWidget(
            _app(
              api: deps.api,
              live: deps.live,
              store: deps.store,
              home: const Scaffold(body: SearchField(ix: null)),
            ),
          );
          await t.enterText(find.byType(TextField), 'zzzznonexistent999');
          await t.pump(const Duration(milliseconds: 250));
          await t.pump(const Duration(milliseconds: 50));

          expect(find.byType(LiveStatus), findsOneWidget);
          expect(
            _hasFlag(
              t.getSemantics(find.byType(LiveStatus)),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );
        } finally {
          deps.live.dispose();
          handle.dispose();
        }
      },
    );

    testWidgets(
      'PlannerScreen exposes LiveStatus on load failure while keeping Retry button outside',
      (t) async {
        final handle = t.ensureSemantics();
        final deps = await _makeDeps(
          handler: (_) async => http.Response('error', 500),
        );
        try {
          await t.pumpWidget(
            _app(
              api: deps.api,
              live: deps.live,
              store: deps.store,
              home: const PlannerScreen(),
            ),
          );
          await t.pump();
          await t.pump(const Duration(milliseconds: 50));

          final liveStatus = find.byType(LiveStatus);
          expect(liveStatus, findsOneWidget);
          expect(
            _hasFlag(t.getSemantics(liveStatus), SemanticsFlag.isLiveRegion),
            isTrue,
          );
          final retry = find.byType(TextButton);
          expect(retry, findsWidgets);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(retry.first),
              SemanticsFlag.isLiveRegion,
            ),
            isFalse,
          );
        } finally {
          deps.live.dispose();
          handle.dispose();
        }
      },
    );

    testWidgets(
      'AlertsScreen exposes LiveStatus for loading, error, and empty states while keeping alerts-retry outside',
      (t) async {
        final handle = t.ensureSemantics();
        final l = lookupAppLocalizations(greek);
        final completer = Completer<http.Response>();
        final loadingDeps = await _makeDeps(handler: (_) => completer.future);
        try {
          await t.pumpWidget(
            _app(
              api: loadingDeps.api,
              live: loadingDeps.live,
              store: loadingDeps.store,
              home: const Scaffold(body: AlertsScreen()),
            ),
          );
          await t.pump();

          final skeleton = find.byType(SkeletonBoard);
          expect(skeleton, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(skeleton),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );
          completer.complete(http.Response('error', 500));
          await t.pumpAndSettle();

          final errFinder = find.text(l.alertsError);
          expect(errFinder, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(errFinder),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );
          final retry = find.byKey(const ValueKey('alerts-retry'));
          expect(retry, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(retry),
              SemanticsFlag.isLiveRegion,
            ),
            isFalse,
            reason: 'alerts-retry must stay outside LiveStatus',
          );
        } finally {
          loadingDeps.live.dispose();
        }

        final emptyDeps = await _makeDeps(
          handler: (_) async => http.Response(
            '{"alerts":[]}',
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          ),
        );
        try {
          await t.pumpWidget(
            _app(
              api: emptyDeps.api,
              live: emptyDeps.live,
              store: emptyDeps.store,
              home: const Scaffold(
                body: AlertsScreen(key: ValueKey('alerts-empty')),
              ),
            ),
          );
          await t.pumpAndSettle();

          final emptyFinder = find.text(l.alertsEmpty);
          expect(emptyFinder, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(emptyFinder),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );
        } finally {
          emptyDeps.live.dispose();
          handle.dispose();
        }
      },
    );

    testWidgets(
      'EtaAccuracySection exposes SectionHeading for accuracy title',
      (t) async {
        final handle = t.ensureSemantics();
        final accuracy = parseAccuracy(
          jsonDecode(
            File('test/fixtures/eta_accuracy.json').readAsStringSync(),
          ),
        )!;
        try {
          await t.pumpWidget(
            MaterialApp(
              theme: buildTheme(Brightness.light),
              locale: greek,
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: EtaAccuracySection(accuracy),
                ),
              ),
            ),
          );

          final heading = find.byType(SectionHeading);
          expect(heading, findsOneWidget);
          expect(
            _hasFlagOrAncestor(t.getSemantics(heading), SemanticsFlag.isHeader),
            isTrue,
          );
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'MuniPanel and MuniStopPanel expose SectionHeading and LiveStatus for loading and failure',
      (t) async {
        final handle = t.ensureSemantics();
        final table = MuniTable(
          municipality: 'Δήμος Χαλανδρίου',
          source: 'https://chalandri.gr/bus',
          checked: '2026-04-01',
          valid: null,
          lines: const [
            MuniLine(
              ref: '1',
              name: 'Κέντρο – Πάτημα',
              routes: ['r1'],
              services: [
                MuniService(
                  days: [1, 2, 3, 4, 5, 6, 7],
                  times: ['09:00', '10:00'],
                  at: 'Αφετηρία',
                ),
              ],
            ),
          ],
        );
        final card = MuniCard(
          id: 'c1',
          municipality: 'Δήμος Χαλανδρίου',
          ref: '1',
          name: 'Κέντρο – Πάτημα',
          routes: const [
            MuniRoute(
              id: 'r1',
              municipality: 'Δήμος Χαλανδρίου',
              ref: '1',
              name: 'Κέντρο – Πάτημα',
              timetableUrl: null,
              stops: ['s1'],
              shape: [],
            ),
          ],
          table: table,
          lines: table.lines,
        );

        final completer = Completer<http.Response>();
        final deps = await _makeDeps(handler: (_) => completer.future);
        final lineScroll = ScrollController();
        final stopScroll = ScrollController();
        try {
          await t.pumpWidget(
            _app(
              api: deps.api,
              live: deps.live,
              store: deps.store,
              home: Scaffold(
                body: MuniPanel(card: card, scroll: lineScroll),
              ),
            ),
          );
          await t.pump();

          final lineHeadings = find.byType(SectionHeading);
          expect(lineHeadings, findsNWidgets(2));
          for (final element in lineHeadings.evaluate()) {
            expect(
              _hasFlagOrAncestor(
                t.getSemantics(find.byWidget(element.widget)),
                SemanticsFlag.isHeader,
              ),
              isTrue,
            );
          }

          await t.pumpWidget(
            _app(
              api: deps.api,
              live: deps.live,
              store: deps.store,
              home: Scaffold(
                body: MuniStopPanel(
                  id: 's1',
                  stop: const MuniStop(name: 'Πλατεία', lat: 38.02, lon: 23.80),
                  scroll: stopScroll,
                ),
              ),
            ),
          );
          await t.pump();

          final stopHeading = find.byType(SectionHeading);
          expect(stopHeading, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(stopHeading),
              SemanticsFlag.isHeader,
            ),
            isTrue,
          );

          final spinner = find.byType(CircularProgressIndicator);
          expect(spinner, findsOneWidget);
          expect(
            t.widget<CircularProgressIndicator>(spinner).semanticsLabel,
            'Φόρτωση…',
          );
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(spinner),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );

          completer.complete(http.Response('error', 500));
          await t.pumpAndSettle();

          final failedNote = find.text(
            'Δεν φόρτωσαν οι δημοτικές γραμμές. Δοκίμασε ξανά σε λίγο.',
          );
          expect(failedNote, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(failedNote),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );
        } finally {
          lineScroll.dispose();
          stopScroll.dispose();
          deps.live.dispose();
          handle.dispose();
        }
      },
    );

    testWidgets(
      'MuniReport exposes SectionHeading and LiveStatus for failure and confirmation',
      (t) async {
        final handle = t.ensureSemantics();
        PackageInfo.setMockInitialValues(
          appName: 'Στάσεις',
          packageName: 'gr.staseis.app',
          version: '0.3.0',
          buildNumber: '9',
          buildSignature: '',
        );
        var succeed = false;
        final deps = await _makeDeps(
          handler: (req) async {
            if (req.method == 'POST') {
              return succeed
                  ? http.Response('{"ok":true}', 200)
                  : http.Response('{"ok":false}', 500);
            }
            return http.Response('{}', 404);
          },
        );
        final table = MuniTable(
          municipality: 'Δήμος Χαλανδρίου',
          source: 'https://chalandri.gr/bus',
          checked: '2026-04-01',
          valid: null,
          lines: const [
            MuniLine(ref: '1', name: 'Κέντρο', routes: ['r1'], services: []),
          ],
        );
        try {
          await t.pumpWidget(
            _app(
              api: deps.api,
              live: deps.live,
              store: deps.store,
              home: Scaffold(
                body: MuniReportLink(
                  items: [
                    (
                      table: table,
                      line: table.lines.first,
                      shown: const ['09:00'],
                    ),
                  ],
                  stop: 'Πλατεία',
                ),
              ),
            ),
          );
          final l = lookupAppLocalizations(greek);
          await t.tap(find.text(l.muniReportLink));
          await t.pumpAndSettle();

          final heading = find.byType(SectionHeading);
          expect(heading, findsOneWidget);
          expect(
            _hasFlagOrAncestor(t.getSemantics(heading), SemanticsFlag.isHeader),
            isTrue,
          );

          await t.tap(find.text(l.muniReportNoShow));
          await t.pumpAndSettle();
          await t.tap(find.byKey(const ValueKey('muniReportSend')));
          await t.pumpAndSettle();

          final failed = find.text(l.muniReportFailed);
          expect(failed, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(failed),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );

          succeed = true;
          await t.tap(find.byKey(const ValueKey('muniReportSend')));
          await t.pumpAndSettle();

          final thanks = find.text(l.muniReportThanks);
          expect(thanks, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(thanks),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );
          final closeBtn = find.widgetWithText(FilledButton, l.commonClose);
          expect(closeBtn, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(closeBtn),
              SemanticsFlag.isLiveRegion,
            ),
            isFalse,
          );
        } finally {
          deps.live.dispose();
          handle.dispose();
        }
      },
    );

    testWidgets(
      'FeedbackForm and WhatsNew expose SectionHeading and LiveStatus while keeping buttons and links outside',
      (t) async {
        final handle = t.ensureSemantics();
        var feedbackOk = false;
        final releasesCompleter = Completer<http.Response>();
        final deps = await _makeDeps(
          handler: (req) async {
            if (req.url.host == 'api.github.com') {
              return releasesCompleter.future;
            }
            if (req.method == 'POST') {
              return feedbackOk
                  ? http.Response('{"ok":true}', 200)
                  : http.Response('{"ok":false}', 500);
            }
            return http.Response('{}', 404);
          },
        );
        try {
          await t.pumpWidget(
            _app(
              api: deps.api,
              live: deps.live,
              store: deps.store,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Column(
                    children: [
                      FeedbackForm(
                        version: '0.3.0 (9)',
                        pickImage: () async => Uint8List.fromList([0, 1, 2, 3]),
                      ),
                      const WhatsNew(),
                    ],
                  ),
                ),
              ),
            ),
          );
          await t.pump();

          final headings = find.byType(SectionHeading);
          expect(headings, findsNWidgets(2));
          for (final element in headings.evaluate()) {
            expect(
              _hasFlagOrAncestor(
                t.getSemantics(find.byWidget(element.widget)),
                SemanticsFlag.isHeader,
              ),
              isTrue,
            );
          }

          final l = lookupAppLocalizations(greek);
          // WhatsNew loading state
          final loadingText = find.text(l.aboutWhatsNewLoading);
          expect(loadingText, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(loadingText),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );

          // WhatsNew error state keeps GitHub link outside LiveStatus
          releasesCompleter.complete(http.Response('error', 500));
          await t.pumpAndSettle();

          final failedReleases = find.text(l.aboutWhatsNewFailed);
          expect(failedReleases, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(failedReleases),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );
          final githubLink = find.widgetWithText(
            TextButton,
            l.aboutWhatsNewOnGitHub,
          );
          expect(githubLink, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(githubLink),
              SemanticsFlag.isLiveRegion,
            ),
            isFalse,
            reason: 'aboutWhatsNewOnGitHub must stay outside LiveStatus',
          );

          // FeedbackForm invalid image error
          await t.tap(find.text(l.aboutFeedbackAttach));
          await t.pumpAndSettle();
          final imgErr = find.text(l.aboutFeedbackImageError);
          expect(imgErr, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(imgErr),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );

          // FeedbackForm send failure
          await t.enterText(
            find.byKey(const ValueKey('feedback-text')),
            'Δοκιμαστικό μήνυμα',
          );
          await t.pumpAndSettle();
          await t.tap(find.widgetWithText(FilledButton, l.aboutFeedbackSend));
          await t.pumpAndSettle();

          final sendErr = find.text(l.aboutFeedbackFailed);
          expect(sendErr, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(sendErr),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );

          // FeedbackForm confirmation keeps Follow and Send Again buttons outside LiveStatus
          feedbackOk = true;
          await t.tap(find.widgetWithText(FilledButton, l.aboutFeedbackSend));
          await t.pumpAndSettle();

          final thanks = find.text(l.aboutFeedbackThanks);
          expect(thanks, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(thanks),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );
          final followBtn = find.text(l.aboutFeedbackFollow);
          expect(followBtn, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(followBtn),
              SemanticsFlag.isLiveRegion,
            ),
            isFalse,
            reason: 'aboutFeedbackFollow must stay outside LiveStatus',
          );
          final againBtn = find.text(l.aboutFeedbackAgain);
          expect(againBtn, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(againBtn),
              SemanticsFlag.isLiveRegion,
            ),
            isFalse,
            reason: 'aboutFeedbackAgain must stay outside LiveStatus',
          );
        } finally {
          deps.live.dispose();
        }

        // WhatsNew empty state
        final emptyReleasesDeps = await _makeDeps(
          handler: (_) async => http.Response('[]', 200),
        );
        try {
          await t.pumpWidget(
            _app(
              api: emptyReleasesDeps.api,
              live: emptyReleasesDeps.live,
              store: emptyReleasesDeps.store,
              home: const Scaffold(body: WhatsNew()),
            ),
          );
          await t.pumpAndSettle();

          final l = lookupAppLocalizations(greek);
          final emptyReleases = find.text(l.aboutWhatsNewEmpty);
          expect(emptyReleases, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(emptyReleases),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );
        } finally {
          emptyReleasesDeps.live.dispose();
          handle.dispose();
        }
      },
    );

    testWidgets(
      'WelcomeScreen exposes SectionHeading for slide titles and permissions header',
      (t) async {
        final handle = t.ensureSemantics();
        try {
          await t.pumpWidget(
            MaterialApp(
              theme: buildTheme(Brightness.light),
              locale: greek,
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: WelcomeScreen(
                onDone: () {},
                askLocation: () async => true,
                askNotifications: () async => true,
              ),
            ),
          );
          await t.pumpAndSettle();

          expect(find.byType(SectionHeading), findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(find.byType(SectionHeading)),
              SemanticsFlag.isHeader,
            ),
            isTrue,
          );

          // Advance to slide 2 then slide 3 (permissions)
          await t.tap(find.text('Επόμενο'));
          await t.pumpAndSettle();
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(find.byType(SectionHeading)),
              SemanticsFlag.isHeader,
            ),
            isTrue,
          );

          await t.tap(find.text('Επόμενο'));
          await t.pumpAndSettle();
          expect(find.byType(SectionHeading), findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(find.byType(SectionHeading)),
              SemanticsFlag.isHeader,
            ),
            isTrue,
          );
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets('HomeHeader exposes SectionHeading for home sheet title', (
      t,
    ) async {
      final handle = t.ensureSemantics();
      final deps = await _makeDeps();
      try {
        await t.pumpWidget(
          _app(
            api: deps.api,
            live: deps.live,
            store: deps.store,
            home: Scaffold(
              body: Column(
                children: [
                  HomeHeader(tab: 0, onFold: () {}),
                  HomeHeader(tab: 1, onFold: () {}),
                  HomeHeader(tab: 0, pinned: true, onFold: () {}),
                ],
              ),
            ),
          ),
        );

        final headings = find.byType(SectionHeading);
        expect(headings, findsNWidgets(3));
        for (final element in headings.evaluate()) {
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(find.byWidget(element.widget)),
              SemanticsFlag.isHeader,
            ),
            isTrue,
          );
        }
      } finally {
        deps.live.dispose();
        handle.dispose();
      }
    });

    testWidgets(
      'AddStopScreen exposes SectionHeading and LiveStatus for loading and empty states',
      (t) async {
        final handle = t.ensureSemantics();
        final completer = Completer<http.Response>();
        final deps = await _makeDeps(handler: (_) => completer.future);
        final l = lookupAppLocalizations(greek);
        try {
          await t.pumpWidget(
            _app(
              api: deps.api,
              live: deps.live,
              store: deps.store,
              home: const AddStopScreen(),
            ),
          );
          await t.pump();

          final heading = find.text(l.addStopTitle);
          expect(heading, findsOneWidget);
          expect(
            _hasFlagOrAncestor(t.getSemantics(heading), SemanticsFlag.isHeader),
            isTrue,
          );

          final spinner = find.byType(CircularProgressIndicator);
          expect(spinner, findsOneWidget);
          expect(
            t.widget<CircularProgressIndicator>(spinner).semanticsLabel,
            l.mapLoadingStops,
          );
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(spinner),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );

          completer.complete(
            http.Response(
              jsonEncode({'v': '1', 's': const [], 'l': const {}}),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            ),
          );
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await t.pump();
          await t.pump();

          final empty = find.text(l.addStopNone);
          expect(empty, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(empty),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );
        } finally {
          deps.live.dispose();
          handle.dispose();
        }
      },
    );

    testWidgets(
      'showLineSpeed exposes LiveStatus for loading and error states',
      (t) async {
        final handle = t.ensureSemantics();
        final completer = Completer<http.Response>();
        final deps = await _makeDeps(handler: (_) => completer.future);
        final l = lookupAppLocalizations(greek);
        try {
          await t.pumpWidget(
            _app(
              api: deps.api,
              live: deps.live,
              store: deps.store,
              home: Builder(
                builder: (context) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () => showLineSpeed(context, line: '040'),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          );
          await t.tap(find.text('open'));
          await t.pump();
          await t.pump(const Duration(milliseconds: 300));

          final spinner = find.byType(CircularProgressIndicator);
          expect(spinner, findsOneWidget);
          expect(
            t.widget<CircularProgressIndicator>(spinner).semanticsLabel,
            l.lineLoading,
          );
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(spinner),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );

          completer.complete(http.Response('error', 500));
          await t.pumpAndSettle();

          final failed = find.text(l.lineSpeedDaysFailed);
          expect(failed, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(failed),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );
        } finally {
          deps.live.dispose();
          handle.dispose();
        }
      },
    );

    testWidgets(
      'LinesScreen exposes LiveStatus for loading and error while keeping retry outside',
      (t) async {
        final handle = t.ensureSemantics();
        final completer = Completer<http.Response>();
        final deps = await _makeDeps(handler: (_) => completer.future);
        final l = lookupAppLocalizations(greek);
        try {
          await t.pumpWidget(
            _app(
              api: deps.api,
              live: deps.live,
              store: deps.store,
              home: const Scaffold(body: LinesScreen()),
            ),
          );
          await t.pump();

          final spinner = find.byType(CircularProgressIndicator);
          expect(spinner, findsOneWidget);
          expect(
            t.widget<CircularProgressIndicator>(spinner).semanticsLabel,
            l.lineLoading,
          );
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(spinner),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );

          completer.complete(http.Response('error', 500));
          await t.pumpAndSettle();

          final errText = find.text(l.menuLinesError);
          expect(errText, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(errText),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );

          final retryBtn = find.widgetWithText(OutlinedButton, l.commonRetry);
          expect(retryBtn, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(retryBtn),
              SemanticsFlag.isLiveRegion,
            ),
            isFalse,
            reason: 'LinesScreen retry button must stay outside LiveStatus',
          );
        } finally {
          deps.live.dispose();
          handle.dispose();
        }
      },
    );

    testWidgets(
      'AppDrawer, city picker, and MissingScreen expose SectionHeading headers',
      (t) async {
        final handle = t.ensureSemantics();
        final deps = await _makeDeps();
        final l = lookupAppLocalizations(greek);
        try {
          await t.pumpWidget(
            _app(
              api: deps.api,
              live: deps.live,
              store: deps.store,
              home: Scaffold(
                drawer: const AppMenu(),
                body: Builder(
                  builder: (context) => Column(
                    children: [
                      ElevatedButton(
                        onPressed: () => Scaffold.of(context).openDrawer(),
                        child: const Text('drawer'),
                      ),
                      ElevatedButton(
                        onPressed: () => pickCity(context),
                        child: const Text('city'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );

          await t.tap(find.text('drawer'));
          await t.pumpAndSettle();
          final drawerHeading = find.text(l.appName);
          expect(drawerHeading, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(drawerHeading),
              SemanticsFlag.isHeader,
            ),
            isTrue,
          );

          Navigator.of(t.element(drawerHeading)).pop();
          await t.pumpAndSettle();

          await t.tap(find.text('city'));
          await t.pumpAndSettle();
          expect(find.byType(SectionHeading), findsNWidgets(2));
          for (final element in find.byType(SectionHeading).evaluate()) {
            expect(
              _hasFlagOrAncestor(
                t.getSemantics(find.byWidget(element.widget)),
                SemanticsFlag.isHeader,
              ),
              isTrue,
            );
          }

          Navigator.of(t.element(find.byType(SectionHeading).first)).pop();
          await t.pumpAndSettle();

          await t.pumpWidget(
            _app(
              api: deps.api,
              live: deps.live,
              store: deps.store,
              home: const Scaffold(body: MissingPage(reason: 'Δοκιμή')),
            ),
          );
          await t.pumpAndSettle();
          expect(find.byType(SectionHeading), findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(find.byType(SectionHeading)),
              SemanticsFlag.isHeader,
            ),
            isTrue,
          );
        } finally {
          deps.live.dispose();
          handle.dispose();
        }
      },
    );

    testWidgets(
      'StationPanel exposes LiveStatus for loading and error/empty departures',
      (t) async {
        final handle = t.ensureSemantics();
        final completer = Completer<http.Response>();
        final deps = await _makeDeps(handler: (_) => completer.future);
        final scroll = ScrollController();
        final l = lookupAppLocalizations(greek);
        try {
          await t.pumpWidget(
            _app(
              api: deps.api,
              live: deps.live,
              store: deps.store,
              home: Scaffold(
                body: StationPanel(
                  sel: const StationSel(
                    'ΣΥΝΤΑΓΜΑ',
                    (37.9755, 23.7348),
                    lines: ['M2'],
                  ),
                  ix: null,
                  scroll: scroll,
                ),
              ),
            ),
          );
          await t.pump();

          final spinner = find.byType(CircularProgressIndicator);
          expect(spinner, findsOneWidget);
          expect(
            t.widget<CircularProgressIndicator>(spinner).semanticsLabel,
            l.lineLoading,
          );
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(spinner),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );

          completer.complete(http.Response('error', 500));
          await t.pumpAndSettle();

          final failed = find.text(l.stationDeparturesFailed);
          expect(failed, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(failed),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );
        } finally {
          scroll.dispose();
          deps.live.dispose();
          handle.dispose();
        }
      },
    );

    testWidgets(
      'StatsScreen exposes LiveStatus for loading, error, and too-few-days while keeping retry outside',
      (t) async {
        final handle = t.ensureSemantics();
        final dayCompleter = Completer<http.Response>();
        final deps = await _makeDeps(
          handler: (req) {
            if (req.url.path.endsWith('index.json')) {
              return Future.value(
                http.Response(
                  jsonEncode({'days': const <String>[]}),
                  200,
                  headers: {'content-type': 'application/json; charset=utf-8'},
                ),
              );
            }
            if (req.url.path.contains('stats')) {
              return dayCompleter.future;
            }
            return Future.value(http.Response('{}', 404));
          },
        );
        final l = lookupAppLocalizations(greek);
        try {
          await t.pumpWidget(
            _app(
              api: deps.api,
              live: deps.live,
              store: deps.store,
              home: const StatsScreen(),
            ),
          );
          await t.pump();

          final spinner = find.byType(CircularProgressIndicator);
          expect(spinner, findsOneWidget);
          expect(
            t.widget<CircularProgressIndicator>(spinner).semanticsLabel,
            l.lineLoading,
          );
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(spinner),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );

          dayCompleter.complete(http.Response('error', 500));
          await t.pumpAndSettle();

          final err = find.text(l.statsDayError);
          expect(err, findsOneWidget);
          expect(
            _hasFlagOrAncestor(t.getSemantics(err), SemanticsFlag.isLiveRegion),
            isTrue,
          );
          final retryBtn = find.widgetWithText(OutlinedButton, l.commonRetry);
          expect(retryBtn, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(retryBtn),
              SemanticsFlag.isLiveRegion,
            ),
            isFalse,
            reason: 'StatsScreen retry button must stay outside LiveStatus',
          );

          // Switch to long tab to verify statsNeedDays live status
          await t.tap(find.text(l.statsTabTrends));
          await t.pumpAndSettle();
          final needDays = find.text(l.statsNeedDays);
          expect(needDays, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(needDays),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );
        } finally {
          deps.live.dispose();
          handle.dispose();
        }
      },
    );

    testWidgets(
      'VehiclePanel exposes LiveStatus for loading and offline state while keeping action buttons outside',
      (t) async {
        final handle = t.ensureSemantics();
        final completer = Completer<http.Response>();
        final deps = await _makeDeps(handler: (_) => completer.future);
        final scroll = ScrollController();
        final l = lookupAppLocalizations(greek);
        try {
          await t.pumpWidget(
            _app(
              api: deps.api,
              live: deps.live,
              store: deps.store,
              home: Scaffold(
                body: VehiclePanel(
                  line: '040',
                  vehicleId: 'v1',
                  scroll: scroll,
                ),
              ),
            ),
          );
          await t.pump();

          final spinner = find.byType(CircularProgressIndicator);
          expect(spinner, findsOneWidget);
          expect(
            t.widget<CircularProgressIndicator>(spinner).semanticsLabel,
            l.lineLoading,
          );
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(spinner),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );

          completer.complete(http.Response('error', 500));
          await t.pumpAndSettle();

          final offline = find.text(l.vehicleOffline);
          expect(offline, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(offline),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );

          final seeLineBtn = find.text(l.vehicleSeeLine('040'));
          expect(seeLineBtn, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(seeLineBtn),
              SemanticsFlag.isLiveRegion,
            ),
            isFalse,
            reason: 'vehicleSeeLine button must stay outside LiveStatus',
          );
        } finally {
          scroll.dispose();
          deps.live.dispose();
          handle.dispose();
        }
      },
    );

    testWidgets(
      'RuleEditScreen exposes LiveStatus for inline validation and RulesScreen exposes SectionHeading',
      (t) async {
        final handle = t.ensureSemantics();
        final deps = await _makeDeps();
        final l = lookupAppLocalizations(greek);
        try {
          await t.pumpWidget(
            _app(
              api: deps.api,
              live: deps.live,
              store: deps.store,
              home: const RulesScreen(),
            ),
          );
          await t.pumpAndSettle();

          expect(find.byType(SectionHeading), findsNWidgets(2));
          for (final element in find.byType(SectionHeading).evaluate()) {
            expect(
              _hasFlagOrAncestor(
                t.getSemantics(find.byWidget(element.widget)),
                SemanticsFlag.isHeader,
              ),
              isTrue,
            );
          }

          await t.pumpWidget(
            _app(
              api: deps.api,
              live: deps.live,
              store: deps.store,
              home: RuleEditScreen(
                rule: const Rule(
                  id: 'r1',
                  line: '040',
                  variant: '1',
                  stopIndex: 0,
                  stopId: 's1',
                  stopName: 'ΣΥΝΤΑΓΜΑ',
                  mode: AlertMode.minutes,
                  n: 5,
                  days: 0x1F,
                  startMin: 540,
                  endMin: 480,
                ),
              ),
            ),
          );
          await t.pumpAndSettle();

          final validation = find.text(l.ruleEditEndAfterStart);
          expect(validation, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(validation),
              SemanticsFlag.isLiveRegion,
            ),
            isTrue,
          );
        } finally {
          deps.live.dispose();
          handle.dispose();
        }
      },
    );

    testWidgets(
      'showAlertSheet exposes SectionHeading for sheet title and repeat heading',
      (t) async {
        final handle = t.ensureSemantics();
        final deps = await _makeDeps();
        final l = lookupAppLocalizations(greek);
        deps.live.statics['040'] = LineStatic(
          id: '040',
          variants: const {
            '1': Variant(
              headsign: 'ΣΥΝΤΑΓΜΑ',
              direction: 0,
              stops: ['s1', 's2'],
              shape: [],
            ),
          },
          stops: const {
            's1': StopInfo(name: 'ΣΥΝΤΑΓΜΑ', lat: 37.9755, lon: 23.7348),
            's2': StopInfo(name: 'ΟΜΟΝΟΙΑ', lat: 37.9841, lon: 23.7279),
          },
        );
        try {
          await t.pumpWidget(
            _app(
              api: deps.api,
              live: deps.live,
              store: deps.store,
              home: Builder(
                builder: (context) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () => showAlertSheet(
                      context,
                      stop: const StopRef(
                        name: 'ΣΥΝΤΑΓΜΑ',
                        lat: 37.9755,
                        lon: 23.7348,
                        lines: ['040'],
                        stopId: 's1',
                      ),
                      line: '040',
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          );
          await t.tap(find.text('open'));
          await t.pumpAndSettle();

          final titleHeading = find.text(l.alertTitle(titleCase('ΣΥΝΤΑΓΜΑ')));
          expect(titleHeading, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(titleHeading),
              SemanticsFlag.isHeader,
            ),
            isTrue,
          );

          await t.tap(find.text(l.alertMoreOptions));
          await t.pumpAndSettle();

          final repeatHeading = find.text(l.alertRepeat);
          expect(repeatHeading, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(repeatHeading),
              SemanticsFlag.isHeader,
            ),
            isTrue,
          );
        } finally {
          deps.live.dispose();
          handle.dispose();
        }
      },
    );

    testWidgets(
      'FollowButton keeps FilledButton outside LiveStatus, excludes decorative spinner, and announces busy status',
      (t) async {
        final handle = t.ensureSemantics();
        final permCompleter = Completer<int>();
        const channel = MethodChannel('flutter.baseflow.com/geolocator');
        t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          (call) => permCompleter.future,
        );
        final deps = await _makeDeps();
        final l = lookupAppLocalizations(greek);
        const busStep = RouteStep(
          kind: StepKind.bus,
          line: '040',
          variant: '1',
          from: 'ΣΥΝΤΑΓΜΑ',
          to: 'ΟΜΟΝΟΙΑ',
          min: 10,
          stops: 3,
          j: 1,
        );
        try {
          await t.pumpWidget(
            _app(
              api: deps.api,
              live: deps.live,
              store: deps.store,
              home: const Scaffold(
                body: FollowButton(steps: [busStep], bus: busStep),
              ),
            ),
          );
          await t.pump();

          await t.tap(find.text(l.followButton));
          await t.pump();

          final button = find.text(l.followButton);
          expect(button, findsOneWidget);
          expect(
            _hasFlagOrAncestor(
              t.getSemantics(button),
              SemanticsFlag.isLiveRegion,
            ),
            isFalse,
            reason: 'FollowButton must stay outside LiveStatus',
          );

          final liveNode = t.getSemantics(find.bySemanticsLabel(l.lineLoading));
          expect(_hasFlag(liveNode, SemanticsFlag.isLiveRegion), isTrue);

          permCompleter.complete(0); // LocationPermission.denied
          await t.pumpAndSettle();
        } finally {
          t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            channel,
            null,
          );
          deps.live.dispose();
          handle.dispose();
        }
      },
    );
  });

  group('Static accessibility guard for CircularProgressIndicator', () {
    test('detects raw unlabeled spinners and allows guarded usages', () {
      const bad = '''
Widget build(BuildContext c) => Center(child: CircularProgressIndicator());
''';
      expect(_findUnlabeledSpinners(bad), [1]);

      const badSized = '''
Widget build(BuildContext c) => const SizedBox(
  width: 16,
  child: CircularProgressIndicator(strokeWidth: 2),
);
''';
      expect(_findUnlabeledSpinners(badSized), [3]);

      const goodLabeled = '''
Widget build(BuildContext c) =>
  const CircularProgressIndicator(semanticsLabel: 'Loading');
''';
      expect(_findUnlabeledSpinners(goodLabeled), isEmpty);

      const goodLiveStatus = '''
Widget build(BuildContext c) => LiveStatus(
  label: 'Locating',
  child: Row(children: [const CircularProgressIndicator(strokeWidth: 2)]),
);
''';
      expect(_findUnlabeledSpinners(goodLiveStatus), isEmpty);

      const goodExcluded = '''
Widget build(BuildContext c) => const ExcludeSemantics(
  child: SizedBox(width: 16, child: CircularProgressIndicator(strokeWidth: 2)),
);
''';
      expect(_findUnlabeledSpinners(goodExcluded), isEmpty);
    });

    test('all CircularProgressIndicator usages in lib/ui/ outside widgets.dart have semanticsLabel, LiveStatus, or ExcludeSemantics', () {
      final uiDir = Directory('lib/ui');
      expect(uiDir.existsSync(), isTrue);
      final violations = <String>[];
      for (final entity in uiDir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final normalized = entity.path.replaceAll('\\', '/');
        if (normalized.endsWith('lib/ui/widgets.dart')) continue;
        final badLines = _findUnlabeledSpinners(entity.readAsStringSync());
        for (final line in badLines) {
          violations.add('$normalized:$line');
        }
      }
      expect(
        violations,
        isEmpty,
        reason: 'Use LiveStatus.loading, wrap in LiveStatus/ExcludeSemantics, or pass semanticsLabel on CircularProgressIndicator.',
      );
    });
  });
}

/// Returns 1-based line numbers of `CircularProgressIndicator(` calls that lack
/// `semanticsLabel:` and are not enclosed within `LiveStatus(...)` or
/// `ExcludeSemantics(...)`.
List<int> _findUnlabeledSpinners(String source) {
  final cleaned = _stripCommentsAndStrings(source);
  final violations = <int>[];
  final callStack = <String>[];
  final semLabelRe = RegExp(r'\bsemanticsLabel\s*:');
  var line = 1;

  for (var i = 0; i < cleaned.length; i++) {
    final ch = cleaned[i];
    if (ch == '\n') {
      line++;
      continue;
    }
    if (ch == '(') {
      final callee = _precedingIdentifier(cleaned, i);
      callStack.add(callee);
      if (callee == 'CircularProgressIndicator') {
        final end = _matchingParen(cleaned, i);
        final args = end == -1 ? '' : cleaned.substring(i + 1, end);
        final hasLabel = semLabelRe.hasMatch(args);
        final hasGuardAncestor = callStack.any(
          (name) => name == 'LiveStatus' || name == 'ExcludeSemantics',
        );
        if (!hasLabel && !hasGuardAncestor) {
          violations.add(line);
        }
      }
    } else if (ch == ')') {
      if (callStack.isNotEmpty) callStack.removeLast();
    }
  }
  return violations;
}

String _stripCommentsAndStrings(String s) {
  final out = StringBuffer();
  var i = 0;
  while (i < s.length) {
    final ch = s[i];
    final next = i + 1 < s.length ? s[i + 1] : '';
    if (ch == '/' && next == '/') {
      i += 2;
      while (i < s.length && s[i] != '\n') {
        out.write(' ');
        i++;
      }
      continue;
    }
    if (ch == '/' && next == '*') {
      out.write('  ');
      i += 2;
      while (i < s.length) {
        if (s[i] == '*' && i + 1 < s.length && s[i + 1] == '/') {
          out.write('  ');
          i += 2;
          break;
        }
        out.write(s[i] == '\n' ? '\n' : ' ');
        i++;
      }
      continue;
    }
    if (ch == '\'' || ch == '"') {
      final quote = ch;
      final triple = i + 2 < s.length && s[i + 1] == quote && s[i + 2] == quote;
      final step = triple ? 3 : 1;
      out.write(' ' * step);
      i += step;
      while (i < s.length) {
        if (!triple && s[i] == '\\' && i + 1 < s.length) {
          out.write('  ');
          i += 2;
          continue;
        }
        if (triple &&
            s[i] == quote &&
            i + 2 < s.length &&
            s[i + 1] == quote &&
            s[i + 2] == quote) {
          out.write('   ');
          i += 3;
          break;
        }
        if (!triple && s[i] == quote) {
          out.write(' ');
          i++;
          break;
        }
        out.write(s[i] == '\n' ? '\n' : ' ');
        i++;
      }
      continue;
    }
    out.write(ch);
    i++;
  }
  return out.toString();
}

String _precedingIdentifier(String s, int parenIndex) {
  var j = parenIndex - 1;
  while (j >= 0 &&
      (s[j] == ' ' || s[j] == '\t' || s[j] == '\n' || s[j] == '\r')) {
    j--;
  }
  final end = j + 1;
  while (j >= 0 && _isIdentChar(s.codeUnitAt(j))) {
    j--;
  }
  return s.substring(j + 1, end);
}

bool _isIdentChar(int c) =>
    (c >= 65 && c <= 90) ||
    (c >= 97 && c <= 122) ||
    (c >= 48 && c <= 57) ||
    c == 95;

int _matchingParen(String s, int openIndex) {
  var depth = 0;
  for (var i = openIndex; i < s.length; i++) {
    if (s[i] == '(') {
      depth++;
    } else if (s[i] == ')') {
      depth--;
      if (depth == 0) return i;
    }
  }
  return -1;
}
