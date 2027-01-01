import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Tristate;

import 'package:athens_transit/background/service.dart';
import 'package:athens_transit/core/city.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/station_panel.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 20; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await t.pump();
  }
}

Future<void> open(
  WidgetTester t,
  StationSel sel,
  http.Client client, {
  City city = City.athens,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final api = Api(
    client: client,
    cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
  );
  await t.pumpWidget(
    Deps(
      store: AppStore(prefs, city: city),
      live: LiveHub(api),
      api: api,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: StationPanel(sel: sel, ix: null, scroll: ScrollController()),
        ),
      ),
    ),
  );
  await settle(t);
}

/// The notification calls the app made, in order.
List<MethodCall> _notifications(WidgetTester t) {
  AndroidFlutterLocalNotificationsPlugin.registerWith();
  final calls = <MethodCall>[];
  final messenger = t.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    const MethodChannel('dexterous.com/flutter/local_notifications'),
    (call) async {
      calls.add(call);
      return null;
    },
  );
  messenger.setMockMethodCallHandler(
    const MethodChannel('flutter_foreground_task/methods'),
    (call) async => 0, // the notification permission, granted
  );
  addTearDown(() {
    messenger.setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('flutter_foreground_task/methods'),
      null,
    );
  });
  return calls;
}

void main() {
  for (final from in [false, true]) {
    testWidgets(
      'station card sets the trip ${from ? "origin" : "destination"}',
      (t) async {
        const sel = StationSel(
          'Σύνταγμα',
          (37.9756, 23.7356),
          lines: ['M2', 'M3'],
        );
        addTearDown(() {
          planRequest.value = null;
          mapSel.value = null;
        });
        mapSel.value = sel;
        await open(t, sel, MockClient((_) async => http.Response('{}', 404)));
        await t.tap(find.text(from ? 'Ταξίδι από εδώ' : 'Πώς πάω εκεί'));
        expect(mapSel.value, isNull);
        final request = planRequest.value!;
        final end = from ? request.from : request.to;
        expect(end?.label, 'Σύνταγμα');
        expect(end?.pts, [sel.at]);
        expect(from ? request.to : request.from, isNull);
      },
    );
  }

  test('midnight polling jitter preserves the scheduled service day', () {
    for (final second in [-3, 3]) {
      final at = DateTime.utc(2026, 12, 29, 22, 0, second);
      expect(railServiceDay('00:00', at), '2026-12-30');
      expect(railServiceDay('24:00', at), '2026-12-29');
      expect(railServiceDay('23:59', at), '2026-12-29');
    }
  });

  test('corrupt persisted rail entries are ignored', () async {
    SharedPreferences.setMockInitialValues({});
    final p = await SharedPreferences.getInstance();
    const key = 'railNote.v1.T6';
    await p.setString(key, 'invalid');
    expect(AlertService.railNote(p, 'T6', DateTime.now()), isNull);
    for (final entry in <List<String>>[
      [],
      ['1'],
      ['5001', 'bad'],
      ['bad', '9999999999999'],
      ['4242', '9999999999999'],
    ]) {
      await p.setStringList(key, entry);
      expect(AlertService.railNote(p, 'T6', DateTime.now()), isNull);
    }
  });

  testWidgets(
    'a failed Android acknowledgement still clears payload, bell and notification',
    (t) async {
      final calls = _notifications(t);
      SharedPreferences.setMockInitialValues({
        'railNote.v1.T6': ['5001', '9999999999999'],
        'timenote_v1.5001': 'payload',
      });
      final p = await SharedPreferences.getInstance();
      await expectLater(
        AlertService.clearRail(p, 'T6', 5001, (_) async => false),
        throwsStateError,
      );
      expect(p.containsKey('timenote_v1.5001'), isFalse);
      expect(p.containsKey('railNote.v1.T6'), isFalse);
      expect(calls.last.method, 'cancel');
    },
  );

  testWidgets(
    'a metro arrival arms once, expires at the lead time and cancels by id',
    (t) async {
      final calls = _notifications(t);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now().toUtc();
      final at = now.add(const Duration(minutes: 4));
      await AlertService.armRail('M2', at, 'Station', 'M2');
      await AlertService.armRail('M2', at, 'Station', 'M2');
      final id = AlertService.railNote(prefs, 'M2', now)!;
      expect(AlertService.railNote(prefs, 'M2', at), isNull);
      final scheduled = calls.singleWhere((c) => c.method == 'zonedSchedule');
      expect(scheduled.arguments['id'], id);
      expect(
        scheduled.arguments['scheduledDateTime'],
        startsWith(at.toIso8601String().substring(0, 19)),
      );
      await AlertService.cancelRail('M2', id);
      expect(calls.last.method, 'cancel');
      expect(AlertService.railNote(prefs, 'M2', now), isNull);
    },
  );

  testWidgets(
    'a suburban station lists its trains: the end of the line, delay, the timetable time',
    (t) async {
      final at = DateTime.now().toUtc().add(const Duration(minutes: 10));
      final client = MockClient((r) async {
        expect(r.url.host, 'railway.gov.gr');
        return http.Response(
          jsonEncode({
            'departures': [
              {
                'trainNumber': '1200',
                'to': 'Άγιοι Ανάργυροι',
                'scheduledTime': at.toIso8601String(),
                'actualTime': at
                    .add(const Duration(minutes: 5))
                    .toIso8601String(),
                'status': 'delayed',
                'delay': 5,
                'platform': '3',
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      // Αθήνα (Λαρίσης), railway.gov.gr id from assets/suburban.json.
      await open(
        t,
        const StationSel(
          'Αθήνα',
          (38.0, 23.72),
          lines: ['PIRAIR'],
          railId: '6928c3c150ab5bc72b39d076',
        ),
        client,
      );
      expect(find.textContaining('προς '), findsOneWidget);
      expect(find.textContaining('επόμενη στάση Άγιοι'), findsNothing);
      expect(find.textContaining('+5′ καθυστέρηση'), findsOneWidget);
      expect(find.text('3'), findsOneWidget); // the platform
      expect(find.byIcon(Icons.notifications_none), findsOneWidget);
    },
  );

  testWidgets(
    'a metro station without the backend says so instead of an empty list',
    (t) async {
      final client = MockClient(
        (r) async => http.Response('{"error":"warming_up"}', 503),
      );
      await open(
        t,
        const StationSel('ΣΥΝΤΑΓΜΑ', (37.975, 23.735), lines: ['M2', 'M3']),
        client,
      );
      expect(find.textContaining('δεν είναι ακόμη διαθέσιμα'), findsOneWidget);
    },
  );

  testWidgets(
    'same-name tram and metro stops show only the tapped station lines',
    (t) async {
      final client = MockClient(
        (r) async => http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'stop': 'ΚΕΝΤΡΟ',
              'indicative': false,
              'departures': [
                {
                  'line': 'M3',
                  'headsign': 'ΑΕΡΟΔΡΟΜΙΟ',
                  't': '10:05',
                  'in_s': 300,
                  'route_color': '#0072bc',
                },
                {
                  'line': 'T6',
                  'headsign': 'ΠΙΚΡΟΔΑΦΝΗ',
                  't': '10:07',
                  'in_s': 420,
                  'route_color': '#f39200',
                },
              ],
            }),
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );
      await open(
        t,
        const StationSel('Κέντρο', (37.94, 23.71), lines: ['T6']),
        client,
      );
      expect(find.textContaining('Πικροδαφνη'), findsOneWidget);
      expect(find.textContaining('Αεροδρομιο'), findsNothing);
      expect(find.text('M3'), findsNothing);
      final calls = _notifications(t);
      final sem = t.ensureSemantics();
      try {
        final bellOff = find.byIcon(Icons.notifications_none);
        expect(bellOff, findsOneWidget);
        final offNode = t.getSemantics(bellOff);
        expect(offNode.flagsCollection.isToggled, Tristate.isFalse);
        expect(offNode.flagsCollection.isSelected, Tristate.isFalse);

        await t.tap(bellOff);
        await t.pumpAndSettle();
        expect(find.byKey(const ValueKey('railLead5')), findsOneWidget);
        expect(find.byKey(const ValueKey('railLead10')), findsNothing);
        await t.tap(find.byKey(const ValueKey('railLead5')));
        await t.pumpAndSettle();
        expect(calls.where((c) => c.method == 'zonedSchedule'), hasLength(1));

        final bellOn = find.byIcon(Icons.notifications_active);
        expect(bellOn, findsOneWidget);
        final onNode = t.getSemantics(bellOn);
        expect(onNode.flagsCollection.isToggled, Tristate.isTrue);
        expect(onNode.flagsCollection.isSelected, Tristate.isTrue);

        await t.tap(bellOn);
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('cancelRailAlert')));
        await t.pumpAndSettle();
        expect(find.byIcon(Icons.notifications_none), findsOneWidget);
        final cancelledNode = t.getSemantics(
          find.byIcon(Icons.notifications_none),
        );
        expect(cancelledNode.flagsCollection.isToggled, Tristate.isFalse);
        expect(cancelledNode.flagsCollection.isSelected, Tristate.isFalse);
      } finally {
        sem.dispose();
      }
      await t.pumpWidget(const SizedBox.shrink());
      await open(
        t,
        const StationSel('Κέντρο', (37.94, 23.71), lines: ['T6']),
        client,
        city: City.thessaloniki,
      );
      expect(find.byIcon(Icons.notifications_none), findsNothing);
    },
  );

  testWidgets(
    'same-name stop with only another station\'s lines shows no departures',
    (t) async {
      final client = MockClient(
        (r) async => http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'stop': 'ΚΕΝΤΡΟ',
              'indicative': false,
              'departures': [
                {
                  'line': 'M3',
                  'headsign': 'ΑΕΡΟΔΡΟΜΙΟ',
                  't': '10:05',
                  'in_s': 300,
                  'route_color': '#0072bc',
                },
              ],
            }),
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );
      await open(
        t,
        const StationSel('Κέντρο', (37.94, 23.71), lines: ['T6']),
        client,
      );
      expect(find.textContaining('Αεροδρομιο'), findsNothing);
      expect(find.text('M3'), findsNothing);
      expect(find.byIcon(Icons.notifications_none), findsNothing);
    },
  );
}
