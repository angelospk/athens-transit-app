// #148 parity with web afe7ee3 / 6c61133: the line card's rider stop shows the stop board's arrival range,
// «~N′» and «στην αφετηρία», as the stop card does.
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

const _stopId = '590023';
const _lat = 37.90289, _lon = 23.74566;

final _line = {
  'id': '171',
  'variants': {
    '3897': {
      'headsign': 'ΒΑΡΚΙΖΑ',
      'direction': 0,
      'stops': [_stopId, '590024', '590025'],
    },
  },
  'stops': {
    _stopId: {'name': 'ΣΤ. ΑΡΓΥΡΟΥΠΟΛΗ', 'lat': _lat, 'lon': _lon},
    '590024': {'name': 'ΔΗΜΑΡΧΕΙΟ', 'lat': 37.90600, 'lon': 23.74800},
    '590025': {'name': 'ΒΑΡΚΙΖΑ', 'lat': 37.91000, 'lon': 23.75200},
  },
};

Map<String, Object?> _row({
  required String vehicle,
  required int etaS,
  int? lowS,
  int? highS,
  bool waiting = false,
}) {
  final now = nowS();
  return {
    'line': '171',
    'headsign': 'ΒΑΡΚΙΖΑ',
    'variant': '3897',
    'vehicle': vehicle,
    'eta_s': etaS,
    'at': now + etaS,
    'delay_s': 0,
    'position_at': now - 10,
    'source': 'live',
    'trip_id': 'T-$vehicle',
    'scheduled': now + etaS,
    'stops_away': 4,
    'distance_m': 1200,
    if (lowS != null) 'at_low': now + lowS,
    if (highS != null) 'at_high': now + highS,
    if (waiting) 'waiting': true,
  };
}

Map<String, Object?> _board() => {
  'stop': {
    'id': _stopId,
    'name': 'ΣΤ. ΑΡΓΥΡΟΥΠΟΛΗ',
    'lat': _lat,
    'lon': _lon,
    'code': '1234',
  },
  'lines': ['171'],
  'updated_at': nowS(),
  'warming': false,
  'refreshing': false,
  'arrivals': [
    _row(vehicle: 'V1', etaS: 300, lowS: 200, highS: 415, waiting: true),
    _row(vehicle: 'V2', etaS: 360, lowS: 200, highS: 420),
  ],
  'usual': <Object>[],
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

  testWidgets('the line card\'s rider stop shows range and the start label', (
    t,
  ) async {
    GeolocatorPlatform.instance = _HereGeo();
    final net = FakeNet()
      ..on(
        r'/static/v1/lines\.json$',
        (_) => json({
          'lines': [
            {
              'id': '171',
              'name': 'ΑΡΓΥΡΟΥΠΟΛΗ - ΒΑΡΚΙΖΑ',
              'color': '#153ce0',
              'text_color': '#ffffff',
              'kind': 'bus',
            },
          ],
        }),
      )
      ..on(r'/static/v1/lines/171\.json$', (_) => json(_line))
      ..on(
        r'/v1/lines/171$',
        (_) => json({
          'line': 'oasa:171',
          'updated_at': nowS(),
          'next_update_at': nowS() + 30,
          'vehicles': <Object>[],
        }),
      )
      ..on(
        r'/v1/lines/171/quality$',
        (_) => json({
          'line': 'oasa:171',
          'vehicles': <Object>[],
          'segments': <Object>[],
          'sources': <Object>[],
        }),
      )
      ..on('/v1/stops/$_stopId\$', (_) => json(_board()))
      ..on(
        r'trips\.json$',
        (_) => json({'v': 'e2e', 's': <Object>[], 'l': <Object>{}}),
      )
      ..on(r'metro\.json$', (_) => json({'stations': <Object>[]}));

    await startApp(t, net, () async {
      await openLine(t, '171');
      await waitFor(t, find.text('Αργυρούπολη - Βάρκιζα'));
      await t.tap(find.text('Αργυρούπολη - Βάρκιζα').first);
      await waitFor(t, find.text('→ Βάρκιζα'));
      await waitFor(t, find.text('3–7′'));
      expect(find.text('~5′'), findsOneWidget);
      expect(find.text('στην αφετηρία'), findsOneWidget);
      await beat(t);
      await idle(t, const Duration(seconds: 1));
    });
  });
}
