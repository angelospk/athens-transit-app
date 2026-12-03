// A stop alert fires once, for the first bus, unless the user turns on «Για κάθε λεωφορείο». Then it stops
// until its end (one-off) or the end of the day (weekly), as «Σταμάτα» does. The minutes never read "~0"
// while the bus is still stops away: the stops are the surer number.
import 'package:athens_transit/core/rules.dart';
import 'package:flutter_test/flutter_test.dart';

const _r = Rule(
  id: 'r1', line: 'A8', variant: 'v', stopIndex: 9, stopId: 's9', stopName: 'ΑΓ. ΑΝΤΩΝΙΟΣ', mode: AlertMode.stops, n: 4,
  days: 0, startMin: 0, endMin: 0, untilS: 9999999999,
);

RuleHit _hit(String rule, String bus, {int? left, int? eta, bool late = false}) =>
    RuleHit(ruleId: rule, line: 'A8', vehicleId: bus, stopsLeft: left, etaS: eta, delayS: late ? 600 : null, late: late);

void main() {
  test('everyBus survives json; an old rule has none, writes no key, and alerts once', () {
    final every = _r.copyWith(everyBus: true);
    expect(Rule.fromJson(every.toJson()), every);
    expect(Rule.fromJson(every.toJson()).everyBus, isTrue);
    expect(_r.toJson().containsKey('everyBus'), isFalse);
    expect(Rule.fromJson(_r.toJson()).everyBus, isFalse);
    expect(every == _r, isFalse);
  });

  test('a once rule keeps only its nearest arrival hit; every-bus and late hits all stay', () {
    final once = _r, every = _r.copyWith(id: 'r2', everyBus: true);
    final hits = [
      _hit('r1', 'far', left: 4, eta: 400),
      _hit('r1', 'near', left: 2, eta: 120),
      _hit('r1', 'slow', left: 3, eta: 300, late: true),
      _hit('r2', 'a', left: 4, eta: 400),
      _hit('r2', 'b', left: 2, eta: 120),
    ];
    final kept = firstHits(hits, [once, every]);
    expect([for (final h in kept) '${h.ruleId}|${h.vehicleId}'], ['r1|near', 'r1|slow', 'r2|a', 'r2|b']);
  });

  test('the fewer stops win, with or without an eta', () {
    expect(firstHits([_hit('r1', 'x', left: 3), _hit('r1', 'y', left: 1)], [_r]).single.vehicleId, 'y');
    expect(firstHits([_hit('r1', 'x', left: 2, eta: 60), _hit('r1', 'y', left: 1)], [_r]).single.vehicleId, 'y');
    expect(firstHits([_hit('r1', 'x', eta: 300), _hit('r1', 'y', eta: 90)], [_r]).single.vehicleId, 'y');
  });

  test('a minutes rule ranks by the eta first', () {
    final mins = _r.copyWith(mode: AlertMode.minutes);
    expect(firstHits([_hit('r1', 'x', left: 2, eta: 240), _hit('r1', 'y', left: 3, eta: 60)], [mins]).single.vehicleId, 'y');
    expect(firstHits([_hit('r1', 'x', left: 2, eta: 240), _hit('r1', 'y', left: 3, eta: 60)], [_r]).single.vehicleId, 'x');
  });

  test('a bus left out was not alerted: after «Συνέχεια» it can still alert', () {
    final w = RuleWatcher({'r1|far': 100, 'r1|near': 100});
    w.unfire(_hit('r1', 'far', left: 4));
    expect(w.toJson()['fired'], {'r1|near': 100});
  });

  test('which hits end the rule: an arrival or leave hit of a once rule, never a late one or a ride', () {
    expect(endsRule(_r, _hit('r1', 'x', left: 2)), isTrue);
    expect(endsRule(_r.copyWith(kind: RuleKind.leave), _hit('r1', 'x', eta: 300)), isTrue);
    expect(endsRule(_r, _hit('r1', 'x', left: 2, late: true)), isFalse);
    expect(endsRule(_r.copyWith(everyBus: true), _hit('r1', 'x', left: 2)), isFalse);
    expect(endsRule(_r.copyWith(kind: RuleKind.board), _hit('r1', 'x', left: 1)), isFalse);
  });

  test('stops away with an eta under half a minute: no "~0 min"', () {
    final t = hitText(_hit('r1', 'x', left: 2, eta: 20), 'ΑΓ. ΑΝΤΩΝΙΟΣ');
    expect(t, isNot(contains('0')));
    expect(t, contains('2'));
    expect(hitText(_hit('r1', 'x', eta: 10), 'ΑΓ. ΑΝΤΩΝΙΟΣ'), isNot(contains('~0')));
    expect(hitText(_hit('r1', 'x', left: 3, eta: 200), 'ΑΓ. ΑΝΤΩΝΙΟΣ'), contains('~3')); // ~3 min still shows
    expect(ruleHitText(_r.copyWith(kind: RuleKind.leave), _hit('r1', 'x', eta: 20), 'ΣΤΑΣΗ').$2, isNot(contains('~0')));
    expect(ruleHitText(_r, _hit('r1', 'x', left: 2, eta: 20, late: true), 'ΣΤΑΣΗ').$2, isNot(contains('~0')));
  });
}
