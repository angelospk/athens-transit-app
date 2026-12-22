import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:athens_transit/background/watch_sync.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/trip_focus.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    resetWatchSyncForTest();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(watchChannel, null);
  });

  test(
    'active trip payload keeps geometry, legs and offline estimate state',
    () {
      final raw = watchTripPayload(
        city: 'thessaloniki',
        legs: [
          {
            'mode': 'ride',
            'line': '12',
            'from': 'A',
            'to': 'B',
            'departAt': 100,
            'arriveAt': 200,
          },
        ],
        polyline: [(40.64, 22.94), (40.65, 22.95)],
        stops: [
          {'id': 'A', 'at': 100},
        ],
        progress: .4,
        estimated: true,
        offline: true,
      );
      final j = jsonDecode(raw) as Map<String, dynamic>;
      expect(j['v'], 1);
      expect(j['type'], 'activeTrip');
      expect(j['active'], true);
      expect(j['city'], 'thessaloniki');
      expect(j['offline'], true);
      expect(j['estimated'], true);
      expect((j['polyline'] as List).length, 2);
      expect((j['legs'] as List).single['arriveAt'], 200);
    },
  );

  test(
    'watchTripPayload strips non-finite points and caps polyline and UTF-8 bytes',
    () {
      final raw = watchTripPayload(
        city: 'athens',
        legs: [
          {
            'mode': 'ride',
            'line': '040',
            'from': 'ΣΥΝΤΑΓΜΑ',
            'to': 'ΠΕΙΡΑΙΑΣ',
            'departAt': 1000,
            'arriveAt': 2000,
          },
        ],
        polyline: [
          (double.nan, 23.7),
          (37.9, double.infinity),
          for (var i = 0; i < 600; i++)
            (37.90001 + i * 0.000123456, 23.70001 + i * 0.000123456),
        ],
        stops: [
          for (var i = 0; i < 40; i++)
            {'id': 'S$i', 'name': 'Στάση Πλατείας Συντάγματος $i', 'at': 1000 + i},
        ],
        estimated: true,
      );
      final bytes = utf8.encode(raw).length;
      expect(bytes, lessThanOrEqualTo(watchTripSafeBytes));
      expect(bytes, lessThanOrEqualTo(watchMaxPayloadBytes));
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final poly = j['polyline'] as List;
      expect(poly.length, lessThanOrEqualTo(watchTripMaxPoints));
      for (final pt in poly) {
        final pair = pt as List;
        expect(pair.length, 2);
        expect((pair[0] as num).isFinite, isTrue);
        expect((pair[1] as num).isFinite, isTrue);
      }
      if (poly.length >= 2) {
        expect((poly.first as List)[0], closeTo(37.90001, 1e-6));
        expect((poly.last as List)[0], closeTo(37.90001 + 599 * 0.000123456, 1e-6));
      }
    },
  );

  test(
    'clearWatchTrip sends explicit cleared payload after an active trip',
    () async {
      final calls = <Map<String, dynamic>>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(watchChannel, (call) async {
            if (call.method == 'syncTrip') {
              calls.add(jsonDecode(call.arguments as String) as Map<String, dynamic>);
            }
            return null;
          });

      await syncWatchTrip(
        city: 'athens',
        legs: [
          {'mode': 'ride', 'line': '040', 'from': 'A', 'to': 'B'},
        ],
      );
      await clearWatchTrip(city: 'athens');
      await clearWatchTrip(city: 'athens'); // deduplicated

      expect(calls, hasLength(2));
      expect(calls.first['active'], true);
      expect(calls.last['v'], 1);
      expect(calls.last['type'], 'activeTrip');
      expect(calls.last['active'], false);
      expect(calls.last['legs'], isEmpty);
      expect(calls.last['polyline'], isEmpty);
    },
  );

  test(
    'startTripFocus and stopTripFocus wire syncWatchTrip and clearWatchTrip',
    () async {
      final calls = <Map<String, dynamic>>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(watchChannel, (call) async {
            if (call.method == 'syncTrip') {
              calls.add(jsonDecode(call.arguments as String) as Map<String, dynamic>);
            }
            return null;
          });

      final trip = ActiveTrip(
        city: 'athens',
        from: (label: 'Σύνταγμα', pts: [(37.9755, 23.7348)]),
        to: (label: 'Πειραιάς', pts: [(37.9420, 23.6465)]),
        steps: [
          const RouteStep(
            kind: StepKind.bus,
            line: '040',
            from: 'ΣΥΝΤΑΓΜΑ',
            to: 'ΠΕΙΡΑΙΑΣ',
            fromAt: (37.9755, 23.7348),
            toAt: (37.9420, 23.6465),
            min: 25,
          ),
        ],
        nowS: 1_000_000,
      );

      startTripFocus(trip, city: 'athens');
      await Future<void>.delayed(Duration.zero);
      stopTripFocus();
      await Future<void>.delayed(Duration.zero);

      expect(calls, hasLength(2));
      expect(calls.first['type'], 'activeTrip');
      expect(calls.first['active'], true);
      expect(calls.first['city'], 'athens');
      expect((calls.first['legs'] as List).single['line'], '040');
      expect(calls.last['active'], false);
      expect(calls.last['legs'], isEmpty);
    },
  );
}
