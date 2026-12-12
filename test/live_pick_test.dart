// #37, #60: one live card at a time. A trip first (the service shows it before any rule), then a ride, then the
// stop alert whose bus comes soonest; the card shown now stays while another's bus is not clearly sooner.

import 'package:athens_transit/background/live_pick.dart';
import 'package:athens_transit/core/rules.dart';
import 'package:flutter_test/flutter_test.dart';

Rule rule(String id, RuleKind kind) => Rule(
      id: id, line: '040', variant: 'v', stopIndex: 1, stopId: 's', stopName: 'S', mode: AlertMode.stops, n: 2,
      days: 0, startMin: 0, endMin: 0, untilS: 1, kind: kind,
    );

void main() {
  test('a trip or ride only displaces a push activity when it can keep a local activity updated', () {
    final ride = rule('r', RuleKind.ride);
    expect(usesLocalActivity([], trip: true, canLocate: false), isFalse);
    expect(usesLocalActivity([ride], trip: false, canLocate: false), isFalse);
    expect(usesLocalActivity([ride], trip: false, canLocate: true), isTrue);
    expect(usesLocalActivity([], trip: true, canLocate: true), isTrue);
    expect(usesLocalActivity([rule('a', RuleKind.arrive)], trip: false, canLocate: true), isFalse);
  });

  group('pickLive', () {
    test('nothing to show: null', () => expect(pickLive(const []), isNull));

    test('a ride wins over a stop alert whose bus comes sooner', () {
      expect(pickLive([(id: 'a', ride: false, etaS: 60), (id: 'r', ride: true, etaS: null)]), 'r');
    });

    test('among stop alerts, the soonest bus', () {
      expect(pickLive([(id: 'a', ride: false, etaS: 600), (id: 'b', ride: false, etaS: 120), (id: 'c', ride: false, etaS: null)]), 'b');
    });

    test('a bus already gone (negative) or unknown is not useful', () {
      expect(pickLive([(id: 'a', ride: false, etaS: -30), (id: 'b', ride: false, etaS: 900)]), 'b');
    });

    test('no bus known for any: the shown card stays, else the first', () {
      expect(pickLive([(id: 'a', ride: false, etaS: null), (id: 'b', ride: false, etaS: null)], current: 'b'), 'b');
      expect(pickLive([(id: 'a', ride: false, etaS: null), (id: 'b', ride: false, etaS: null)]), 'a');
    });

    test('the shown card stays while the other bus is less than a minute sooner', () {
      final cs = [(id: 'a', ride: false, etaS: 200), (id: 'b', ride: false, etaS: 170)];
      expect(pickLive(cs, current: 'a'), 'a');
      expect(pickLive([(id: 'a', ride: false, etaS: 200), (id: 'b', ride: false, etaS: 120)], current: 'a'), 'b');
    });

    test('a shown card that lost its bus gives way to one with a bus', () {
      expect(pickLive([(id: 'a', ride: false, etaS: null), (id: 'b', ride: false, etaS: 400)], current: 'a'), 'b');
    });

    test('a shown stop alert gives way to a ride at once', () {
      expect(pickLive([(id: 'a', ride: false, etaS: 30), (id: 'r', ride: true, etaS: 900)], current: 'a'), 'r');
    });

    test('two rides: the shown one stays, else the first', () {
      expect(pickLive([(id: 'r1', ride: true, etaS: null), (id: 'r2', ride: true, etaS: null)], current: 'r2'), 'r2');
      expect(pickLive([(id: 'r1', ride: true, etaS: null), (id: 'r2', ride: true, etaS: null)]), 'r1');
    });
  });

  test('rule payloads', () {
    expect(rulePayload('x1'), 'rule:x1');
    expect(ruleOfPayload('rule:x1'), 'x1');
    expect(ruleOfPayload('rule:'), isNull);
    expect(ruleOfPayload('trip:x1'), isNull);
    expect(ruleOfPayload(null), isNull);
  });

  test('liveShownOf: the trip, a ride or followed trip, a stop alert; a gone rule is none', () {
    final rules = [rule('a', RuleKind.arrive), rule('l', RuleKind.leave), rule('r', RuleKind.ride), rule('b', RuleKind.board)];
    expect(liveShownOf('trip:42', rules), (id: 'trip:42', kind: LiveKind.trip));
    expect(liveShownOf('a', rules)?.kind, LiveKind.alert);
    expect(liveShownOf('l', rules)?.kind, LiveKind.alert);
    expect(liveShownOf('r', rules)?.kind, LiveKind.ride);
    expect(liveShownOf('b', rules)?.kind, LiveKind.ride);
    expect(liveShownOf('gone', rules), isNull);
  });
}
