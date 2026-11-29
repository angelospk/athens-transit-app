import 'package:athens_transit/core/stop_window.dart';
import 'package:flutter_test/flutter_test.dart';

String show(List<StopRow> rows) => rows.map((r) => r.stop != null ? '${r.stop}' : '[${r.from}-${r.to}]').join(' ');

void main() {
  test('a short line shows every stop', () {
    expect(show(stopWindow(5, focus: 2)), '0 1 2 3 4');
  });

  test('a long line: the first, a fold, the stops around the focus, a fold, the last', () {
    expect(show(stopWindow(40, focus: 20)), '0 [1-17] 18 19 20 21 22 23 24 [25-38] 39');
  });

  test('no focus: from the start', () {
    expect(show(stopWindow(30)), '0 1 2 3 4 [5-28] 29');
  });

  test('a fold of one stop is that stop; the focus near the end', () {
    expect(show(stopWindow(20, focus: 15)), '0 [1-12] 13 14 15 16 17 18 19');
    expect(show(stopWindow(20, focus: 4)), '0 1 2 3 4 5 6 7 8 [9-18] 19');
  });
}
