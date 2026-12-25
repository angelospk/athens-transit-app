import 'dart:io';

import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/planner_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

// A trip link opened while the planner is on screen: the new planner gets the two ends, not the closing one.
void main() {
  testWidgets('a trip asked while a planner is open reaches the new planner', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(await SharedPreferences.getInstance());
    final api = Api(
      client: MockClient((r) async => http.Response('', 404)),
      cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
    );
    await tester.pumpWidget(
      Deps(
        store: store,
        live: LiveHub(api),
        api: api,
        child: MaterialApp(theme: buildTheme(Brightness.light), navigatorKey: navKey, home: const Scaffold()),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    addTearDown(() => planRequest.value = null);
    showPlanner(from: (label: 'Παλιά αρχή', pts: [(37.97, 23.72)]));
    await settle();
    showPlanner(from: (label: 'Αφετηρία', pts: [(37.98, 23.73)]), to: (label: 'Προορισμός', pts: [(38.07, 23.80)]));
    await settle();
    expect(find.byType(PlannerScreen), findsOneWidget);
    expect(find.text('Αφετηρία'), findsOneWidget);
    expect(find.text('Προορισμός'), findsOneWidget);
  });
}
