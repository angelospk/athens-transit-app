// The backend planner (/v2/plan, CONTRACT §9 in athens-transit-map): the request URL, the parse, and an
// itinerary as the route screen's steps.
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart' show AppStore, approxPoint;
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/plan_rows.dart';
import 'package:athens_transit/ui/route_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/trip_focus.dart' show walkTarget;
import 'package:athens_transit/ui/widgets.dart' show Deps, LineBadge;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const ix = TripIndex(
  v: '',
  s: [
    ('ΑΡΧΗ', 38.000, 23.700), // 0
    ('ΜΕΣΗ', 38.010, 23.700), // 1
    ('ΑΛΛΑΓΗ', 38.020, 23.700), // 2
    ('ΤΕΛΟΣ', 38.030, 23.700), // 3
  ],
  l: {
    '040': {
      'v9': [3, 2],
      'v1': [0, 1, 2, 3],
    },
  },
  ids: ['100', '101', '102', '103'],
);

Map<String, dynamic> leg(
  String kind,
  String? a,
  String? b,
  int dep,
  int arr, {
  String? line,
  String? mode,
  String? head,
  int? hops,
  int? dist,
}) => {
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
    'oasa:040': {
      'id': 'oasa:040',
      'label': '040',
      'mode': 'bus',
      'color': '#123456',
    },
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
      'depart_at': 1000,
      'arrive_at': 4000,
      'duration_s': 3000,
      'transfers': 1,
      'walk_m': 300,
      'modes': ['bus', 'metro'],
      'legs': [
        leg('walk', null, 'oasa:100', 1000, 1200, dist: 250),
        leg(
          'ride',
          'oasa:100',
          'oasa:102',
          1500,
          2100,
          line: 'oasa:040',
          mode: 'bus',
          head: 'ΤΕΛΟΣ',
          hops: 2,
        ),
        leg(
          'walk',
          'oasa:102',
          'stasy:a',
          2100,
          2160,
          dist: 20,
        ), // too short to be a step
        leg(
          'ride',
          'stasy:a',
          'stasy:b',
          2400,
          3600,
          line: 'stasy:M2',
          mode: 'metro',
          head: 'Ελληνικό',
          hops: 10,
        ),
        leg('walk', 'stasy:b', null, 3600, 4000, dist: 0),
      ],
    },
    {'depart_at': 5000, 'arrive_at': 6000, 'legs': []}, // no legs: dropped
    {
      'legs': [leg('walk', null, null, 1, 2)],
    }, // no times: dropped
    {
      'depart_at': 1,
      'arrive_at': 9,
      'legs': [
        leg('walk', null, null, 1, 2),
        {'kind': 'ride'},
      ],
    }, // a broken leg: dropped whole
  ],
};

