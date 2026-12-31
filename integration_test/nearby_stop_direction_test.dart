// Nearby stops say where each stop is and where its buses go: on the home sheet («Κοντά σου», from the
// user's position) and on a searched place («Στάσεις κοντά»), an arrow turned to the stop, the distance with
// its compass point («50 μ. ΒΑ») and «→ προς Σύνταγμα, Γλυφάδα». «Στάσεις κοντά» has every mode: bus stops,
// the metro, the tram and the suburban railway (assets/suburban.json), each with its icon; a station opens
// its board.
import 'package:athens_transit/ui/map_screen.dart'
    show NearPlaceTile, TowardsLine, WayArrow;
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/search.dart';
import 'package:athens_transit/ui/widgets.dart' show CloseSel;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

// The user at Πλατεία Κολωνακίου (matching assets/places_el.json), location allowed: the emulator's own GPS is not in Athens.
const _lat = 37.97745, _lon = 23.74125;
// A second searched place on Ιερά Οδός: Ρουφ (suburban, assets/suburban.json) ~300 m south-west, Κεραμεικός
// (metro) ~550 m north-east, no bus stop.
const _iLat = 37.9750, _iLon = 23.7070;
const _roufId = '6928c3c150ab5bc72b39d041';

Map<String, dynamic> _place(String name, double lat, double lon) => {
  'type': 'Feature',
  'geometry': {
    'type': 'Point',
    'coordinates': [lon, lat],
  },
  'properties': {'name': name, 'city': 'Αθήνα'},
};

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
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;
  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.whileInUse;
  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => _pos;
  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => _pos;
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      Stream.value(_pos);
  @override
  Stream<ServiceStatus> getServiceStatusStream() =>
      Stream.value(ServiceStatus.enabled);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('nearby stops show the way to the stop and where its buses go', (
    t,
  ) async {
    GeolocatorPlatform.instance = _HereGeo();
    final net = athens()
      ..on(
        r'trips\.json$',
        (_) => json({
          'v': 'e2e',
          's': [
            [
              'ΚΟΛΩΝΑΚΙ',
              37.9778,
              23.7418,
              '060101',
            ], // ~62 m north-east (51°) of Πλατεία Κολωνακίου
            [
              'ΠΛ. ΚΟΛΩΝΑΚΙΟΥ',
              37.9768,
              23.7406,
              '060102',
            ], // ~92 m south-west (218°)
            ['ΣΥΝΤΑΓΜΑ', 37.9755, 23.7300, '060103'],
            ['ΓΛΥΦΑΔΑ', 37.8650, 23.7530, '025104'],
          ],
          'l': {
            '060': {
              '1': [0, 1, 2],
            },
            '025': {
              '1': [1, 0, 3],
            },
          },
        }),
      )
      ..on(
        r'metro\.json$',
        (_) => json({
          'stations': [
            {
              'name': 'Ευαγγελισμός',
              'lat': 37.9765,
              'lon': 23.7470,
              'lines': ['M3'],
            }, // ~500 m east of the user
            {
              'name': 'Σύνταγμα',
              'lat': 37.9746,
              'lon': 23.7340,
              'lines': ['T6'],
            }, // ~710 m south-west, a tram stop
            {
              'name': 'Κεραμεικός',
              'lat': 37.9785,
              'lon': 23.7115,
              'lines': ['M3'],
            }, // ~2,7 km west
          ],
        }),
      )
      ..on(
        r'geocode\.haroldpoi\.dev/api',
        (r) => json({
          'type': 'FeatureCollection',
          'features': [
            (r.url.queryParameters['q'] ?? '').contains('Ιερά')
                ? _place('Ιερά Οδός 100', _iLat, _iLon)
                : _place('Πλατεία Κολωνακίου', _lat, _lon),
          ],
        }),
      );

    await startApp(t, net, () async {
      // «Κοντά σου»: the stop card's meta row has the arrow and the compass point, the line under it the direction.
      await waitFor(t, find.text('Κοντά σου'));
      await t.tap(
        find.byKey(const ValueKey('homeTab|Κοντά σου')),
      ); // the home bar opens the list
      await waitFor(t, find.byType(WayArrow));
      // The stop index and station list load independently.
      await waitFor(t, find.text('Ευαγγελισμός'));
      await beat(t);
      expect(
        find.textContaining(RegExp(r'στάση λεωφορείων · .*μ\. ΒΑ')),
        findsWidgets,
      );
      expect(
        find.textContaining(RegExp(r'σταθμός μετρό · .*μ\. Α')),
        findsWidgets,
      );
      expect(find.byType(TowardsLine), findsWidgets);
      expect(find.textContaining('προς Σύνταγμα'), findsWidgets);
      await idle(t, const Duration(seconds: 1));

      // A searched place: «Στάσεις κοντά» has the same, from the place.
      final search = find.descendant(
        of: find.byType(SearchField),
        matching: find.byType(TextField),
      );
      await t.tap(search);
      await t.enterText(search, 'Κολωνάκι');
      await t.pump();
      await waitFor(t, find.text('Πλατεία Κολωνακίου'));
      await t.tap(find.text('Πλατεία Κολωνακίου').first);
      await waitFor(t, find.text('Στάσεις κοντά'));
      // Wait for the place sheet to open before expanding it. The heading exists during the opening animation.
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('sheetGrip')));
      await t.pumpAndSettle();
      final rows = find.byType(NearPlaceTile);
      await waitFor(
        t,
        find.descendant(of: rows, matching: find.byIcon(Icons.tram_outlined)),
      );
      expect(
        find.descendant(of: rows, matching: find.byType(WayArrow)),
        findsNWidgets(4),
      );
      expect(
        find.descendant(
          of: rows,
          matching: find.byIcon(Icons.directions_bus_outlined),
        ),
        findsNWidgets(2),
      );
      expect(
        find.descendant(of: rows, matching: find.byIcon(Icons.subway_outlined)),
        findsOneWidget,
      );
      // A bus stop's lines are badges under the way now, not a comma list after it.
      expect(
        find.descendant(
          of: rows,
          matching: find.textContaining(RegExp(r'μ\. ΒΑ$')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: rows,
          matching: find.textContaining(RegExp(r'μ\. ΝΔ$')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: rows, matching: find.text('025')),
        findsNWidgets(2),
      );
      expect(
        find.descendant(of: rows, matching: find.text('060')),
        findsNWidgets(2),
      );
      // Bus, metro and tram here: the mode chips show.
      expect(find.byKey(const ValueKey('placeModes')), findsOneWidget);
      expect(
        find.descendant(
          of: rows,
          matching: find.textContaining('προς Σύνταγμα'),
        ),
        findsNWidgets(2),
      );
      // The metro and the tram, nearest after the bus stops: their kind, the way and their lines.
      expect(
        find.descendant(
          of: rows,
          matching: find.textContaining(RegExp(r'μ\. Α · σταθμός μετρό')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: rows,
          matching: find.textContaining(RegExp(r'μ\. ΝΔ · στάση τραμ')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: rows, matching: find.text('M3')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: rows, matching: find.text('T6')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: rows, matching: find.text('Κεραμεικός')),
        findsNothing,
      );
      await idle(t, const Duration(seconds: 1));

      // Another place, by the suburban railway: Ρουφ and Κεραμεικός, no bus stop. A tap on Ρουφ opens its live board.
      await t.fling(
        find.byType(NearPlaceTile).first,
        const Offset(0, 500),
        1000,
      );
      await t.pumpAndSettle();
      await waitFor(t, find.byType(CloseSel));
      await t.tap(find.byType(CloseSel).first);
      await beat(t);
      final again = find.descendant(
        of: find.byType(SearchField),
        matching: find.byType(TextField),
      );
      await t.tap(again);
      await t.enterText(again, 'Ιερά Οδός');
      await t.pump();
      await waitFor(t, find.text('Ιερά Οδός 100'));
      await t.tap(find.text('Ιερά Οδός 100').first);
      await waitFor(
        t,
        find.descendant(of: rows, matching: find.byIcon(Icons.train_outlined)),
      );
      expect(
        find.descendant(
          of: rows,
          matching: find.byIcon(Icons.directions_bus_outlined),
        ),
        findsNothing,
      );
      expect(
        find.descendant(of: rows, matching: find.byIcon(Icons.subway_outlined)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: rows,
          matching: find.textContaining(
            RegExp(r'μ\. ΝΔ · σταθμός προαστιακού'),
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: rows,
          matching: find.textContaining(RegExp(r'μ\. ΒΑ · σταθμός μετρό')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: rows,
          matching: find.textContaining('Πειραιάς – Αεροδρόμιο'),
        ),
        findsOneWidget,
      );
      await t.tap(find.descendant(of: rows, matching: find.text('Ρουφ')));
      await beat(t);
      final sel = mapSel.value;
      expect(sel, isA<StationSel>());
      expect((sel as StationSel).railId, _roufId);
      await idle(t, const Duration(seconds: 1));
    });
  });
}
