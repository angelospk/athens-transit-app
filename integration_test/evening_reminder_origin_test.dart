// #105: a leave reminder belongs to the rider, not to the ends of the moment. Armed from one place, the
// evening card read at another keeps it: the details say where it is from («Υπενθύμιση από άλλη
// τοποθεσία · HH:MM»), the plans of the new place cannot drop it, and only its own cancel clears it.
import 'dart:convert';

import 'package:athens_transit/background/service.dart';
import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/plan_rows.dart' show planClock;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/evening_fixture.dart';
import 'backends.dart';
import 'harness.dart';

/// The trip the rider armed before moving on: no plan of the new place runs it.
const _armedTrip = 'gone-run|gone-run|oasa:3';
const _noteKey = 'home_leave_note_v1';
const _fromKey = 'home_leave_from_v1';
const _elsewhere = 'Υπενθύμιση από άλλη τοποθεσία';
const _cancelAlert = 'Ακύρωση ειδοποίησης';

/// The rider is now here: a cell of its own, ~1 km from home, far from where the reminder was armed.
const _moved = (37.9000, 23.7400);

String _cell(Pt p) => '${p.$1},${p.$2}';

/// The grid cell of both ends, as the card keeps it (data/store.dart `approxPoint`).
String _context(Pt from, Pt to) => '${_cell(approxPoint(from))}|${_cell(approxPoint(to))}';

/// The plan of the place the rider moved to: its runs are the fixture's, none of them the armed trip's, so
/// no row here can offer that reminder's cancel (the same key is `test/evening_origin_change_test.dart`).
Map<String, dynamic> _planAtNewPlace(int now) {
  final plan = eveningFixture(now);
  (plan['itineraries'] as List).removeAt(0); // one trip: the card's list fits a phone
  return plan;
}

class _MovedLocation extends GeolocatorPlatform {
  Position get _here => Position(
    latitude: _moved.$1,
    longitude: _moved.$2,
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
    'a reminder armed at another place survives the evening card here, and its own cancel clears it',
    (t) async {
      final original = GeolocatorPlatform.instance;
      GeolocatorPlatform.instance = _MovedLocation();
      addTearDown(() => GeolocatorPlatform.instance = original);
      // 18:00 UTC is 20:00 in Athens: the evening card's hour.
      final now = DateTime.utc(2026, 11, 12, 18).millisecondsSinceEpoch ~/ 1000;
      final at = now + 1200; // 20:20, still to come
      final armedAt = planClock(at);
      // What the rider's phone wrote when the reminder was armed at the old place.
      final oldContext = _context(eveningFrom, eveningTo);
      final net = athens()
        ..on(r'/v2/plan\?', (_) => json(_planAtNewPlace(now)))
        ..on(r'/v2/stops/', (_) => json(eveningBoard(now + 570)))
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
          final prefs = await SharedPreferences.getInstance();
          final near = find.byKey(const ValueKey('homeTab|Κοντά σου'));
          final card = find.byKey(const ValueKey('eveningHomeCard'));
          await waitFor(t, near);
          await t.tap(near);
          await waitFor(t, card, timeout: const Duration(seconds: 35));
          // The card planned from the new place: its own runs answered, the reminder untouched.
          expect(await AlertService.homeLeave(), (trip: _armedTrip, at: at));
          expect(await AlertService.homeLeaveFrom(), oldContext);

          await t.tap(card);
          final elsewhere = find.textContaining(_elsewhere);
          await waitFor(t, elsewhere);
          expect(find.text('$_elsewhere · $armedAt'), findsOneWidget);
          // This place's row offers to arm, never to cancel; the reminder keeps a row of its own.
          expect(find.text('Ειδοποίηση αναχώρησης για το τελευταίο'), findsOneWidget);
          expect(find.text(_cancelAlert), findsOneWidget);
          final reminderRow = find
              .ancestor(of: elsewhere, matching: find.byType(Row))
              .first;
          expect(
            find.descendant(of: reminderRow, matching: find.text(_cancelAlert)),
            findsOneWidget,
            reason: 'the cancel on screen is the reminder\'s, not a row of this place',
          );
          expect(prefs.getStringList(_noteKey), [_armedTrip, '$at']);
          expect(prefs.getString(_fromKey), oldContext);

          // Another poll of the new place, a minute later in the plan: no plan here runs the armed trip,
          // and still nothing drops it.
          await idle(t, const Duration(seconds: 22));
          expect(await AlertService.homeLeave(), (trip: _armedTrip, at: at));
          expect(prefs.getStringList(_noteKey), [_armedTrip, '$at']);
          expect(prefs.getString(_fromKey), oldContext);
          expect(find.text('$_elsewhere · $armedAt'), findsOneWidget);

          await t.tap(find.descendant(of: reminderRow, matching: find.text(_cancelAlert)));
          await waitGone(t, elsewhere);
          expect(prefs.getStringList(_noteKey), isNull);
          expect(prefs.getString(_fromKey), isNull);
          expect(await AlertService.homeLeave(), isNull);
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
          _noteKey: [_armedTrip, '$at'],
          _fromKey: oldContext,
        },
      );
    },
  );
}
