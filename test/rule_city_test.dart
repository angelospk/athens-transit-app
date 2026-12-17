// Stop alerts in every city (app#18): a rule knows its city, so the background service asks that city's
// backend, and a line id that two cities share ("10") is never mixed up.
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/background/service.dart';
import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/rules.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/offline_pack.dart';
import 'package:athens_transit/data/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _r = Rule(
  id: 'r1',
  line: '10',
  variant: 'v',
  stopIndex: 1,
  stopId: 's1',
  stopName: 'ΚΑΜΑΡΑ',
  mode: AlertMode.stops,
  n: 1,
  days: 0,
  startMin: 0,
  endMin: 0,
  untilS: 9999999999,
);

void main() {
  test('a rule is of Athens unless it says otherwise; an old rule has no key and stays Athens', () {
    expect(_r.city, 'athens');
    expect(_r.toJson().containsKey('city'), isFalse);
    expect(Rule.fromJson(_r.toJson()).city, 'athens');
    final t = _r.copyWith(city: 'thessaloniki');
    expect(t.toJson()['city'], 'thessaloniki');
    expect(Rule.fromJson(t.toJson()), t);
    expect(t == _r, isFalse);
    expect(t.copyWith(n: 2).city, 'thessaloniki'); // an edit keeps the city
  });

  test('lineKey: Athens keeps the line id; another city\'s line gets its city in front', () {
    expect(_r.lineKey, '10');
    expect(_r.copyWith(city: 'thessaloniki').lineKey, 'thessaloniki:10');
  });

  test('a bell is of its city: the same line and stop name in another city is not it', () {
    expect(hasAlert([_r], '10', 'ΚΑΜΑΡΑ', 9), isTrue); // Athens by default
    expect(hasAlert([_r], '10', 'ΚΑΜΑΡΑ', 9, city: 'thessaloniki'), isFalse);
    final t = _r.copyWith(city: 'thessaloniki');
    expect(hasAlert([t], '10', 'ΚΑΜΑΡΑ', 9, city: 'thessaloniki'), isTrue);
    expect(hasAlert([t], '10', 'ΚΑΜΑΡΑ', 9), isFalse);
  });

  test('the watcher reads each rule\'s own city\'s line: line "10" of Athens and of Thessaloniki are two lines', () {
    LineStatic st(String stop) => LineStatic(
      id: '10',
      variants: {
        'v': Variant(
          headsign: 'X',
          direction: 0,
          shape: const [],
          stops: ['s0', stop],
        ),
      },
      stops: {
        's0': const StopInfo(name: 'A', lat: 40, lon: 22),
        stop: const StopInfo(name: 'ΚΑΜΑΡΑ', lat: 40.001, lon: 22),
      },
    );
    const bus = Vehicle(
      id: 'b1',
      lat: 40,
      lon: 22,
      positionAt: 1000,
      variant: 'v',
      nextStopId: 's1',
    );
    const live = LineLive(
      line: '10',
      updatedAt: 1000,
      nextUpdateAt: 1030,
      vehicles: [bus],
    );
    final t = _r.copyWith(id: 'r1t', city: 'thessaloniki');
    // Only Thessaloniki's line 10 is loaded (Athens's is not): the Athens rule finds nothing, Thessaloniki's does.
    final hits = RuleWatcher().check([_r, t], {t.lineKey: st('s1')}, {
      t.lineKey: live,
    }, 1000);
    expect({for (final h in hits) h.ruleId}, {'r1t'});
  });

  test(
    'a notification payload carries its city; one without it opens Athens',
    () {
      final o = parseOpen(
        jsonEncode({
          'line': '10',
          'vehicle': 'b',
          'stop': 'ΚΑΜΑΡΑ',
          'lat': 40.6,
          'lon': 22.9,
          'city': 'thessaloniki',
          'stopId': 'stop-1',
        }),
      )!;
      expect(o.city, 'thessaloniki');
      expect(o.stopId, 'stop-1');
      final old = parseOpen(
        jsonEncode({
          'line': '040',
          'vehicle': 'b',
          'stop': 'X',
          'lat': 37.9,
          'lon': 23.7,
        }),
      )!;
      expect(old.city, 'athens');
      expect(old.stopId, isNull);
    },
  );

  test('a citybus rule polls its own city\'s backend: /<code>/v1/lines/<id>', () async {
    final asked = <String>[];
    final client = MockClient((r) async {
      asked.add(r.url.toString());
      return http.Response(
        jsonEncode({'line': '101', 'updated_at': 1000, 'next_update_at': 1030, 'vehicles': []}),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    final rule = _r.copyWith(id: 'p', line: '101', city: 'patras');
    expect(rule.lineKey, 'patras:101');
    expect(City.byId(rule.city).alerts, isTrue);
    final live = await Api(city: City.byId(rule.city), client: client, cache: DiskCache(dir: Directory.systemTemp.createTempSync())).live(rule.line);
    expect(asked, ['https://staseis-rt.haroldpoi.dev/pat/v1/lines/101']);
    expect(live.line, '101');
  });

  test('the offline pack keeps the open city\'s rule lines only', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = AppStore(prefs, city: City.thessaloniki)
      ..putRule(_r.copyWith(id: 'a', line: '040'))
      ..putRule(_r.copyWith(id: 't', line: '10', city: 'thessaloniki'));
    expect(offlineLines(store), {'10'});
  });
}
