// Planner «Για αργότερα» (later) and distant same-name places (Koropi station vs Koropi area).
import 'dart:async';
import 'dart:convert';

import 'package:athens_transit/core/athens_time.dart';
import 'package:athens_transit/core/places_index.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/planner_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle, MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_cache.dart';

void main() {
  tearDown(() {
    debugLocale = null;
    planRequest.value = null;
    rootBundle.clear();
  });

  group('laterAfterS', () {
    test('future time on the same Athens day returns that unix timestamp', () {
      // 2026-07-08 12:00 UTC = 15:00 Athens (UTC+3).
      final now = DateTime.utc(2026, 7, 8, 12, 0);
      final got = laterAfterS(const TimeOfDay(hour: 16, minute: 30), now);
      expect(got, now.millisecondsSinceEpoch ~/ 1000 + 90 * 60);
    });

    test('overnight 01:00 asked at 23:00 Athens is tonight (+2 h)', () {
      // 2026-07-08 20:00 UTC = 23:00 Athens (UTC+3).
      final now = DateTime.utc(2026, 7, 8, 20, 0);
      final got = laterAfterS(const TimeOfDay(hour: 1, minute: 0), now);
      expect(got, now.millisecondsSinceEpoch ~/ 1000 + 120 * 60);
    });

    test('any past clock time means tomorrow, including 03:00 at 13:00', () {
      final now = DateTime.utc(2026, 12, 12, 11); // Athens 13:00
      expect(
        laterAfterS(const TimeOfDay(hour: 3, minute: 0), now),
        DateTime.utc(2026, 12, 13, 1).millisecondsSinceEpoch ~/ 1000,
      );
      expect(
        laterAfterS(const TimeOfDay(hour: 8, minute: 0), now),
        DateTime.utc(2026, 12, 13, 6).millisecondsSinceEpoch ~/ 1000,
      );
    });

    test('explicit tomorrow retains a future afternoon time', () {
      final now = DateTime.utc(2026, 12, 12, 11);
      expect(
        laterAfterS(const TimeOfDay(hour: 15, minute: 0), now, tomorrow: true),
        DateTime.utc(2026, 12, 13, 13).millisecondsSinceEpoch ~/ 1000,
      );
    });

    test('tomorrow uses the destination day DST offset', () {
      final now = DateTime.utc(2026, 3, 28, 12); // day before spring change
      expect(
        laterAfterS(const TimeOfDay(hour: 8, minute: 0), now),
        DateTime.utc(2026, 3, 29, 5).millisecondsSinceEpoch ~/ 1000,
      );
    });

    test('confirming the current minute remains Now across endpoint-selection delay', () {
      final confirmed = departureChoice(
        const TimeOfDay(hour: 15, minute: 0),
        DateTime.utc(2026, 7, 8, 12, 0, 43, 999),
      );
      expect(
        confirmed,
        isNull,
        reason: 'Now is represented without an expiring timestamp',
      );
      expect(
        departureChoice(
          const TimeOfDay(hour: 15, minute: 0),
          DateTime.utc(2026, 7, 8, 12, 0, 43),
          tomorrow: true,
        ),
        DateTime.utc(2026, 7, 9, 12),
      );
    });

    test('exact current Athens minute returns now', () {
      final now = DateTime.utc(2026, 7, 8, 12, 0, 43);
      expect(
        laterAfterS(const TimeOfDay(hour: 15, minute: 0), now),
        now.millisecondsSinceEpoch ~/ 1000,
      );
    });
  });

  group('planner picker & later UI', () {
    final tripsJson = jsonEncode({
      'v': '2026-12-11',
      's': [
        ['ΑΦΕΤΗΡΙΑ', 37.9755, 23.7355],
        ['ΤΕΡΜΑ', 37.9855, 23.7455],
      ],
      'l': {
        '040': {
          'v1': [0, 1],
        },
      },
      'ids': ['1', '2'],
    });
    final linesJson = jsonEncode({
      'lines': [
        {'id': '040', 'name': 'ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ'},
      ],
    });

    Future<void> settle(WidgetTester t) async {
      for (var i = 0; i < 15; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> pumpPlanner(WidgetTester t, MockClient client) async {
      debugLocale = greek;
      SharedPreferences.setMockInitialValues({});
      final store = AppStore(await SharedPreferences.getInstance());
      final api = Api(client: client, cache: MemoryCache());
      await t.runAsync(loadPlacesIndex);
      await t.pumpWidget(
        Deps(
          store: store,
          live: LiveHub(api),
          api: api,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            locale: greek,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
              child: child!,
            ),
            home: const Scaffold(body: PlannerScreen()),
          ),
        ),
      );
      await settle(t);
    }

    http.Response jsonRes(String body) => http.Response(
      body,
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

    testWidgets(
      'the nearest metro fills only the chosen endpoint and hides while typing',
      (t) async {
        const channel = MethodChannel('flutter.baseflow.com/geolocator');
        t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
          call,
        ) async {
          if (call.method == 'checkPermission') return 3;
          if (call.method == 'isLocationServiceEnabled') return true;
          if (call.method == 'getLastKnownPosition') {
            return {
              'latitude': 37.9755,
              'longitude': 23.7355,
              'timestamp': DateTime.now().millisecondsSinceEpoch,
              'accuracy': 5.0,
            };
          }
          return null;
        });
        addTearDown(
          () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            channel,
            null,
          ),
        );
        final metroLoaded = Completer<void>();
        final client = MockClient((req) async {
          final p = req.url.path;
          if (p.endsWith('trips.json')) return jsonRes(tripsJson);
          if (p.endsWith('lines.json')) return jsonRes(linesJson);
          if (p.endsWith('metro.json')) {
            await metroLoaded.future;
            return jsonRes(
              jsonEncode({
                'lines': {},
                'stations': [
                  {
                    'name': 'Τραμ',
                    'lat': 37.9755,
                    'lon': 23.7355,
                    'lines': ['T6'],
                  },
                  {
                    'name': 'Σύνταγμα',
                    'lat': 37.9756,
                    'lon': 23.7356,
                    'lines': ['M2', 'M3'],
                  },
                  {
                    'name': 'Ομόνοια',
                    'lat': 37.9842,
                    'lon': 23.7281,
                    'lines': ['M1', 'M2'],
                  },
                ],
              }),
            );
          }
          if (req.url.host == 'geocode.haroldpoi.dev') {
            return jsonRes('{"features":[]}');
          }
          return http.Response('', 404);
        });
        await pumpPlanner(t, client);
        await t.tap(find.text('Προς'));
        await settle(t);
        final nearestMetro = find.byKey(const ValueKey('nearestMetro'));
        expect(nearestMetro, findsNothing);
        metroLoaded.complete();
        for (var i = 0; i < 10 && nearestMetro.evaluate().isEmpty; i++) {
          await settle(t);
        }
        expect(nearestMetro, findsOneWidget);
        expect(find.widgetWithText(ListTile, 'Σύνταγμα'), findsOneWidget);
        await t.enterText(find.byType(TextField), 'Ομό');
        await t.pump();
        expect(find.byKey(const ValueKey('nearestMetro')), findsNothing);
        await t.enterText(find.byType(TextField), '');
        await t.pump();
        await t.tap(find.byKey(const ValueKey('nearestMetro')));
        await settle(t);
        expect(find.text('Σύνταγμα'), findsOneWidget);
        expect(
          find.text('Η θέση μου'),
          findsOneWidget,
          reason: 'the origin remains the current location',
        );
      },
    );

    testWidgets(
      'Koropi suburban station does not suppress the Koropi area ~2.5 km away',
      (t) async {
        final client = MockClient((req) async {
          final p = req.url.path;
          if (p.endsWith('trips.json')) return jsonRes(tripsJson);
          if (p.endsWith('lines.json')) return jsonRes(linesJson);
          if (p.endsWith('metro.json')) {
            return jsonRes('{"lines":{},"stations":[]}');
          }
          if (req.url.host == 'geocode.haroldpoi.dev') {
            return jsonRes('{"features":[]}');
          }
          return http.Response('', 404);
        });
        await pumpPlanner(t, client);
        // Open "Προς" picker.
        await t.tap(find.text('Προς'));
        await settle(t);
        await t.enterText(find.byType(TextField), 'Κορωπί');
        await t.pump();
        await t.pump(const Duration(milliseconds: 250));
        // Both the Προαστιακός station «Κορωπί» and the gazetteer area «Κορωπί» (~2.5 km apart) appear.
        expect(find.widgetWithText(ListTile, 'Κορωπί'), findsNWidgets(2));
        expect(find.text('Περιοχή'), findsOneWidget);
        expect(find.textContaining('Πειραιάς – Αεροδρόμιο'), findsOneWidget);
      },
    );

    testWidgets(
      'confirming the current minute keeps Now after a delayed rebuild',
      (t) async {
        var calls = 0;
        Uri? planUrl;
        final client = MockClient((req) async {
          final p = req.url.path;
          if (p.endsWith('trips.json')) return jsonRes(tripsJson);
          if (p.endsWith('lines.json')) return jsonRes(linesJson);
          if (p.endsWith('metro.json'))
            return jsonRes('{"lines":{},"stations":[]}');
          if (p.contains('/v2/plan')) {
            calls++;
            planUrl = req.url;
            return jsonRes('{"itineraries":[],"lines":{},"stops":{}}');
          }
          return http.Response('', 404);
        });
        planRequest.value = (
          from: (label: 'Αφετηρία', pts: const [(37.9755, 23.7355)]),
          to: (label: 'Τέρμα', pts: const [(37.9855, 23.7455)]),
        );
        await pumpPlanner(t, client);
        await t.tap(find.text('Αργότερα'));
        await settle(t);
        final ok = MaterialLocalizations.of(t.element(find.byType(AlertDialog)))
            .okButtonLabel;
        await t.tap(find.text(ok));
        await settle(t);
        await t.runAsync(
          () => Future<void>.delayed(const Duration(seconds: 2)),
        );
        await t.pump(const Duration(minutes: 1));
        await settle(t);
        expect(
          t
              .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Τώρα'))
              .selected,
          isTrue,
        );
        expect(calls, greaterThan(0));
        expect(
          planUrl!.queryParameters.keys.any((key) => key.contains('after')),
          isFalse,
        );
        expect(find.byKey(const ValueKey('plannerLaterPassed')), findsNothing);
      },
    );

    testWidgets(
      'picking 03:05 selects its next occurrence and sends that date to /v2/plan',
      (t) async {
        var planCalls = 0;
        Uri? planUrl;
        final client = MockClient((req) async {
          final p = req.url.path;
          if (p.endsWith('trips.json')) return jsonRes(tripsJson);
          if (p.endsWith('lines.json')) return jsonRes(linesJson);
          if (p.endsWith('metro.json')) {
            return jsonRes('{"lines":{},"stations":[]}');
          }
          if (p.contains('/v2/plan')) {
            planCalls++;
            planUrl = req.url;
            return jsonRes('{"itineraries":[],"lines":{},"stops":{}}');
          }
          return http.Response('', 404);
        });
        planRequest.value = (
          from: (label: 'Αφετηρία', pts: const [(37.9755, 23.7355)]),
          to: (label: 'Τέρμα', pts: const [(37.9855, 23.7455)]),
        );
        await pumpPlanner(t, client);
        final before = planCalls;
        // Pick a time guaranteed to have already passed today in Athens (unless Athens is 03:00–03:05).
        final w = athensWall(DateTime.now().toUtc());
        if (w.hour >= 4) {
          await t.tap(find.text('Αργότερα'));
          await settle(t);
          await t.tap(find.byKey(const ValueKey('departureTime')));
          await settle(t);
          // Switch time picker to keyboard entry and enter 03:05 (already passed whenever Athens hour >= 4).
          await t.tap(find.byIcon(Icons.keyboard_outlined));
          await settle(t);
          final fields = find.byType(TextFormField);
          await t.enterText(fields.at(0), '03');
          await t.enterText(fields.at(1), '05');
          final ok = MaterialLocalizations.of(
            t.element(find.byType(TimePickerDialog)),
          ).okButtonLabel;
          await t.tap(find.text(ok).last);
          await settle(t);
          expect(
            t
                .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Αύριο'))
                .selected,
            isTrue,
          );
          await t.tap(find.text(ok).last);
          await settle(t);
          expect(find.text('Αύριο 03:05'), findsOneWidget);
          expect(planCalls, greaterThan(before));
          expect(
            planUrl!.queryParameters.values,
            contains(
              laterAfterS(
                const TimeOfDay(hour: 3, minute: 5),
                DateTime.now().toUtc(),
              ).toString(),
            ),
          );
          expect(
            find.byKey(const ValueKey('plannerLaterPassed')),
            findsNothing,
          );
        }
      },
    );
  });
}
