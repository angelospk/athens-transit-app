import 'dart:io';
import 'dart:math';

import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/route_screen.dart';
import 'package:athens_transit/ui/trip_focus.dart';
import 'package:athens_transit/ui/vehicle_screen.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import 'backends.dart';
import 'harness.dart';

const _a = (37.981, 23.728), _b = (37.968, 23.733);
const _from = (label: 'Ομόνοια', pts: [_a]);
const _to = (label: 'Περίπατος', pts: [(37.967, 23.731)]);
const _steps = [
  RouteStep(
    kind: StepKind.metro,
    line: 'M2',
    from: 'ΟΜΟΝΟΙΑ',
    to: 'ΑΚΡΟΠΟΛΗ',
    fromAt: _a,
    toAt: _b,
    min: 4,
  ),
  RouteStep(
    kind: StepKind.walk,
    exit: true,
    from: 'ΑΚΡΟΠΟΛΗ',
    to: 'ΑΚΡΟΠΟΛΗ',
    fromAt: _b,
    toAt: _b,
    min: 2,
  ),
  RouteStep(kind: StepKind.walk, from: 'ΑΚΡΟΠΟΛΗ', to: '', fromAt: _b, min: 2),
];

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'trip inspection keeps the city visible and leaves the camera still while browsing',
    (t) async {
      const ix = TripIndex(v: 'e2e', s: [], l: {});
      final net = athens()
        ..on(
          r'/v2/vehicles/suburban$',
          (_) => json({
            'vehicles': [
              {
                'id': 'proastiakos:1222',
                'line': 'proastiakos:PIRAIR',
                'mode': 'suburban',
                'label': '1222',
                'headsign': 'Αεροδρόμιο',
                'position': {
                  'kind': 'gps',
                  'lat': 37.974,
                  'lon': 23.732,
                  'at': nowS(),
                },
              },
            ],
          }),
        );
      await startApp(t, net, () async {
        final map = t.state<MapScreenState>(find.byType(MapScreen));
        final store = Deps.of(t.element(find.byType(MapScreen))).store;
        store.setRail(tracks: true);
        await waitUntil(t, () => map.visibleTracks, 'visible rail tracks');
        final m = map.controller!;

        final it = stepItinerary(_steps, from: _from, to: _to, startS: nowS());
        final draw = planDraw(it, PlanResponse(itineraries: [it]));
        void open({TripDraw? draw}) => openRoute(
          navKey.currentContext!,
          ix: ix,
          steps: _steps,
          from: _from,
          to: _to,
          live: false,
          draw: draw,
        );
        final route = find.byType(RouteScreen);
        final wholeMap = find.text('Δες τη διαδρομή στον χάρτη').hitTestable();
        final exit = find.byKey(const ValueKey('routeStepTap1'));
        open(draw: draw);
        await waitFor(t, route);
        await t.ensureVisible(exit);
        await t.tap(exit);
        await idle(t, const Duration(milliseconds: 600));
        expect(mapSel.value, isNull);
        expect(route, findsOneWidget);
        expect(find.byKey(const ValueKey('routeInlineBoard')), findsNothing);
        expect(find.byKey(const ValueKey('routeStepMap1')), findsNothing);

        await waitFor(t, wholeMap);
        await t.tap(wholeMap);
        await waitGone(t, route);
        await idle(t, const Duration(seconds: 2));
        expect(map.visibleTracks, isFalse);
        expect(map.visibleRail, (true, true, true));
        expect(store.showTracks, isTrue);
        final mapWidget = find.byType(MapLibreMap);
        final bounds =
            Offset.zero &
            (t.getSize(mapWidget) *
                (Platform.isAndroid ? t.view.devicePixelRatio : 1));
        final legs = await m.queryRenderedFeaturesInRect(bounds, [
          'trip-plan-hit',
        ], null);
        expect(legs, isNotEmpty);
        final hit = legs.first['id'] as String;
        void tapFeature(String id, String layer) {
          for (final tap in m.onFeatureTapped) {
            tap(
              const Point(100, 100),
              const LatLng(37.974, 23.732),
              id,
              layer,
              null,
            );
          }
        }

        final camera = m.cameraPosition!;
        tapFeature(hit, 'trip-plan-hit');
        await idle(t, const Duration(milliseconds: 600));
        expect(tripPreviewLeg.value, int.parse(hit.split('|').last));
        expect(m.cameraPosition!.target, camera.target);
        expect(m.cameraPosition!.zoom, camera.zoom);

        mapBack();
        await waitFor(t, route);
        await t.tap(
          find.byKey(const ValueKey('routeFollowTripBtn')).hitTestable(),
        );
        await waitFor(t, find.byKey(const ValueKey('tripFocusCard')));
        await idle(t, const Duration(seconds: 3));
        expect(map.shownBus('040', '44548'), isNotNull);
        final trains = await m.queryRenderedFeaturesInRect(bounds, [
          'train-icon',
        ], null);
        expect(trains.map((feature) => feature['id']), contains('gps|1222'));
        tapFeature('gps|1222', 'train-disc');
        final trainCard = find.byKey(const ValueKey('trainMarkerCard'));
        await waitFor(t, trainCard.hitTestable());
        expect(
          find.descendant(
            of: trainCard,
            matching: find.textContaining('Αεροδρόμιο'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: trainCard, matching: find.textContaining('GPS')),
          findsOneWidget,
        );
        navKey.currentState!.pop();
        await waitGone(t, trainCard);
        tapFeature('v|040|44548', 'veh-bus');
        await waitFor(t, find.byType(VehiclePanel).hitTestable());
        expect(activeTrip.value, isNotNull);
        mapSel.value = null;
        await waitFor(
          t,
          find.byKey(const ValueKey('tripStopBtn')).hitTestable(),
        );
        await t.tap(find.byKey(const ValueKey('tripStopBtn')).hitTestable());
        await waitUntil(
          t,
          () =>
              activeTrip.value == null &&
              tripDraw.value == null &&
              map.visibleTracks,
          'route cleared and rail tracks restored',
        );
        expect(tripPreviewLeg.value, isNull);

        open();
        await waitFor(t, wholeMap);
        await t.tap(wholeMap);
        await waitGone(t, route);
        expect(tripDraw.value, isNotNull);
        t.widget<MapLibreMap>(mapWidget).onMapClick!(
          const Point(100, 100),
          const LatLng(37.974, 23.732),
        );
        await waitUntil(
          t,
          () => tripDraw.value == null && map.visibleTracks,
          'preview closed by an empty map tap',
        );
        expect(mapSel.value, isNull);
      });
    },
  );
}
