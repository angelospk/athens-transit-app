import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/clock.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'memory_cache.dart';

String _liveJson(int updatedAt, int nextUpdateAt) => jsonEncode({'line': '040', 'updated_at': updatedAt, 'next_update_at': nextUpdateAt, 'vehicles': []});

String _tileJson(int updatedAt, int nextUpdateAt) => jsonEncode({'updated_at': updatedAt, 'next_update_at': nextUpdateAt, 'vehicles': []});

void main() {
  group('ClockOffset', () {
    test('trusts the device clock when the snapshot bounds allow it', () {
      final c = ClockOffset()..observe(1030, 1000, 1000000, 0);
      expect(c.ms, 0);
    });

    test('takes the lower bound when the device clock is ahead or behind', () {
      final ahead = ClockOffset()..observe(1030, 1000, 1060000, 0);
      expect(ahead.ms, -60000);
      final behind = ClockOffset()..observe(1030, 1000, 940000, 0);
      expect(behind.ms, 60000);
    });

    test('keeps the offset across a wall clock jump measured by the monotonic clock', () {
      final c = ClockOffset()..observe(1030, 1000, 1000000, 0);
      expect(c.ms, 0);
      c.observe(1031, 1001, 1100000, 1000); // wall jumped forward 100 s, mono advanced 1 s
      expect(1100000 + c.ms, 1001000);
    });

    test('a stuck feed drops the stale upper bound after next_update_at and slack', () {
      final c = ClockOffset()..observe(1030, 1000, 1060000, 0);
      expect(c.ms, -60000, reason: 'device clock ahead: lower bound wins');
      c.observe(1030, 1000, 1093000, 33000); // same snapshot, now past next_update_at + 2 s
      expect(c.ms, 0, reason: 'the stale snapshot no longer rules out the device clock');
    });

    test('the HTTP Date header is a lower bound', () {
      final c = ClockOffset()..observe(1030, 1000, 1000000, 0, dateMs: 1005000);
      expect(c.ms, 5000);
    });
  });

  group('Api/LiveHub clock', () {
    test('a live answer corrects nowMs/nowS from the HTTP Date header and server timestamps', () async {
      final date = HttpDate.format(DateTime.fromMillisecondsSinceEpoch(1005000, isUtc: true));
      final api = Api(
        clockMs: () => 1060000, // device clock 60 s ahead
        cache: MemoryCache(),
        client: MockClient((r) async => http.Response(_liveJson(1000, 1030), 200, headers: {'date': date})),
      );
      await api.live('040');
      expect(api.nowMs, 1005000);
      expect(api.nowS, 1005);
      expect(LiveHub(api).nowS, 1005);
      expect(LiveHub(api, clockMs: () => 2000000).nowS, 2000, reason: 'an injected LiveHub clock stays deterministic');
    });

    test('a tile answer corrects nowS from its timestamps even without a Date header', () async {
      final api = Api(
        clockMs: () => 1060000,
        cache: MemoryCache(),
        client: MockClient((r) async => http.Response(_tileJson(1000, 1030), 200)),
      );
      await api.tile(13, 1, 2);
      expect(api.nowS, 1000);
    });

    test('an invalid Date header is ignored without failing the response', () async {
      final api = Api(
        clockMs: () => 1000000,
        cache: MemoryCache(),
        client: MockClient((r) async => http.Response(_liveJson(1000, 1030), 200, headers: {'date': 'not a date'})),
      );
      await api.live('040');
      expect(api.nowS, 1000);
    });
  });
}
