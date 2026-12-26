// The bot's alert payload: the same strings the web makes (athens-transit-map src/lib/tglink.ts and
// tests/tglink.test.ts; the exact payloads below come from running the web's encoder on the same index).

import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/rules.dart';
import 'package:athens_transit/core/tglink.dart';
import 'package:flutter_test/flutter_test.dart';

final ix = TripIndex(
  v: '2026-07-08',
  s: [for (var k = 0; k < 60; k++) ('S$k', 38.0, 23.7)],
  l: {
    '622': {'5433': [0, 1, 2, 3], '5432': [3, 2, 1, 0]},
    'Α1': {'10': [for (var k = 0; k < 50; k++) k]},
    '040': {'1': [5, 6]},
  },
);

AlertLines pick(String line, String id, int i) => AlertLines(line, [(id: id, i: i)]);

List<AlertLines> manyA1() => [AlertLines('Α1', [for (var k = 0; k < 20; k++) (id: '10', i: k)])];

Rule rule({
  String line = '622',
  String variant = '5433',
  int stopIndex = 2,
  String stopId = 'S2',
  AlertMode mode = AlertMode.stops,
  int n = 3,
  int days = 0,
  int start = 0,
  int end = 0,
  int? untilS = 2000000000,
}) =>
    Rule(
      id: 'r',
      line: line,
      variant: variant,
      stopIndex: stopIndex,
      stopId: stopId,
      stopName: 'STOP',
      mode: mode,
      n: n,
      days: days,
      startMin: start,
      endMin: end,
      untilS: untilS,
    );

