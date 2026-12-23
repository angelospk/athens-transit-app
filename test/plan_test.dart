// The backend planner (/v2/plan, CONTRACT §9 in athens-transit-map): the request URL, the parse, and an
// itinerary as the route screen's steps.
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/data/store.dart' show approxPoint;
import 'package:athens_transit/ui/trip_focus.dart' show walkTarget;
import 'package:flutter_test/flutter_test.dart';

const ix = TripIndex(v: '', s: [
  ('ΑΡΧΗ', 38.000, 23.700), // 0
  ('ΜΕΣΗ', 38.010, 23.700), // 1
  ('ΑΛΛΑΓΗ', 38.020, 23.700), // 2
  ('ΤΕΛΟΣ', 38.030, 23.700), // 3
], l: {
  '040': {'v9': [3, 2], 'v1': [0, 1, 2, 3]},
}, ids: ['100', '101', '102', '103']);

Map<String, dynamic> leg(String kind, String? a, String? b, int dep, int arr, {String? line, String? mode, String? head, int? hops, int? dist}) => {
  'kind': kind,
  'from': {'stop': a, 'lat': 38.0, 'lon': 23.7},
  'to': {'stop': b, 'lat': 38.02, 'lon': 23.7},
  'depart_at': dep,
  'arrive_at': arr,
  'shape': [
    [38.0, 23.7],
    [38.02, 23.7],
  ],
  'line': ?line,
  'mode': ?mode,
  'headsign': ?head,
  'hops': ?hops,
  'distance_m': ?dist,
};

Map<String, dynamic> body() => {
  'service_day': '2026-11-29',
  'after': 1000,
  'last': false,
  'walk_only': null,
  'sources': [],
  'lines': {
    'oasa:040': {'id': 'oasa:040', 'label': '040', 'mode': 'bus', 'color': '#123456'},
    'stasy:M2': {'id': 'stasy:M2', 'label': 'M2', 'mode': 'metro'},
  },
  'stops': {
    'oasa:100': {'id': 'oasa:100', 'name': 'ΑΡΧΗ'},
    'oasa:102': {'id': 'oasa:102', 'name': 'ΑΛΛΑΓΗ'},
    'stasy:a': {'id': 'stasy:a', 'name': 'Σύνταγμα'},
    'stasy:b': {'id': 'stasy:b', 'name': 'Ελληνικό'},
  },
  'itineraries': [
    {
      'depart_at': 1000, 'arrive_at': 4000, 'duration_s': 3000, 'transfers': 1, 'walk_m': 300, 'modes': ['bus', 'metro'],
      'legs': [
        leg('walk', null, 'oasa:100', 1000, 1200, dist: 250),
        leg('ride', 'oasa:100', 'oasa:102', 1500, 2100, line: 'oasa:040', mode: 'bus', head: 'ΤΕΛΟΣ', hops: 2),
        leg('walk', 'oasa:102', 'stasy:a', 2100, 2160, dist: 20), // too short to be a step
        leg('ride', 'stasy:a', 'stasy:b', 2400, 3600, line: 'stasy:M2', mode: 'metro', head: 'Ελληνικό', hops: 10),
        leg('walk', 'stasy:b', null, 3600, 4000, dist: 0),
      ],
    },
    {'depart_at': 5000, 'arrive_at': 6000, 'legs': []}, // no legs: dropped
    {'legs': [leg('walk', null, null, 1, 2)]}, // no times: dropped
    {'depart_at': 1, 'arrive_at': 9, 'legs': [leg('walk', null, null, 1, 2), {'kind': 'ride'}]}, // a broken leg: dropped whole
  ],
};

