import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:athens_transit/core/eta.dart';
import 'package:athens_transit/core/live_quality.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/data/api.dart';

void main() {
  test('empty and malformed stop boards are safe and deterministic', () {
    final empty = parseServerStopBoard({'arrivals': [], 'updated_at': 1});
    expect(empty?.arrivals, isEmpty);
    final parsed = parseServerStopBoard({
      'arrivals': [
        null,
        {'line': '', 'at': 1},
        {'line': '040', 'at': 1_800_000_120, 'source': 'live', 'eta_s': 120},
      ],
    });
    expect(parsed?.arrivals, hasLength(1));
    expect(parsed!.arrivals.single.line, '040');
    expect(parsed.arrivals.single.source, 'live');
  });

  test('GTFS/RT drift skips unknown variants and keeps known arrivals', () {
    final static = LineStatic.fromJson(jsonDecode('''
      {"id":"040","stops":{"A":{"name":"A","lat":0,"lon":0},"B":{"name":"B","lat":0,"lon":0.01}},
       "variants":{"v":{"headsign":"B","direction":0,"shape":[[0,0],[0,0.01]],"stops":["A","B"]}}}
    '''));
    final live = LineLive.fromJson({
      'line': '040', 'updated_at': 1_800_000_000, 'next_update_at': 1_800_000_030,
      'vehicles': [
        {'id': 'ghost', 'lat': 0, 'lon': 0, 'variant': 'missing', 'next_stop_id': 'missing-stop', 'position_at': 1_800_000_000},
        {'id': 'known', 'lat': 0, 'lon': 0, 'variant': 'v', 'next_stop_id': 'B', 'position_at': 1_800_000_000, 'speed': 5},
      ],
    });
    final arrivals = arrivalsAt('B', {'040': static}, {'040': live}, 1_800_000_000);
    expect(arrivals.map((a) => a.vehicleId), ['known']);
  });

  test('stale positions and unknown quality levels have explicit degraded semantics', () {
    final vehicle = Vehicle.fromJson({
      'id': 'oasa:v1', 'lat': 0, 'lon': 0, 'position_at': 1_800_000_000,
      'variant': 'v', 'next_stop_id': 'B', 'delay_s': 420,
    });
    expect(vehicle.positionAt, 1_800_000_000);
    expect(QualityLevel.parse('future-backend-level'), QualityLevel.unknown);
    expect(VehicleQuality.tryParse({'level': 'worse', 'basis': 'schedule'}), isNotNull);
  });
}
