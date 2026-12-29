import 'dart:io';

import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/alerts_screen.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/menu.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppStore> _menu(WidgetTester tester, {City city = City.athens}) async {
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
        navigatorKey: navKey,
        theme: buildTheme(Brightness.light),
        home: const Scaffold(body: AppMenu()),
      ),
    ),
  );
  return store;
}

void main() {
  // Home-screen widgets exist on Android and iOS: the menu has the «Widgets» page on both.
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('«Widgets» in the menu on ${platform.name}', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      try {
        await _menu(tester);
        expect(find.text('Widgets'), findsOneWidget);
        expect(find.text('Ρυθμίσεις'), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  // Every city has the same menu; the planner is the backend's (plan), and «Γυρνάς σπίτι» is Athens's.
  testWidgets('the menu names the city; every city has the same items', (
    tester,
  ) async {
    await _menu(tester);
    expect(find.text('Αθήνα'), findsOneWidget);
    for (final x in ['Διαδρομή', 'Ενημερώσεις', 'Ειδοποιήσεις', 'Στατιστικά']) {
      expect(find.text(x), findsOneWidget, reason: x);
    }
    await _menu(tester, city: City.thessaloniki);
    expect(find.text('Θεσσαλονίκη'), findsOneWidget);
    expect(find.text('Γραμμές'), findsOneWidget);
    expect(
      find.text('Διαδρομή'),
      findsOneWidget,
    ); // the planner: the backend plans Thessaloniki (staseis-rt#197)
    for (final x in ['Ειδοποιήσεις', 'Στατιστικά', 'Ενημερώσεις', 'Widgets']) {
      expect(find.text(x), findsOneWidget, reason: x);
    }
  });

  // UX v2 (6A + 6B, Harold 2026-12-10): the same rows in every city. A timetable-only city has no vehicles, so no
  // live alerts or statistics: those rows stay faded. Widgets also show timetable arrivals.
  // The operator's announcements are missing in every city (rt#43).
  testWidgets(
    'a timetable-only city: the same rows, the missing ones faded and saying so',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await _menu(tester, city: City.drama);
        expect(find.text('Δράμα'), findsOneWidget);
        for (final x in [
          'Διαδρομή',
          'Γραμμές',
          'Ενημερώσεις',
          'Ειδοποιήσεις',
          'Μέρη',
          'Widgets',
          'Στατιστικά',
          'Ρυθμίσεις',
        ]) {
          expect(find.text(x), findsOneWidget, reason: x);
        }
        expect(
          find.text('όχι ακόμη στη Δράμα'),
          findsNWidgets(City.drama.plan ? 2 : 3),
        );
        await tester.tap(find.text('Widgets'));
        await tester.pumpAndSettle();
        expect(find.byType(WidgetsScreen), findsOneWidget);
        expect(find.text('Δεν υπάρχει ακόμη στη Δράμα'), findsNothing);
        expect(find.byType(FilledButton), findsOneWidget);
        expect(
          tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNull,
          reason:
              'Adding a widget requires a saved stop, not live GPS service.',
        );
        navKey.currentState!.pop();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Στατιστικά'));
        await tester.pumpAndSettle();
        expect(find.text('Δεν υπάρχει ακόμη στη Δράμα'), findsOneWidget);
        expect(find.textContaining('δεν στέλνουν θέση'), findsOneWidget);
        expect(find.text('Αλλαγή πόλης'), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets(
    'a live city: «Ενημερώσεις» opens AlertsScreen (no faded rows in Athens)',
    (tester) async {
      await _menu(tester);
      expect(find.text('όχι ακόμη στην Αθήνα'), findsNothing);
      await tester.tap(find.text('Ενημερώσεις'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(AlertsScreen), findsOneWidget);
      expect(find.text('Ενημερώσεις σήμερα'), findsOneWidget);
    },
  );

  testWidgets('«Πόλη» picks a city: the store switches to it', (tester) async {
    final store = await _menu(tester);
    await tester.tap(find.text('Πόλη'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Θεσσαλονίκη'));
    await tester.pumpAndSettle();
    expect(store.city, City.thessaloniki);
  });

  // The 28 citybus.gr cities (app#61): a list under the two big buttons, with a search and the service tag.
  testWidgets(
    '«Πόλη»: a search finds Πάτρα; a timetable-only city says so; a citybus city has the whole menu',
    (tester) async {
      final store = await _menu(tester);
      await tester.tap(find.text('Πόλη'));
      await tester.pumpAndSettle();
      expect(
        find.text('Αθήνα'),
        findsNWidgets(2),
      ); // the drawer's subtitle and the big button
      await tester.enterText(find.byType(TextField), 'δραμ');
      await tester.pumpAndSettle();
      expect(find.text('Δράμα'), findsOneWidget);
      expect(find.text('Μόνο Πρόγραμμα'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'πατ');
      await tester.pumpAndSettle();
      expect(find.text('Δράμα'), findsNothing);
      await tester.tap(find.text('Πάτρα'));
      await tester.pumpAndSettle();
      expect(store.city.id, 'patras');

      await _menu(tester, city: City.byId('patras'));
      expect(find.text('Πάτρα'), findsOneWidget);
      expect(find.text('Γραμμές'), findsOneWidget);
      // One menu in every city: the planner too (MOTIS behind /v2/plan, staseis-rt #211).
      for (final x in [
        'Διαδρομή',
        'Ειδοποιήσεις',
        'Στατιστικά',
        'Ενημερώσεις',
        'Widgets',
      ]) {
        expect(find.text(x), findsOneWidget, reason: x);
      }
    },
  );
}
