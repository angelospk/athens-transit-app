import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/directions.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/routes.dart';
import 'package:athens_transit/core/stop_window.dart';
import 'package:flutter_test/flutter_test.dart';

LineStatic _st(String f) => LineStatic.fromJson(jsonDecode(File('test/fixtures/$f').readAsStringSync()) as Map<String, dynamic>);

void main() {
  // UX v2 2E: Heraklion 12 runs four routes (two variants of one route are one), all to ΕΛΜΕΠΑ. Each is
  // named by where it starts, from its headsign without the terminus.
  test('Heraklion 12: four routes by where they start, joined at Κατσαμπάς', () {
    final st = _st('her-lines-12.json');
    final g = directionGroups(st);
    expect(g, hasLength(1));
    final rs = lineRoutes(st, g.first.variants, terminus: g.first.to);
    expect([for (final r in rs) r.label], ['ΑΕΡΟΔΡΟΜΙΟ', 'ΚΑΛΛΙΘΕΑ – ΚΑΤΣΑΜΠΑ', 'ΑΜΝΙΣΣΟ', 'ΚΑΛΛΙΘΕΑ – ΑΛΛΙΚΑΡΝΑΣΟΣ']);
    expect(rs.first.variants, {'20031', '21018'}); // the same stops: one route
    expect(manyStarts(st, rs), isTrue);
    expect(st.stops[joinStop(rs)]!.name, 'ΚΑΤΣΑΜΠΑΣ');
    expect(rs[2].stops.length, 43);
  });

  test('Heraklion 31: three routes, joined at the bus station', () {
    final st = _st('her-lines-31.json');
    final g = directionGroups(st).single;
    final rs = lineRoutes(st, g.variants, terminus: g.to);
    expect([for (final r in rs) r.label], ['ΑΕΡΟΔΡΟΜΙΟ', 'ΛΙΜΑΝΙ', 'ΚΑΛΛΙΘΕΑ']); // «(Μ)» and «ΙΚΑ» dropped
    expect(manyStarts(st, rs), isTrue);
    expect(st.stops[joinStop(rs)]!.name, 'ΚΕΝΤΡΙΚΟΣ ΣΤΑΘΜΟΣ ΥΠΕΡΑΣΤΙΚΩΝ ΛΕΩΦΟΡΕΙΩΝ');
  });

  // UX v2 2D: a line of many routes (Heraklion 50, the school runs) gets a list, not chips or a drawing.
  test('Heraklion 50: thirteen routes, by headsign', () {
    final st = _st('her-lines-50.json');
    final rs = lineRoutes(st, st.variants.keys);
    expect(rs, hasLength(13));
    expect(rs.first.label, 'ΣΧΟΛΙΚΟ ΑΓ. ΑΙΚΑΤΕΡΙΝΗ (Μ)');
  });

  // Athens 040: two directions, each one route from one start: no chooser.
  test('Athens 040: one start per direction', () {
    final st = _st('lines-040.json');
    for (final g in directionGroups(st)) {
      expect(manyStarts(st, lineRoutes(st, g.variants, terminus: g.to)), isFalse, reason: g.to);
    }
  });

  test('two routes from one start and one name tell their way apart', () {
    const s = StopInfo(name: 'X', lat: 0, lon: 0);
    final st = LineStatic(id: 'x', stops: {for (final k in ['a', 'b', 'c', 'd', 'e']) k: StopInfo(name: k.toUpperCase(), lat: s.lat, lon: s.lon)}, variants: {
      '1': const Variant(headsign: 'ΑΛΦΑ - ΕΨΙΛΟΝ', direction: 0, shape: [], stops: ['a', 'b', 'e']),
      '2': const Variant(headsign: 'ΑΛΦΑ - ΕΨΙΛΟΝ', direction: 0, shape: [], stops: ['a', 'c', 'e']),
      '3': const Variant(headsign: 'ΔΕΛΤΑ - ΕΨΙΛΟΝ', direction: 0, shape: [], stops: ['d', 'e']),
    });
    final rs = lineRoutes(st, st.variants.keys, terminus: 'ΕΨΙΛΟΝ');
    expect([for (final r in rs) (r.label, r.via)], [('ΑΛΦΑ', 'B'), ('ΑΛΦΑ', 'C'), ('ΔΕΛΤΑ', null)]);
  });

  test('a start named as the terminus keeps its whole name once the terminus part is gone', () {
    const s = StopInfo(name: 'X', lat: 0, lon: 0);
    final st = LineStatic(id: 'x', stops: {for (final k in ['a', 'b', 'e']) k: StopInfo(name: k.toUpperCase(), lat: s.lat, lon: s.lon)}, variants: {
      '1': const Variant(headsign: 'ΑΝΩ ΙΛΙΣΙΑ - ΙΛΙΣΙΑ', direction: 0, shape: [], stops: ['a', 'e']),
      '2': const Variant(headsign: 'ΓΟΥΔΙ ΙΛΙΣΙΑ', direction: 0, shape: [], stops: ['b', 'e']),
    });
    final rs = lineRoutes(st, st.variants.keys, terminus: 'ΙΛΙΣΙΑ');
    expect([for (final r in rs) r.label], ['ΑΝΩ ΙΛΙΣΙΑ', 'ΓΟΥΔΙ']);
  });

  // UX v2 2C: a bus sits between two shown stops: the one it passed and the one it goes to.
  test('the stop window keeps the stops around each bus', () {
    final rows = stopWindow(40, focus: 20, keep: {5, 6});
    final shown = [for (final r in rows) ?r.stop];
    expect(shown, containsAll([0, 5, 6, 18, 19, 20, 24, 39]));
    expect(shown, isNot(contains(10)));
  });
}