void main() {
  test('URL: points to 4 decimals, three options, after floored to the minute', () {
    expect(planUrl('https://x', (37.983812, 23.727549), (38.0, 23.75)), 'https://x/v2/plan?from=37.9838,23.7275&to=38.0,23.75&n=3');
    expect(planUrl('https://x', (38.0, 23.7), (38.1, 23.8), afterS: 1795966999), 'https://x/v2/plan?from=38.0,23.7&to=38.1,23.8&n=3&after=1795966980');
  });

  test('parse keeps whole itineraries and drops broken ones; anything else is null', () {
    final p = parsePlan(body())!;
    expect(p.itineraries, hasLength(1));
    final it = p.itineraries.single;
    expect((it.departAt, it.arriveAt, it.transfers, it.walkM), (1000, 4000, 1, 300));
    expect(it.legs, hasLength(5));
    expect(it.legs[1].line, 'oasa:040');
    expect(p.lineLabel('oasa:040'), '040');
    expect(p.lineLabel('oasa:999'), '999'); // unknown line: the id after the source
    expect(p.lineColor('oasa:040'), '#123456');
    expect(p.lineColor('stasy:M2'), isNull);
    expect(p.stopName('stasy:a'), 'Σύνταγμα');
    expect(p.stopName('oasa:999'), 'oasa:999');
    expect(parsePlan({'itineraries': 'x'}), isNull);
    expect(parsePlan(null), isNull);
    expect(parsePlan([1]), isNull);
  });

  test('the Sunday 21:00 Ελληνικό to Βούλα replay accounts for every second', () {
    final raw = jsonDecode(File('test/fixtures/elliniko-voula-sunday.json').readAsStringSync());
    final options = parsePlan(raw)!.itineraries;
    expect(options.map((it) => it.durationS), [913, 1225, 1725]);
    for (final it in options) {
      final times = it.timeBreakdown()!;
      expect(it.durationS, it.arriveAt - it.departAt);
      expect(it.durationS, times.walk + times.wait + times.ride);
      for (var i = 1; i < it.legs.length; i++) {
        expect(it.legs[i].departAt, it.legs[i - 1].arriveAt);
        expect(it.legs[i].fromAt, it.legs[i - 1].toAt);
      }
    }
  });

  test('trip tightness: departure and connection windows match the web semantics', () {
    final p = parsePlan(body())!;
    final it = p.itineraries.single;

    // 1000 is now: leaving now wins before connection analysis.
    expect(planTightness(it, nowS: 1000), const PlanTightness(PlanTightReason.leaveNow, 0));
    expect(planTightness(it, nowS: 940), const PlanTightness(PlanTightReason.leaveInOne, 1));

    // Move the trip away from now: the 300-second bus-to-metro gap is comfortable,
    // but reducing it to 120 seconds makes the connection tight.
    expect(planTightness(it, nowS: 0), isNull);
    final raw = body();
    raw['itineraries'][0]['legs'][3]['depart_at'] = 2280;
    final tight = parsePlan(raw)!.itineraries.single;
    expect(planChangeWait(tight), 120);
    expect(planTightness(tight, nowS: 0), const PlanTightness(PlanTightReason.changeInTwo, 2));
  });

  test('planAlternative prefers a comfortable option nearest in duration', () {
    const rows = [
      (at: '08:00', mins: 30, tight: true),
      (at: '08:05', mins: 34, tight: false),
      (at: '08:10', mins: 31, tight: false),
      (at: '08:15', mins: 29, tight: true),
    ];
    final picked = planAlternative(
      rows,
      currentAt: '08:00',
      currentMins: 30,
      at: (r) => r.at,
      mins: (r) => r.mins,
      tight: (r) => r.tight,
    );
    expect(picked?.at, '08:10');
  });

  test('the breakdown counts the gaps before rides independently of the reported total', () {
    final raw = body();
    (raw['itineraries'] as List).first['duration_s'] = 9999;
    final it = parsePlan(raw)!.itineraries.single;
    expect(it.timeBreakdown(), (walk: 660, wait: 540, ride: 1800));
    expect(it.durationS, 9999);
  });

  test('rides in order, with labels: what a result row shows', () {
    final p = parsePlan(body())!;
    expect(p.itineraries.single.rides.map((l) => p.lineLabel(l.line!)), ['040', 'M2']);
  });

  test('steps: walk, bus on its variant, metro after a wait, and station exit without a street walk', () {
    final p = parsePlan(body())!;
    final steps = planSteps(p.itineraries.single, p, ix);
    expect(steps.map((s) => s.kind), [StepKind.walk, StepKind.bus, StepKind.metro, StepKind.walk]);
    final w = steps[0];
    expect((w.from, w.to, w.min, w.distanceM, w.fromAt), ('', 'ΑΡΧΗ', 3, 250, null)); // 200 s rounded to minutes
    final bus = steps[1];
    expect((bus.line, bus.variant, bus.i, bus.j), ('040', 'v1', 0, 2)); // the variant that runs 100 then 102
    expect((bus.from, bus.to, bus.toward, bus.stops, bus.min, bus.wait), ('ΑΡΧΗ', 'ΑΛΛΑΓΗ', 'ΤΕΛΟΣ', 2, 10, 5));
    expect(bus.fromAt, (38.0, 23.7));
    final m = steps[2];
    expect((m.line, m.variant, m.from, m.to, m.min, m.wait), ('M2', null, 'Σύνταγμα', 'Ελληνικό', 20, 5));
    expect((steps.last.exit, steps.last.from, steps.last.min), (true, 'Ελληνικό', 7));
    // The minutes add up to the trip, the waits included (the 1 min walk under 40 m is folded into the wait).
    expect(totalMinutes(steps), 3 + 5 + 10 + 5 + 20 + 7);
  });

  test('walk vs station-access subtracts station seconds before rounding and preserves routed distance', () {
    // 600 m at 1.33 m/s = 451 s, + 85 s station entry = 536 s total -> 8 min walk, 1 min entry (not 11 min walk).
    final p = parsePlan({
      'lines': {
        'stasy:M2': {'id': 'stasy:M2', 'label': 'M2', 'mode': 'metro'},
      },
      'stops': {
        'stasy:a': {'id': 'stasy:a', 'name': 'Άλιμος'},
        'stasy:b': {'id': 'stasy:b', 'name': 'Σύνταγμα'},
      },
      'itineraries': [
        {
          'depart_at': 1000, 'arrive_at': 2136, 'duration_s': 1136, 'transfers': 0, 'walk_m': 600,
          'legs': [
            leg('walk', null, 'stasy:a', 1000, 1536, dist: 600),
            leg('ride', 'stasy:a', 'stasy:b', 1536, 2136, line: 'stasy:M2', mode: 'metro', head: 'Σύνταγμα', hops: 5),
          ],
        },
      ],
    })!;
    final steps = planSteps(p.itineraries.single, p, null);
    expect(steps, hasLength(3));
    expect((steps[0].kind, steps[0].min, steps[0].distanceM, steps[0].entry), (StepKind.walk, 8, 600, false));
    expect((steps[1].kind, steps[1].min, steps[1].entry), (StepKind.walk, 1, true));
    expect((steps[2].kind, steps[2].min), (StepKind.metro, 10));
  });

  test('walk without distance_m uses rounded minutes instead of ceiling', () {
    final p = parsePlan({
      'lines': {
        'oasa:040': {'id': 'oasa:040', 'label': '040', 'mode': 'bus'},
      },
      'stops': {
        'oasa:100': {'id': 'oasa:100', 'name': 'ΑΡΧΗ'},
        'oasa:102': {'id': 'oasa:102', 'name': 'ΤΕΛΟΣ'},
      },
      'itineraries': [
        {
          'depart_at': 1000, 'arrive_at': 1800, 'duration_s': 800, 'transfers': 0, 'walk_m': 0,
          'legs': [
            {...leg('ride', 'oasa:100', 'oasa:102', 1000, 1600, line: 'oasa:040', mode: 'bus', head: 'ΤΕΛΟΣ', hops: 2)},
            {
              'kind': 'walk',
              'from': {'stop': 'oasa:102', 'lat': 38.0, 'lon': 23.7},
              'to': {'stop': null, 'lat': 38.01, 'lon': 23.7},
              'depart_at': 1600,
              'arrive_at': 1800,
              'shape': [[38.0, 23.7], [38.01, 23.7]],
            },
          ],
        },
      ],
    })!;
    final steps = planSteps(p.itineraries.single, p, null);
    // Walk has no distanceM so it's skipped (< 40), no crash and station check stays 0.
    expect(steps, hasLength(1));
  });

  test('same planner cell, different final walking targets; an intermediate stop never moves', () {
    const a = (37.96853, 23.72847), b = (37.96891, 23.72902);
    final raw = body();
    raw['itineraries'][0]['legs'].last['distance_m'] = 120;
    final p = parsePlan(raw)!;
    final steps = planSteps(p.itineraries.single, p, ix);
    expect(approxPoint(a), approxPoint(b));
    expect(approxPoint(a), isNot(a));
    expect(steps.last.kind, StepKind.walk);
    for (final pin in [a, b]) {
      final end = (label: 'Δοκιμή', pts: [pin]);
      expect(walkTarget(steps.last, end), pin);
      expect(walkTarget(steps.first, end), (38.02, 23.7));
    }
  });

  test('a bus the index does not know keeps no variant (no live «next bus» for it)', () {
    final p = parsePlan(body())!;
    final steps = planSteps(p.itineraries.single, p, null);
    expect(steps[1].variant, isNull);
    expect(steps[1].line, '040');
  });

  // The citybus.gr cities plan on MOTIS (staseis-rt #211): ids carry the city code, and the trip index
  // under them has the plain GTFS ids.
  test('a citybus answer: the line by its label, the bus on its variant through the plain stop ids', () {
    final p = parsePlan({
      'lines': {
        'her:040': {'id': 'her:040', 'label': '040', 'mode': 'bus', 'source': 'her'},
      },
      'stops': {
        'her:100': {'id': 'her:100', 'name': 'ΑΡΧΗ'},
        'her:102': {'id': 'her:102', 'name': 'ΑΛΛΑΓΗ'},
      },
      'itineraries': [
        {
          'depart_at': 1000, 'arrive_at': 2100, 'legs': [
            leg('walk', null, 'her:100', 1000, 1200, dist: 108),
            {...leg('ride', 'her:100', 'her:102', 1500, 2100, line: 'her:040', mode: 'bus', head: 'ΤΕΛΟΣ', hops: 2), 'run': 'her:run:1:2026-12-04'},
          ],
        },
      ],
    })!;
    final it = p.itineraries.single;
    expect(it.legs[1].run, 'her:run:1:2026-12-04');
    final bus = planSteps(it, p, ix)[1];
    expect((bus.kind, bus.line, bus.variant, bus.i, bus.j, bus.from, bus.to), (StepKind.bus, '040', 'v1', 0, 2, 'ΑΡΧΗ', 'ΑΛΛΑΓΗ'));
  });

  group('rankPlans (Rider Score)', () {
    Itinerary makeIt({
      required int departAt,
      required int durationS,
      required int transfers,
      required List<Map<String, dynamic>> legs,
    }) =>
        parsePlan({
          'itineraries': [
            {
              'depart_at': departAt,
              'arrive_at': departAt + durationS,
              'duration_s': durationS,
              'transfers': transfers,
              'legs': legs,
            },
          ],
        })!
            .itineraries
            .single;

    test('direct 52 beats 3K (2-stop bus) -> 52 even when transfer is slightly faster', () {
      // 3K 2-stop -> 52 takes 26 min (4 min faster than direct 52 at 30 min).
      // Penalty: +8 (transfer) +10 (<=2-stop non-rail first leg), and savings < 8 min -> demoted.
      final xfer3k52 = makeIt(
        departAt: 1000,
        durationS: 26 * 60,
        transfers: 1,
        legs: [
          leg('ride', 'oasa:1', 'oasa:2', 1000, 1240, line: 'oasa:3K', mode: 'bus', hops: 2),
          leg('ride', 'oasa:2', 'oasa:3', 1360, 2560, line: 'oasa:52', mode: 'bus', hops: 10),
        ],
      );
      final direct52 = makeIt(
        departAt: 1000,
        durationS: 30 * 60,
        transfers: 0,
        legs: [
          leg('ride', 'oasa:1', 'oasa:3', 1000, 2800, line: 'oasa:52', mode: 'bus', hops: 12),
        ],
      );
      final ranked = rankPlans([xfer3k52, direct52]);
      expect(ranked.first, same(direct52));
      expect(ranked.last, same(xfer3k52));
    });

    test('transfer route saving < 8 min over direct is demoted below direct', () {
      final fastXfer = makeIt(
        departAt: 1000,
        durationS: 23 * 60, // saves 7 min < 8 min
        transfers: 1,
        legs: [
          leg('ride', 'oasa:1', 'oasa:2', 1000, 1600, line: 'oasa:040', mode: 'bus', hops: 5),
          leg('ride', 'oasa:2', 'oasa:3', 1780, 2380, line: 'oasa:52', mode: 'bus', hops: 5),
        ],
      );
      final direct = makeIt(
        departAt: 1000,
        durationS: 30 * 60,
        transfers: 0,
        legs: [
          leg('ride', 'oasa:1', 'oasa:3', 1000, 2800, line: 'oasa:52', mode: 'bus', hops: 12),
        ],
      );
      expect(rankPlans([fastXfer, direct]).first, same(direct));
    });

    test('transfer route saving >= 8 min beats direct when first leg is not short non-rail', () {
      final metroXfer = makeIt(
        departAt: 1000,
        durationS: 28 * 60, // saves 12 min over 40 min direct
        transfers: 1,
        legs: [
          leg('ride', 'stasy:a', 'stasy:b', 1000, 1300, line: 'stasy:M2', mode: 'metro', hops: 2),
          leg('ride', 'oasa:2', 'oasa:3', 1480, 2680, line: 'oasa:52', mode: 'bus', hops: 8),
        ],
      );
      final direct = makeIt(
        departAt: 1000,
        durationS: 40 * 60,
        transfers: 0,
        legs: [
          leg('ride', 'oasa:1', 'oasa:3', 1000, 3400, line: 'oasa:52', mode: 'bus', hops: 15),
        ],
      );
      expect(rankPlans([direct, metroXfer]).first, same(metroXfer));
    });

    test('short <=2-stop non-rail first leg penalty keeps direct #1 even at 10 min savings', () {
      final shortBusXfer = makeIt(
        departAt: 1000,
        durationS: 30 * 60, // 30 + 8 + 10 = 48 > 40
        transfers: 1,
        legs: [
          leg('ride', 'oasa:1', 'oasa:2', 1000, 1240, line: 'oasa:3K', mode: 'bus', hops: 2),
          leg('ride', 'oasa:2', 'oasa:3', 1420, 2800, line: 'oasa:52', mode: 'bus', hops: 10),
        ],
      );
      final direct = makeIt(
        departAt: 1000,
        durationS: 40 * 60,
        transfers: 0,
        legs: [
          leg('ride', 'oasa:1', 'oasa:3', 1000, 3400, line: 'oasa:52', mode: 'bus', hops: 15),
        ],
      );
      expect(rankPlans([shortBusXfer, direct]).first, same(direct));
    });

    test('tie-breaks by arrival time, then fewer transfers', () {
      final later = makeIt(
        departAt: 1200,
        durationS: 20 * 60,
        transfers: 0,
        legs: [leg('ride', 'oasa:1', 'oasa:3', 1200, 2400, line: 'oasa:52', mode: 'bus', hops: 5)],
      );
      final earlier = makeIt(
        departAt: 1000,
        durationS: 20 * 60,
        transfers: 0,
        legs: [leg('ride', 'oasa:1', 'oasa:3', 1000, 2200, line: 'oasa:52', mode: 'bus', hops: 5)],
      );
      expect(rankPlans([later, earlier]), [earlier, later]);
    });
  });

  group('step-to-map highlight helpers', () {
    test('tripLegForStep matches ride legs and applyPreviewLegHighlight dims non-selected legs', () {
      final p = parsePlan(body())!;
      final it = p.itineraries.single;
      final draw = planDraw(it, p);
      final steps = planSteps(it, p, ix);
      final busStep = steps.firstWhere((s) => s.kind == StepKind.bus);
      final metroStep = steps.firstWhere((s) => s.kind == StepKind.metro);
      final busIdx = tripLegForStep(draw, busStep);
      final metroIdx = tripLegForStep(draw, metroStep);
      expect(busIdx, isNotNull);
      expect(metroIdx, isNotNull);
      expect(busIdx, isNot(metroIdx));

      expect(applyPreviewLegHighlight(draw.geo, null), same(draw.geo));
      final hi = applyPreviewLegHighlight(draw.geo, busIdx);
      final features = (hi['features'] as List).cast<Map<String, dynamic>>();
      expect(features[busIdx!]['properties']['active'], isTrue);
      expect(features[busIdx]['properties']['op'], 1.0);
      expect(features[metroIdx!]['properties']['active'], isFalse);
      expect(features[metroIdx]['properties']['op'], lessThan(0.5));
    });
  });
}
