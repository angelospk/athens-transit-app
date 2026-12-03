// «Γυρνάς σπίτι»: the direct ways home from where the user is, and the last run of each, the one that
// goes first on top («το πρώτο από τα τελευταία»).
import 'package:athens_transit/core/go_home.dart';
import 'package:athens_transit/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

const lat0 = 38.0, lon0 = 23.7;
List<double> north(double m) => [lat0 + m / 111195, lon0];

LineStatic line(String id) => LineStatic.fromJson({
      'id': id,
      'variants': {
        'out': {'headsign': 'ΚΕΝΤΡΟ - ΠΡΟΑΣΤΙΟ', 'direction': 0, 'shape': [for (final m in [0.0, 4200.0]) north(m)], 'stops': ['a', 'b', 'c']},
      },
      'stops': {
        for (final (s, m) in [('a', 0.0), ('b', 3600.0), ('c', 4200.0)]) s: {'name': s.toUpperCase(), 'lat': north(m)[0], 'lon': north(m)[1]},
      },
    });

Map<String, dynamic> sched(List<String> deps) => {
      'directions': [
        {'direction': 0, 'headsign': 'ΠΡΟΑΣΤΙΟ', 'departures': [for (final t in deps) {'t': t}]},
      ],
    };

void main() {
  final ix = TripIndex(v: 't', s: [
    for (final (s, m) in [('A', 0.0), ('B', 3600.0), ('C', 4200.0)]) (s, north(m)[0], north(m)[1]),
  ], l: {
    '040': {'out': [0, 1, 2]},
    '209': {'out': [0, 1, 2]},
    'X': {'back': [2, 1, 0]}, // the other way: not home
  });
  final from = (north(50)[0], north(50)[1]);
  final home = (north(3650)[0], north(3650)[1]);

  test('the ways home: lines that ride from near here to near home, with where to board', () {
    final b = homeBoards(ix, from, home);
    expect(b.map((x) => x.line).toSet(), {'040', '209'});
    expect(b.first.stop, 'A');
    expect(b.first.i, 0);
  });

  test('the last runs home, the one that goes first on top; a line without a timetable is left out', () {
    final b = homeBoards(ix, from, home);
    final now = DateTime.utc(2026, 10, 29, 19); // 21:00 Athens
    final last = lastHome(b, {'040': sched(['22:00', '24:40']), '209': sched(['21:00', '23:10'])}, {'040': line('040'), '209': line('209')}, now: now);
    expect(last.map((x) => (x.line, x.atS)), [('209', 23 * 3600 + 10 * 60), ('040', 24 * 3600 + 40 * 60)]);
    expect(lastHome(b, {'040': sched(['22:00'])}, {'040': line('040'), '209': line('209')}, now: now).map((x) => x.line), ['040']);
  });

  test('already home: no ways', () {
    expect(homeBoards(ix, home, home), isEmpty);
  });

  test('the last run as a moment, from the schedule\'s own day: at 00:10 the new day\'s «24:40» is tomorrow\'s 00:40', () {
    final b = homeBoards(ix, from, home);
    final now = DateTime.utc(2026, 11, 30, 22, 10); // 00:10 Athens on 2026-12-01
    Map<String, dynamic> dated(String date) => {'date': date, ...sched(['22:00', '24:40'])};
    final st = {'040': line('040'), '209': line('209')};
    // What the backend serves after midnight: the new day.
    final fresh = lastHome(b, {'040': dated('2026-12-01')}, st, now: now);
    expect(fresh.single.at, DateTime.utc(2026, 12, 1, 22, 40)); // Wed 00:40 Athens
    // A copy cached before midnight: still yesterday's, its 24:40 is 00:40 tonight.
    final stale = lastHome(b, {'040': dated('2026-11-30')}, st, now: now);
    expect(stale.single.at, DateTime.utc(2026, 11, 30, 22, 40));
    expect(stale.single.atS, 24 * 3600 + 40 * 60);
    // Two lines, one cached copy of yesterday (24:40 = 00:40 tonight) and one new (23:10 = tomorrow evening):
    // the earliest moment first, though its seconds are the larger.
    final mixed = lastHome(b, {'040': dated('2026-11-30'), '209': {'date': '2026-12-01', ...sched(['21:00', '23:10'])}}, st, now: now);
    expect(mixed.map((x) => x.line), ['040', '209']);
  });
}
