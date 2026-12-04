// The watch apps' city lists are generated from lib/core/city.dart (tool/gen_watch_cities.dart): they must
// not drift from the phone's list.

import 'dart:io';

import 'package:athens_transit/core/city.dart';
import 'package:flutter_test/flutter_test.dart';

import '../tool/gen_watch_cities.dart';

void main() {
  final specs = parseCities(File('lib/core/city.dart').readAsStringSync());

  test('the generator reads every phone city, in the phone order, with the phone API and stop index', () {
    expect([for (final s in specs) s.id], [for (final c in City.values) c.id]);
    for (final (i, c) in City.values.indexed) {
      final s = specs[i];
      expect(s.api, c.api, reason: c.id);
      expect(s.nameEl, c.name, reason: c.id);
      expect(s.nameEn, c.nameEn, reason: c.id);
      expect(double.parse(s.s), c.box.s, reason: c.id);
      expect(double.parse(s.w), c.box.w, reason: c.id);
      expect(double.parse(s.n), c.box.n, reason: c.id);
      expect(double.parse(s.e), c.box.e, reason: c.id);
      expect(double.parse(s.lat), c.centre.$1, reason: c.id);
      expect(double.parse(s.lon), c.centre.$2, reason: c.id);
      // Athens: the watch reads the stop index from the web host, not from the phone's `tripsUrl`.
      if (c != City.athens) expect(s.trips, c.trips, reason: c.id);
    }
  });

  test('the Wear OS and Apple Watch lists are what the generator writes: run `dart run tool/gen_watch_cities.dart`', () {
    for (final (path, block) in [(kotlinPath, kotlinBlock(specs)), (swiftPath, swiftBlock(specs))]) {
      final text = File(path).readAsStringSync();
      expect(replaceBlock(text, block), text, reason: '$path differs from lib/core/city.dart');
    }
  });
}
