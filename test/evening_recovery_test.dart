import 'dart:convert';

import 'package:athens_transit/background/service.dart';
import 'package:athens_transit/core/evening_plan.dart';
import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/core/trip_run.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/evening_home.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/route_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/trip_focus.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'evening_fixture.dart';
import 'memory_cache.dart';

Future<void> _mount(
  WidgetTester t,
  Api api,
  int Function() now,
  Widget home,
) async {
  final live = LiveHub(api, clockMs: () => now() * 1000);
  final store = AppStore(await SharedPreferences.getInstance());
  addTearDown(live.dispose);
  addTearDown(store.dispose);
  await t.pumpWidget(
    Deps(
      api: api,
      live: live,
      store: store,
      child: MaterialApp(
        navigatorKey: navKey,
        theme: buildTheme(Brightness.light),
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(body: home),
      ),
    ),
  );
  await t.pumpAndSettle();
}

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'a failed last-plan refresh keeps the timetable and retries at the next visible tick',
    (t) async {
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      const channel = MethodChannel(
        'dexterous.com/flutter/local_notifications',
      );
      final messenger = t.binding.defaultBinaryMessenger;
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final start = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      var now = start;
      var lastRequests = 0;
      final fixture = eveningFixture(start);
      final plan = parsePlan(fixture)!;
      final option = eveningOptions([plan], {}).last;
      await AlertService.setHomeLeave(
        option.key.toString(),
        option.leaveAt,
        'Leave now',
        'Last trips home',
      );
      final api = Api(
        client: MockClient((req) async {
          if (req.url.queryParameters['last'] == 'true') {
            lastRequests++;
            if (lastRequests == 2) throw http.ClientException('offline');
            return _json(fixture);
          }
          if (req.url.path.startsWith('/v2/stops/')) {
            return _json(eveningBoard(start + 570));
          }
          return _json({}, 404);
        }),
      );
      await _mount(
        t,
        api,
        () => now,
        const EveningHome(me: eveningFrom, home: eveningTo),
      );
      expect(find.text('040 → 550'), findsOneWidget);
      expect(find.text('7′'), findsOneWidget);

      for (var tick = 0; tick < 3; tick++) {
        now += 20;
        await t.pump(const Duration(seconds: 20));
        await t.pumpAndSettle();
      }
      expect(lastRequests, 2);
      expect(find.text('040 → 550'), findsOneWidget);
      expect(find.text('timetable estimate'), findsOneWidget);
      expect(find.text('7′'), findsOneWidget);
      expect(await AlertService.homeLeave(), (
        trip: option.key.toString(),
        at: option.leaveAt,
      ));
      expect(calls, isNot(contains('cancel')));

      now += 20;
      await t.pump(const Duration(seconds: 20));
      await t.pumpAndSettle();
      expect(lastRequests, 3);
      expect(find.text('040 → 550'), findsOneWidget);
      expect(find.text('timetable estimate'), findsNothing);
      expect(find.text('6′'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final checkIndex in [true, false]) {
    testWidgets(
      checkIndex
          ? 'a backup opened from trip focus keeps variant and vehicle data'
          : 'backing out of a backup keeps the active trip drawing',
      (t) async {
        const now = 1800000000;
        final fixture = eveningFixture(now);
        final plan = parsePlan(fixture)!;
        final api = Api(
          cache: MemoryCache(),
          client: MockClient((req) async {
            if (req.url.path == '/v2/plan') return _json(fixture);
            if (req.url.path.startsWith('/v2/stops/')) {
              return _json(eveningBoard(now + 570));
            }
            if (req.url.toString() == tripsUrl) {
              return _json({
                'v': 'test',
                's': [
                  ['Σύνταγμα', 37.974, 23.735, '1'],
                  ['Αλλαγή', 37.951, 23.739, '2'],
                ],
                'l': {
                  '040': {
                    '040-out': [0, 1],
                  },
                },
              });
            }
            return _json({}, 404);
          }),
        );
        final original = ActiveTrip(
          from: (label: 'Start', pts: [eveningFrom]),
          to: (label: 'Home', pts: [eveningTo]),
          steps: planSteps(plan.itineraries.last, plan, null),
          draw: planDraw(plan.itineraries.last, plan),
          evening: true,
          background: false,
          nowS: now,
        )..run = const TripRun(leg: 1, phase: TripPhase.wait, missed: true);
        addTearDown(stopTripFocus);
        await _mount(
          t,
          api,
          () => now,
          TripFocusOverlay(
            trip: original,
            onFocusPoint: (_) {},
            onFitTrip: () {},
            onStop: stopTripFocus,
            locate: () async => null,
            nowS: () => now,
          ),
        );
        startTripFocus(original);
        await t.tap(find.text('Trips home'));
        await t.pumpAndSettle();
        await t.tap(find.text('040').hitTestable().first);
        await t.pumpAndSettle();
        final preview = t.widget<RouteScreen>(find.byType(RouteScreen));
        if (checkIndex) {
          final first = preview.steps.firstWhere((s) => s.kind == StepKind.bus);
          expect(first.variant, '040-out');
          expect((first.i, first.j), (0, 1));
          expect(preview.draw?.firstVehicle?.id, 'oasa:vehicle:42');
          await t.tap(find.byKey(const ValueKey('routeFollowBackground')));
          await t.tap(find.byKey(const ValueKey('routeFollowTripBtn')));
          await t.pumpAndSettle();
          expect(activeTrip.value, isNot(same(original)));
          expect(
            activeTrip.value?.steps
                .firstWhere((s) => s.kind == StepKind.bus)
                .variant,
            '040-out',
          );
          expect(tripDraw.value, same(preview.draw));
        } else {
          navKey.currentState!.pop();
          await t.pumpAndSettle();
          expect(activeTrip.value, same(original));
          expect(tripDraw.value, same(original.draw));
          navKey.currentState!.pop();
          await t.pumpAndSettle();
          expect(tripDraw.value, same(original.draw));
        }
        await t.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
