import 'dart:io';

import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/planner_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _planner(WidgetTester tester, City city) async {
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(await SharedPreferences.getInstance(), city: city);
  final api = Api(
    city: city,
    cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
  );
  await tester.pumpWidget(
    Deps(
      store: store,
      live: LiveHub(api),
      api: api,
      child: MaterialApp(
        key: ValueKey(city),
        theme: buildTheme(Brightness.light),
        home: const Scaffold(body: PlannerScreen()),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  // The app's metro data (metro.json) is Athens' only: in Thessaloniki no «Μετρό, τραμ, προαστιακός» chip and no copy
  // that sends the rider to the metro.
  testWidgets('«Μετρό, τραμ, προαστιακός» only in a city with a metro', (tester) async {
    await _planner(tester, City.athens);
    expect(find.text('Μετρό, τραμ, προαστιακός'), findsOneWidget);
    await _planner(tester, City.thessaloniki);
    expect(find.text('Μετρό, τραμ, προαστιακός'), findsNothing);
    expect(find.textContaining('μετρό'), findsNothing);
  });
}
