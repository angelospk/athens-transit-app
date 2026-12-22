// «Ρυθμίσεις» in five groups (#27): Εμφάνιση και γλώσσα, Μετακινήσεις, Χάρτης, Ειδοποιήσεις, Δεδομένα. Each
// group is a header and one card with its controls; a group with nothing to show (no alerts in the city) is gone.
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

Future<AppStore> _settings(WidgetTester t, City city) async {
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(await SharedPreferences.getInstance(), city: city);
  final api = Api(city: city, cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
  await t.binding.setSurfaceSize(const Size(400, 2400)); // the whole list built at once
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(Deps(
    store: store,
    live: LiveHub(api),
    api: api,
    child: MaterialApp(key: ValueKey(city), theme: buildTheme(Brightness.light), home: const Scaffold(body: SettingsScreen())),
  ));
  await t.pump();
  return store;
}

const _groups = {
  'Εμφάνιση και γλώσσα': ['settingsTheme', 'settingsLanguage'],
  'Μετακινήσεις': ['settingsWalk', 'settingsPlanView'],
  'Χάρτης': ['settingsOfflineMap', 'settingsMapHelp'],
  'Ειδοποιήσεις': ['settingsLiveCard', 'settingsLastBus'],
  'Δεδομένα': ['settingsWidgetPlace', 'settingsDeleteAll'],
};
const _cards = {
  'Εμφάνιση και γλώσσα': 'settingsGroupLook',
  'Μετακινήσεις': 'settingsGroupTrips',
  'Χάρτης': 'settingsGroupMap',
  'Ειδοποιήσεις': 'settingsGroupAlerts',
  'Δεδομένα': 'settingsGroupData',
};

Finder _card(String title) => find.byKey(ValueKey(_cards[title]!));

void main() {
  testWidgets('five groups in order, each a header over one card with its own controls', (t) async {
    await _settings(t, City.athens);
    var above = double.negativeInfinity;
    for (final MapEntry(key: title, value: keys) in _groups.entries) {
      final header = find.text(title);
      expect(header, findsOneWidget, reason: title);
      // A header for screen readers, above its card.
      expect(t.getSemantics(header).flagsCollection.isHeader, isTrue, reason: title);
      final y = t.getTopLeft(header).dy;
      expect(y, greaterThan(above), reason: '$title out of order');
      above = y;
      expect(_card(title), findsOneWidget, reason: title);
      expect(t.getTopLeft(_card(title)).dy, greaterThan(y), reason: '$title: the card under its header');
      for (final k in keys) {
        expect(find.descendant(of: _card(title), matching: find.byKey(ValueKey(k))), findsOneWidget, reason: '$title: $k');
      }
      // A card of the shared design, one rule between its rows and none around it.
      final box = t.widget<Container>(_card(title)).decoration as BoxDecoration;
      expect(box, Ds.card(Tones.light));
      expect(find.descendant(of: _card(title), matching: find.byType(Divider)), findsNWidgets(keys.length - 1), reason: title);
    }
    expect(find.byType(Divider), findsNWidgets(5)); // only the rules inside the cards
    expect(find.byIcon(Icons.language), findsNothing); // the globe stays on the welcome
  });

  testWidgets('the controls still change the settings', (t) async {
    final store = await _settings(t, City.athens);
    await t.tap(find.descendant(of: find.byKey(const ValueKey('settingsTheme')), matching: find.text('Σκούρο')));
    await t.pump();
    expect(store.theme, ThemeMode.dark);
    final walk = store.walkMin;
    await t.tap(find.descendant(of: find.byKey(const ValueKey('settingsWalk')), matching: find.byTooltip('Περισσότερο')));
    await t.pump();
    expect(store.walkMin, walk + 1);
    expect(find.descendant(of: find.byKey(const ValueKey('settingsWalk')), matching: find.text('${walk + 1}′')), findsOneWidget);
    await t.tap(find.descendant(of: find.byKey(const ValueKey('settingsPlanView')), matching: find.text('Χρονογραμμή')));
    await t.pump();
    expect(store.planTimeline, isTrue);
    final live = store.liveDefault;
    await t.tap(find.byKey(const ValueKey('settingsLiveCard')));
    await t.pump();
    expect(store.liveDefault, !live);
  });

  testWidgets('a city without stop alerts has no «Ειδοποιήσεις» group', (t) async {
    await _settings(t, City.drama);
    expect(find.text('Ειδοποιήσεις'), findsNothing);
    expect(_card('Ειδοποιήσεις'), findsNothing);
    expect(find.byKey(const ValueKey('settingsLiveCard')), findsNothing);
    expect(find.byKey(const ValueKey('settingsLastBus')), findsNothing);
    for (final title in ['Εμφάνιση και γλώσσα', 'Μετακινήσεις', 'Χάρτης', 'Δεδομένα']) {
      expect(_card(title), findsOneWidget, reason: title);
    }
    // Thessaloniki has alerts but no Athens «Σπίτι»: the group with the live card alone.
    await _settings(t, City.thessaloniki);
    expect(find.descendant(of: _card('Ειδοποιήσεις'), matching: find.byKey(const ValueKey('settingsLiveCard'))), findsOneWidget);
    expect(find.byKey(const ValueKey('settingsLastBus')), findsNothing);
    expect(find.descendant(of: _card('Ειδοποιήσεις'), matching: find.byType(Divider)), findsNothing);
  });

  testWidgets('«Διαγραφή όλων» in «Δεδομένα» asks first; Άκυρο keeps everything', (t) async {
    final store = await _settings(t, City.athens);
    store.setWalkMin(9);
    await t.pump();
    final del = find.byKey(const ValueKey('settingsDeleteAll'));
    final err = Theme.of(t.element(del)).colorScheme.error;
    // Title and bin in the error colour.
    expect(t.widget<Text>(find.descendant(of: del, matching: find.text('Διαγραφή όλων των δεδομένων'))).style?.color, err);
    expect(IconTheme.of(t.element(find.descendant(of: del, matching: find.byIcon(Icons.delete_outline)))).color, err);
    await t.tap(del);
    await t.pumpAndSettle();
    expect(find.text('Διαγραφή όλων των δεδομένων;'), findsOneWidget);
    await t.tap(find.text('Άκυρο'));
    await t.pumpAndSettle();
    expect(find.text('Διαγραφή όλων των δεδομένων;'), findsNothing);
    expect(store.walkMin, 9);
  });
}
