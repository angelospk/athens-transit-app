// #105: a leave reminder belongs to the rider, not to the endpoints of the moment. Armed in one place it
// stays armed when the departure point changes (the card says where it is from and offers its cancel), the
// same place still drops a run the plans no longer have, and a delayed run still moves it. Only the grid
// cell of the ends is kept, never a precise position.
import 'dart:async';
import 'dart:convert';

import 'package:athens_transit/background/service.dart';
import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/evening_home.dart';
import 'package:athens_transit/ui/map_sel.dart' show navKey;
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'evening_fixture.dart';

const _fromKey = 'home_leave_from_v1';
const _notifications = MethodChannel('dexterous.com/flutter/local_notifications');

/// English copy the card shows for a reminder armed somewhere else.
const _elsewhere = 'Reminder from another location';

int _now() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

http.Response _json(Object body) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

String _cell(Pt p) => '${p.$1},${p.$2}';
String _context(Pt from, Pt to) =>
    '${_cell(approxPoint(from))}|${_cell(approxPoint(to))}';

/// The same trip by other runs: the reminder armed for the runs of the first place matches none of these.
Map<String, dynamic> _otherRuns(Map<String, dynamic> plan) {
  for (final it in plan['itineraries'] as List) {
    for (final leg in (it as Map)['legs'] as List) {
      final run = (leg as Map)['run'];
      if (run is String) leg['run'] = 'other-$run';
    }
  }
  return plan;
}

class _Calls {
  _Calls(this.tester);
  final WidgetTester tester;
  final calls = <String>[];

  void register() {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_notifications, (call) async {
      calls.add(call.method);
      return null;
    });
    // The permission question is answered the first time a reminder is armed.
    messenger.setMockMethodCallHandler(
      const MethodChannel('flutter_foreground_task/methods'),
      (call) async => 0,
    );
    addTearDown(() {
      messenger.setMockMethodCallHandler(_notifications, null);
      messenger.setMockMethodCallHandler(
        const MethodChannel('flutter_foreground_task/methods'),
        null,
      );
    });
  }
}

