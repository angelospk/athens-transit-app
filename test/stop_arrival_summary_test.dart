import 'dart:async';
import 'dart:convert';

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

import 'stop_board_test.dart' show MemoryCache;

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
      expect(find.text('Κωδ. 200'), findsOneWidget);
      oldCode.complete(
        json({
          'stop': {'code': '100'},
        }),
      );
      await t.pumpAndSettle();
      expect(find.text('Κωδ. 100'), findsNothing);
      expect(find.text('Κωδ. 200'), findsOneWidget);
      await pump(first, 'B', 39, lines: ['040']);
      expect(
        paths.any((p) => p.endsWith('/lines/040.json')),
        isTrue,
        reason: 'Changing the selected lines must load the new line.',
      );
      await pump(second, 'B', 39);
      expect(find.text('Κωδ. 900'), findsOneWidget);
      expect(find.text('Κωδ. 200'), findsNothing);
      await t.pumpWidget(const SizedBox());
      first.dispose();
      second.dispose();
    },
  );
}
