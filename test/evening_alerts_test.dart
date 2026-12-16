import 'dart:async';
import 'dart:convert';

import 'package:athens_transit/background/service.dart';
import 'package:athens_transit/core/evening_plan.dart';
import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/plan.dart';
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

const _reminder = 'home_leave_note_v1';
const _notifications = MethodChannel(
  'dexterous.com/flutter/local_notifications',
);
int _now() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

http.Response _json(Object body) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

List<EveningOption> _options(int now) =>
    eveningOptions([parsePlan(eveningFixture(now))!], {});

Future<void> _show(
  WidgetTester tester,
  int now,
  FutureOr<http.Response> Function(Uri) respond, {
  List<String>? saved,
  FutureOr<Object?> Function(MethodCall)? notify,
  ValueNotifier<Pt>? origin,
}) async {
  AndroidFlutterLocalNotificationsPlugin.registerWith();
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    _notifications,
    (call) async => notify?.call(call),
  );
  addTearDown(() => messenger.setMockMethodCallHandler(_notifications, null));
  SharedPreferences.setMockInitialValues({_reminder: ?saved});
  final api = Api(client: MockClient((req) async => respond(req.url)));
  final live = LiveHub(api, clockMs: () => now * 1000);
  final store = AppStore(await SharedPreferences.getInstance());
  addTearDown(live.dispose);
  addTearDown(store.dispose);
  await tester.pumpWidget(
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
          body: origin == null
              ? const EveningHome(me: eveningFrom, home: eveningTo)
              : ValueListenableBuilder<Pt>(
                  valueListenable: origin,
                  builder: (_, me, _) => EveningHome(me: me, home: eveningTo),
                ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final throws in [false, true]) {
    test(
      'Android note keeps the old payload when scheduling ${throws ? 'throws' : 'returns false'}',
      () async {
        const key = 'timenote_v1.200110';
        const previous =
            '{"title":"Original","body":"Original body","payload":null}';
        SharedPreferences.setMockInitialValues({key: previous});
        final updated = AlertService.scheduleAndroidNote(
          200110,
          'New',
          'New body',
          null,
          () async {
            if (throws) throw PlatformException(code: 'schedule failed');
            return false;
          },
        );
        if (throws) {
          await expectLater(updated, throwsA(isA<PlatformException>()));
        } else {
          expect(await updated, isFalse);
        }
        expect(
          (await SharedPreferences.getInstance()).getString(key),
          previous,
        );
      },
    );
  }

  testWidgets(
    'a cancelled final ride leaves the earlier reachable ride eligible',
    (t) async {
      final now = _now();
      await _show(
        t,
        now,
        (url) => _json(
          url.path == '/v2/plan'
              ? eveningFixture(now)
              : {
                  'arrivals': [
                    {'run': 'later', 'at': now + 1320, 'status': 'cancelled'},
                  ],
                },
        ),
      );
      await t.tap(find.byKey(const ValueKey('eveningHomeCard')));
      await t.pumpAndSettle();
      expect(find.byIcon(Icons.notifications_active_outlined), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump();
    },
  );

  testWidgets(
    'a cold start looks for a saved ride missing from the last trips',
    (t) async {
      final now = _now();
      final saved = _options(now).first;
      final calls = <Uri>[];
      final last = eveningFixture(now);
      (last['itineraries'] as List).removeAt(0);
      await _show(t, now, (url) {
        calls.add(url);
        if (url.path == '/v2/plan') {
          return _json(
            url.queryParameters['last'] == 'true' ? last : eveningFixture(now),
          );
        }
        return _json(eveningBoard(now + 570));
      }, saved: [saved.key.toString(), '${saved.leaveAt}']);
      expect(
        calls.where(
          (url) =>
              url.path == '/v2/plan' &&
              !url.queryParameters.containsKey('last'),
        ),
        hasLength(1),
      );
      expect(await AlertService.homeLeave(), (
        trip: saved.key.toString(),
        at: now + 450,
      ));
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump();
    },
  );

  for (final failedLookup in [false, true]) {
    testWidgets(
      'location change with ${failedLookup ? 'failed' : 'successful'} lookup reconciles saved ride',
      (t) async {
        final now = _now();
        final saved = _options(now).first;
        final origin = ValueNotifier<Pt>(eveningFrom);
        addTearDown(origin.dispose);
        var moved = false;
        var movedLookups = 0;
        await _show(
          t,
          now,
          (url) {
            if (url.path != '/v2/plan') return _json({'arrivals': []});
            if (!moved) return _json(eveningFixture(now));
            if (url.queryParameters['last'] != 'true') {
              movedLookups++;
              if (failedLookup) return http.Response('{}', 503);
            }
            return _json({'itineraries': []});
          },
          saved: [saved.key.toString(), '${saved.leaveAt}'],
          origin: origin,
        );
        moved = true;
        origin.value = (38, 23.8);
        await t.pump();
        await t.pumpAndSettle();
        expect(movedLookups, 1);
        expect(
          await AlertService.homeLeave(),
          failedLookup ? (trip: saved.key.toString(), at: saved.leaveAt) : null,
        );
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump();
      },
    );
  }

  for (final newChoice in [false, true]) {
    testWidgets(
      'a late lookup preserves ${newChoice ? 'a newer explicit reminder' : 'the reminder at newer endpoints'}',
      (t) async {
        final now = _now();
        final saved = _options(now).first;
        final origin = ValueNotifier<Pt>(eveningFrom);
        addTearDown(origin.dispose);
        final oldLookup = Completer<http.Response>();
        var asked = false;
        await _show(
          t,
          now,
          (url) {
            if (url.path != '/v2/plan') return _json({'arrivals': []});
            if (origin.value != eveningFrom) return _json(eveningFixture(now));
            if (url.queryParameters['last'] == 'true') {
              return _json({'itineraries': []});
            }
            asked = true;
            return oldLookup.future;
          },
          saved: [saved.key.toString(), '${saved.leaveAt}'],
          origin: origin,
        );
        expect(asked, isTrue);
        final wanted = newChoice
            ? (trip: 'new explicit run', at: now + 900)
            : (trip: saved.key.toString(), at: saved.leaveAt);
        if (newChoice) {
          await AlertService.setHomeLeave(
            wanted.trip,
            wanted.at,
            'Leave',
            'Home',
          );
        } else {
          origin.value = (38, 23.8);
          await t.pumpAndSettle();
        }
        oldLookup.complete(_json({'itineraries': []}));
        await t.pumpAndSettle();
        expect(await AlertService.homeLeave(), wanted);
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump();
      },
    );
  }

  testWidgets(
    'an automatic alarm update failure is shown and preserves its saved time',
    (t) async {
      final now = _now();
      final saved = _options(now).first;
      await _show(
        t,
        now,
        (url) => _json(
          url.path == '/v2/plan'
              ? eveningFixture(now)
              : eveningBoard(now + 570),
        ),
        saved: [saved.key.toString(), '${saved.leaveAt}'],
        notify: (call) {
          if (call.method == 'zonedSchedule') {
            throw PlatformException(code: 'schedule failed');
          }
          return null;
        },
      );
      expect(find.byType(SnackBar), findsOneWidget);
      expect(await AlertService.homeLeave(), (
        trip: saved.key.toString(),
        at: saved.leaveAt,
      ));
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump();
    },
  );
}
