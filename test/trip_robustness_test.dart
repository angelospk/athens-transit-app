import 'dart:io';

import 'package:athens_transit/background/service.dart';
import 'package:athens_transit/background/trip_bg.dart';
import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/metro_exits.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/core/trip_run.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/trip_focus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const Pt _home = (38, 23.7), _board = (38.004, 23.7), _off = (38.03, 23.7);
const Pt _afterOff = (38.031, 23.7),
    _transfer = (38.032, 23.7),
    _end = (38.05, 23.7);

const _approach = RouteStep(
  kind: StepKind.walk,
  from: '',
  to: 'First stop',
  toAt: _board,
  min: 5,
);
const _bus = RouteStep(
  kind: StepKind.bus,
  line: '040',
  from: 'First stop',
  to: 'Transfer stop',
  fromAt: _board,
  toAt: _off,
  min: 8,
  wait: 2,
);
const _change = RouteStep(
  kind: StepKind.walk,
  from: 'Transfer stop',
  to: 'Second stop',
  fromAt: _off,
  toAt: _transfer,
  min: 2,
);
const _second = RouteStep(
  kind: StepKind.bus,
  line: '550',
  from: 'Second stop',
  to: '',
  fromAt: _transfer,
  toAt: _end,
  min: 5,
  wait: 1,
);

ActiveTrip _trip(List<RouteStep> steps, {int now = 1000}) => ActiveTrip(
  from: (label: 'Home', pts: [_home]),
  to: (label: 'Destination', pts: [_end]),
  steps: steps,
  nowS: now,
);

class _Ops implements TripBgOps {
  @override
  Future<void> askPermissions() async {}
  @override
  Future<void> ensureRunning() async {}
  @override
  Future<void> nudge() async {}
  @override
  Future<void> ended() async {}
  @override
  Future<void> prefetch(Set<String> lines, String city) async {}
}

