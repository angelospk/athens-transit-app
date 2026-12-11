// A stop alert without «Για κάθε λεωφορείο» alerts once, for the nearest bus. With a live card it then holds on
// that bus: the card follows it to the stop and no later bus alerts or takes the card. The rule stops (as
// «Σταμάτα») once the bus is past the stop or on another variant, lost for 3′, or 20′ after the alert. The push
// server (iOS) keeps the same lifecycle.
import 'dart:convert';

import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'core_test.dart' show straightLine, vehicleAt;

// The stop is s2 (2000 m); the rule alerts 2 stops before it.
const _r = Rule(
  id: 'r1', line: 'T1', variant: 'v1', stopIndex: 2, stopId: 's2', stopName: 'STOP s2', mode: AlertMode.stops, n: 2,
  days: 0, startMin: 0, endMin: 0, untilS: 9999999999,
);

final _st = {'T1': straightLine()};

Map<String, LineLive> _feed(List<Vehicle> vs, int at) =>
    {'T1': LineLive(line: 'T1', updatedAt: at, nextUpdateAt: at + 30, vehicles: vs)};

// Bus [id] [m] metres along, seen at [at]: before s2 its next stop is s1 or s2, past it s3.
Vehicle _bus(String id, double m, int at, {String variant = 'v1'}) =>
    vehicleAt(m, next: m < 1000 ? 's1' : (m < 2000 ? 's2' : 's3'), at: at, speeds: List.filled(8, 5.0), id: id, noTrip: true, variant: variant);

RuleHit _hit(String bus) => RuleHit(ruleId: 'r1', line: 'T1', vehicleId: bus, stopsLeft: 1, etaS: 60, delayS: null);

// One tick of the service: locks first, then hits; a sent hit locks or stops its rule. Returns the hits sent and
// the rules that stopped.
(List<RuleHit>, List<String>) _tick(RuleWatcher w, List<Rule> rules, Map<String, LineLive> live, int nowS) {
  final stopped = w.follow(rules, _st, live, nowS).keys.toList();
  final left = rules.where((r) => !stopped.contains(r.id)).toList();
  final found = w.check(left, _st, live, nowS);
  final hits = firstHits(found, left);
  for (final h in found) {
    if (!hits.contains(h)) w.unfire(h);
  }
  for (final h in hits) {
    final r = left.firstWhere((x) => x.id == h.ruleId);
    switch (afterHit(r, h)) {
      case AfterHit.stop:
        stopped.add(r.id);
      case AfterHit.lock:
        w.lock(h, nowS);
      case AfterHit.keep:
        break;
    }
  }
  return (hits, stopped);
}