/// The evening card at [origin]'s value; the details page it opens keeps the place it was opened at.
Future<ValueNotifier<Pt>> _mount(
  WidgetTester t,
  int Function() clock,
  FutureOr<http.Response> Function(Uri) respond,
) async {
  SharedPreferences.setMockInitialValues({});
  final api = Api(client: MockClient((req) async => respond(req.url)));
  final live = LiveHub(api, clockMs: () => clock() * 1000);
  final store = AppStore(await SharedPreferences.getInstance());
  addTearDown(live.dispose);
  addTearDown(store.dispose);
  final origin = ValueNotifier<Pt>(eveningFrom);
  addTearDown(origin.dispose);
  t.view.physicalSize = const Size(1080, 2600);
  t.view.devicePixelRatio = 2.75;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    Deps(
      api: api,
      live: live,
      store: store,
      child: MaterialApp(
        navigatorKey: navKey,
        theme: buildTheme(Brightness.light),
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: ValueListenableBuilder<Pt>(
            valueListenable: origin,
            builder: (_, me, _) => EveningHome(me: me, home: eveningTo),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  return origin;
}

/// Opens the card's details and arms the leave reminder of the last trip there.
Future<String> _armLastTrip(WidgetTester t) async {
  await t.tap(find.byKey(const ValueKey('eveningHomeCard')));
  await t.pumpAndSettle();
  await t.tap(find.text('Set leave alert for the last trip'));
  await t.pumpAndSettle();
  return (await AlertService.homeLeave())!.trip;
}

Future<void> _reopen(WidgetTester t) async {
  await t.tap(find.byKey(const ValueKey('eveningHomeCard')));
  await t.pumpAndSettle();
}

Future<void> _dispose(WidgetTester t) async {
  await t.pumpWidget(const SizedBox.shrink());
  await t.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'a reminder armed here is kept when the rider moves away, with its own cancel',
    (t) async {
      var now = _now();
      final calls = _Calls(t)..register();
      final elsewhere = (38.0, 23.8);
      var moved = false;
      final origin = await _mount(t, () => now, (url) {
        if (url.path != '/v2/plan') return _json({'arrivals': []});
        if (!moved) return _json(eveningFixture(now));
        // The rider's new place: other runs, so no option here is the armed trip.
        return _json(_otherRuns(eveningFixture(now)));
      });
      final trip = await _armLastTrip(t);
      final armed = (trip: trip, at: now + 1200);
      expect(await AlertService.homeLeave(), armed);
      expect(await AlertService.homeLeaveFrom(), _context(eveningFrom, eveningTo));
      // Only the grid cell of both ends, never the position itself.
      final saved = (await SharedPreferences.getInstance()).getString(_fromKey)!;
      expect(saved, isNot(contains('${eveningFrom.$1},${eveningFrom.$2}')));

      navKey.currentState!.pop();
      await t.pumpAndSettle();
      moved = true;
      origin.value = elsewhere;
      await t.pump();
      await t.pumpAndSettle();
      expect(await AlertService.homeLeave(), armed, reason: 'a move is not a cancellation');

      await _reopen(t);
      expect(find.textContaining(_elsewhere), findsOneWidget);
      expect(
        calls.calls.where((m) => m == 'cancel'),
        isEmpty,
        reason: 'nothing cancelled the armed reminder',
      );
      await t.tap(find.text('Cancel leave alert'));
      await t.pumpAndSettle();
      expect(await AlertService.homeLeave(), isNull);
      expect(find.textContaining(_elsewhere), findsNothing);
      await _dispose(t);
    },
  );

  testWidgets(
    'the same place still drops a run the plans no longer have',
    (t) async {
      var now = _now();
      final calls = _Calls(t)..register();
      var dropped = false;
      await _mount(
        t,
        () => now,
        (url) => _json(
          url.path != '/v2/plan'
              ? {'arrivals': []}
              : dropped
              ? {'itineraries': <Object>[]}
              : eveningFixture(now),
        ),
      );
      await _armLastTrip(t);
      expect(await AlertService.homeLeave(), isNotNull);
      navKey.currentState!.pop();
      await t.pumpAndSettle();
      dropped = true;
      // A new plan minute: the same stops are planned again, and no plan still runs the armed trip.
      now += 60;
      await t.pump(const Duration(seconds: 20));
      await t.pumpAndSettle();
      expect(
        await AlertService.homeLeave(),
        isNull,
        reason: 'the same endpoints’ plans prove the armed run is gone',
      );
      expect(calls.calls, contains('cancel'));
      await _dispose(t);
    },
  );

  testWidgets(
    'the same trip at another place is still another place\'s reminder',
    (t) async {
      var now = _now();
      final calls = _Calls(t)..register();
      final elsewhere = (38.0, 23.8);
      final origin = await _mount(t, () => now, (url) {
        if (url.path != '/v2/plan') return _json({'arrivals': []});
        // The new place's plans run the very same trip: its key here is the armed one's.
        return _json(eveningFixture(now));
      });
      final trip = await _armLastTrip(t);
      final armed = (trip: trip, at: now + 1200);
      expect(await AlertService.homeLeave(), armed);

      navKey.currentState!.pop();
      await t.pumpAndSettle();
      origin.value = elsewhere;
      await t.pump();
      await t.pumpAndSettle();
      await _reopen(t);
      // The rows here run the armed trip, but they are not where it was armed: none may claim its cancel.
      expect(find.textContaining(_elsewhere), findsOneWidget);
      expect(find.text('Cancel leave alert'), findsOneWidget, reason: 'only the reminder\'s own row');
      expect(find.text('Set leave alert for the last trip'), findsWidgets);
      expect(await AlertService.homeLeave(), armed, reason: 'the rows here did not touch it');
      expect(await AlertService.homeLeaveFrom(), _context(eveningFrom, eveningTo));
      expect(calls.calls.where((m) => m == 'cancel'), isEmpty);
      // The preserved row's own cancel is the one that clears it.
      final roster = find.ancestor(of: find.textContaining(_elsewhere), matching: find.byType(Row)).first;
      await t.tap(find.descendant(of: roster, matching: find.text('Cancel leave alert')));
      await t.pumpAndSettle();
      expect(await AlertService.homeLeave(), isNull);
      expect(await AlertService.homeLeaveFrom(), isNull);
      expect(find.textContaining(_elsewhere), findsNothing);
      await _dispose(t);
    },
  );

  testWidgets(
    'a reminder from before the place was recorded is not called elsewhere, and its place still drops it',
    (t) async {
      var now = _now();
      final calls = _Calls(t)..register();
      final elsewhere = (38.0, 23.8);
      var dropped = false;
      final origin = await _mount(t, () => now, (url) {
        if (url.path != '/v2/plan') return _json({'arrivals': []});
        if (dropped) return _json({'itineraries': <Object>[]});
        return _json(eveningFixture(now));
      });
      final trip = await _armLastTrip(t);
      navKey.currentState!.pop();
      await t.pumpAndSettle();
      // A reminder stored before the ends were recorded: no `home_leave_from_v1`.
      await (await SharedPreferences.getInstance()).remove(_fromKey);
      expect(await AlertService.homeLeaveFrom(), isNull);

      origin.value = elsewhere;
      await t.pump();
      await t.pumpAndSettle();
      // Nowhere else: a legacy reminder counts for the place it is read at (the web does the same).
      expect(await AlertService.homeLeave(), (trip: trip, at: now + 1200));
      await _reopen(t);
      expect(find.textContaining(_elsewhere), findsNothing);
      expect(find.text('Cancel leave alert'), findsOneWidget, reason: 'this place\'s row claims it');
      navKey.currentState!.pop();
      await t.pumpAndSettle();

      // Back home the plans no longer run it: the same place still drops it.
      dropped = true;
      origin.value = eveningFrom;
      await t.pump();
      await t.pumpAndSettle();
      expect(await AlertService.homeLeave(), isNull);
      expect(calls.calls, contains('cancel'));
      await _dispose(t);
    },
  );

  testWidgets(
    'a delayed run in the same place moves its reminder and keeps its place',
    (t) async {
      var now = _now();
      _Calls(t).register();
      var late = false;
      await _mount(
        t,
        () => now,
        (url) => _json(
          url.path != '/v2/plan'
              ? {
                  'arrivals': [
                    if (late) {'run': 'later', 'at': now + 1360, 'source': 'live'},
                  ],
                }
              : eveningFixture(now),
        ),
      );
      final trip = await _armLastTrip(t);
      expect(await AlertService.homeLeave(), (trip: trip, at: now + 1200));
      navKey.currentState!.pop();
      await t.pumpAndSettle();
      late = true;
      now += 20;
      await t.pump(const Duration(seconds: 20));
      await t.pumpAndSettle();
      expect(await AlertService.homeLeave(), (trip: trip, at: now + 1240));
      expect(await AlertService.homeLeaveFrom(), _context(eveningFrom, eveningTo));
      await _dispose(t);
    },
  );

  testWidgets(
    'a delayed run keeps a legacy reminder without a place',
    (t) async {
      var now = _now();
      _Calls(t).register();
      var late = false;
      await _mount(
        t,
        () => now,
        (url) => _json(
          url.path != '/v2/plan'
              ? {
                  'arrivals': [
                    if (late) {'run': 'later', 'at': now + 1360, 'source': 'live'},
                  ],
                }
              : eveningFixture(now),
        ),
      );
      final trip = await _armLastTrip(t);
      navKey.currentState!.pop();
      await t.pumpAndSettle();
      await (await SharedPreferences.getInstance()).remove(_fromKey);
      expect(await AlertService.homeLeaveFrom(), isNull);
      late = true;
      now += 20;
      await t.pump(const Duration(seconds: 20));
      await t.pumpAndSettle();
      expect(await AlertService.homeLeave(), (trip: trip, at: now + 1240));
      expect(
        await AlertService.homeLeaveFrom(),
        isNull,
        reason: 'a delay moves the time, never writes a place on a legacy reminder',
      );
      await _dispose(t);
    },
  );

  testWidgets(
    'a new explicit choice at the new place replaces the reminder',
    (t) async {
      var now = _now();
      final calls = _Calls(t)..register();
      final elsewhere = (38.0, 23.8);
      var moved = false;
      final origin = await _mount(t, () => now, (url) {
        if (url.path != '/v2/plan') return _json({'arrivals': []});
        if (!moved) return _json(eveningFixture(now));
        return _json(_otherRuns(eveningFixture(now)));
      });
      final first = await _armLastTrip(t);
      navKey.currentState!.pop();
      await t.pumpAndSettle();
      moved = true;
      origin.value = elsewhere;
      await t.pump();
      await t.pumpAndSettle();
      await _reopen(t);
      expect(await AlertService.homeLeave(), (trip: first, at: now + 1200));
      await t.tap(find.text('Set leave alert for the last trip'));
      await t.pumpAndSettle();
      final chosen = await AlertService.homeLeave();
      expect(chosen, isNotNull);
      expect(chosen!.trip, isNot(first));
      expect(chosen.at, now + 1200);
      expect(await AlertService.homeLeaveFrom(), _context(elsewhere, eveningTo));
      expect(find.textContaining(_elsewhere), findsNothing);
      expect(calls.calls.where((m) => m == 'cancel'), isEmpty);
      await _dispose(t);
    },
  );
}
