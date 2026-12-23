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

  testWidgets('four cards, then dedicated location and notifications steps triggered by the primary button', (t) async {
    var loc = 0, notes = 0, done = 0;
    await t.pumpWidget(app(WelcomeScreen(
      onDone: () => done++,
      askLocation: () async => ++loc > 0,
      askNotifications: () async => ++notes < 0, // refused
    )));
    expect(find.text('Καλώς ήρθες στις Στάσεις'), findsOneWidget);
    for (var i = 0; i < 4; i++) {
      await t.tap(find.text('Επόμενο'));
      await t.pumpAndSettle();
    }
    // Dedicated Location step
    expect(find.text('Τοποθεσία'), findsOneWidget);
    expect(find.text('Χωρίς λογαριασμό, διαφημίσεις ή tracking'), findsOneWidget);
    expect(find.text('Όχι τώρα'), findsOneWidget);
    expect((loc, notes, done), (0, 0, 0));

    // Primary button proactively calls askLocation() and advances to Notifications step
    await t.tap(find.byKey(const ValueKey('ask-location')));
    await t.pumpAndSettle();
    expect((loc, notes, done), (1, 0, 0));
    expect(find.text('Ειδοποιήσεις'), findsOneWidget);
    expect(find.text('Όχι τώρα'), findsOneWidget);

    // Primary button proactively calls askNotifications() and finishes onboarding
    await t.tap(find.byKey(const ValueKey('ask-notifications')));
    await t.pumpAndSettle();
    expect((loc, notes, done), (1, 1, 1));
  });

  testWidgets('«Όχι τώρα» skips location and notifications without prompting', (t) async {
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
    expect(find.text('Τοποθεσία'), findsOneWidget);
    expect(find.text('Παράλειψη'), findsNothing);

    await t.tap(find.byKey(const ValueKey('skip-location')));
    await t.pumpAndSettle();
    expect(find.text('Ειδοποιήσεις'), findsOneWidget);
    expect((loc, notes, done), (0, 0, 0));

    await t.tap(find.byKey(const ValueKey('skip-notifications')));
    await t.pumpAndSettle();
    expect((loc, notes, done), (0, 0, 1));
  });

  testWidgets('«Παράλειψη» skips the tour, not the permissions', (t) async {
    var done = 0;
    await t.pumpWidget(app(WelcomeScreen(onDone: () => done++, askLocation: () async => true, askNotifications: () async => true)));
    await t.tap(find.text('Παράλειψη'));
    await t.pumpAndSettle();
    expect(find.text('Τοποθεσία'), findsOneWidget);
    expect(find.text('Παράλειψη'), findsNothing);
    expect(done, 0);
  });
}