void main() {
  test('what a hit does: a once rule with a card locks, without one stops; every bus, late, ride keep', () {
    expect(afterHit(_r, _hit('A')), AfterHit.lock);
    expect(afterHit(_r.copyWith(live: false), _hit('A')), AfterHit.stop);
    expect(afterHit(_r.copyWith(kind: RuleKind.leave), _hit('A')), AfterHit.lock);
    expect(afterHit(_r.copyWith(everyBus: true), _hit('A')), AfterHit.keep);
    expect(afterHit(_r.copyWith(kind: RuleKind.ride), _hit('A')), AfterHit.keep);
    expect(afterHit(_r, RuleHit(ruleId: 'r1', line: 'T1', vehicleId: 'A', stopsLeft: 1, etaS: 60, delayS: 600, late: true)), AfterHit.keep);
  });

  test('the first hit locks on the nearest bus; a second bus never alerts and the rule runs on', () {
    final w = RuleWatcher();
    final (hits, stopped) = _tick(w, [_r], _feed([_bus('A', 1500, 1000), _bus('B', 900, 1000)], 1000), 1000);
    expect(hits.map((h) => h.vehicleId), ['A']);
    expect(stopped, isEmpty);
    expect(w.locks['r1'], const HitLock(vehicleId: 'A', hitAtS: 1000, seenAtS: 1000));
    // B comes within 1 stop later: still no alert, still A's.
    final (h2, s2) = _tick(w, [_r], _feed([_bus('A', 1800, 1030), _bus('B', 1400, 1030)], 1030), 1030);
    expect(h2, isEmpty);
    expect(s2, isEmpty);
    expect(w.locks['r1']!.vehicleId, 'A');
    expect(w.locks['r1']!.seenAtS, 1030);
  });

  test('a locked rule gives no delay alert either', () {
    final w = RuleWatcher()..lock(_hit('A'), 1000);
    final late = vehicleAt(1500, next: 's2', at: 1030, speeds: List.filled(8, 5.0), delay: 900, id: 'B', noTrip: true);
    expect(w.check([_r.copyWith(lateMin: 5)], _st, _feed([late], 1030), 1030), isEmpty);
  });

  test('the bus past the stop ends the rule at once', () {
    final w = RuleWatcher()..lock(_hit('A'), 1000);
    final (hits, stopped) = _tick(w, [_r], _feed([_bus('A', 2200, 1060), _bus('B', 1500, 1060)], 1060), 1060);
    expect(stopped, ['r1']);
    expect(hits, isEmpty, reason: 'B does not alert in the tick that ends the rule');
    expect(w.locks, isEmpty);
  });

  test('the bus on another variant ends the rule at once', () {
    final w = RuleWatcher()..lock(_hit('A'), 1000);
    expect(_tick(w, [_r], _feed([_bus('A', 500, 1060, variant: 'v2')], 1060), 1060).$2, ['r1']);
  });

  test('GPS lost after the hit: the lock waits under 3′, ends at 3′ from the last sighting', () {
    final w = RuleWatcher()..lock(_hit('A'), 1000);
    expect(lockStatus(_r, w.locks['r1']!, _st['T1'], _feed([_bus('A', 1900, 1030)], 1030)['T1'], 1030), LockStatus.approaching);
    expect(_tick(w, [_r], _feed([_bus('A', 1900, 1030)], 1030), 1030).$2, isEmpty);
    // Gone from the feed, then an old fix (> 120 s): grace until 1030 + 180.
    expect(_tick(w, [_r], _feed(const [], 1100), 1100).$2, isEmpty);
    expect(lockStatus(_r, w.locks['r1']!, _st['T1'], _feed(const [], 1100)['T1'], 1100), LockStatus.grace);
    expect(_tick(w, [_r], _feed([_bus('A', 1900, 1030)], 1209), 1209).$2, isEmpty);
    expect(_tick(w, [_r], _feed(const [], 1210), 1210).$2, ['r1']);
  });

  test('a bus stuck before the stop: the rule ends 20′ after the hit', () {
    final w = RuleWatcher()..lock(_hit('A'), 1000);
    for (var t = 1030; t < 1000 + maxPostHitS; t += 30) {
      expect(_tick(w, [_r], _feed([_bus('A', 1900, t)], t), t).$2, isEmpty, reason: 'at $t');
    }
    expect(_tick(w, [_r], _feed([_bus('A', 1900, 2200)], 2200), 2200).$2, ['r1']);
  });

  test('no live card: the rule stops on its hit', () {
    final w = RuleWatcher();
    final r = _r.copyWith(live: false);
    final (hits, stopped) = _tick(w, [r], _feed([_bus('A', 1500, 1000)], 1000), 1000);
    expect(hits, hasLength(1));
    expect(stopped, ['r1']);
    expect(w.locks, isEmpty);
  });

  test('every bus: never locks, alerts for A and then for B', () {
    final w = RuleWatcher();
    final r = _r.copyWith(everyBus: true, n: 1);
    final (h1, s1) = _tick(w, [r], _feed([_bus('A', 1500, 1000), _bus('B', 500, 1000)], 1000), 1000);
    expect(h1.map((h) => h.vehicleId), ['A']);
    final (h2, s2) = _tick(w, [r], _feed([_bus('A', 2200, 1100), _bus('B', 1500, 1100)], 1100), 1100);
    expect(h2.map((h) => h.vehicleId), ['B']);
    expect([...s1, ...s2], isEmpty);
    expect(w.locks, isEmpty);
  });

  test('locks of rules no longer active (stopped, deleted, off) go without stopping anything', () {
    final w = RuleWatcher()..lock(_hit('A'), 1000);
    expect(w.follow([], _st, _feed(const [], 1030), 1030), isEmpty);
    expect(w.locks, isEmpty);
  });

  test('a weekly rule stops until Athens midnight of the hit; a lock from yesterday stops nothing today', () {
    final weekly = _r.copyWith(days: 0x7F, startMin: 0, endMin: 1440).copyWithoutUntil();
    final hitAt = DateTime.utc(2026, 10, 27, 6, 10); // Tue 08:10 Athens (EET)
    final lock = HitLock(vehicleId: 'A', hitAtS: hitAt.millisecondsSinceEpoch ~/ 1000, seenAtS: 0);
    final midnight = DateTime.utc(2026, 10, 27, 22).millisecondsSinceEpoch ~/ 1000;
    expect(lockStopUntilS(weekly, lock), midnight);
    expect(stoppedIds(['r1|${lockStopUntilS(weekly, lock)}'], midnight - 1), {'r1'});
    expect(stoppedIds(['r1|${lockStopUntilS(weekly, lock)}'], midnight + 60), isEmpty, reason: 'runs again the next day');
    // A one-off stops for good: until its own end.
    expect(lockStopUntilS(_r, lock), 9999999999);
  });

  test('locks survive a restart of the service; an old snapshot has none and writes no key', () {
    final w = RuleWatcher()..lock(_hit('A'), 1000);
    w.follow([_r], _st, _feed([_bus('A', 1800, 1030)], 1030), 1030);
    final back = RuleWatcher.fromJson(jsonDecode(jsonEncode(w.toJson())) as Map<String, dynamic>);
    expect(back.locks, {'r1': const HitLock(vehicleId: 'A', hitAtS: 1000, seenAtS: 1030)});
    expect(back.check([_r], _st, _feed([_bus('B', 1500, 1060)], 1060), 1060), isEmpty);
    final old = RuleWatcher.fromJson({'fired': {'r1|A': 100}});
    expect(old.locks, isEmpty);
    expect(old.toJson(), {'fired': {'r1|A': 100}});
  });
}

extension on Rule {
  // copyWith cannot clear untilS: the weekly twin of the test rule.
  Rule copyWithoutUntil() => Rule.fromJson({...toJson(), 'untilS': null});
}
