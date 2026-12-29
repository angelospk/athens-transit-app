// UX v2 7A frames 2 and 3: the route screen's rail, its street walks with Google Maps, «Ακολούθησε τη διαδρομή»
// for every trip; and trip focus mode on the map (the card of the step now, «Επόμενο», «Όλα τα βήματα»,
// «Σταμάτα»), run by core/trip_run.dart on one leg per step.
import 'dart:io';

import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/core/trip_run.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/plan_rows.dart' show planClock;
import 'package:athens_transit/ui/route_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/trip_focus.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _ix = TripIndex(v: '', s: [], l: {}, ids: []);
const Pt _home = (37.9800, 23.7300),
    _kifisia = (37.9840, 23.7330),
    _syntagma = (37.9755, 23.7348),
    _end = (37.9745, 23.7360);
const Pt _stopA = (37.9810, 23.7310), _stopB = (37.9900, 23.7400);
final PlanEnd _from = (label: 'Σπίτι', pts: const [_home]);
final PlanEnd _to = (label: 'Πλατεία', pts: const [_end]);

// Κηφισιά → Σύνταγμα by metro: walk to the station, down to the platform, M1, the way out, walk to the end.
const _metroTrip = [
  RouteStep(
    kind: StepKind.walk,
    from: '',
    to: 'Κηφισιά',
    toAt: _kifisia,
    min: 5,
  ),
  RouteStep(
    kind: StepKind.walk,
    from: 'Κηφισιά',
    to: 'Κηφισιά',
    fromAt: _kifisia,
    toAt: _kifisia,
    min: 1,
    entry: true,
  ),
  RouteStep(
    kind: StepKind.metro,
    line: 'M1',
    from: 'Κηφισιά',
    to: 'Σύνταγμα',
    fromAt: _kifisia,
    toAt: _syntagma,
    min: 20,
    wait: 2,
  ),
  RouteStep(
    kind: StepKind.walk,
    from: 'Σύνταγμα',
    to: 'Σύνταγμα',
    fromAt: _syntagma,
    toAt: _syntagma,
    min: 3,
    exit: true,
  ),
  RouteStep(
    kind: StepKind.walk,
    from: 'Σύνταγμα',
    to: '',
    fromAt: _syntagma,
    min: 2,
  ),
];

// One bus: walk to its stop, the 040, walk to the end.
const _busTrip = [
  RouteStep(kind: StepKind.walk, from: '', to: 'ΑΡΧΗ', toAt: _stopA, min: 4),
  RouteStep(
    kind: StepKind.bus,
    line: '040',
    from: 'ΑΡΧΗ',
    to: 'ΤΕΛΟΣ',
    toward: 'ΠΕΙΡΑΙΑΣ',
    fromAt: _stopA,
    toAt: _stopB,
    stops: 6,
    min: 12,
    wait: 3,
  ),
  RouteStep(kind: StepKind.walk, from: 'ΤΕΛΟΣ', to: '', fromAt: _stopB, min: 3),
];

Future<Widget> _deps(Widget child) async {
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(await SharedPreferences.getInstance());
  final api = Api(
    client: MockClient((_) async => http.Response('', 404)),
    cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
  );
  return Deps(
    store: store,
    live: LiveHub(api),
    api: api,
    child: MaterialApp(
      theme: buildTheme(Brightness.light),
      locale: greek,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: child,
    ),
  );
}

Future<void> _route(
  WidgetTester t,
  List<RouteStep> steps, {
  TripDraw? draw,
}) async {
  await t.pumpWidget(
    await _deps(
      RouteScreen(
        ix: _ix,
        steps: steps,
        from: _from,
        to: _to,
        live: false,
        draw: draw,
      ),
    ),
  );
  await t.pump();
}

Future<void> openTripAllSteps(WidgetTester t) async {
  await t.tap(find.byKey(const ValueKey('tripMoreBtn')));
  await t.pumpAndSettle();
  await t.tap(find.byKey(const ValueKey('tripAllStepsBtn')));
  await t.pumpAndSettle();
}

Future<void> advanceStep(WidgetTester t) async {
  await openTripAllSteps(t);
  await t.pumpAndSettle();
  final action = find.byKey(const ValueKey('tripAdvanceBtn'));
  await t.ensureVisible(action);
  await t.tap(action);
  await t.pumpAndSettle();
}

