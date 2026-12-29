import 'package:athens_transit/ui/planner_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'the drawer opens the planner with one header and back returns to the map',
    (t) async {
      final net = athens()
        ..on(r'trips\.json$', (_) => json({'v': 'e2e', 's': [], 'l': {}}));
      await startApp(t, net, () async {
        final menu = find.byTooltip('Μενού').hitTestable();
        final drawer = find.byType(Drawer);
        final planner = find.byType(PlannerScreen);
        final entry = find
            .descendant(
              of: drawer,
              matching: find.widgetWithText(ListTile, 'Διαδρομή'),
            )
            .hitTestable();

        Future<void> openFromDrawer() async {
          await waitFor(t, menu);
          await t.tap(menu);
          await waitFor(t, entry);
          await t.tap(entry);
          await waitFor(t, find.text('Από').hitTestable());
          expect(planner, findsOneWidget);
          expect(find.widgetWithText(AppBar, 'Διαδρομή'), findsOneWidget);
          expect(find.byType(BackButton), findsOneWidget);
        }

        await openFromDrawer();
        await t.tap(find.byType(BackButton).hitTestable());
        await waitGone(t, planner);
        await waitFor(t, menu);
        expect(drawer.hitTestable(), findsNothing);

        await openFromDrawer();
        await t.binding.handlePopRoute();
        await waitGone(t, planner);
        await waitFor(t, menu);
        expect(drawer.hitTestable(), findsNothing);
      });
    },
  );
}
