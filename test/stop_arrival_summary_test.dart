import 'dart:async';
import 'dart:convert';

import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/stop_arrival_summary.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_cache.dart';

void main() {
  testWidgets(
    'a reused stop card changes stop and hub while an old answer is pending',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final store = AppStore(await SharedPreferences.getInstance());
      final oldCode = Completer<http.Response>();
      final paths = <String>[];
      http.Response json(Object value) => http.Response(jsonEncode(value), 200);
      LiveHub hub(String code, {bool holdFirst = false}) => LiveHub(
        Api(
          cache: MemoryCache(),
          client: MockClient((r) async {
            paths.add(r.url.path);
            if (r.url.path.endsWith('trips.json')) {
              return json({
                'v': 'test',
                's': [
                  ['A', 38.0, 23.7, 'a'],
                  ['B', 39.0, 23.7, 'b'],
                ],
                'l': {},
              });
            }
            if (r.url.path.contains('/v2/stops/')) {
              if (holdFirst && r.url.path.endsWith(':a')) return oldCode.future;
              return json({
                'stop': {'code': code},
              });
            }
            return http.Response('', 404);
          }),
        ),
      );
      final first = hub('200', holdFirst: true), second = hub('900');
      Future<void> pump(
        LiveHub live,
        String name,
        double lat, {
        List<String> lines = const [],
      }) async {
        await t.pumpWidget(
          Deps(
            store: store,
            live: live,
            api: live.api,
            child: MaterialApp(
              theme: buildTheme(Brightness.light),
              home: Scaffold(
                body: StopArrivalSummary(
                  name: name,
                  lat: lat,
                  lon: 23.7,
                  lines: lines,
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
      }

      await pump(first, 'A', 38);
      expect(oldCode.isCompleted, isFalse);
      await pump(first, 'B', 39);
      expect(find.textContaining('Κωδ.'), findsNothing);
      expect(find.byType(StopCode), findsNothing);
      oldCode.complete(
        json({
          'stop': {'code': '100'},
        }),
      );
      await t.pumpAndSettle();
      expect(find.textContaining('Κωδ.'), findsNothing);
      expect(find.byType(StopCode), findsNothing);
      await pump(first, 'B', 39, lines: ['040']);
      expect(
        paths.any((p) => p.endsWith('/lines/040.json')),
        isTrue,
        reason: 'Changing the selected lines must load the new line.',
      );
      await pump(second, 'B', 39);
      expect(find.textContaining('Κωδ.'), findsNothing);
      expect(find.byType(StopCode), findsNothing);
      await t.pumpWidget(const SizedBox());
      first.dispose();
      second.dispose();
    },
  );

  testWidgets(
    'a stop card marks the stale lines while working lines still show',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final store = AppStore(await SharedPreferences.getInstance());
      const now = 10000;
      http.Response json(Object value) => http.Response(jsonEncode(value), 200);
      final hub = LiveHub(
        Api(
          cache: MemoryCache(),
          client: MockClient((r) async {
            if (r.url.path.endsWith('trips.json')) {
              return json({
                'v': 'test',
                's': [
                  ['STOP', 38.0, 23.7, 's1'],
                ],
                'l': {
                  '040': {
                    'v': [0],
                  },
                  '024': {
                    'v': [0],
                  },
                },
              });
            }
            return http.Response('', 404);
          }),
        ),
        clockMs: () => now * 1000,
      );
      addTearDown(hub.dispose);
      LineStatic statics(String id) => LineStatic(
        id: id,
        variants: {
          'v': const Variant(
            headsign: 'END',
            direction: 0,
            shape: [(38, 23.7), (38.01, 23.7)],
            stops: ['s1', 'b'],
          ),
        },
        stops: {
          's1': const StopInfo(name: 'STOP', lat: 38, lon: 23.7),
          'b': const StopInfo(name: 'END', lat: 38.01, lon: 23.7),
        },
      );
      LineLive live(String line) => LineLive(
        line: line,
        updatedAt: now,
        nextUpdateAt: now + 30,
        vehicles: [
          Vehicle(
            id: 'bus-$line',
            lat: 38,
            lon: 23.7,
            positionAt: now,
            variant: 'v',
            nextStopId: 's1',
            alongM: 0,
          ),
        ],
      );
      hub.statics['040'] = statics('040');
      hub.statics['024'] = statics('024');
      hub.lives['040'] = live('040');
      hub.lives['024'] = live('024');
      hub.offline.add('024');
      await t.pumpWidget(
        Deps(
          store: store,
          live: hub,
          api: hub.api,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: const Scaffold(
              body: StopArrivalSummary(
                name: 'STOP',
                lat: 38,
                lon: 23.7,
                lines: ['040', '024'],
                stopId: 's1',
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('040'), findsOneWidget);
      expect(find.text('024'), findsOneWidget);
      expect(find.text('Παλιά δεδομένα'), findsOneWidget);
      expect(find.text('Χωρίς σύνδεση'), findsNothing);
      hub.offline.add('040');
      hub.notifyLineForTest('040');
      await t.pump();
      expect(find.text('Χωρίς σύνδεση'), findsOneWidget);
      expect(find.text('Παλιά δεδομένα'), findsNothing);
      expect(find.text('024'), findsNothing);
      await t.pumpWidget(const SizedBox());
    },
  );
}
