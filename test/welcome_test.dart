import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/welcome.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget app(Widget home) => MaterialApp(theme: buildTheme(Brightness.light), home: home);

void main() {
  test('the welcome shows on a new install only, and once', () async {
    SharedPreferences.setMockInitialValues({});
    var p = await SharedPreferences.getInstance();
    expect(needsWelcome(p), isTrue);
    await markWelcomed(p);
    expect(needsWelcome(p), isFalse);

    // An install from before the welcome: it already has saved state, so it never sees it.
    SharedPreferences.setMockInitialValues({stateKey: '{}'});
    p = await SharedPreferences.getInstance();
    expect(needsWelcome(p), isFalse);
  });

  testWidgets('3 vector slides with combined location + notifications and denied feedback', (t) async {
    var loc = 0, notes = 0, done = 0;
    await t.pumpWidget(app(WelcomeScreen(
      onDone: () => done++,
      askLocation: () async => ++loc > 0, // granted
      askNotifications: () async {
        notes++;
        return false; // denied
      },
    )));
    // Slide 0: labeled language button + no static screenshot Image.asset
    expect(find.text('Καλώς ήρθες στις Στάσεις'), findsOneWidget);
    expect(find.text('Ελληνικά'), findsOneWidget);
    expect(find.byType(Image), findsNothing);

    await t.tap(find.byKey(const ValueKey('welcome-next')));
    await t.pumpAndSettle();
    // Slide 1: routes & alerts without stale "στο μενού" copy
    expect(find.text('Διαδρομές & ειδοποιήσεις'), findsOneWidget);
    expect(find.textContaining('στο μενού'), findsNothing);

    await t.tap(find.byKey(const ValueKey('welcome-next')));
    await t.pumpAndSettle();
    // Slide 2: both Location and Notifications combined
    expect(find.text('Τοποθεσία'), findsOneWidget);
    expect(find.text('Ειδοποιήσεις'), findsOneWidget);
    expect(find.text('Χωρίς λογαριασμό, διαφημίσεις ή tracking'), findsOneWidget);
    expect(find.text('Όχι τώρα'), findsOneWidget);
    expect((loc, notes, done), (0, 0, 0));

    // Grant location
    await t.tap(find.byKey(const ValueKey('ask-location')));
    await t.pumpAndSettle();
    expect((loc, notes, done), (1, 0, 0));
    expect(find.text('Δόθηκε'), findsOneWidget);

    // Deny notifications -> explicit feedback shown
    await t.tap(find.byKey(const ValueKey('ask-notifications')));
    await t.pumpAndSettle();
    expect((loc, notes, done), (1, 1, 0));
    expect(find.text('Δεν δόθηκε · δοκίμασε ξανά'), findsOneWidget);

    // Finish onboarding
    await t.tap(find.byKey(const ValueKey('welcome-start')));
    await t.pumpAndSettle();
    expect((loc, notes, done), (1, 1, 1));
  });

  testWidgets('«Παράλειψη» skips to combined permissions; «Όχι τώρα» finishes without prompting', (t) async {
    var loc = 0, notes = 0, done = 0;
    await t.pumpWidget(app(WelcomeScreen(
      onDone: () => done++,
      askLocation: () async {
        loc++;
        return true;
      },
      askNotifications: () async {
        notes++;
        return true;
      },
    )));
    await t.tap(find.text('Παράλειψη'));
    await t.pumpAndSettle();
    expect(find.text('Άδειες'), findsOneWidget);
    expect(find.text('Παράλειψη'), findsNothing);
    expect(done, 0);

    await t.tap(find.byKey(const ValueKey('skip-permissions')));
    await t.pumpAndSettle();
    expect((loc, notes, done), (0, 0, 1));
  });
}
