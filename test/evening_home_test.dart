import 'dart:convert';

import 'package:athens_transit/background/service.dart';
import 'package:athens_transit/core/evening_plan.dart';
import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/go_home_card.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'evening_fixture.dart';

void main() {
  test(
    'live run, leading walk, remaining transfer time and a distinct backup',
    () {
      const now = 1000000;
      final p = parsePlan(eveningFixture(now))!;
      final options = eveningOptions(
        [p],
        {'oasa:1': parseBoardings(eveningBoard(now + 570))},
      );
      final first = options.first;
      expect(first.leaveAt, now + 450);
      expect(first.live, isTrue);
      expect(first.canCatch(now), isTrue);
      expect(first.adjusted.rides.first.departAt, now + 570);
      expect(first.adjusted.rides[1].departAt, first.trip.rides[1].departAt);
      expect(planChangeSlacks(first.adjusted), [90]);
      expect(eveningBackup(first, options)?.first.run, 'later');
      expect(eveningBackup(first, [first]), isNull);
      expect(
        planDraw(
          first.adjusted,
          p,
          firstVehicle: first.boarding?.vehicle,
        ).firstVehicle?.id,
        'oasa:vehicle:42',
      );

      final late = eveningOptions(
        [p],
        {'oasa:1': parseBoardings(eveningBoard(now + 670))},
      ).first;
      expect(
        late.canCatch(now),
        isFalse,
        reason: '70 seconds late uses up the 60-second transfer',
      );
      final absent = eveningOptions(
        [p],
        {'oasa:1': parseBoardings(eveningBoard(now + 570, missing: true))},
        previous: options,
      );
      expect(absent.where((o) => o.canCatch(now)).single.first.run, 'later');
      final offline = eveningOptions([p], {'oasa:1': null}, previous: options);
      expect(offline.first.leaveAt, now + 480);
      expect(offline.first.live, isFalse);
    },
  );

  test(
    'boarding history survives a failed board across an onward-leg replan',
    () {
      const now = 1000000;
      final p = parsePlan(eveningFixture(now))!;
      final options = eveningOptions(
        [p],
        {'oasa:1': parseBoardings(eveningBoard(now + 570))},
      );
      final offline = eveningOptions([p], {'oasa:1': null}, previous: options);
      expect(offline.first.live, isFalse);
      final emptyAfter = eveningOptions(
        [p],
        {'oasa:1': const []},
        previous: offline,
      ).firstWhere((o) => o.first.run == 'first');
      expect(
        emptyAfter.canCatch(now),
        isFalse,
        reason: 'a failed board keeps the record of a run seen live',
      );

      final raw = eveningFixture(now);
      final changed = parsePlan({
        ...raw,
        'itineraries': [
          for (final trip in raw['itineraries'] as List)
            {
              ...(trip as Map<String, Object?>),
              'legs': [
                for (final leg in trip['legs'] as List)
                  if ((leg as Map<String, Object?>)['run'] == 'link')
                    {...leg, 'run': 'link2'}
                  else
                    leg,
              ],
            },
        ],
      })!;
      final changedMissing = eveningOptions(
        [changed],
        {'oasa:1': const []},
        previous: options,
      ).firstWhere((o) => o.first.run == 'first');
      expect(
        changedMissing.canCatch(now),
        isFalse,
        reason: 'an onward-leg change keeps history for the same first run',
      );
    },
  );

  test(
    'cancelled first run stays uncatchable through a failed and an empty board',
    () {
      const now = 1000000;
      final p = parsePlan(eveningFixture(now))!;
      final cancelled = eveningOptions(
        [p],
        {
          'oasa:1': parseBoardings({
            'arrivals': [
              {
                'run': 'first',
                'at': now + 600,
                'source': 'timetable',
                'status': 'cancelled',
              },
            ],
          }),
        },
      );
      final failed = eveningOptions([p], {'oasa:1': null}, previous: cancelled);
      final afterFailed = failed.firstWhere((o) => o.first.run == 'first');
      expect(afterFailed.canCatch(now), isFalse);
      expect(
        afterFailed.dropped,
        isFalse,
        reason: 'a failed board does not mark the run dropped',
      );
      final afterEmpty = eveningOptions(
        [p],
        {'oasa:1': const []},
        previous: failed,
      ).firstWhere((o) => o.first.run == 'first');
      expect(afterEmpty.canCatch(now), isFalse);
      expect(afterEmpty.dropped, isTrue);
    },
  );

  test('evening options sort by adjusted arrival, not raw arrival', () {
    const now = 1000000;
    PlanLeg ride(int start, int end, String run) => PlanLeg(
      kind: 'ride',
      line: 'oasa:040',
      run: run,
      departAt: now + start,
      arriveAt: now + end,
      fromStop: 'oasa:1',
      toStop: 'oasa:3',
      fromAt: (37.974, 23.735),
      toAt: (37.894, 23.747),
    );
    final plan = PlanResponse(
      itineraries: [
        Itinerary(
          departAt: now + 500,
          arriveAt: now + 1000,
          legs: [ride(500, 1000, 'a')],
        ),
        Itinerary(
          departAt: now + 520,
          arriveAt: now + 1010,
          legs: [ride(520, 1010, 'b')],
        ),
      ],
    );
    final rows = parseBoardings({
      'arrivals': [
        {'run': 'a', 'at': now + 800, 'source': 'live'},
        {'run': 'b', 'at': now + 800, 'source': 'live'},
      ],
    });
    final options = eveningOptions([plan], {'oasa:1': rows});
    expect(options.map((o) => o.first.run), ['b', 'a']);
  });

  test('walk-only response and fresh last-trip query', () {
    expect(
      parsePlan({
        'itineraries': [],
        'walk_only': {'duration_s': 360},
      })?.walkOnlyS,
      360,
    );
    expect(
      Uri.parse(
        planUrl(
          'https://example.test',
          eveningFrom,
          eveningTo,
          last: true,
          afterS: 121,
        ),
      ).queryParameters,
      containsPair('last', 'true'),
    );
    expect(
      Uri.parse(
        planUrl('https://example.test', eveningFrom, eveningTo, afterS: 121),
      ).queryParameters,
      isNot(contains('last')),
    );
  });

  testWidgets(
    'updating the last-trip reminder replaces its pending notification',
    (t) async {
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      const channel = MethodChannel(
        'dexterous.com/flutter/local_notifications',
      );
      final calls = <MethodCall>[];
      final messenger = t.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      SharedPreferences.setMockInitialValues({});
      final leave = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 300;
      await AlertService.setHomeLeave(
        'last run',
        leave,
        'Leave now',
        'Last trips home',
      );
      await AlertService.setHomeLeave(
        'last run',
        leave + 90,
        'Leave now',
        'Last trips home',
      );
      expect(await AlertService.homeLeave(), (
        trip: 'last run',
        at: leave + 90,
      ));
      await AlertService.cancelHomeLeave();
      expect(await AlertService.homeLeave(), isNull);
      final scheduled = calls
          .where((c) => c.method == 'zonedSchedule')
          .toList();
      expect(scheduled, hasLength(2));
      final id = (scheduled.first.arguments as Map)['id'];
      expect((scheduled.last.arguments as Map)['id'], id);
      expect((calls.last.arguments as Map)['id'], id);
    },
  );

  testWidgets(
    'a visible evening card snaps both locations and moves to Plan B after a dropped run',
    (t) async {
      final now = DateTime.utc(2026, 11, 12, 18).millisecondsSinceEpoch ~/ 1000;
      final queries = <Uri>[];
      var dropped = false;
      final api = Api(
        client: MockClient((req) async {
          final query = req.url;
          queries.add(query);
          if (query.path == '/v2/plan') {
            return http.Response.bytes(
              utf8.encode(jsonEncode(eveningFixture(now))),
              200,
            );
          }
          if (query.path.startsWith('/v2/stops/')) {
            return http.Response(
              jsonEncode(eveningBoard(now + 570, missing: dropped)),
              200,
            );
          }
          return http.Response('{}', 404);
        }),
      );
      final live = LiveHub(api, clockMs: () => now * 1000);
      SharedPreferences.setMockInitialValues({});
      final store = AppStore(await SharedPreferences.getInstance())
        ..setHome(const SavedPlace(label: 'Home', lat: 37.8926, lon: 23.7471));
      await t.pumpWidget(
        Deps(
          api: api,
          live: live,
          store: store,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: const Scaffold(
              body: SizedBox(
                width: 320,
                child: SmartCard(me: eveningFrom, ix: null),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.text('Last trips home'),
        findsOneWidget,
        reason: 'queried: $queries',
      );
      expect(find.text('040 → 550'), findsOneWidget);
      expect(find.text('7′'), findsOneWidget);
      final first = queries.first.queryParameters;
      final snapped = Uri.parse(
        planUrl(
          'https://example.test',
          approxPoint(eveningFrom),
          approxPoint(eveningTo),
        ),
      ).queryParameters;
      expect(first['from'], snapped['from']);
      expect(first['to'], snapped['to']);
      expect(first['from'], isNot('${eveningFrom.$1},${eveningFrom.$2}'));
      expect(first['last'], 'true');
      dropped = true;
      await t.pump(const Duration(seconds: 20));
      await t.pumpAndSettle();
      expect(find.text('X14'), findsOneWidget);
      expect(find.text('timetable estimate'), findsOneWidget);
      expect(
        queries
            .where(
              (q) =>
                  q.path == '/v2/plan' &&
                  !q.queryParameters.containsKey('last'),
            )
            .single
            .queryParameters['after'],
        '$now',
      );
      await t.pumpWidget(const SizedBox.shrink());
      live.dispose();
      store.dispose();
    },
  );
}
