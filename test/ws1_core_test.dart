// WS1 (2026-12-11): stop names as OASA and OSETH write them short, a stop's times at that stop (also for a
// variant with no shape), and one row per line and way on the stop card.
import 'package:athens_transit/core/eta.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/nearby.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const lat0 = 38.0, lon0 = 23.7;
List<double> north(double m) => [lat0 + m / 111195, lon0];

LineStatic line({bool shape = true}) => LineStatic.fromJson({
      'id': 'T1',
      'variants': {
        'v1': {
          'headsign': 'ΑΡΧΗ - ΤΕΛΟΣ',
          'direction': 0,
          'shape': shape ? [for (final m in [0.0, 4200.0]) north(m)] : [],
          'stops': ['a', 'b', 'c'],
        },
      },
      'stops': {
        for (final (id, m) in [('a', 0.0), ('b', 2100.0), ('c', 4200.0)]) id: {'name': id, 'lat': north(m)[0], 'lon': north(m)[1]},
      },
    });

int wall(String hhmm) => int.parse(hhmm.split(':')[0]) * 3600 + int.parse(hhmm.split(':')[1]) * 60;

Arrival arr(String line, String headsign, int eta, {String? back}) =>
    Arrival(line: line, variant: 'v', headsign: headsign, vehicleId: '$line$eta', etaS: eta, stopsLeft: 2, delayS: 0, positionAt: 0, back: back);

void main() {
  group('stopHits: short forms and other endings', () {
    const ix = TripIndex(v: '', s: [
      ('ΠΛ. ΚΟΛΩΝΑΚΙΟΥ', 37.977, 23.741), // 0
      ('ΣΤ. ΕΥΑΓΓΕΛΙΣΜΟΥ', 37.976, 23.747), // 1
      ('ΑΓ. ΝΙΚΟΛΑΟΣ', 37.990, 23.730), // 2
      ('Λ. ΑΛΕΞΑΝΔΡΑΣ', 37.990, 23.740), // 3
      ('ΚΟΛΩΝΑΚΙ', 37.978, 23.742), // 4
      ('ΝΙΚΟΛΑΟΥ ΠΛΑΣΤΗΡΑ', 38.0, 23.7), // 5
    ], l: {});

    test('«Πλατεία Κολωνακίου» finds «ΠΛ. ΚΟΛΩΝΑΚΙΟΥ»', () => expect(stopHits(ix, 'Πλατεία Κολωνακίου'), [0]));
    test('«Σταθμός Ευαγγελισμού» and «Σταθμός Ευαγγελισμός» find «ΣΤ. ΕΥΑΓΓΕΛΙΣΜΟΥ»', () {
      expect(stopHits(ix, 'Σταθμός Ευαγγελισμού'), [1]);
      expect(stopHits(ix, 'Σταθμός Ευαγγελισμός'), [1]);
    });
    test('«Άγιος Νικόλαος» finds «ΑΓ. ΝΙΚΟΛΑΟΣ»', () => expect(stopHits(ix, 'Άγιος Νικόλαος'), [2]));
    test('«Λεωφόρος Αλεξάνδρας» finds «Λ. ΑΛΕΞΑΝΔΡΑΣ»', () => expect(stopHits(ix, 'Λεωφόρος Αλεξάνδρας'), [3]));
    test('a half-typed full form already finds it («πλατ κολ»)', () => expect(stopHits(ix, 'πλατ κολ'), [0]));
    test('the name as written still ranks first, the short-form match after', () {
      expect(stopHits(ix, 'κολωνακι'), [4, 0]); // prefix, then inside a word
      expect(stopHits(ix, 'πλ. κολωνακιου'), [0]);
    });
    test('every word must match: «Άγιος Κολωνακίου» finds nothing', () => expect(stopHits(ix, 'Άγιος Κολωνακίου'), isEmpty));
    test('Greeklish still works', () => expect(stopHits(ix, 'kolonaki'), contains(4)));
  });

  test('a variant with no shape: each stop at the straight-line distance from the start', () {
    final offs = line(shape: false).offsetsFor('v1');
    expect(offs[0], 0);
    expect(offs[1], closeTo(2100, 5));
    expect(offs[2], closeTo(4200, 10));
    // So its planned time is the time at the stop, not the start's departure: 2100 m at 4.2 m/s = 500 s.
    expect(plannedEtas(['10:00'], line(shape: false), 'v1', 1, wall('09:50')), [600 + 500]);
  });

  test('a run that did not start: its time at this stop, not at the start', () {
    final j = {
      'directions': [
        {
          'headsign': 'ΤΕΛΟΣ',
          'departures': [
            {'t': '10:20', 'seen': false},
          ],
        },
      ],
    };
    final m = missedRuns(j, line(), 'v1', 1, wall('10:35')).single;
    expect(m.t, '10:20');
    expect(m.atStop, '10:28'); // 10:20 + 500 s, to the minute
    expect(wallClock(wall('24:05')), '00:05');
  });

  test('groupArrivals: one row per line and place, case and punctuation aside', () {
    final g = groupArrivals([
      arr('040', 'ΣΥΝΤΑΓΜΑ - ΠΕΙΡΑΙΑΣ', 240),
      arr('040', 'Σύνταγμα - Πειραιάς.', 720),
      arr('040', 'ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ', 300),
      arr('B1', 'ΣΥΝΤΑΓΜΑ - ΠΕΙΡΑΙΑΣ', 360),
    ]);
    expect([for (final x in g) '${x.$1.line} ${x.$1.etaS} ${x.$2.map((a) => a.etaS).join(',')}'], ['040 240 720', '040 300 ', 'B1 360 ']);
  });

  test('groupArrivals: the way back of a loop stays its own row', () {
    final g = groupArrivals([arr('L', 'Α - Β', 60), arr('L', 'Α - Β', 120, back: 'Α')]);
    expect(g.length, 2);
  });
}