void main() {
  test(
    'URL: points to 4 decimals, five options, after floored to the minute',
    () {
      expect(
        planUrl('https://x', (37.983812, 23.727549), (38.0, 23.75)),
        'https://x/v2/plan?from=37.9838,23.7275&to=38.0,23.75&n=5',
      );
      expect(
        planUrl('https://x', (38.0, 23.7), (38.1, 23.8), afterS: 1795966999),
        'https://x/v2/plan?from=38.0,23.7&to=38.1,23.8&n=5&after=1795966980',
      );
    },
  );

  test('parse keeps whole itineraries and drops broken ones; anything else is null', () {
    final p = parsePlan(body())!;
    expect(p.itineraries, hasLength(1));
    final it = p.itineraries.single;
    expect(
      (it.departAt, it.arriveAt, it.transfers, it.walkM),
      (1000, 4000, 1, 300),
    );
    expect(it.legs, hasLength(5));
    expect(it.legs[1].line, 'oasa:040');
    expect(p.lineLabel('oasa:040'), '040');
    expect(
      p.lineLabel('oasa:999'),
      '999',
    ); // unknown line: the id after the source
    expect(p.lineColor('oasa:040'), '#123456');
    expect(p.lineColor('stasy:M2'), isNull);
    expect(p.stopName('stasy:a'), 'Σύνταγμα');
    expect(p.stopName('oasa:999'), 'oasa:999');
    expect(p.after, 1000);
    expect(p.planner, isNull);
    final motis = parsePlan({...body(), 'planner': 'motis'})!;
    expect(motis.planner, 'motis');
    expect(motis.after, 1000);
    expect(parsePlan({'itineraries': 'x'}), isNull);
    expect(parsePlan(null), isNull);
    expect(parsePlan([1]), isNull);
  });

  test('parses official service notices and unconfirmed ride metadata', () {
    final raw = body();
    raw['service_notices'] = [
      {
        'id': 'stasy:new-year-eve-2026',
        'title': 'STASY',
        'url': 'https://stasy.example/notice',
        'cutoff_at': 1798750800,
        'modes': ['metro', 'tram'],
      },
    ];
    final rows = raw['itineraries'] as List;
    ((rows.first as Map)['legs'] as List)[3]['service_status'] = 'unconfirmed';
    ((rows.first as Map)['legs'] as List)[3]['service_notice_url'] =
        'https://stasy.example/notice';
    final parsed = parsePlan(raw)!;
    expect(parsed.serviceNotices.single.url, 'https://stasy.example/notice');
    expect(parsed.itineraries.single.rides.last.serviceStatus, 'unconfirmed');
  });

  test(
    'keeps live and missed leg markers and warns about a missed connection',
    () {
      final raw = body();
      final first = (raw['itineraries'] as List).first as Map<String, dynamic>;
      final legs = first['legs'] as List;
      (legs[1] as Map<String, dynamic>)
        ..['source'] = 'live'
        ..['missed'] = true;
      final it = parsePlan(raw)!.itineraries.single;
      expect(it.legs[1].source, 'live');
      expect(it.legs[1].live, isTrue);
      expect(it.legs[1].missed, isTrue);
      expect(
        planTightness(it, nowS: 0),
        const PlanTightness(PlanTightReason.missed, 0),
      );
    },
  );

  test(
    'the Sunday 21:00 Ελληνικό to Βούλα replay accounts for every second',
    () {
      final raw = jsonDecode(
        File('test/fixtures/elliniko-voula-sunday.json').readAsStringSync(),
      );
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
    },
  );

  test(
    'trip tightness: departure and connection windows match the web semantics',
    () {
      final p = parsePlan(body())!;
      final it = p.itineraries.single;

      // 1000 is now: leaving now wins before connection analysis.
      expect(
        planTightness(it, nowS: 1000),
        const PlanTightness(PlanTightReason.leaveNow, 0),
      );
      expect(
        planTightness(it, nowS: 940),
        const PlanTightness(PlanTightReason.leaveInOne, 1),
      );

      // Move the trip away from now: the 300-second bus-to-metro gap is comfortable,
      // but reducing it to 120 seconds makes the connection tight.
      expect(planTightness(it, nowS: 0), isNull);
      final raw = body();
      raw['itineraries'][0]['legs'][3]['depart_at'] = 2280;
      final tight = parsePlan(raw)!.itineraries.single;
      expect(planChangeWait(tight), 120);
      expect(
        planTightness(tight, nowS: 0),
        const PlanTightness(PlanTightReason.changeInTwo, 2),
      );
    },
  );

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

  test('planAlternative falls back to the closest duration when every alternative is tight', () {
    const rows = [
      (at: '08:00', mins: 30, tight: true),
      (at: '08:05', mins: 34, tight: true),
      (at: '08:10', mins: 32, tight: true),
      (at: '08:15', mins: 25, tight: true),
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
    expect(p.itineraries.single.rides.map((l) => p.lineLabel(l.line!)), [
      '040',
      'M2',
    ]);
  });

  test('steps: walk, bus on its variant, metro after a wait, and station exit without a street walk', () {
    final p = parsePlan(body())!;
    final steps = planSteps(p.itineraries.single, p, ix);
    expect(steps.map((s) => s.kind), [
      StepKind.walk,
      StepKind.bus,
      StepKind.metro,
      StepKind.walk,
    ]);
    final w = steps[0];
    expect(
      (w.from, w.to, w.min, w.distanceM, w.fromAt),
      ('', 'ΑΡΧΗ', 3, 250, null),
    ); // 200 s rounded to minutes
    final bus = steps[1];
    expect(
      (bus.line, bus.variant, bus.i, bus.j),
      ('040', 'v1', 0, 2),
    ); // the variant that runs 100 then 102
    expect(
      (bus.from, bus.to, bus.toward, bus.stops, bus.min, bus.wait),
      ('ΑΡΧΗ', 'ΑΛΛΑΓΗ', 'ΤΕΛΟΣ', 2, 10, 5),
    );
    expect(bus.fromAt, (38.0, 23.7));
    final m = steps[2];
    expect(
      (m.line, m.variant, m.from, m.to, m.min, m.wait),
      ('M2', null, 'Σύνταγμα', 'Ελληνικό', 20, 5),
    );
    expect(
      (steps.last.exit, steps.last.from, steps.last.min),
      (true, 'Ελληνικό', 7),
    );
    // The minutes add up to the trip, the waits included (the 1 min walk under 40 m is folded into the wait).
    expect(totalMinutes(steps), 3 + 5 + 10 + 5 + 20 + 7);
  });

  test('walk vs station-access subtracts station seconds before rounding and preserves routed distance', () {
    // 600 m at 1.33 m/s = 451 s, + 85 s station entry = 536 s total -> 8 min walk, 1 min entry (not 11 min walk).
    final p = parsePlan({
      'planner': 'motis',
      'lines': {
        'stasy:M2': {'id': 'stasy:M2', 'label': 'M2', 'mode': 'metro'},
      },
      'stops': {
        'stasy:a': {'id': 'stasy:a', 'name': 'Άλιμος'},
        'stasy:b': {'id': 'stasy:b', 'name': 'Σύνταγμα'},
      },
      'itineraries': [
        {
          'depart_at': 1000,
          'arrive_at': 2136,
          'duration_s': 1136,
          'transfers': 0,
          'walk_m': 600,
          'legs': [
            leg('walk', null, 'stasy:a', 1000, 1536, dist: 600),
            leg(
              'ride',
              'stasy:a',
              'stasy:b',
              1536,
              2136,
              line: 'stasy:M2',
              mode: 'metro',
              head: 'Σύνταγμα',
              hops: 5,
            ),
          ],
        },
      ],
    })!;
    final steps = planSteps(p.itineraries.single, p, null);
    expect(steps, hasLength(3));
    expect(
      (steps[0].kind, steps[0].min, steps[0].distanceM, steps[0].entry),
      (StepKind.walk, 8, 600, false),
    );
    expect(
      (steps[1].kind, steps[1].min, steps[1].entry),
      (StepKind.walk, 1, true),
    );
    expect((steps[2].kind, steps[2].min), (StepKind.metro, 10));
  });

  test('raptor (or no planner) splits station time at 1.2 m/s', () {
    for (final planner in [null, 'raptor']) {
      final p = parsePlan({
        if (planner != null) 'planner': planner,
        'lines': {
          'stasy:M2': {'id': 'stasy:M2', 'label': 'M2', 'mode': 'metro'},
        },
        'stops': {
          'stasy:a': {'id': 'stasy:a', 'name': 'Άλιμος'},
          'stasy:b': {'id': 'stasy:b', 'name': 'Σύνταγμα'},
        },
        'itineraries': [
          {
            'depart_at': 1000,
            'arrive_at': 2136,
            'duration_s': 1136,
            'transfers': 0,
            'walk_m': 600,
            'legs': [
              leg('walk', null, 'stasy:a', 1000, 1536, dist: 600),
              leg(
                'ride',
                'stasy:a',
                'stasy:b',
                1536,
                2136,
                line: 'stasy:M2',
                mode: 'metro',
                head: 'Σύνταγμα',
                hops: 5,
              ),
            ],
          },
        ],
      })!;
      final steps = planSteps(p.itineraries.single, p, null);
      // 600 m at 1.2 m/s = 500 s; the remaining 36 s is not a whole station step.
      expect(steps, hasLength(2));
      expect(
        (steps[0].kind, steps[0].min, steps[0].distanceM),
        (StepKind.walk, 9, 600),
      );
      expect(steps[1].kind, StepKind.metro);
    }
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
          'depart_at': 1000,
          'arrive_at': 1800,
          'duration_s': 800,
          'transfers': 0,
          'walk_m': 0,
          'legs': [
            {
              ...leg(
                'ride',
                'oasa:100',
                'oasa:102',
                1000,
                1600,
                line: 'oasa:040',
                mode: 'bus',
                head: 'ΤΕΛΟΣ',
                hops: 2,
              ),
            },
            {
              'kind': 'walk',
              'from': {'stop': 'oasa:102', 'lat': 38.0, 'lon': 23.7},
              'to': {'stop': null, 'lat': 38.01, 'lon': 23.7},
              'depart_at': 1600,
              'arrive_at': 1800,
              'shape': [
                [38.0, 23.7],
                [38.01, 23.7],
              ],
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
        'her:040': {
          'id': 'her:040',
          'label': '040',
          'mode': 'bus',
          'source': 'her',
        },
      },
      'stops': {
        'her:100': {'id': 'her:100', 'name': 'ΑΡΧΗ'},
        'her:102': {'id': 'her:102', 'name': 'ΑΛΛΑΓΗ'},
      },
      'itineraries': [
        {
          'depart_at': 1000,
          'arrive_at': 2100,
          'legs': [
            leg('walk', null, 'her:100', 1000, 1200, dist: 108),
            {
              ...leg(
                'ride',
                'her:100',
                'her:102',
                1500,
                2100,
                line: 'her:040',
                mode: 'bus',
                head: 'ΤΕΛΟΣ',
                hops: 2,
              ),
              'run': 'her:run:1:2026-12-04',
            },
          ],
        },
      ],
    })!;
    final it = p.itineraries.single;
    expect(it.legs[1].run, 'her:run:1:2026-12-04');
    final bus = planSteps(it, p, ix)[1];
    expect(
      (bus.kind, bus.line, bus.variant, bus.i, bus.j, bus.from, bus.to),
      (StepKind.bus, '040', 'v1', 0, 2, 'ΑΡΧΗ', 'ΑΛΛΑΓΗ'),
    );
  });

  group('rankPlans (Rider Score)', () {
    Itinerary makeIt({
      required int departAt,
      required int durationS,
      required int transfers,
      required List<Map<String, dynamic>> legs,
      int walkM = 0,
    }) => parsePlan({
      'itineraries': [
        {
          'depart_at': departAt,
          'arrive_at': departAt + durationS,
          'duration_s': durationS,
          'transfers': transfers,
          'walk_m': walkM,
          'legs': legs,
        },
      ],
    })!.itineraries.single;

    test('direct 52 beats 3K (2-stop bus) -> 52 even when transfer is slightly faster', () {
      // 3K 2-stop -> 52 takes 26 min (4 min faster than direct 52 at 30 min).
      // Penalty: +8 (transfer) +10 (<=2-stop non-rail first leg), and savings < 8 min -> demoted.
      final xfer3k52 = makeIt(
        departAt: 1000,
        durationS: 26 * 60,
        transfers: 1,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:2',
            1000,
            1240,
            line: 'oasa:3K',
            mode: 'bus',
            hops: 2,
          ),
          leg(
            'ride',
            'oasa:2',
            'oasa:3',
            1360,
            2560,
            line: 'oasa:52',
            mode: 'bus',
            hops: 10,
          ),
        ],
      );
      final direct52 = makeIt(
        departAt: 1000,
        durationS: 30 * 60,
        transfers: 0,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:3',
            1000,
            2800,
            line: 'oasa:52',
            mode: 'bus',
            hops: 12,
          ),
        ],
      );
      final ranked = rankPlans([xfer3k52, direct52]);
      expect(ranked.first, same(direct52));
      expect(ranked.last, same(xfer3k52));
    });

    test(
      'transfer route saving < 8 min over direct is demoted below direct',
      () {
        final fastXfer = makeIt(
          departAt: 1000,
          durationS: 23 * 60, // saves 7 min < 8 min
          transfers: 1,
          legs: [
            leg(
              'ride',
              'oasa:1',
              'oasa:2',
              1000,
              1600,
              line: 'oasa:040',
              mode: 'bus',
              hops: 5,
            ),
            leg(
              'ride',
              'oasa:2',
              'oasa:3',
              1780,
              2380,
              line: 'oasa:52',
              mode: 'bus',
              hops: 5,
            ),
          ],
        );
        final direct = makeIt(
          departAt: 1000,
          durationS: 30 * 60,
          transfers: 0,
          legs: [
            leg(
              'ride',
              'oasa:1',
              'oasa:3',
              1000,
              2800,
              line: 'oasa:52',
              mode: 'bus',
              hops: 12,
            ),
          ],
        );
        expect(rankPlans([fastXfer, direct]).first, same(direct));
      },
    );

    test('transfer route saving >= 8 min beats direct when first leg is not short non-rail', () {
      final metroXfer = makeIt(
        departAt: 1000,
        durationS: 28 * 60, // saves 12 min over 40 min direct
        transfers: 1,
        legs: [
          leg(
            'ride',
            'stasy:a',
            'stasy:b',
            1000,
            1300,
            line: 'stasy:M2',
            mode: 'metro',
            hops: 2,
          ),
          leg(
            'ride',
            'oasa:2',
            'oasa:3',
            1480,
            2680,
            line: 'oasa:52',
            mode: 'bus',
            hops: 8,
          ),
        ],
      );
      final direct = makeIt(
        departAt: 1000,
        durationS: 40 * 60,
        transfers: 0,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:3',
            1000,
            3400,
            line: 'oasa:52',
            mode: 'bus',
            hops: 15,
          ),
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
          leg(
            'ride',
            'oasa:1',
            'oasa:2',
            1000,
            1240,
            line: 'oasa:3K',
            mode: 'bus',
            hops: 2,
          ),
          leg(
            'ride',
            'oasa:2',
            'oasa:3',
            1420,
            2800,
            line: 'oasa:52',
            mode: 'bus',
            hops: 10,
          ),
        ],
      );
      final direct = makeIt(
        departAt: 1000,
        durationS: 40 * 60,
        transfers: 0,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:3',
            1000,
            3400,
            line: 'oasa:52',
            mode: 'bus',
            hops: 15,
          ),
        ],
      );
      expect(rankPlans([shortBusXfer, direct]).first, same(direct));
    });

    test('tie-breaks by arrival time, then fewer transfers', () {
      final later = makeIt(
        departAt: 1200,
        durationS: 20 * 60,
        transfers: 0,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:3',
            1200,
            2400,
            line: 'oasa:52',
            mode: 'bus',
            hops: 5,
          ),
        ],
      );
      final earlier = makeIt(
        departAt: 1000,
        durationS: 20 * 60,
        transfers: 0,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:3',
            1000,
            2200,
            line: 'oasa:52',
            mode: 'bus',
            hops: 5,
          ),
        ],
      );
      expect(rankPlans([later, earlier]), [earlier, later]);
    });

    test('charges the wait for a later departure', () {
      final later = makeIt(
        departAt: 1800,
        durationS: 500,
        transfers: 0,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:3',
            1800,
            2300,
            line: 'oasa:52',
            mode: 'bus',
            hops: 5,
          ),
        ],
      );
      final earlier = makeIt(
        departAt: 1000,
        durationS: 1200,
        transfers: 0,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:3',
            1000,
            2200,
            line: 'oasa:52',
            mode: 'bus',
            hops: 5,
          ),
        ],
      );
      expect(rankPlans([later, earlier]).first, same(earlier));
    });

    test('prefers a close route with less walking', () {
      final longWalk = makeIt(
        departAt: 1000,
        durationS: 30 * 60,
        transfers: 0,
        walkM: 1400,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:3',
            1000,
            2800,
            line: 'oasa:long',
            mode: 'bus',
            hops: 12,
          ),
        ],
      );
      final shortWalk = makeIt(
        departAt: 1000,
        durationS: 32 * 60,
        transfers: 0,
        walkM: 650,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:3',
            1000,
            2920,
            line: 'oasa:short',
            mode: 'bus',
            hops: 12,
          ),
        ],
      );
      expect(
        rankPlans([longWalk, shortWalk]).first.legs.first.line,
        'oasa:short',
      );
    });

    test(
      'a direct bus leaving much later does not beat a transfer leaving now',
      () {
        final xfer = makeIt(
          departAt: 1000,
          durationS:
              29 *
              60, // direct arrives 51 min later: not a small-saving transfer
          transfers: 1,
          legs: [
            leg(
              'ride',
              'oasa:1',
              'oasa:2',
              1000,
              1600,
              line: 'oasa:040',
              mode: 'bus',
              hops: 5,
            ),
            leg(
              'ride',
              'oasa:2',
              'oasa:3',
              1780,
              2740,
              line: 'oasa:52',
              mode: 'bus',
              hops: 5,
            ),
          ],
        );
        final directLater = makeIt(
          departAt: 1000 + 50 * 60,
          durationS: 30 * 60,
          transfers: 0,
          legs: [
            leg(
              'ride',
              'oasa:1',
              'oasa:3',
              1000 + 50 * 60,
              1000 + 80 * 60,
              line: 'oasa:52',
              mode: 'bus',
              hops: 12,
            ),
          ],
        );
        expect(rankPlans([directLater, xfer]).first, same(xfer));
      },
    );

    test('exactly 8 min saving is still penalized and zero hops is not a short leg', () {
      final xfer8 = makeIt(
        departAt: 1000,
        durationS: 22 * 60,
        transfers: 1,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:2',
            1000,
            1300,
            line: 'oasa:040',
            mode: 'bus',
            hops: 5,
          ),
          leg(
            'ride',
            'oasa:2',
            'oasa:3',
            1400,
            2320,
            line: 'oasa:52',
            mode: 'bus',
            hops: 5,
          ),
        ],
      );
      final direct = makeIt(
        departAt: 1000,
        durationS: 30 * 60,
        transfers: 0,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:3',
            1000,
            2800,
            line: 'oasa:52',
            mode: 'bus',
            hops: 12,
          ),
        ],
      );
      expect(rankPlans([xfer8, direct]).first, same(direct));

      final zeroHops = makeIt(
        departAt: 1000,
        durationS: 30 * 60,
        transfers: 1,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:2',
            1000,
            1240,
            line: 'oasa:3K',
            mode: 'bus',
            hops: 0,
          ),
          leg(
            'ride',
            'oasa:2',
            'oasa:3',
            1420,
            2800,
            line: 'oasa:52',
            mode: 'bus',
            hops: 10,
          ),
        ],
      );
      final direct40 = makeIt(
        departAt: 1000,
        durationS: 40 * 60,
        transfers: 0,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:3',
            1000,
            3400,
            line: 'oasa:52',
            mode: 'bus',
            hops: 15,
          ),
        ],
      );
      expect(rankPlans([zeroHops, direct40]).first, same(zeroHops));
    });

    test('small-saving transfer stays below direct after live adjustments; 8 min demoted, 9 min kept', () {
      final direct = makeIt(
        departAt: 1000,
        durationS: 30 * 60,
        transfers: 0,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:3',
            1000,
            2800,
            line: 'oasa:52',
            mode: 'bus',
            hops: 12,
          ),
        ],
      );
      final exact8 = makeIt(
        departAt: 1000,
        durationS: 22 * 60,
        transfers: 1,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:2',
            1000,
            1300,
            line: 'oasa:040',
            mode: 'bus',
            hops: 5,
          ),
          leg(
            'ride',
            'oasa:2',
            'oasa:3',
            1400,
            2320,
            line: 'oasa:52',
            mode: 'bus',
            hops: 5,
          ),
        ],
      );
      final save9 = makeIt(
        departAt: 1000,
        durationS: 21 * 60,
        transfers: 1,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:2',
            1000,
            1300,
            line: 'oasa:040',
            mode: 'bus',
            hops: 5,
          ),
          leg(
            'ride',
            'oasa:2',
            'oasa:3',
            1400,
            2260,
            line: 'oasa:52',
            mode: 'bus',
            hops: 5,
          ),
        ],
      );
      double directDelay(Itinerary it) => it.transfers == 0 ? 12 : 0;
      expect(
        rankPlans([exact8, direct], extraMinutes: directDelay).first,
        same(direct),
      );
      expect(
        rankPlans([direct, exact8], extraMinutes: directDelay).first,
        same(direct),
      );
      expect(
        rankPlans([save9, direct], extraMinutes: directDelay).first,
        same(save9),
      );
    });

    test('a direct bus leaving 12 min later does not beat a transfer arriving 13 min earlier', () {
      final direct = makeIt(
        departAt: 1000 + 12 * 60,
        durationS: 30 * 60,
        transfers: 0,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:3',
            1000 + 12 * 60,
            1000 + 42 * 60,
            line: 'oasa:52',
            mode: 'bus',
            hops: 12,
          ),
        ],
      );
      final xfer = makeIt(
        departAt: 1000,
        durationS: 29 * 60,
        transfers: 1,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:2',
            1000,
            1600,
            line: 'oasa:040',
            mode: 'bus',
            hops: 5,
          ),
          leg(
            'ride',
            'oasa:2',
            'oasa:3',
            1780,
            2740,
            line: 'oasa:52',
            mode: 'bus',
            hops: 5,
          ),
        ],
      );
      expect(rankPlans([direct, xfer]).first, same(xfer));
    });

    test('a direct bus leaving much later does not demote a transfer arriving well before it', () {
      final directLater = makeIt(
        departAt: 1000 + 50 * 60,
        durationS: 40 * 60,
        transfers: 0,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:3',
            1000 + 50 * 60,
            1000 + 90 * 60,
            line: 'oasa:52',
            mode: 'bus',
            hops: 12,
          ),
        ],
      );
      final xfer = makeIt(
        departAt: 1000,
        durationS: 35 * 60,
        transfers: 1,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:2',
            1000,
            1600,
            line: 'oasa:040',
            mode: 'bus',
            hops: 5,
          ),
          leg(
            'ride',
            'oasa:2',
            'oasa:3',
            1800,
            3100,
            line: 'oasa:52',
            mode: 'bus',
            hops: 5,
          ),
        ],
      );
      expect(
        rankPlans([
          directLater,
          xfer,
        ], extraMinutes: (it) => it.transfers > 0 ? -10000 : 0).first,
        same(xfer),
      );
    });

    test('a missed direct route does not keep a working transfer below it', () {
      final missedDirect = makeIt(
        departAt: 1000,
        durationS: 30 * 60,
        transfers: 0,
        legs: [
          {
            ...leg(
              'ride',
              'oasa:1',
              'oasa:3',
              1000,
              2800,
              line: 'oasa:52',
              mode: 'bus',
              hops: 12,
            ),
            'missed': true,
          },
        ],
      );
      final workingXfer = makeIt(
        departAt: 1000,
        durationS: 22 * 60,
        transfers: 1,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:2',
            1000,
            1300,
            line: 'oasa:040',
            mode: 'bus',
            hops: 5,
          ),
          leg(
            'ride',
            'oasa:2',
            'oasa:3',
            1400,
            2320,
            line: 'oasa:52',
            mode: 'bus',
            hops: 5,
          ),
        ],
      );
      expect(
        rankPlans([
          missedDirect,
          workingXfer,
        ], extraMinutes: (it) => it.legs.any((l) => l.missed) ? 15 : 0).first,
        same(workingXfer),
      );
    });

    test('a working direct is the anchor; a missed direct is demoted below working options', () {
      final viableDirect = makeIt(
        departAt: 1000,
        durationS: 30 * 60,
        transfers: 0,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:3',
            1000,
            2800,
            line: 'oasa:52',
            mode: 'bus',
            hops: 12,
          ),
        ],
      );
      final missedDirect = makeIt(
        departAt: 1000,
        durationS: 28 * 60,
        transfers: 0,
        legs: [
          {
            ...leg(
              'ride',
              'oasa:1',
              'oasa:4',
              1000,
              2680,
              line: 'oasa:040',
              mode: 'bus',
              hops: 12,
            ),
            'missed': true,
          },
        ],
      );
      final workingXfer = makeIt(
        departAt: 1000,
        durationS: 25 * 60,
        transfers: 1,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:2',
            1000,
            1300,
            line: 'oasa:040',
            mode: 'bus',
            hops: 5,
          ),
          leg(
            'ride',
            'oasa:2',
            'oasa:3',
            1400,
            2500,
            line: 'oasa:52',
            mode: 'bus',
            hops: 5,
          ),
        ],
      );
      final ranked = rankPlans(
        [missedDirect, workingXfer, viableDirect],
        extraMinutes: (it) => it.legs.any((l) => l.missed)
            ? 27
            : it.transfers == 0
            ? 12
            : 24,
      );
      expect(ranked[0], same(viableDirect));
      expect(ranked[1], same(workingXfer));
      expect(ranked[2], same(missedDirect));
    });

    test('a missed connection in a transfer is below working options', () {
      final viableDirect = makeIt(
        departAt: 1000,
        durationS: 30 * 60,
        transfers: 0,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:3',
            1000,
            2800,
            line: 'oasa:52',
            mode: 'bus',
            hops: 12,
          ),
        ],
      );
      final workingXfer = makeIt(
        departAt: 1000,
        durationS: 25 * 60,
        transfers: 1,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:2',
            1000,
            1300,
            line: 'oasa:040',
            mode: 'bus',
            hops: 5,
          ),
          leg(
            'ride',
            'oasa:2',
            'oasa:3',
            1400,
            2500,
            line: 'oasa:52',
            mode: 'bus',
            hops: 5,
          ),
        ],
      );
      final missedXfer = makeIt(
        departAt: 1000,
        durationS: 20 * 60,
        transfers: 1,
        legs: [
          leg(
            'ride',
            'oasa:1',
            'oasa:5',
            1000,
            1500,
            line: 'oasa:040',
            mode: 'bus',
            hops: 5,
          ),
          {
            ...leg(
              'ride',
              'oasa:5',
              'oasa:3',
              1500,
              2200,
              line: 'oasa:52',
              mode: 'bus',
              hops: 5,
            ),
            'missed': true,
          },
        ],
      );
      final ranked = rankPlans([
        missedXfer,
        workingXfer,
        viableDirect,
      ], extraMinutes: (it) => it.legs.any((l) => l.missed) ? 15 : 0);
      expect(ranked[0], same(viableDirect));
      expect(ranked[1], same(workingXfer));
      expect(ranked[2], same(missedXfer));
    });
  });

  group('alt_lines & groupCorridorPlans', () {
    Map<String, dynamic> customLeg(
      String kind,
      String? a,
      String? b,
      int dep,
      int arr, {
      required (double, double) fromAt,
      required (double, double) toAt,
      String? line,
      String? mode,
      String? head,
      int? hops,
      int? dist,
      List<String>? altLines,
      String? serviceStatus,
      String? serviceNoticeUrl,
    }) => {
      'kind': kind,
      'from': {'stop': a, 'lat': fromAt.$1, 'lon': fromAt.$2},
      'to': {'stop': b, 'lat': toAt.$1, 'lon': toAt.$2},
      'depart_at': dep,
      'arrive_at': arr,
      'shape': [
        [fromAt.$1, fromAt.$2],
        [toAt.$1, toAt.$2],
      ],
      'line': ?line,
      'mode': ?mode,
      'headsign': ?head,
      'hops': ?hops,
      'distance_m': ?dist,
      'alt_lines': ?altLines,
      'service_status': ?serviceStatus,
      'service_notice_url': ?serviceNoticeUrl,
    };

    Itinerary makePlan({
      required int departAt,
      required int durationS,
      required int transfers,
      required List<Map<String, dynamic>> legs,
    }) => parsePlan({
      'itineraries': [
        {
          'depart_at': departAt,
          'arrive_at': departAt + durationS,
          'duration_s': durationS,
          'transfers': transfers,
          'legs': legs,
        },
      ],
    })!.itineraries.single;

    test('parses alt_lines, deduplicates, excludes primary, and defaults to empty when omitted', () {
      final p = parsePlan({
        'lines': {
          'oasa:040': {'id': 'oasa:040', 'label': '040', 'mode': 'bus'},
          'oasa:A2': {'id': 'oasa:A2', 'label': 'Α2', 'mode': 'bus'},
          'oasa:B2': {'id': 'oasa:B2', 'label': 'Β2', 'mode': 'bus'},
        },
        'stops': {
          'oasa:100': {'id': 'oasa:100', 'name': 'ΣΥΝΤΑΓΜΑ'},
          'oasa:102': {'id': 'oasa:102', 'name': 'ΠΕΙΡΑΙΑΣ'},
        },
        'itineraries': [
          {
            'depart_at': 1000,
            'arrive_at': 2800,
            'duration_s': 1800,
            'transfers': 0,
            'legs': [
              customLeg(
                'ride',
                'oasa:100',
                'oasa:102',
                1000,
                2800,
                fromAt: (37.9755, 23.7348),
                toAt: (37.9475, 23.6425),
                line: 'oasa:040',
                mode: 'bus',
                head: 'ΠΕΙΡΑΙΑΣ',
                hops: 10,
                altLines: ['oasa:040', 'oasa:A2', 'oasa:B2', 'oasa:A2', ''],
              ),
              customLeg(
                'walk',
                'oasa:102',
                null,
                2800,
                2900,
                fromAt: (37.9475, 23.6425),
                toAt: (37.9480, 23.6430),
                dist: 80,
              ),
            ],
          },
        ],
      })!;
      final it = p.itineraries.single;
      expect(it.legs[0].altLines, ['oasa:A2', 'oasa:B2']);
      expect(it.legs[1].altLines, isEmpty);
      final steps = planSteps(it, p, null);
      expect(steps.first.altLines, ['Α2', 'Β2']);
    });

    test(
      'groups 040 + Α2 + Β2 from same stop into 1 card, leaving room for Metro',
      () {
        const start = (37.9755, 23.7348);
        const end = (37.9475, 23.6425);
        final response = PlanResponse(
          itineraries: const [],
          lines: {
            'oasa:040': {'id': 'oasa:040', 'label': '040', 'mode': 'bus'},
            'oasa:A2': {'id': 'oasa:A2', 'label': 'Α2', 'mode': 'bus'},
            'oasa:B2': {'id': 'oasa:B2', 'label': 'Β2', 'mode': 'bus'},
            'stasy:M1': {
              'id': 'stasy:M1',
              'label': 'M1',
              'mode': 'metro',
              'color': '#008000',
              'text_color': '#FFFFFF',
            },
          },
          stops: {
            'oasa:100': {'id': 'oasa:100', 'name': 'ΣΥΝΤΑΓΜΑ'},
            'oasa:102': {'id': 'oasa:102', 'name': 'ΦΑΛΗΡΟ'},
            'stasy:m1a': {'id': 'stasy:m1a', 'name': 'Ομόνοια'},
            'stasy:m1b': {'id': 'stasy:m1b', 'name': 'Φάληρο'},
          },
        );
        final busB2 = makePlan(
          departAt: 1200,
          durationS: 32 * 60,
          transfers: 0,
          legs: [
            customLeg(
              'ride',
              'oasa:100',
              'oasa:102',
              1200,
              1200 + 32 * 60,
              fromAt: start,
              toAt: end,
              line: 'oasa:B2',
              mode: 'bus',
              head: 'ΒΟΥΛΑ',
              hops: 12,
            ),
          ],
        );
        final bus040 = makePlan(
          departAt: 1000,
          durationS: 30 * 60,
          transfers: 0,
          legs: [
            customLeg(
              'ride',
              'oasa:100',
              'oasa:102',
              1000,
              1000 + 30 * 60,
              fromAt: start,
              toAt: end,
              line: 'oasa:040',
              mode: 'bus',
              head: 'ΠΕΙΡΑΙΑΣ',
              hops: 12,
            ),
          ],
        );
        final busA2 = makePlan(
          departAt: 1100,
          durationS: 31 * 60,
          transfers: 0,
          legs: [
            customLeg(
              'ride',
              'oasa:100',
              'oasa:102',
              1100,
              1100 + 31 * 60,
              fromAt: start,
              toAt: end,
              line: 'oasa:A2',
              mode: 'bus',
              head: 'ΒΟΥΛΑ',
              hops: 12,
            ),
          ],
        );
        final metro = makePlan(
          departAt: 1050,
          durationS: 35 * 60,
          transfers: 0,
          legs: [
            customLeg(
              'ride',
              'stasy:m1a',
              'stasy:m1b',
              1050,
              1050 + 35 * 60,
              fromAt: start,
              toAt: end,
              line: 'stasy:M1',
              mode: 'metro',
              head: 'Πειραιάς',
              hops: 8,
            ),
          ],
        );

        final ranked = rankPlans([
          busB2,
          metro,
          busA2,
          bus040,
        ], response: response);
        expect(ranked, hasLength(2));
        expect(ranked[0].rides.single.line, 'oasa:040');
        expect(ranked[0].rides.single.altLines, ['oasa:A2', 'oasa:B2']);
        expect(ranked[1].rides.single.line, 'stasy:M1');
        expect(ranked[1].rides.single.altLines, isEmpty);
      },
    );

    test('requires exact stop IDs and rejects duration diff > 300 s', () {
      const a = (37.9755, 23.7348);
      const near = (37.9759, 23.7348); // ~44 m north, different stop ID
      const dest = (37.9475, 23.6425);

      final base = makePlan(
        departAt: 1000,
        durationS: 1800,
        transfers: 0,
        legs: [
          customLeg(
            'ride',
            'oasa:1',
            'oasa:2',
            1000,
            2800,
            fromAt: a,
            toAt: dest,
            line: 'oasa:040',
            mode: 'bus',
          ),
        ],
      );
      final sameStopAtLimit = makePlan(
        departAt: 1060,
        durationS: 1800 + 300, // exactly +5 min at exact same stop: grouped
        transfers: 0,
        legs: [
          customLeg(
            'ride',
            'oasa:1',
            'oasa:2',
            1060,
            1060 + 2100,
            fromAt: a,
            toAt: dest,
            line: 'oasa:A2',
            mode: 'bus',
          ),
        ],
      );
      final diffStopNear = makePlan(
        departAt: 1060,
        durationS: 1800,
        transfers: 0,
        legs: [
          customLeg(
            'ride',
            'oasa:9',
            'oasa:2',
            1060,
            2860,
            fromAt: near,
            toAt: dest,
            line: 'oasa:B2',
            mode: 'bus',
          ),
        ],
      );
      final tooSlow = makePlan(
        departAt: 1060,
        durationS: 1800 + 301, // > 5 min: separate
        transfers: 0,
        legs: [
          customLeg(
            'ride',
            'oasa:1',
            'oasa:2',
            1060,
            1060 + 2101,
            fromAt: a,
            toAt: dest,
            line: 'oasa:X95',
            mode: 'bus',
          ),
        ],
      );

      final grouped = groupCorridorPlans([
        sameStopAtLimit,
        base,
        diffStopNear,
        tooSlow,
      ]);
      expect(grouped, hasLength(3));
      expect(grouped[0].rides.single.line, 'oasa:040');
      expect(grouped[0].rides.single.altLines, ['oasa:A2']);
      expect(grouped[1].rides.single.line, 'oasa:B2');
      expect(grouped[2].rides.single.line, 'oasa:X95');
    });

    test('preserves backend alt_lines and merges differing secondary legs', () {
      const a = (37.9755, 23.7348);
      const b = (37.9475, 23.6425);
      final primary = makePlan(
        departAt: 1000,
        durationS: 1800,
        transfers: 0,
        legs: [
          customLeg(
            'ride',
            'oasa:1',
            'oasa:2',
            1000,
            2800,
            fromAt: a,
            toAt: b,
            line: 'oasa:040',
            mode: 'bus',
            altLines: ['oasa:A2'],
          ),
        ],
      );
      final secondary = makePlan(
        departAt: 1060,
        durationS: 1860,
        transfers: 0,
        legs: [
          customLeg(
            'ride',
            'oasa:1',
            'oasa:2',
            1060,
            2920,
            fromAt: a,
            toAt: b,
            line: 'oasa:B2',
            mode: 'bus',
            altLines: ['oasa:A2', 'oasa:040', 'oasa:E14'],
          ),
        ],
      );
      final grouped = groupCorridorPlans([secondary, primary]);
      expect(grouped, hasLength(1));
      expect(grouped.single.rides.single.line, 'oasa:040');
      expect(grouped.single.rides.single.altLines, [
        'oasa:A2',
        'oasa:B2',
        'oasa:E14',
      ]);
    });

    testWidgets(
      'renders grouped LineBadges and first-to-arrive cue in PlanRow and RouteScreen',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final store = AppStore(await SharedPreferences.getInstance());
        final api = Api(
          client: MockClient((_) async => http.Response('{}', 404)),
        );
        final nowS =
            DateTime.utc(2026, 12, 23, 10, 0).millisecondsSinceEpoch ~/ 1000;
        final live = LiveHub(api, clockMs: () => nowS * 1000);
        final response = parsePlan({
          'lines': {
            'oasa:040': {'id': 'oasa:040', 'label': '040', 'mode': 'bus'},
            'oasa:A2': {'id': 'oasa:A2', 'label': 'Α2', 'mode': 'bus'},
            'oasa:B2': {'id': 'oasa:B2', 'label': 'Β2', 'mode': 'bus'},
            'oasa:E14': {'id': 'oasa:E14', 'label': 'Ε14', 'mode': 'bus'},
          },
          'stops': {
            'oasa:100': {'id': 'oasa:100', 'name': 'ΣΥΝΤΑΓΜΑ'},
            'oasa:102': {'id': 'oasa:102', 'name': 'ΦΑΛΗΡΟ'},
          },
          'itineraries': [
            {
              'depart_at': nowS + 600,
              'arrive_at': nowS + 2400,
              'duration_s': 1800,
              'transfers': 0,
              'walk_m': 0,
              'legs': [
                customLeg(
                  'ride',
                  'oasa:100',
                  'oasa:102',
                  nowS + 600,
                  nowS + 2400,
                  fromAt: (37.9755, 23.7348),
                  toAt: (37.9475, 23.6425),
                  line: 'oasa:040',
                  mode: 'bus',
                  head: 'ΠΕΙΡΑΙΑΣ',
                  hops: 10,
                  altLines: ['oasa:A2', 'oasa:B2'],
                  serviceStatus: 'unconfirmed',
                  serviceNoticeUrl: 'https://stasy.gr/notice',
                ),
              ],
            },
            {
              'depart_at': nowS + 600,
              'arrive_at': nowS + 2400,
              'duration_s': 1800,
              'transfers': 0,
              'walk_m': 0,
              'legs': [
                customLeg(
                  'ride',
                  'oasa:100',
                  'oasa:102',
                  nowS + 600,
                  nowS + 2400,
                  fromAt: (37.9755, 23.7348),
                  toAt: (37.9475, 23.6425),
                  line: 'oasa:040',
                  mode: 'bus',
                  head: 'ΠΕΙΡΑΙΑΣ',
                  hops: 10,
                  altLines: ['oasa:A2', 'oasa:B2', 'oasa:E14'],
                ),
              ],
            },
          ],
        })!;
        final it = response.itineraries.first;
        final itFour = response.itineraries.last;
        final steps = planSteps(it, response, null);

        Widget wrap(Widget child, Locale locale) => Deps(
          api: api,
          live: live,
          store: store,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            locale: locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Scaffold(body: child),
          ),
        );

        // Greek PlanRow with 3 lines (040, Α2, Β2)
        await tester.pumpWidget(
          wrap(
            PlanRow(it: it, r: response, ix: null, now: false, onTap: () {}),
            const Locale('el'),
          ),
        );
        await tester.pump();
        expect(find.widgetWithText(LineBadge, '040'), findsOneWidget);
        expect(find.widgetWithText(LineBadge, 'Α2'), findsOneWidget);
        expect(find.widgetWithText(LineBadge, 'Β2'), findsOneWidget);
        expect(find.text('όποιο έρθει πρώτο'), findsOneWidget);
        expect(find.text('μη επιβεβαιωμένη'), findsOneWidget);

        // Caps at 3 badges and shows +1 when a 4th line shares the corridor
        await tester.pumpWidget(
          wrap(
            PlanRow(
              it: itFour,
              r: response,
              ix: null,
              now: false,
              onTap: () {},
            ),
            const Locale('en'),
          ),
        );
        await tester.pump();
        expect(find.widgetWithText(LineBadge, '040'), findsOneWidget);
        expect(find.widgetWithText(LineBadge, 'Α2'), findsOneWidget);
        expect(find.widgetWithText(LineBadge, 'Β2'), findsOneWidget);
        expect(find.widgetWithText(LineBadge, 'Ε14'), findsNothing);
        expect(find.text('+1'), findsOneWidget);
        expect(find.text('first to arrive'), findsOneWidget);

        // English RouteScreen
        await tester.pumpWidget(
          wrap(
            RouteScreen(
              ix: ix,
              steps: steps,
              from: (label: 'Σύνταγμα', pts: [(37.9755, 23.7348)]),
              to: (label: 'Φάληρο', pts: [(37.9475, 23.6425)]),
              live: false,
              timed: (
                depart: DateTime.fromMillisecondsSinceEpoch(
                  it.departAt * 1000,
                  isUtc: true,
                ),
                arrive: DateTime.fromMillisecondsSinceEpoch(
                  it.arriveAt * 1000,
                  isUtc: true,
                ),
              ),
              itinerary: it,
              planResponse: response,
            ),
            const Locale('en'),
          ),
        );
        await tester.pump();
        expect(find.widgetWithText(LineBadge, '040'), findsOneWidget);
        expect(find.widgetWithText(LineBadge, 'Α2'), findsOneWidget);
        expect(find.widgetWithText(LineBadge, 'Β2'), findsOneWidget);
        expect(find.text('first to arrive'), findsOneWidget);
        expect(find.text('unconfirmed'), findsOneWidget);
      },
    );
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
