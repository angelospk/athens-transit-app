import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/route_screen.dart';
import 'package:athens_transit/ui/trip_focus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'follow shows the current step and keeps trip actions under More',
    (t) async {
      final net = athens();
      final beforeShare = tripShareLauncher;
      final beforeToken = tripTelegramRequester;
      final sent = <Uri>[];
      tripTelegramRequester = (_, _) async => null;
      tripShareLauncher = (uri) async {
        sent.add(uri);
        return true;
      };
      addTearDown(() {
        tripShareLauncher = beforeShare;
        tripTelegramRequester = beforeToken;
      });

      await startApp(t, net, () async {
        final trip = ActiveTrip(
          from: (label: 'Ομόνοια', pts: [(37.981, 23.728)]),
          to: (label: 'Σύνταγμα', pts: [(37.975, 23.735)]),
          steps: const [
            RouteStep(
              kind: StepKind.walk,
              from: '',
              to: 'Πλατεία',
              toAt: (37.978, 23.731),
              min: 5,
            ),
            RouteStep(
              kind: StepKind.walk,
              from: 'Πλατεία',
              to: '',
              fromAt: (37.978, 23.731),
              min: 5,
            ),
          ],
          nowS: nowS() + 300,
        );
        startTripFocus(trip);
        final more = find.text('Περισσότερα').hitTestable();
        final all = find.text('Όλα τα βήματα').hitTestable();
        final remind = find.text('Πες μου πότε να ξεκινήσω');
        final share = find.text('Στείλε το στο Telegram').hitTestable();
        final reroute = find.text('Νέα διαδρομή από εδώ');

        await waitFor(t, more);
        expect(all, findsNothing);
        expect(remind, findsNothing);
        expect(share, findsNothing);
        expect(reroute, findsNothing);
        expect(find.text('Βήμα 1 από 2'), findsOneWidget);
        await t.tap(find.byKey(const ValueKey('tripNextStep')).hitTestable());
        await waitFor(t, find.text('Βήμα 2 από 2'));
        expect(trip.run.leg, 0);
        await t.tap(find.byKey(const ValueKey('tripPrevStep')).hitTestable());
        await waitFor(t, find.text('Βήμα 1 από 2'));

        await t.tap(more);
        await waitFor(t, all);
        expect(reroute, findsOneWidget);
        expect(remind, findsOneWidget);
        expect(share, findsOneWidget);
        await t.tap(share);
        await waitUntil(t, () => sent.isNotEmpty, 'the Telegram share action');
        expect(sent.single.host, 't.me');

        await t.tap(all);
        await waitFor(t, find.byKey(const ValueKey('tripStep1')).hitTestable());
        await t.tap(find.byKey(const ValueKey('tripStep1')).hitTestable());
        await waitGone(t, find.byKey(const ValueKey('tripStep1')));
        expect(find.text('Βήμα 2 από 2'), findsOneWidget);
        expect(trip.run.leg, 0);
        await t.tap(find.byKey(const ValueKey('tripStopBtn')).hitTestable());
        await waitGone(t, find.byKey(const ValueKey('tripFocusCard')));
        expect(activeTrip.value, isNull);
      });
    },
  );
}