void main() {
  group('the web encoder, character for character', () {
    test('one-off', () {
      expect(encodeAlert(ix, 3, [AlertLines('622', [(id: '5433', i: 2), (id: '5432', i: 1)]), pick('Α1', '10', 45)]), '11u43011020100102019');
      expect(encodeAlert(ix, 2, manyA1()), '11u42020000200102002020030200402005020060200702008020090200a');
      expect(encodeAlert(ix, 7, [pick('622', '5433', 2)]), '11u4701102');
      expect(encodeAlert(ix, 1, [pick('040', '1', 0), pick('622', '5432', 1)]), '11u410000001001');
      expect(encodeAlert(TripIndex(v: '2020-01-01', s: ix.s, l: ix.l), 1, [pick('622', '5433', 0)]), '1000101100');
      expect(encodeAlert(ix, 2, manyA1(), max: 40), '11u4202000020010200202003020040200502006');
    });

    test('recurring', () {
      const rep = (days: 31, start: 450, len: 60); // weekdays 07:30, for an hour
      expect(encodeAlert(ix, 2, [pick('622', '5433', 2)], rep: rep), '21u420v2i401102');
      expect(encodeAlert(ix, 2, manyA1(), rep: rep), '21u420v2i402000020010200202003020040200502006020070200802009');
      expect(encodeAlert(ix, 5, [pick('040', '1', 1)], rep: (days: 96, start: 1380, len: 60)), '21u452o7o400001');
    });
  });

  group('encodeAlert / decodeAlert (web tests)', () {
    test('uses the exact suspension payload shared with the web bot', () {
      final closed = TripIndex(v: '2026-11-18-closed-400507', s: ix.s, l: {'622': {'5433': [0, 1, 2]}});
      final lines = [pick('622', '5433', 2)];
      final p = encodeAlert(closed, 3, lines)!;
      expect(p, '11xt-NDAwNTA3_300002');
      expect(decodeAlert(closed, p).lines, lines);
      expect(decodeAlert(ix, p).why, 'old');
    });
    test('round-trips lines, variants, boarding positions and n, in the link alphabet', () {
      final lines = [AlertLines('622', [(id: '5433', i: 2), (id: '5432', i: 1)]), pick('Α1', '10', 45)];
      final p = encodeAlert(ix, 3, lines)!;
      expect(p, matches(RegExp(r'^[A-Za-z0-9_-]+$')));
      expect(p.length, lessThanOrEqualTo(maxPayload));
      final d = decodeAlert(ix, p);
      expect((d.ok, d.n, d.rep), (true, 3, null));
      expect(d.lines, lines);
    });

    test('keeps the first entries that fit 64 characters', () {
      final p = encodeAlert(ix, 2, manyA1())!;
      expect(p.length, lessThanOrEqualTo(maxPayload));
      expect(decodeAlert(ix, p).lines.first.variants.map((v) => v.i), List.generate(11, (k) => k));
    });

    test('gives null when nothing can be encoded', () {
      expect(encodeAlert(ix, 3, [pick('999', '1', 0)]), isNull);
      expect(encodeAlert(ix, 3, [pick('622', '5433', 9)]), isNull); // no stop 9
      expect(encodeAlert(ix, 9, [pick('622', '5433', 1)]), isNull); // n out of range
      expect(encodeAlert(ix, 8, [pick('622', '5433', 1)]), isNull);
      expect(encodeAlert(ix, 0, [pick('622', '5433', 1)]), isNull);
      expect(encodeAlert(ix, 3, [pick('622', 'nope', 1)]), isNull); // no such variant
      expect(encodeAlert(ix, 3, [pick('622', '5433', -1)]), isNull);
      expect(encodeAlert(TripIndex(v: 'nope', s: ix.s, l: ix.l), 1, [pick('622', '5433', 0)]), isNull); // no version
      expect(encodeAlert(ix, 3, const []), isNull);
    });

    test('carries up to 7 stops ahead', () {
      expect(decodeAlert(ix, encodeAlert(ix, 7, [pick('622', '5433', 2)])!).n, 7);
    });

    test('refuses links from other stop data and broken links', () {
      final p = encodeAlert(ix, 3, [pick('622', '5433', 2)])!;
      expect(decodeAlert(TripIndex(v: '2026-10-08', s: ix.s, l: ix.l), p).why, 'old');
      for (final bad in ['', 'x', '${p}a', p.substring(0, p.length - 1), p.replaceFirst('1', '2'), '1${p.substring(1, 4)}0${p.substring(5)}', '$p!!!!!']) {
        expect(decodeAlert(ix, bad).ok, isFalse, reason: bad);
      }
      expect(decodeAlert(ix, '${p.substring(0, 5)}zz${p.substring(7)}').why, 'bad'); // line index out of range
    });

    test('merges entries of one line in order', () {
      final d = decodeAlert(ix, encodeAlert(ix, 1, [pick('040', '1', 0), pick('622', '5432', 1)])!);
      expect(d.lines.map((l) => l.line), ['040', '622']);
    });
  });

  group('recurring alerts in the link (web tests)', () {
    final lines = [pick('622', '5433', 2)];
    const rep = (days: 31, start: 450, len: 60);

    test('round-trips days, start and length after a "2"', () {
      final p = encodeAlert(ix, 2, lines, rep: rep)!;
      expect(p[0], '2');
      expect(p, matches(RegExp(r'^[0-9a-z]+$')));
      final d = decodeAlert(ix, p);
      expect((d.ok, d.n, d.rep), (true, 2, rep));
      expect(d.lines, lines);
      expect(decodeAlert(ix, encodeAlert(ix, 2, lines)!).rep, isNull); // one-off: no rep
    });

    test('keeps the entries that fit next to the longer head', () {
      final p = encodeAlert(ix, 2, manyA1(), rep: rep)!;
      expect(p.length, lessThanOrEqualTo(maxPayload));
      expect(decodeAlert(ix, p).lines.first.variants, hasLength(10));
    });

    test('refuses a schedule it cannot keep', () {
      for (final r in [
        (days: 0, start: 450, len: 60),
        (days: 128, start: 450, len: 60),
        (days: 31, start: 452, len: 60),
        (days: 31, start: 450, len: 50),
        (days: 31, start: 450, len: 0),
        (days: 31, start: 450, len: 255),
        (days: 31, start: 1410, len: 60),
      ]) {
        expect(encodeAlert(ix, 2, lines, rep: r), isNull, reason: '$r');
      }
      final p = encodeAlert(ix, 2, lines, rep: rep)!;
      expect(decodeAlert(ix, '${p.substring(0, 5)}00${p.substring(7)}').ok, isFalse); // no days
    });
  });

  group('a rule as a payload', () {
    test('a one-off rule in stops: v1, its stops ahead (at most 7)', () {
      expect(encodeRule(ix, rule(n: 3)), '11u4301102');
      expect(decodeAlert(ix, encodeRule(ix, rule(n: 10))!).n, 7);
    });

    test('a weekly rule: v2 with its days and window', () {
      final p = encodeRule(ix, rule(days: 0x1F, start: 450, end: 495, untilS: null))!;
      final d = decodeAlert(ix, p);
      // 45 minutes from 07:30 on weekdays.
      expect(d.rep, (days: 31, start: 450, len: 45));
      expect(d.lines, [pick('622', '5433', 2)]);
    });

    test('the weekly window fits the payload: start to 5′, length to 15′ (15 to 240), within the day', () {
      expect(repOf(rule(days: 1, start: 452, end: 500, untilS: null)), (days: 1, start: 450, len: 60));
      expect(repOf(rule(days: 1, start: 600, end: 605, untilS: null)), (days: 1, start: 600, len: 15));
      expect(repOf(rule(days: 1, start: 0, end: 1440, untilS: null)), (days: 1, start: 0, len: 240));
      expect(repOf(rule(days: 1, start: 1430, end: 1440, untilS: null)), isNull); // no 15 minutes left in the day
      expect(repOf(rule(days: 1, start: 1420, end: 1440, untilS: null)), (days: 1, start: 1420, len: 15));
      expect(repOf(rule(days: 0, untilS: null)), isNull);
      expect(repOf(rule(days: 0x1F)), isNull); // one-off
    });

    test('minutes count as the stops the bus covers then, at 4.2 m/s', () {
      final offs = <double>[0, 400, 800, 1200, 1600, 2000, 2400, 2800];
      // 5′ = 1260 m back from stop 7 (2800 m): stop 3 (1200 m) is the first that far, 4 stops ahead.
      expect(stopsAhead(rule(mode: AlertMode.minutes, n: 5, stopIndex: 7), offsets: offs), 4);
      expect(stopsAhead(rule(mode: AlertMode.minutes, n: 1, stopIndex: 7), offsets: offs), 1);
      // Past the line's start: every stop before, at most 7.
      expect(stopsAhead(rule(mode: AlertMode.minutes, n: 30, stopIndex: 2), offsets: offs), 2);
      // No shape (all 0) or no offsets: about two minutes a stop.
      expect(stopsAhead(rule(mode: AlertMode.minutes, n: 5, stopIndex: 3), offsets: List.filled(8, 0.0)), 3);
      expect(stopsAhead(rule(mode: AlertMode.minutes, n: 30, stopIndex: 3)), 7);
      expect(stopsAhead(rule(mode: AlertMode.minutes, n: 1, stopIndex: 0)), 1);
    });

    test('the stop by its id when the index counts it elsewhere', () {
      final withIds = TripIndex(v: ix.v, s: ix.s, l: ix.l, ids: [for (var k = 0; k < 60; k++) 'S$k']);
      // The rule says index 1 of 5432 but stop S1 is at index 2 there ([3, 2, 1, 0]).
      final p = encodeRule(withIds, rule(variant: '5432', stopIndex: 1, stopId: 'S1'))!;
      expect(decodeAlert(withIds, p).lines.single.variants.single.i, 2);
      // A stop the variant no longer has (a GTFS update): null, never the stop now at the rule's old index.
      expect(encodeRule(withIds, rule(variant: '5432', stopIndex: 1, stopId: 'X')), isNull);
      // The index has no id there: the rule's index stands.
      final noIds = TripIndex(v: ix.v, s: ix.s, l: ix.l, ids: [for (var k = 0; k < 60; k++) '']);
      expect(decodeAlert(noIds, encodeRule(noIds, rule(variant: '5432', stopIndex: 1, stopId: 'X'))!).lines.single.variants.single.i, 1);
    });

    test('null when the index lacks the line, the variant or the stop', () {
      expect(encodeRule(ix, rule(line: '999')), isNull);
      expect(encodeRule(ix, rule(variant: 'x')), isNull);
      expect(encodeRule(ix, rule(stopIndex: 9)), isNull);
      expect(encodeRule(ix, rule(untilS: null, days: 0)), isNull); // neither one-off nor weekly
    });
  });
}
