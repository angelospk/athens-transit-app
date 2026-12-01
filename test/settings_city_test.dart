import 'dart:io';

import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/settings_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _settings(WidgetTester tester, City city) async {
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(await SharedPreferences.getInstance(), city: city);
  final api = Api(city: city, cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
  await tester.pumpWidget(Deps(
    store: store,
    live: LiveHub(api),
    api: api,
    child: MaterialApp(key: ValueKey(city), theme: buildTheme(Brightness.light), home: const Scaffold(body: SettingsScreen())),
  ));
  await tester.pump();
}

void main() {
  // Live cards follow stop alerts and the Friday/Saturday nudge reads the Athens home stop: both are
  // Athens-only, so Thessaloniki does not offer switches that do nothing there.
  testWidgets('the alert switches show only in a city with stop alerts', (tester) async {
    await _settings(tester, City.athens);
    expect(find.byType(SwitchListTile), findsNWidgets(3)); // the 2 alert switches and the offline map (#59)
    await _settings(tester, City.thessaloniki);
    expect(find.byType(SwitchListTile), findsOneWidget); // the offline map only
    expect(find.text('Χάρτης χωρίς δίκτυο'), findsOneWidget);
    expect(find.text('Θέμα'), findsOneWidget);
  });
}
