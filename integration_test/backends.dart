// The fake backends of the scenarios and the steps they share.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures.g.dart';
import 'harness.dart';

// Athens with line 040: its static file (test/fixtures) and one bus on it, seen [ageS] seconds ago.
FakeNet athens({int ageS = 20}) => FakeNet()
  ..on(r'/static/v1/lines\.json$', (_) => json(jsonDecode(fixtures['lines']!)))
  ..on(r'/static/v1/lines/040\.json$', (_) => json(jsonDecode(fixtures['lines-040']!)))
  ..on(r'transit\.haroldpoi\.dev/v1/lines/040$', (_) {
    final j = jsonDecode(fixtures['line-040']!) as Map<String, dynamic>;
    final now = nowS();
    j['updated_at'] = now;
    j['next_update_at'] = now + 30;
    for (final v in j['vehicles'] as List) {
      v['position_at'] = now - ageS;
    }
    return json(j);
  });

Future<void> openLine(WidgetTester t, String q) async {
  await beat(t);
  await t.tap(find.text('Στάση, γραμμή ή μέρος'));
  await t.pump(const Duration(milliseconds: 500));
  await beat(t);
  await t.enterText(find.byType(TextField).first, q);
  await idle(t, const Duration(seconds: 2));
}

// Patras (citybus.gr) with line 609 and two buses on it (test/fixtures/pat-*.json, 2026-12-08): the one
// before ΟΣΕ has its run matched from the timetable (trip_guess, staseis-rt #200), the one before ΙΑΤΡΙΚΗ
// has it from its own run code. [on]: add them to another city's backend.
FakeNet patras([FakeNet? on]) => (on ?? FakeNet())
  ..on(r'/pat/static/v1/lines\.json$', (_) => json(jsonDecode(fixtures['pat-lines']!)))
  ..on(r'/pat/static/v1/lines/609\.json$', (_) => json(jsonDecode(fixtures['pat-lines-609']!)))
  ..on(r'/pat/v1/lines/609$', (_) {
    final j = jsonDecode(fixtures['pat-line-609']!) as Map<String, dynamic>;
    final now = nowS();
    j['updated_at'] = now;
    j['next_update_at'] = now + 30;
    for (final v in j['vehicles'] as List) {
      v['position_at'] = now - 15;
    }
    return json(j);
  });
