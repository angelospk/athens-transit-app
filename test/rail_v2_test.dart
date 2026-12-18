import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/train_marker.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('trains(suburban: true) asks /v2/vehicles/suburban and parses its markers', () async {
    final asked = <String>[];
    final client = MockClient((r) async {
      asked.add(r.url.toString());
      return http.Response.bytes(
        utf8.encode(jsonEncode({
          'updated_at': 100,
          'next_update_at': 105,
          'vehicles': [
            {
              'id': 'proastiakos:1222',
              'line': 'proastiakos:PIRAIR',
              'run': 'proastiakos:run:1222:2026-10-29',
              'mode': 'suburban',
              'headsign': 'Αεροδρόμιο',
              'label': '1222',
              'position': {'kind': 'gps', 'lat': 38, 'lon': 23.1, 'bearing': 270, 'at': 100},
              'delay_s': 0,
              'next_stop': 'proastiakos:6928c3c150ab5bc72b39cee5',
              'at_terminus': false,
              'direction': 0,
              'motion': null,
              'source': 'proastiakos',
            },
          ],
          'sources': [],
        })),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    final api = Api(client: client, cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
    final rows = await api.trains(suburban: true);
    expect(asked, hasLength(1));
    expect(Uri.parse(asked.single).path, endsWith('/v2/vehicles/suburban'));
    expect(rows.single.id, 'gps|1222');
    expect(rows.single.mode, TrainMode.suburban);
    expect(rows.single.label, '1222');
  });
}