void _showTrip(ActiveTrip trip) {
  setMetroExitsForTest(MetroExits.empty);
  TripBg.attach(_Ops(), city: () => 'athens');
  addTearDown(() {
    TripBg.detach();
    stopTripFocus();
    setMetroExitsForTest(null);
  });
  startTripFocus(trip);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(AndroidFlutterLocalNotificationsPlugin.registerWith);

  test(
    'a confirmed alighting stop survives a restore and walking out of range',
    () {
      final plan = _trip([_approach, _bus, _change, _second]).plan;
      final at = plan.legs[1].arriveAt;
      final reached = tripStep(
        plan,
        const TripRun(leg: 1, phase: TripPhase.ride),
        TripTick(now: at, me: _off, onLine: true),
      );
      expect(reached.run.phase, TripPhase.ride);
      expect(reached.moments, [TripMoment.getOffNow]);
      final saved = TripRun.fromJson(reached.run.toJson());
      expect(
        tripStep(plan, saved, TripTick(now: at + 10)).run.phase,
        TripPhase.ride,
      );
      expect(
        tripStep(
          plan,
          saved,
          TripTick(now: at + 20, me: _afterOff, onLine: true),
        ).run.phase,
        TripPhase.ride,
      );
      final after = tripStep(
        plan,
        saved,
        TripTick(now: at + 30, me: _afterOff),
      );
      expect(
        (after.run.leg, after.run.phase, after.run.walkStartedAt),
        (2, TripPhase.walk, at + 30),
      );
      expect(after.moments, [TripMoment.transfer]);
    },
  );

  test(
    'a late walking tick gives the new bus wait a chance to observe the bus',
    () {
      final trip = _trip([_approach, _bus]);
      final now = trip.plan.legs[1].departAt + 90;
      final entered = tripStep(trip.plan, trip.run, TripTick(now: now));
      expect((entered.run.leg, entered.run.phase), (1, TripPhase.wait));
      final held = tripStep(
        trip.plan,
        entered.run,
        TripTick(now: now + 10, holdBusWait: true),
      );
      expect(held.run.phase, TripPhase.wait);
      final offline = tripStep(trip.plan, entered.run, TripTick(now: now + 10));
      expect(offline.run.phase, TripPhase.ride);
    },
  );

  test('an older save can complete alighting, and a new boarding needs new evidence', () {
    final plan = _trip([_bus, _change, _second]).plan;
    final now = plan.legs[0].arriveAt;
    final restored = TripRun.fromJson({
      'leg': 0,
      'phase': 'ride',
      'fired': ['0:getOffNow'],
      'boardedFrom': 'wait',
    });
    final tick = TripTick(now: now, me: _afterOff);
    expect(tripStep(plan, restored, tick).run.phase, TripPhase.walk);

    final reboarded = tripBoard(plan, restored.undoBoarding()!)!;
    final savedAgain = TripRun.fromJson(reboarded.toJson());
    expect(savedAgain.fired, contains('0:getOffNow'));
    expect(tripStep(plan, savedAgain, tick).run.phase, TripPhase.ride);
  });

  group('saved trips', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      final dir = Directory.systemTemp.createTempSync('trip-robustness-');
      setTripLockForTest('${dir.path}/trip.lock');
      addTearDown(() {
        setTripLockForTest(null);
        dir.deleteSync(recursive: true);
      });
    });

    test(
      'a no-op service tick leaves a foreground observation eligible to commit',
      () async {
        final trip = _trip([_bus, _change, _second]);
        _showTrip(trip);
        await TripBg.pending;
        final base = (await readSavedTrip())!;
        expect(await commitTripTick(base, base), isTrue);
        expect((await readSavedTrip())!.revision, base.revision);

        final boarded = tripStep(
          trip.plan,
          trip.run,
          const TripTick(now: 1120, me: _board, onLine: true),
        );
        await TripBg.sync(
          trip,
          revision: base.revision,
          run: boarded.run,
          bus: '0|bus',
        );
        expect((await readSavedTrip())!.run.phase, TripPhase.ride);
        expect(await commitTripTick(base, base), isFalse);
      },
    );

    test(
      'the service retries a missing timetable after a same-day reconnect',
      () async {
        const notifications = MethodChannel(
          'dexterous.com/flutter/local_notifications',
        );
        const geolocator = MethodChannel('flutter.baseflow.com/geolocator');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(notifications, (_) async => true);
        messenger.setMockMethodCallHandler(geolocator, (call) async {
          if (call.method == 'checkPermission') return 0; // denied
          if (call.method == 'isLocationServiceEnabled') return false;
          return null;
        });
        addTearDown(() {
          messenger.setMockMethodCallHandler(notifications, null);
          messenger.setMockMethodCallHandler(geolocator, null);
        });
        final now = DateTime.now();
        final trip = _trip(
          [
            const RouteStep(
              kind: StepKind.bus,
              line: '040',
              from: 'First stop',
              to: 'Transfer stop',
              min: 8,
            ),
          ],
          now: now.millisecondsSinceEpoch ~/ 1000 - 20,
        )..run = const TripRun(leg: 0, phase: TripPhase.wait, missed: true);
        await editSavedTrip((_) => SavedTrip.of(trip, city: 'athens'));
        var connected = false;
        var schedules = 0;
        final client = MockClient((request) async {
          if (request.url.path.endsWith('/schedule')) {
            schedules++;
            if (connected) return http.Response('{"directions":[]}', 200);
          }
          if (connected) return http.Response('{}', 404);
          throw http.ClientException('offline', request.url);
        });
        final task = RuleTask();
        await http.runWithClient(() async {
          // onStart awaits a complete tick. Reuse the handler so its poll cache survives.
          await task.onStart(now, TaskStarter.developer);
          expect(schedules, 1);
          connected = true;
          await task.onStart(now, TaskStarter.developer);
          expect(schedules, 2);
          await task.onStart(now, TaskStarter.developer);
          expect(schedules, 2);
        }, () => client);
      },
    );

    for (final resume in [false, true]) {
      testWidgets(
        resume
            ? 'resuming an open trip refreshes its card'
            : 'arrival pulled by a foreground tick refreshes the card',
        (tester) async {
          final trip = _trip([
            const RouteStep(
              kind: StepKind.metro,
              line: 'M2',
              from: 'First stop',
              to: 'Destination',
              min: 8,
              wait: 2,
            ),
          ]);
          _showTrip(trip);
          await TripBg.pending;

          await tester.pumpWidget(
            MaterialApp(
              theme: buildTheme(Brightness.light),
              locale: const Locale('en'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: Scaffold(
                body: TripFocusOverlay(
                  trip: trip,
                  onFocusPoint: (_) {},
                  onFitTrip: () {},
                  onStop: () {},
                  locate: () async => null,
                  nowS: () => 1000,
                  every: const Duration(minutes: 1),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text("You're there!"), findsNothing);

          final saved = (await readSavedTrip())!;
          final phase = resume ? TripPhase.ride : TripPhase.arrived;
          expect(
            await commitTripTick(
              saved,
              saved.copyWith(run: saved.run.copyWith(phase: phase)),
            ),
            isTrue,
          );
          if (resume) {
            await TripBg.resumed();
            await tester.pumpAndSettle();
            expect(find.text('I got off'), findsOneWidget);
          } else {
            await tester.pump(const Duration(minutes: 1));
            await tester.pumpAndSettle();
            expect(find.text("You're there!"), findsOneWidget);
          }
          expect(activeTrip.value, same(trip));
          expect(trip.run.phase, phase);
        },
      );
    }
  });
}
