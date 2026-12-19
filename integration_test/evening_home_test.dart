import 'dart:convert';

import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/route_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:integration_test/integration_test.dart';

import '../test/evening_fixture.dart';
import 'backends.dart';
import 'harness.dart';

class _EveningLocation extends GeolocatorPlatform {
  Position get _here => Position(
    latitude: eveningFrom.$1,
    longitude: eveningFrom.$2,
    timestamp: DateTime.now(),
    accuracy: 5,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );

  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;
  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => _here;
  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => _here;
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      Stream.value(_here);
  @override
  Stream<ServiceStatus> getServiceStatusStream() =>
      Stream.value(ServiceStatus.enabled);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'evening home shows a transfer and a backup, then replans after the first bus drops',
    (t) async {
      final original = GeolocatorPlatform.instance;
      GeolocatorPlatform.instance = _EveningLocation();
      addTearDown(() => GeolocatorPlatform.instance = original);
      final now = DateTime.utc(2026, 11, 12, 18).millisecondsSinceEpoch ~/ 1000;
      var dropped = false;
      var lastRequests = 0;
      final net = athens()
        ..on(r'/v2/plan\?', (req) {
          if (req.url.queryParameters['last'] == 'true' &&
              ++lastRequests == 1) {
            return json({}, 503);
          }
          return json(eveningFixture(now));
        })
        ..on(
          r'/v2/stops/',
          (_) => json(eveningBoard(now + 570, missing: dropped)),
        )
        ..on(
          r'/v2/lines/.*/vehicles',
          (_) => json({
            'vehicles': [
              {
                'id': 'oasa:vehicle:42',
                'line': 'oasa:040',
                'lat': 37.975,
                'lon': 23.736,
                'position_at': nowS(),
              },
            ],
          }),
        );
      await startApp(
        t,
        net,
        () async {
          final near = find.byKey(const ValueKey('homeTab|Κοντά σου'));
          final card = find.byKey(const ValueKey('eveningHomeCard'));
          await waitFor(t, near);
          await t.tap(near);
          await waitFor(
            t,
            find.text('040 → 550'),
            timeout: const Duration(seconds: 35),
          );
          expect(lastRequests, greaterThanOrEqualTo(2));
          expect(find.text('7′'), findsOneWidget);
          await t.tap(card);
          final backup = find.textContaining('Αν το χάσεις, πάρε X14');
          await waitFor(t, backup);
          // The page is still sliding in when its texts show: its rows are tapped once it has settled.
          await t.pumpAndSettle();
          expect(find.text('Φύγε σε 7′'), findsOneWidget);
          expect(
            find.text('Ειδοποίηση αναχώρησης για το τελευταίο'),
            findsOneWidget,
          );
          await t.tap(find.text('040').hitTestable().first);
          await waitFor(t, find.byType(RouteScreen));
          // The summary's labelled button puts the trip on the map (it is a button, not a tooltip).
          await t.tap(find.text('Δες τη διαδρομή στον χάρτη'));
          await waitGone(t, find.byType(RouteScreen));
          expect(tripDraw.value?.firstVehicle?.id, 'oasa:vehicle:42');
          final deadline = DateTime.now().add(const Duration(seconds: 5));
          bool askedVehicle() => net.asked.any(
            (u) => Uri.decodeFull(u).contains('/v2/lines/oasa:040/vehicles'),
          );
          while (!askedVehicle() && DateTime.now().isBefore(deadline)) {
            await t.pump(const Duration(milliseconds: 200));
          }
          expect(askedVehicle(), isTrue);
          final features = tripDraw.value!.geo['features'] as List;
          expect(
            features.where((f) => f['properties']['kind'] == 'ride'),
            hasLength(2),
          );
          expect(
            features.where((f) => f['properties']['kind'] == 'walk'),
            isNotEmpty,
          );

          await t.binding.handlePopRoute();
          await waitFor(t, find.byType(RouteScreen));
          await t.binding.handlePopRoute();
          await waitFor(t, backup);
          dropped = true;
          await waitGone(t, backup, timeout: const Duration(seconds: 35));
          expect(find.text('X14'), findsWidgets);
          expect(
            net.asked
                .map(Uri.parse)
                .any(
                  (u) =>
                      u.path == '/v2/plan' &&
                      !u.queryParameters.containsKey('last') &&
                      u.queryParameters['after'] == '$now',
                ),
            isTrue,
          );
        },
        clockMs: () => now * 1000,
        initial: {
          stateKey: jsonEncode({
            'places': [
              SavedPlace(
                label: 'Σπίτι',
                lat: eveningTo.$1,
                lon: eveningTo.$2,
              ).toJson(),
            ],
          }),
        },
      );
    },
  );
}
