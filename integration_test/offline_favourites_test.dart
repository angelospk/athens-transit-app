// Refs #95 and #96: saved stops stay useful on airplane mode, even when too far to walk.
import 'package:athens_transit/core/athens_time.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/go_home_card.dart';
import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

const _lon = 23.7;
const _meLat = 37.922;
const _near = FavStop(
  name: 'ΚΟΝΤΙΝΗ ΣΤΑΣΗ',
  lat: 37.923,
  lon: _lon,
  lines: ['911'],
  stopId: '60600',
);
const _far = FavStop(
  name: 'ΑΓ. ΑΙΚΑΤΕΡΙΝΗ',
  lat: 38,
  lon: _lon,
  lines: ['054', '911'],
  stopId: '60305',
);
const _start = 37.985;
const _end = 38.01;

class _FavouriteLocation extends GeolocatorPlatform {
  Position get _position => Position(
    latitude: _meLat,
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
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;
  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => _position;
  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => _position;
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      Stream.value(_position);
  @override
  Stream<ServiceStatus> getServiceStatusStream() =>
      Stream.value(ServiceStatus.enabled);
}

Map<String, Object> _stop(String name, double lat) => {
  'name': name,
  'lat': lat,
  'lon': _lon,
};

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'a distant favourite stays openable offline and recovers its live arrivals',
    (t) async {
      final geo = GeolocatorPlatform.instance;
      GeolocatorPlatform.instance = _FavouriteLocation();
      addTearDown(() => GeolocatorPlatform.instance = geo);

      var scheduleAvailable = false;
      final net = athens()
        ..on(r'/v1/lines/054/schedule$', (_) {
          if (!scheduleAvailable) return json({}, 503);
          final now = athensWall(DateTime.now().toUtc());
          final minutes = now.hour * 60 + now.minute + 15;
          final time =
              '${minutes ~/ 60}:${(minutes % 60).toString().padLeft(2, '0')}';
          return json({
            'directions': [
              {
                'direction': 0,
                'headsign': 'ΑΦΕΤΗΡΙΑ - ΤΕΡΜΑ',
                'departures': [
                  {'t': time},
                ],
              },
            ],
          });
        })
        ..on(
          r'trips\.json$',
          (_) => json({
            'v': 'offline-favourites',
            's': [
              [_far.name, _far.lat, _lon, _far.stopId],
              [_far.name, 38.0003, _lon, '60306'],
              [_near.name, _near.lat, _lon, _near.stopId],
            ],
            'l': {
              '054': {
                'out': [0],
                'back': [1],
              },
              '911': {
                'out': [2, 0],
              },
            },
          }),
        )
        ..on(
          r'/static/v1/lines/054\.json$',
          (_) => json({
            'id': '054',
            'stops': {
              'start': _stop('ΑΦΕΤΗΡΙΑ', _start),
              '60305': _stop(_far.name, _far.lat),
              '60306': _stop(_far.name, 38.0003),
              'end': _stop('ΤΕΡΜΑ', _end),
            },
            'variants': {
              'out': {
                'headsign': 'ΑΦΕΤΗΡΙΑ - ΤΕΡΜΑ',
                'direction': 0,
                'stops': ['start', '60305', 'end'],
                'shape': [
                  [_start, _lon],
                  [_end, _lon],
                ],
              },
              'back': {
                'headsign': 'ΤΕΡΜΑ - ΑΦΕΤΗΡΙΑ',
                'direction': 1,
                'stops': ['end', '60306', 'start'],
                'shape': [
                  [_end, _lon],
                  [_start, _lon],
                ],
              },
            },
          }),
        )
        ..on(r'/v1/(?:lines/054|vehicles/tiles/\d+/\d+/\d+)$', (_) {
          final now = nowS();
          return json({
            'line': '054',
            'updated_at': now,
            'next_update_at': now + 5,
            'vehicles': [
              {
                'line': '054',
                'id': 'out-bus',
                'lat': _start,
                'lon': _lon,
                'position_at': now - 5,
                'variant': 'out',
                'next_stop_id': '60305',
                'along_m': 0,
              },
              {
                'line': '054',
                'id': 'back-bus',
                'lat': _end,
                'lon': _lon,
                'position_at': now - 5,
                'variant': 'back',
                'next_stop_id': '60306',
                'along_m': 0,
              },
            ],
          });
        })
        ..on(
          r'/v2/stops/.*60305$',
          (_) => json({
            'stop': {'code': '060305'},
          }),
        );

      await startApp(t, net, () async {
        await waitFor(t, find.byType(HomeBar));
        final d = Deps.of(t.element(find.byType(MapScreen)));
        d.store.addFav(_far);
        d.store.addFav(_near);

        await t.tap(find.byKey(const ValueKey('homeTab|Αγαπημένα')));
        final far = find.byKey(ValueKey('fav|${_far.key}'));
        final near = find.byKey(ValueKey('fav|${_near.key}'));
        final farArrival = find.descendant(
          of: far,
          matching: find.byType(ArrivalRow),
        );
        await waitFor(t, farArrival);
        expect(find.byType(SmartShell), findsNothing);
        expect(
          find.descendant(
            of: far,
            matching: find.byIcon(Icons.directions_walk),
          ),
          findsNothing,
        );
        // The nearby saved stop retains its ordinary walking action.
        final grip = find.byKey(const ValueKey('sheetGrip'));
        await waitFor(t, grip.hitTestable());
        await t.tap(grip.hitTestable());
        final nearWalk = find.descendant(
          of: near,
          matching: find.byIcon(Icons.directions_walk),
        );
        await waitFor(t, nearWalk);
        expect(nearWalk, findsOneWidget);

        net.offline = (_) => true;
        final cached = find.descendant(
          of: far,
          matching: find.text('εκτίμηση'),
        );
        await waitFor(t, cached, timeout: const Duration(seconds: 45));
        expect(t.widget<ArrivalRow>(farArrival).first.vehicleId, 'out-bus');
        expect(
          find.descendant(of: far, matching: find.text('Κωδ. 060305')),
          findsNothing,
        );
        final heading = find.descendant(
          of: far,
          matching: find.text(titleCase(_far.name)),
        );
        await t.tap(heading.hitTestable());

        final panel = find.byType(StopPanel);
        final panelArrivals = find.descendant(
          of: panel,
          matching: find.byType(ArrivalRow),
        );
        await waitFor(
          t,
          find.descendant(of: panel, matching: find.text('εκτίμηση')),
        );
        expect(t.widget<ArrivalRow>(panelArrivals).first.vehicleId, 'out-bus');
        await waitFor(
          t,
          find.descendant(of: panel, matching: find.text('Κωδ. 060305')),
        );
        final line = find.descendant(
          of: panel,
          matching: find.widgetWithText(LineButton, '911'),
        );
        await waitFor(t, line.hitTestable());
        await t.tap(line.hitTestable());
        expect((mapSel.value as LineSel).stop?.stopId, _far.stopId);
        mapSel.value = const StopSel(
          StopRef(
            name: 'ΑΓ. ΑΙΚΑΤΕΡΙΝΗ',
            lat: 38,
            lon: _lon,
            lines: ['054', '911'],
            stopId: '60305',
          ),
        );
        await waitFor(t, panelArrivals);
        final planned = find.descendant(
          of: panel,
          matching: find.textContaining(
            RegExp('από το πρόγραμμα', caseSensitive: false),
          ),
        );
        expect(planned, findsNothing);

        scheduleAvailable = true;
        net.offline = (_) => false;
        final live = find.descendant(
          of: panel,
          matching: find.byWidgetPredicate(
            (w) =>
                w is ArrivalRow &&
                !w.estimate &&
                w.first.vehicleId == 'out-bus',
          ),
        );
        await waitFor(t, live, timeout: const Duration(seconds: 65));
        await waitFor(t, planned, timeout: const Duration(seconds: 40));
        expect(
          find.descendant(of: panel, matching: find.text('εκτίμηση')),
          findsNothing,
        );
        expect(
          find.descendant(
            of: panel,
            matching: find.textContaining('Χωρίς λεωφορείο κοντά τώρα'),
          ),
          findsNothing,
        );
      });
    },
  );
}