void main() {
  setUp(() => debugLocale = greek);
  tearDown(() {
    debugLocale = null;
    stopTripFocus();
    mapSel.value = null;
  });

  group('route screen', () {
    testWidgets(
      '«Ακολούθησε τη διαδρομή» on a metro-only trip starts trip focus with its draw',
      (t) async {
        const draw = TripDraw(
          {'type': 'FeatureCollection', 'features': <Object>[]},
          [_kifisia],
        );
        await _route(t, _metroTrip, draw: draw);
        final btn = find.byKey(const ValueKey('routeFollowTripBtn'));
        expect(btn, findsOneWidget);
        expect(find.text('Ακολούθησε τη διαδρομή'), findsOneWidget);
        mapSel.value = const PlaceSel('x', _end);
        await t.tap(btn);
        await t.pump();
        final trip = activeTrip.value;
        expect(trip, isNotNull);
        expect(trip!.steps, same(_metroTrip));
        expect(tripDraw.value, same(draw));
        expect(mapSel.value, isNull);
        expect(
          trip.activeBusLine,
          isNull,
        ); // the next ride is a train: no bus to show
      },
    );

    testWidgets('«Ακολούθησε τη διαδρομή» on a bus trip too, not live', (
      t,
    ) async {
      await _route(t, _busTrip);
      expect(find.byKey(const ValueKey('routeFollowTripBtn')), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('routeFollowTripBtn')));
      await t.pump();
      expect(activeTrip.value?.activeBusLine, '040');
    });

    testWidgets(
      'a street walk has its metres and Google Maps; the station\'s own steps do not',
      (t) async {
        await _route(t, _metroTrip);
        // Steps 0 (to the station) and 4 (to the end, the trip's own end as its place) are in the street.
        expect(find.byKey(const ValueKey('routeWalkMaps0')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('routeWalkMaps1')),
          findsNothing,
        ); // down to the platform
        expect(
          find.byKey(const ValueKey('routeWalkMaps3')),
          findsNothing,
        ); // the way out
        expect(find.text('Google Maps'), findsWidgets);
        expect(
          find.text('~${roundWalkM(distM(_home, _kifisia))} μ.'),
          findsOneWidget,
        );
        expect(
          find.byIcon(Icons.stairs_outlined),
          findsWidgets,
        ); // the entry and the exit pills
        expect(find.text('Στην αποβάθρα · σταθμός Κηφισιά'), findsOneWidget);
        await t.scrollUntilVisible(
          find.byKey(const ValueKey('routeWalkMaps4')),
          180,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.byKey(const ValueKey('routeWalkMaps4')), findsOneWidget);
        expect(find.byKey(const ValueKey('routeWalkMaps3')), findsNothing);
      },
    );
  });

  group('trip focus overlay', () {
    late int now;
    late List<Pt> focused;
    late int stops, fits;

    Future<ActiveTrip> pump(
      WidgetTester t,
      List<RouteStep> steps, {
      Future<Pt?> Function()? locate,
    }) async {
      now = 100000;
      focused = [];
      stops = 0;
      fits = 0;
      final trip = ActiveTrip(from: _from, to: _to, steps: steps, nowS: now);
      await t.pumpWidget(
        await _deps(
          Scaffold(
            body: Stack(
              children: [
                Positioned.fill(
                  child: TripFocusOverlay(
                    trip: trip,
                    onFocusPoint: focused.add,
                    onFitTrip: () => fits++,
                    onStop: () => stops++,
                    locate: locate ?? () async => null,
                    nowS: () => now,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await t.pump();
      return trip;
    }

    testWidgets('the current card confirms reaching the station and platform', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(360, 740);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      final trip = await pump(t, _metroTrip);
      await t.tap(find.text('Έφτασα'));
      await t.pumpAndSettle();
      expect((trip.run.leg, trip.run.phase), (1, TripPhase.walk));
      await t.tap(find.text('Είμαι στην αποβάθρα'));
      await t.pumpAndSettle();
      expect((trip.run.leg, trip.run.phase), (2, TripPhase.wait));
    });

    testWidgets(
      'skipping the ride starts the final walk countdown and arrival estimate together',
      (t) async {
        final trip = await pump(t, _busTrip);
        await advanceStep(t);
        await advanceStep(t);
        await advanceStep(t);
        expect(trip.run.leg, 2);
        expect(find.text('~3′'), findsOneWidget);
        final l = lookupAppLocalizations(greek);
        expect(find.text(l.routeArrive(planClock(now + 180))), findsOneWidget);
        now += 60;
        await t.pump(const Duration(seconds: 10));
        await t.pump();
        expect(find.text('~2′'), findsOneWidget);
        expect(find.text(l.routeArrive(planClock(now + 120))), findsOneWidget);
      },
    );

    testWidgets(
      'M2 boards directly from the wait before departure without GPS and can return to it',
      (t) async {
        final trip = await pump(t, [
          const RouteStep(
            kind: StepKind.walk,
            from: '',
            to: 'Άγιος Δημήτριος',
            toAt: _kifisia,
            min: 5,
          ),
          const RouteStep(
            kind: StepKind.walk,
            from: 'Άγιος Δημήτριος',
            to: 'Άγιος Δημήτριος',
            fromAt: _kifisia,
            toAt: _kifisia,
            min: 1,
            entry: true,
          ),
          const RouteStep(
            kind: StepKind.metro,
            line: 'M2',
            from: 'Άγιος Δημήτριος',
            to: 'Σύνταγμα',
            fromAt: _kifisia,
            toAt: _syntagma,
            min: 12,
            wait: 3,
          ),
          _metroTrip[3],
          _metroTrip[4],
        ]);
        final board = find.byKey(const ValueKey('tripBoardBtn'));
        expect(
          board,
          findsNothing,
          reason: 'there is another approach leg before the ride',
        );
        await advanceStep(t);
        await advanceStep(t);
        expect(trip.run.phase, TripPhase.wait);
        expect(trip.plan.legs[2].departAt, greaterThan(now));
        expect(find.text('Περιμένεις το M2'), findsOneWidget);
        await t.tap(board);
        await t.pumpAndSettle();
        expect((trip.run.leg, trip.run.phase), (2, TripPhase.ride));
        expect(find.text('Κατέβα: Σύνταγμα'), findsOneWidget);
        await t.tap(find.byKey(const ValueKey('tripUndoBoardBtn')));
        await t.pumpAndSettle();
        expect((trip.run.leg, trip.run.phase), (2, TripPhase.wait));
        expect(find.text('Περιμένεις το M2'), findsOneWidget);
      },
    );

    testWidgets(
      'boarding is absent on a transfer walk with another walk before the next ride',
      (t) async {
        final trip = await pump(t, [..._busTrip, ..._metroTrip]);
        await advanceStep(t); // Reach the first bus.
        await advanceStep(t); // Board.
        await advanceStep(t); // Alight; the next ride is beyond several walks.
        expect((trip.run.leg, trip.run.phase), (2, TripPhase.walk));
        expect(find.byKey(const ValueKey('tripBoardBtn')), findsNothing);
        expect(find.byKey(const ValueKey('tripUndoBoardBtn')), findsNothing);
      },
    );

    testWidgets(
      'an open manual boarding action cannot advance a newer ride phase',
      (t) async {
        final trip = await pump(t, _busTrip);
        await advanceStep(t);
        expect(trip.run.phase, TripPhase.wait);
        await openTripAllSteps(t);
        await t.pumpAndSettle();
        final button = find.byKey(const ValueKey('tripAdvanceBtn'));
        expect(
          find.descendant(of: button, matching: find.text('Επιβιβάστηκα')),
          findsOneWidget,
        );
        trip.run = tripAdvance(
          trip.plan,
          trip.run,
          now: now,
        ); // progress from the service while the sheet stays open
        expect(trip.run.phase, TripPhase.ride);
        await t.ensureVisible(button);
        await t.tap(button);
        await t.pumpAndSettle();
        expect(trip.run.phase, TripPhase.ride);
        expect(trip.run.leg, 1);
      },
    );

    testWidgets('return to current centres the latest rider fix', (t) async {
      await pump(t, _busTrip, locate: () async => _home);
      final before = focused.length;
      await t.tap(find.byKey(const ValueKey('tripNextStep')));
      await t.pump();
      expect(focused, hasLength(before));
      await t.tap(find.byKey(const ValueKey('tripPreviewBack')));
      await t.pump();
      expect(focused.last, _home);
    });

    testWidgets(
      'alighting checkbox mutes this trip and camera resumes on return',
      (t) async {
        final trip = await pump(t, _busTrip);
        expect(trip.alightMuted, isFalse);
        await t.tap(find.byKey(const ValueKey('tripMoreBtn')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('tripAlightAlerts')));
        await t.pump();
        expect(trip.alightMuted, isTrue);
        expect(trip.alertsChangedAt, greaterThan(0));
        Navigator.of(t.element(find.byKey(const ValueKey('tripAlightAlerts'))))
            .pop();
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('tripNextStep')));
        await t.pump();
        expect(trip.cameraFollowing.value, isFalse);
        await t.tap(find.byKey(const ValueKey('tripPreviewBack')));
        await t.pump();
        expect(trip.cameraFollowing.value, isTrue);
        expect(trip.alightMuted, isTrue);
        await t.tap(find.byKey(const ValueKey('tripMoreBtn')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('tripAlightAlerts')));
        await t.pump();
        expect(trip.alightMuted, isFalse);
      },
    );

    testWidgets('preview is separate from the current step confirmation', (
      t,
    ) async {
      final trip = await pump(t, _busTrip);
      final before = focused.length;
      final progress = find.byKey(const ValueKey('tripProgressBtn'));
      final next = find.byKey(const ValueKey('tripNextStep'));
      expect(progress.hitTestable(), findsOneWidget);
      await t.tap(next);
      await t.pump();
      expect((trip.run.leg, trip.run.phase), (0, TripPhase.walk));
      expect(focused, hasLength(before));
      expect(find.text('Βήμα 2 από 3'), findsOneWidget);
      expect(progress, findsNothing);
      expect(find.byKey(const ValueKey('tripBoardBtn')), findsNothing);
      await t.tap(find.byKey(const ValueKey('tripPreviewBack')));
      await t.pump();
      await t.tap(progress);
      await t.pumpAndSettle();
      expect((trip.run.leg, trip.run.phase), (1, TripPhase.wait));
    });

    testWidgets(
      'the current step moves on to the wait and the ride, Google Maps only on a walk',
      (t) async {
        final trip = await pump(t, _busTrip);
        expect(find.byKey(const ValueKey('tripFocusCard')), findsOneWidget);
        expect(find.text('Βήμα 1 από 3'), findsOneWidget);
        expect(find.text('Περπάτα ως τη στάση Αρχη'), findsOneWidget);
        expect(find.text('~4′'), findsOneWidget);
        expect(find.byKey(const ValueKey('tripWalkMapsBtn')), findsOneWidget);
        expect(find.text('Οδηγίες στο Google Maps'), findsOneWidget);
        expect(find.text('Μετά: Ανέβα στο 040 προς Πειραιας'), findsOneWidget);

        await advanceStep(t);
        await t.pump();
        expect(find.text('Βήμα 2 από 3'), findsOneWidget);
        expect(find.text('Περιμένεις το 040'), findsOneWidget);
        expect(find.byKey(const ValueKey('tripWalkMapsBtn')), findsNothing);
        expect(trip.currentLegIndex.value, 1);
        expect(trip.run.phase, TripPhase.wait);

        await advanceStep(t);
        await t.pump();
        expect(find.text('Κατέβα: Τελος'), findsOneWidget);
        expect(find.text('Βήμα 2 από 3'), findsOneWidget);

        await advanceStep(t);
        await t.pump();
        expect(find.text('Περπάτα ως τον προορισμό'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('tripWalkMapsBtn')),
          findsOneWidget,
        ); // to the trip's own end

        await advanceStep(t);
        await t.pump();
        expect(find.text('Έφτασες!'), findsOneWidget);
        expect(find.byKey(const ValueKey('tripProgressBtn')), findsNothing);
        expect(trip.activeBusLine, isNull);
      },
    );

    testWidgets(
      '«Όλα τα βήματα» lists the steps without panning when one is selected',
      (t) async {
        await pump(t, _metroTrip);
        final before = focused.length;
        await openTripAllSteps(t);
        await t.pumpAndSettle();
        for (var k = 0; k < _metroTrip.length; k++) {
          expect(find.byKey(ValueKey('tripStep$k')), findsOneWidget);
        }
        expect(find.byKey(const ValueKey('tripStepMaps0')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('tripStepMaps1')),
          findsNothing,
        ); // stairs: no Google Maps
        await t.tap(find.byKey(const ValueKey('tripStep2')));
        await t.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('tripStep2')),
          findsNothing,
        ); // the sheet closed
        expect(focused, hasLength(before));
      },
    );

    testWidgets('«Σταμάτα» and the frame button call back', (t) async {
      await pump(t, _metroTrip);
      expect(find.byIcon(Icons.zoom_out_map), findsNothing);
      await openTripAllSteps(t);
      await t.pumpAndSettle();
      await t.tap(find.text('Όλη η διαδρομή στον χάρτη'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('tripStopBtn')));
      expect((stops, fits), (1, 1));
    });

    testWidgets(
      'The preview buttons look at the other steps while the trip runs on; the pill goes back to the step now',
      (t) async {
        final trip = await pump(t, _metroTrip);
        final before = focused.length;
        expect(find.text('Βήμα 1 από 5'), findsOneWidget);
        expect(find.text('Περπάτα ως τον σταθμό Κηφισιά'), findsOneWidget);
        expect(find.byKey(const ValueKey('tripPreviewBack')), findsNothing);
        expect(
          t
              .widget<IconButton>(find.byKey(const ValueKey('tripPrevStep')))
              .onPressed,
          isNull,
        ); // the first step

        await t.tap(find.byKey(const ValueKey('tripNextStep')));
        await t.pump();
        expect(find.text('Βήμα 2 από 5'), findsOneWidget);
        expect(find.text('Στην αποβάθρα · σταθμός Κηφισιά'), findsOneWidget);
        expect(find.byKey(const ValueKey('tripPreviewBack')), findsOneWidget);
        expect(
          find.text('Προεπισκόπηση · Επιστροφή στο τρέχον'),
          findsOneWidget,
        );
        expect(focused, hasLength(before));
        expect(
          (trip.run.leg, trip.currentLegIndex.value),
          (0, 0),
        ); // the trip itself did not move

        await t.tap(find.byKey(const ValueKey('tripNextStep')));
        await t.pump();
        expect(find.text('Βήμα 3 από 5'), findsOneWidget);
        expect(find.text('Μετρό M1: Κηφισιά → Σύνταγμα'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('tripCountdown')),
          findsNothing,
        ); // a preview: no countdown
        await t.tap(find.byKey(const ValueKey('tripNextStep')));
        await t.tap(find.byKey(const ValueKey('tripNextStep')));
        await t.pump();
        expect(find.text('Βήμα 5 από 5'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('tripWalkMapsBtn')),
          findsOneWidget,
        ); // a street walk: Google Maps to its end
        expect(
          t
              .widget<IconButton>(find.byKey(const ValueKey('tripNextStep')))
              .onPressed,
          isNull,
        ); // the last step
        expect(focused, hasLength(before));

        await t.tap(find.byKey(const ValueKey('tripPrevStep')));
        await t.pump();
        expect(find.text('Βήμα 4 από 5'), findsOneWidget);
        expect(focused, hasLength(before));

        await t.tap(find.byKey(const ValueKey('tripPreviewBack')));
        await t.pump();
        expect(find.text('Βήμα 1 από 5'), findsOneWidget);
        expect(find.byKey(const ValueKey('tripPreviewBack')), findsNothing);
        expect(find.byKey(const ValueKey('tripCountdown')), findsOneWidget);
        expect(focused.last, _kifisia);

        // Confirming the current step from All steps also leaves preview.
        await t.tap(find.byKey(const ValueKey('tripNextStep')));
        await t.pump();
        await t.tap(find.byKey(const ValueKey('tripNextStep')));
        await t.pump();
        await advanceStep(t);
        await t.pump();
        expect((trip.run.leg, trip.currentLegIndex.value), (1, 1));
        expect(find.text('Βήμα 2 από 5'), findsOneWidget);
        expect(find.byKey(const ValueKey('tripPreviewBack')), findsNothing);
      },
    );

    testWidgets(
      'a swipe across the card browses; a step in «Όλα τα βήματα» shows on the card',
      (t) async {
        await pump(t, _metroTrip);
        await t.fling(
          find.byKey(const ValueKey('tripFocusCard')),
          const Offset(-300, 0),
          1200,
        );
        await t.pump();
        expect(find.text('Βήμα 2 από 5'), findsOneWidget);
        await t.fling(
          find.byKey(const ValueKey('tripFocusCard')),
          const Offset(300, 0),
          1200,
        );
        await t.pump();
        expect(find.text('Βήμα 1 από 5'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('tripPreviewBack')),
          findsNothing,
        ); // back on the step now

        // Looking at the next step when the trip reaches it: that is the step now, no preview any more.
        await t.tap(find.byKey(const ValueKey('tripNextStep')));
        await t.pump();
        expect(find.byKey(const ValueKey('tripPreviewBack')), findsOneWidget);
        now += 5 * 60; // the walk's 5′ are over
        await t.pump(const Duration(seconds: 10));
        await t.pump();
        expect(find.text('Βήμα 2 από 5'), findsOneWidget);
        expect(find.byKey(const ValueKey('tripPreviewBack')), findsNothing);

        await openTripAllSteps(t);
        await t.pumpAndSettle();
        final before = focused.length;
        await t.tap(find.byKey(const ValueKey('tripStep3')));
        await t.pumpAndSettle();
        expect(find.text('Βήμα 4 από 5'), findsOneWidget);
        expect(find.text('Έξοδος από τον σταθμό Σύνταγμα'), findsOneWidget);
        expect(find.byKey(const ValueKey('tripPreviewBack')), findsOneWidget);
        expect(focused, hasLength(before));
      },
    );

    testWidgets('without a fix the timetable moves the trip on, tick by tick', (
      t,
    ) async {
      await pump(t, _busTrip);
      expect(find.text('Βήμα 1 από 3'), findsOneWidget);
      now += 4 * 60; // the walk's 4′ are over
      await t.pump(const Duration(seconds: 10));
      await t.pump();
      expect(find.text('Περιμένεις το 040'), findsOneWidget);
    });

    testWidgets(
      'with a fix at the stop the walk ends there, before its minutes',
      (t) async {
        await pump(t, _busTrip, locate: () async => _stopA);
        expect(find.text('Περιμένεις το 040'), findsOneWidget);
      },
    );
  });

  test('the step itinerary: one leg per step; a planned departure is kept', () {
    final it = stepItinerary(
      [
        _busTrip[0],
        const RouteStep(
          kind: StepKind.bus,
          line: '040',
          from: 'ΑΡΧΗ',
          to: 'ΤΕΛΟΣ',
          fromAt: _stopA,
          toAt: _stopB,
          min: 12,
          departAt: 2000,
        ),
        _busTrip[2],
      ],
      from: _from,
      to: _to,
      startS: 1000,
    );
    expect(it.legs.map((l) => l.kind), ['walk', 'ride', 'walk']);
    expect(
      (it.legs[0].departAt, it.legs[0].arriveAt, it.legs[0].fromAt),
      (1000, 1240, _home),
    );
    expect(
      (it.legs[1].departAt, it.legs[1].arriveAt, it.legs[1].mode),
      (2000, 2720, 'bus'),
    );
    expect((it.legs[2].toAt, it.arriveAt), (_end, 2900));
  });

  test(
    'startTripFocus and stopTripFocus set and clear the trip and its draw',
    () {
      const draw = TripDraw({
        'type': 'FeatureCollection',
        'features': <Object>[],
      }, []);
      final trip = ActiveTrip(
        from: _from,
        to: _to,
        steps: _busTrip,
        draw: draw,
      );
      startTripFocus(trip);
      expect((activeTrip.value, tripDraw.value), (trip, draw));
      mapSel.value = const PlaceSel('x', _end);
      mapSel.value =
          null; // closing the map's sheet keeps a followed trip on the map
      expect(tripDraw.value, draw);
      stopTripFocus();
      expect((activeTrip.value, tripDraw.value), (null, null));
    },
  );
}
