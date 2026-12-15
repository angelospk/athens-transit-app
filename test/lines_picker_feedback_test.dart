import 'dart:io';
import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/lines_picker.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Stop 1043, public index checked 2026-12-15.
const lines = ["01N", "01X", "02K", "10", "14A", "17", "1N", "24", "27", "28", "29", "29A", "31", "32", "32A", "34", "34A", "37", "38", "45", "45A", "45B", "52B", "58", "83", "83A", "83B", "83T", "83X"];

void main() {
  for (final scale in [1.0, 1.6]) {
    for (final full in [false, true]) {
    testWidgets('Aristotelous: Save stays reachable at text scale $scale, full: $full', (t) async {
      t.view.physicalSize = const Size(360, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = AppStore(prefs, city: City.thessaloniki);
      if (full) store.myLines = ['A', 'B', 'C', 'D', 'E'];
      final dir = Directory.systemTemp.createTempSync('staseis-picker-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final api = Api(city: City.thessaloniki, cache: DiskCache(dir: dir),
        client: MockClient((_) async => throw const SocketException('offline')));
      final hub = LiveHub(api);
      addTearDown(hub.dispose);
      await t.pumpWidget(Deps(store: store, api: api, live: hub, child: MaterialApp(
        locale: greek, supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
        home: Scaffold(body: Builder(builder: (context) => TextButton(
          child: const Text('Save Aristotelous'),
          onPressed: () async {
            final picked = await pickLines(context, lines, {});
            if (picked != null) store.addFav(FavStop(name: 'ΠΛΑΤΕΙΑ ΑΡΙΣΤΟΤΕΛΟΥΣ', lat: 40.63624, lon: 22.9432, lines: picked.toList()));
          },
        ))),
      )));
      await t.tap(find.text('Save Aristotelous'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      if (full) {
        expect(t.widget<FilterChip>(find.widgetWithText(FilterChip, '01N')).onSelected, isNull);
      } else {
        await t.tap(find.widgetWithText(FilterChip, '01N'));
        await t.pumpAndSettle();
      }
      expect(find.widgetWithText(FilledButton, 'Αποθήκευση').hitTestable(), findsOneWidget);
      await t.tap(find.widgetWithText(FilledButton, 'Αποθήκευση'));
      await t.pumpAndSettle();
      expect(store.favs.single.name, 'ΠΛΑΤΕΙΑ ΑΡΙΣΤΟΤΕΛΟΥΣ');
      expect(store.favs.single.lines, full ? isEmpty : ['01N']);
      expect(AppStore(prefs, city: City.thessaloniki).favs.single.name, 'ΠΛΑΤΕΙΑ ΑΡΙΣΤΟΤΕΛΟΥΣ');
    });
    }
  }
}
