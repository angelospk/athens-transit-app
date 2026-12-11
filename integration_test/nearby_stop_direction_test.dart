// Nearby stops say where each stop is and where its buses go: on the home sheet («Κοντά σου», from the
// user's position) and on a searched place («Στάσεις κοντά»), an arrow turned to the stop, the distance with
// its compass point («50 μ. ΒΑ») and «→ προς Σύνταγμα, Γλυφάδα».
import 'package:athens_transit/ui/map_screen.dart' show TowardsLine, WayArrow;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

// The user at Πλατεία Κολωνακίου, location allowed: the emulator's own GPS is not in Athens.
const _lat = 37.9773, _lon = 23.7414;

class _HereGeo extends GeolocatorPlatform {
  Position get _pos => Position(
        latitude: _lat,
        longitude: _lon,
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
  Future<LocationPermission> checkPermission() async => LocationPermission.whileInUse;
  @override
  Future<LocationPermission> requestPermission() async => LocationPermission.whileInUse;
  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Future<Position?> getLastKnownPosition({bool forceLocationManager = false}) async => _pos;
  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) async => _pos;
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) => Stream.value(_pos);
  @override
  Stream<ServiceStatus> getServiceStatusStream() => Stream.value(ServiceStatus.enabled);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('nearby stops show the way to the stop and where its buses go', (t) async {
    GeolocatorPlatform.instance = _HereGeo();
    final net = athens()
      ..on(r'trips\.json$', (_) => json({
            'v': 'e2e',
            's': [
              ['ΚΟΛΩΝΑΚΙ', 37.9776, 23.7418, '060101'], // ~45 m north-east of the user
              ['ΠΛ. ΚΟΛΩΝΑΚΙΟΥ', 37.9769, 23.7409, '060102'], // ~60 m south-west
              ['ΣΥΝΤΑΓΜΑ', 37.9755, 23.7300, '060103'],
              ['ΓΛΥΦΑΔΑ', 37.8650, 23.7530, '025104'],
            ],
            'l': {
              '060': {'1': [0, 1, 2]},
              '025': {'1': [1, 0, 3]},
            },
          }))
      ..on(r'metro\.json$', (_) => json({'stations': []}))
      ..on(r'photon\.komoot\.io/api', (_) => json({
            'type': 'FeatureCollection',
            'features': [
              {
                'type': 'Feature',
                'geometry': {'type': 'Point', 'coordinates': [_lon, _lat]},
                'properties': {'name': 'Πλατεία Κολωνακίου', 'city': 'Αθήνα'},
              },
            ],
          }));

    await startApp(t, net, () async {
      // «Κοντά σου»: the stop card's meta row has the arrow and the compass point, the line under it the direction.
      await waitFor(t, find.text('Κοντά σου'));
      await waitFor(t, find.byType(WayArrow));
      await beat(t);
      expect(find.textContaining(RegExp(r'στάση λεωφορείων · .*μ\. ΒΑ')), findsWidgets);
      expect(find.textContaining(RegExp(r'μ\. ΝΔ')), findsWidgets);
      expect(find.byType(TowardsLine), findsWidgets);
      expect(find.textContaining('προς Σύνταγμα'), findsWidgets);
      await idle(t, const Duration(seconds: 1));

      // A searched place: «Στάσεις κοντά» has the same, from the place.
      final search = find.byType(TextField).first;
      await t.tap(search);
      await t.enterText(search, 'Κολωνάκι');
      await t.pump();
      await waitFor(t, find.text('Πλατεία Κολωνακίου'));
      await t.tap(find.text('Πλατεία Κολωνακίου').first);
      await waitFor(t, find.text('Στάσεις κοντά'));
      final rows = find.byWidgetPredicate((w) => w is ListTile && '${w.key}'.contains('placeStop|'));
      await waitFor(t, find.descendant(of: rows, matching: find.byType(WayArrow)));
      expect(find.descendant(of: rows, matching: find.textContaining(RegExp(r'μ\. ΒΑ · 025, 060'))), findsOneWidget);
      expect(find.descendant(of: rows, matching: find.textContaining(RegExp(r'μ\. ΝΔ'))), findsOneWidget);
      expect(find.descendant(of: rows, matching: find.textContaining('προς Σύνταγμα')), findsNWidgets(2));
      await idle(t, const Duration(seconds: 1));
    });
  });
}
