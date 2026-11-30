import 'package:flutter_test/flutter_test.dart';
import 'package:athens_transit/core/directions.dart';
import 'package:athens_transit/core/models.dart';

Variant _v(String headsign, List<String> stops) => Variant(headsign: headsign, direction: 0, shape: const [], stops: stops);

// 831 (static 2026-11): an alternative route ends at ΠΑΝΕΠΙΣΤΗΜΙΟ ΔΥΤΙΚΗΣ ΑΤΤΙΚΗΣ, ~400 m from ΑΙΓΑΛΕΩ.
LineStatic _s831({double uniLat = 38.00116, double uniLon = 23.67369}) => LineStatic(id: '831', variants: {
      '1886': _v('ΠΕΙΡΑΙΑΣ - ΑΙΓΑΛΕΩ', ['pir', 'aig']),
      '2805': _v('ΠΕΙΡΑΙΑΣ - ΑΙΓΑΛΕΩ (ΕΝΑΛΛΑΚΤΙΚΗ)', ['pir', 'uni']),
      '3636': _v('ΑΙΓΑΛΕΩ - ΠΕΙΡΑΙΑΣ (ΕΝΑΛΛΑΚΤΙΚΗ)', ['uni', 'pir']),
      '3637': _v('ΑΙΓΑΛΕΩ - ΠΕΙΡΑΙΑΣ', ['aig', 'pir']),
      '4527': _v('ΠΕΙΡΑΙΑΣ - ΑΙΓΑΛΕΩ (ΕΝΑΛΛΑΚΤΙΚΗ)', ['pir', 'aig']),
    }, stops: {
      'pir': const StopInfo(name: 'ΠΕΙΡΑΙΑΣ', lat: 37.93843, lon: 23.63188),
      'aig': const StopInfo(name: 'ΑΙΓΑΛΕΩ', lat: 38.00245, lon: 23.66935),
      'uni': StopInfo(name: 'ΠΑΝΕΠΙΣΤΗΜΙΟ ΔΥΤΙΚΗΣ ΑΤΤΙΚΗΣ', lat: uniLat, lon: uniLon),
    });

void main() {
  test('831: two directions by terminus, the near alternative end joined (as the web)', () {
    final g = directionGroups(_s831());
    expect(g.map((x) => x.to), ['ΑΙΓΑΛΕΩ', 'ΠΕΙΡΑΙΑΣ']);
    expect(g[0].variants, {'1886', '2805', '4527'});
    expect(g[1].variants, {'3636', '3637'});
    // The timetable is matched on the plain headsign (the most common one; ties: the first).
    expect(g[0].headsign, 'ΠΕΙΡΑΙΑΣ - ΑΙΓΑΛΕΩ (ΕΝΑΛΛΑΚΤΙΚΗ)');
    expect(g[1].headsign, 'ΑΙΓΑΛΕΩ - ΠΕΙΡΑΙΑΣ (ΕΝΑΛΛΑΚΤΙΚΗ)');
  });

  test('a terminus more than 1 km away stays its own direction', () {
    expect(directionGroups(_s831(uniLat: 38.02, uniLon: 23.70)), hasLength(3));
  });

  test('the two directions of a line are never joined, however near their ends', () {
    final st = LineStatic(id: 'x', variants: {'v1': _v('', ['a', 'b']), 'v2': _v('', ['b', 'a'])}, stops: {
      'a': const StopInfo(name: 'Α', lat: 38, lon: 23.7),
      'b': const StopInfo(name: 'Β', lat: 38.001, lon: 23.7),
    });
    expect(directionGroups(st), hasLength(2));
  });

  test('one terminus: one group; ends with one name get the headsign', () {
    final one = LineStatic(id: 'x', variants: {'v1': _v('', ['b', 'a']), 'v2': _v('', ['c', 'a'])}, stops: {
      'a': const StopInfo(name: 'A', lat: 0, lon: 0),
    });
    expect(directionGroups(one), hasLength(1));
    final loop = LineStatic(id: 'x', variants: {
      'v1': _v('ΔΕΞΙΟΣΤΡΟΦΗ', ['b', 'a']),
      'v2': _v('ΑΡΙΣΤΕΡΟΣΤΡΟΦΗ', ['a', 'b']),
      'v3': _v('', []),
    }, stops: {
      'a': const StopInfo(name: 'ΑΦΕΤΗΡΙΑ', lat: 0, lon: 0),
      'b': const StopInfo(name: 'ΑΦΕΤΗΡΙΑ', lat: 0, lon: 0),
    });
    expect(directionGroups(loop).map((g) => g.to), ['ΑΦΕΤΗΡΙΑ (ΔΕΞΙΟΣΤΡΟΦΗ)', 'ΑΦΕΤΗΡΙΑ (ΑΡΙΣΤΕΡΟΣΤΡΟΦΗ)']);
  });

  test('ties break in the web\'s variant order (integer keys first, ascending), not the map\'s', () {
    // Three ends of one variant each, met as a (variant 2), b (10), c (x): «a», the first of the smallest,
    // joins its nearest end, «c». The web gives [B: 10], [C: x, 2] for this line.
    final st = LineStatic(id: 'x', variants: {'x': _v('', ['s', 'c']), '10': _v('', ['s', 'b']), '2': _v('', ['s', 'a'])}, stops: {
      'a': const StopInfo(name: 'A', lat: 38.0, lon: 23.700),
      'b': const StopInfo(name: 'B', lat: 38.0, lon: 23.710),
      'c': const StopInfo(name: 'C', lat: 38.0, lon: 23.705),
      's': const StopInfo(name: 'S', lat: 37.9, lon: 23.7),
    });
    final g = directionGroups(st);
    expect(g.map((x) => x.to), ['B', 'C']);
    expect(g[0].variants, {'10'});
    expect(g[1].variants, {'x', '2'});
  });
}
