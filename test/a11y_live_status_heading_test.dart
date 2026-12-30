import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/app_update.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/main.dart';
import 'package:athens_transit/ui/alerts_screen.dart';
import 'package:athens_transit/ui/favs_screen.dart';
import 'package:athens_transit/ui/help.dart';
import 'package:athens_transit/ui/line_panel.dart';
import 'package:athens_transit/ui/line_speed.dart';
import 'package:athens_transit/ui/map_load_status.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/planner_screen.dart';
import 'package:athens_transit/ui/search.dart';
import 'package:athens_transit/ui/settings_screen.dart';
import 'package:athens_transit/ui/station_panel.dart';
import 'package:athens_transit/ui/stats_screen.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/update_prompt.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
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
  });
}
