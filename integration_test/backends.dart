// The fake backends of the scenarios and the steps they share.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures.g.dart';
import 'harness.dart';

// Athens with line 040: its static file (test/fixtures) and its buses on the line and map, seen [ageS] seconds ago.
FakeNet athens({int ageS = 20}) => FakeNet()
  ..on(
    r'/v2/alerts$',
    (_) => json({'alerts': <Object>[], 'updated_at': nowS()}),
  )
  ..on(r'/static/v1/lines\.json$', (_) => json(jsonDecode(fixtures['lines']!)))
  ..on(
    r'/static/v1/lines/040\.json$',
    (_) => json(jsonDecode(fixtures['lines-040']!)),
  )
  ..on(
    r'transit\.haroldpoi\.dev/v1/(?:lines/040|vehicles/tiles/\d+/\d+/\d+)$',
    (_) {
      final j = jsonDecode(fixtures['line-040']!) as Map<String, dynamic>;
      final now = nowS();
      j['updated_at'] = now;
      j['next_update_at'] = now + 30;
      for (final v in j['vehicles'] as List) {
        v['line'] = '040';
        v['position_at'] = now - ageS;
      }
      return json(j);
    },
  );

Future<void> openLine(WidgetTester t, String q) async {
  await beat(t);
  await t.tap(find.byType(TextField).first);
  await t.pump(const Duration(milliseconds: 500));
  await beat(t);
  await t.enterText(find.byType(TextField).first, q);
  await idle(t, const Duration(seconds: 2));
}

// A bus of the line card's stops (UX v2 2C: the buses sit among the stops, each between the stop it passed
// and the one it goes to): waits for the list, scrolls the sheet to the bus and returns its row.
Future<Finder> busRow(WidgetTester t, String id) async {
  final row = find.byKey(ValueKey('bus-$id'));
  final sheet = find
      .descendant(
        of: find.byType(CustomScrollView).last,
        matching: find.byType(Scrollable),
      )
      .first;
  await waitFor(t, sheet);
  t
      .state<ScrollableState>(sheet)
      .position
      .jumpTo(0); // from the list's head down to the bus
  await t.pump();
  await t.scrollUntilVisible(
    find.text('Στάσεις και λεωφορεία τώρα'),
    120,
    scrollable: sheet,
  );
  await t.scrollUntilVisible(row, 120, scrollable: sheet);
  // scrollUntilVisible can leave the bus underneath the line's pinned direction buttons.
  await Scrollable.ensureVisible(t.element(row), alignment: .75);
  await waitFor(t, row.hitTestable());
  return row;
}

// Scrolls the line card to [f] (a finder sees only what is on the screen) and returns it.
Future<Finder> inLineCard(WidgetTester t, Finder f) async {
  await waitFor(t, find.byType(CustomScrollView));
  await t.scrollUntilVisible(
    f,
    120,
    scrollable: find
        .descendant(
          of: find.byType(CustomScrollView).last,
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await beat(t);
  return f;
}

// Patras (citybus.gr) with line 609 and two buses on it (test/fixtures/pat-*.json, 2026-12-08): the one
// before ΟΣΕ has its run matched from the timetable (trip_guess, staseis-rt #200), the one before ΙΑΤΡΙΚΗ
// has it from its own run code. [on]: add them to another city's backend.
FakeNet patras([FakeNet? on]) => (on ?? FakeNet())
  ..on(
    r'/pat/static/v1/lines\.json$',
    (_) => json(jsonDecode(fixtures['pat-lines']!)),
  )
  ..on(
    r'/pat/static/v1/lines/609\.json$',
    (_) => json(jsonDecode(fixtures['pat-lines-609']!)),
  )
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

// Heraklion (citybus.gr), lines of several routes to one end (test/fixtures/her-*.json, 2026-12-10): 31 runs
// three (from the airport, the port, Καλλιθέα) that join at the bus station, 12 four, 50 thirteen school runs.
// Two buses on 31 from the port and one from the airport, each at the stop before its next.
FakeNet heraklion([FakeNet? on]) {
  Map<String, dynamic> st(String l) =>
      jsonDecode(fixtures['her-lines-$l']!) as Map<String, dynamic>;
  Map<String, dynamic> bus(
    Map<String, dynamic> s,
    String id,
    String variant,
    int next,
  ) {
    final stops = ((s['variants'] as Map)[variant] as Map)['stops'] as List;
    final at = (s['stops'] as Map)[stops[next - 1]] as Map;
    return {
      'id': id,
      'lat': at['lat'],
      'lon': at['lon'],
      'bearing': 0,
      'position_at': nowS() - 15,
      'variant': variant,
      'next_stop_id': stops[next],
      'speed': 5.0,
      'delay_s': null,
    };
  }

  return (on ?? FakeNet())
    ..on(
      r'/her/static/v1/lines\.json$',
      (_) => json(jsonDecode(fixtures['her-lines']!)),
    )
    ..on(
      r'/her/static/v1/lines/(12|31|50)\.json$',
      (r) => json(st(RegExp(r'/(\d+)\.json$').firstMatch(r.url.path)![1]!)),
    )
    ..on(
      r'/her/v1/lines/(12|50)$',
      (r) => json({
        'line': r.url.pathSegments.last,
        'updated_at': nowS(),
        'next_update_at': nowS() + 30,
        'vehicles': <Object>[],
      }),
    )
    ..on(r'/her/v1/lines/31$', (_) {
      final s = st('31');
      return json({
        'line': '31',
        'updated_at': nowS(),
        'next_update_at': nowS() + 30,
        'vehicles': [
          bus(s, 'h1', '23029', 13),
          bus(s, 'h2', '23029', 5),
          bus(s, 'h3', '21029', 4),
        ],
      });
    });
}
