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
  await tester.binding.setSurfaceSize(const Size(400, 2400)); // the whole list built at once
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(Deps(
    store: store,
    live: LiveHub(api),
    api: api,
    child: MaterialApp(key: ValueKey(city), theme: buildTheme(Brightness.light), home: const Scaffold(body: SettingsScreen())),
  ));
  await tester.pump();
}

void main() {
  // Live cards follow stop alerts, in every city with them. The Friday/Saturday nudge reads the Athens home
  // stop, so Thessaloniki does not offer a switch that does nothing there.
  testWidgets('the live card switch shows in every city with stop alerts; the last-bus nudge only in Athens', (tester) async {
    await _settings(tester, City.athens);
    expect(find.byType(SwitchListTile), findsNWidgets(3)); // the 2 alert switches and the offline map (#59)
    await _settings(tester, City.thessaloniki);
    expect(find.byType(SwitchListTile), findsNWidgets(2)); // the live card and the offline map
    expect(find.text('Live στην οθόνη κλειδώματος'), findsOneWidget);
    expect(find.text('Χάρτης χωρίς δίκτυο'), findsOneWidget);
    expect(find.text('Θέμα'), findsOneWidget);
  });
}
