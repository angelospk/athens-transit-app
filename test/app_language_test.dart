// The app's language: the device's, or Ελληνικά / English chosen on the welcome's globe or in «Ρυθμίσεις».
// The choice is saved, every screen and the texts outside the widget tree follow it at once, and «Διαγραφή
// όλων» brings back the device's.
import 'dart:io';

import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/main.dart' show TransitApp;
import 'package:athens_transit/ui/settings_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/welcome.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Api _api() => Api(client: MockClient((_) async => http.Response('', 503)), cache: DiskCache(dir: Directory.systemTemp.createTempSync()));

void main() {
  tearDown(() {
    appLocaleOverride = null;
    showWelcome.value = false;
  });

  test('setLocaleCode is saved, read back, drives deviceLocale and l10n, and reset clears it', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = AppStore(prefs);
    expect(store.localeCode, isNull);
    expect(store.locale, isNull);
    expect(deviceLocale, greek); // the tests' device (flutter_test_config.dart)

    store.setLocaleCode('en');
    expect(store.locale, english);
    expect(deviceLocale, english);
    expect(l10n.welcomeSkip, 'Skip');

    appLocaleOverride = null;
    final again = AppStore(prefs); // the next start
    expect(again.localeCode, 'en');
    expect(deviceLocale, english);
    expect(savedLocaleCode(prefs), 'en');

    again.setLocaleCode('xx'); // unknown: the device's
    expect(again.localeCode, isNull);
    expect(deviceLocale, greek);

    again.setLocaleCode('en');
    await again.reset();
    expect(again.localeCode, isNull);
    expect(deviceLocale, greek);
    expect(l10n.welcomeSkip, 'Παράλειψη');
    expect(AppStore(prefs).localeCode, isNull);
  });

  testWidgets('the welcome\'s globe switches the whole app to English at once', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = AppStore(prefs);
    final api = _api();
    showWelcome.value = true;
    await t.pumpWidget(Deps(store: store, live: LiveHub(api), api: api, child: TransitApp(prefs: prefs)));
    await t.pump();
    expect(find.text('Καλώς ήρθες στις Στάσεις'), findsOneWidget);
    final globe = find.byKey(const ValueKey('welcomeLanguageBtn'));
    expect(globe, findsOneWidget);
    expect(find.descendant(of: globe, matching: find.byIcon(Icons.language)), findsOneWidget);
    expect(find.byTooltip('Γλώσσα / Language'), findsOneWidget);

    await t.tap(globe);
    await t.pumpAndSettle();
    expect(find.descendant(of: find.byType(CheckedPopupMenuItem<String>), matching: find.text('Ελληνικά')), findsOneWidget);
    expect(find.descendant(of: find.byType(CheckedPopupMenuItem<String>), matching: find.text('English')), findsOneWidget);
    await t.tap(find.descendant(of: find.byType(CheckedPopupMenuItem<String>), matching: find.text('English')));
    await t.pumpAndSettle();

    expect(store.localeCode, 'en');
    expect(find.text('Welcome to Staseis'), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);
    expect(find.text('Καλώς ήρθες στις Στάσεις'), findsNothing);

    // Back to Greek, with the active language checked in the menu.
    await t.tap(globe);
    await t.pumpAndSettle();
    final checked = t.widget<CheckedPopupMenuItem<String>>(find.ancestor(of: find.text('English'), matching: find.byType(CheckedPopupMenuItem<String>)));
    expect(checked.checked, isTrue);
    await t.tap(find.descendant(of: find.byType(CheckedPopupMenuItem<String>), matching: find.text('Ελληνικά')));
    await t.pumpAndSettle();
    expect(find.text('Καλώς ήρθες στις Στάσεις'), findsOneWidget);
    expect(store.localeCode, 'el');
  });

  testWidgets('the welcome alone (no app around it) still shows the globe', (t) async {
    await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), home: WelcomeScreen(onDone: () {})));
    expect(find.byKey(const ValueKey('welcomeLanguageBtn')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('welcomeLanguageBtn')));
    await t.pumpAndSettle();
    await t.tap(find.text('English'));
    await t.pumpAndSettle(); // nothing to save it in: no error
    expect(find.text('Παράλειψη'), findsOneWidget);
  });

  testWidgets('«Ρυθμίσεις»: Γλώσσα in «Εμφάνιση και γλώσσα»; English switches the screen at once', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = AppStore(prefs);
    final api = _api();
    await t.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(Deps(
      store: store,
      live: LiveHub(api),
      api: api,
      child: ListenableBuilder(
        listenable: store,
        builder: (_, _) => MaterialApp(
          theme: buildTheme(Brightness.light),
          locale: store.locale,
          localeListResolutionCallback: (locales, _) => store.locale ?? debugLocale ?? resolveLocale(locales),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const Scaffold(body: SettingsScreen()),
        ),
      ),
    ));
    await t.pump();
    expect(find.text('Γλώσσα'), findsOneWidget);
    expect(find.text('Εμφάνιση και γλώσσα'), findsOneWidget);
    expect(find.text('Συστήματος'), findsOneWidget);
    await t.tap(find.text('English'));
    await t.pumpAndSettle();
    expect(store.localeCode, 'en');
    expect(find.text('Language'), findsOneWidget);
    expect(find.text('Theme'), findsOneWidget);
    expect(find.text('Appearance and language'), findsOneWidget);
    await t.tap(find.descendant(of: find.byKey(const ValueKey('settingsLanguage')), matching: find.text('System')));
    await t.pumpAndSettle();
    expect(store.localeCode, isNull);
    expect(find.text('Γλώσσα'), findsOneWidget);
  });
}
