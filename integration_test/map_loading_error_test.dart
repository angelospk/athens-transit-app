// The map's initial vehicle loading fails: the same bar says so with «Ξανά», and retry loads.
import 'dart:async';

import 'package:athens_transit/ui/map_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'initial map vehicle failure shows «Δεν φορτώθηκαν τα οχήματα · Ξανά» and retry loads',
    (t) async {
      var fail = true;
      var asked = 0;
      var hold = false;
      final refresh = Completer<http.Response>();
      final retry = Completer<http.Response>();
      final net = athens()
        ..on(r'/v1/vehicles/tiles/', (_) {
          asked++;
          if (fail) {
            return hold ? refresh.future : json({'error': 'boom'}, 500);
          }
          return retry.future;
        });
      await startApp(t, net, () async {
        await waitFor(t, find.byType(HomeBar));
        await waitUntil(t, () => asked > 0, 'the first vehicle tile request');
        await waitFor(t, find.textContaining('Δεν φορτώθηκαν τα οχήματα'));
        expect(find.text('Δεν φορτώθηκαν τα οχήματα ·'), findsOneWidget);
        expect(find.text('Ξανά'), findsOneWidget);
        expect(find.text('Φορτώνουμε τα οχήματα…'), findsNothing);
        await beat(t);
        await idle(t, const Duration(milliseconds: 300));

        // A map move after failure must keep the error bar; it must not flash loading.
        final errorAsked = asked;
        hold = true;
        await t.drag(find.byType(MapLibreMap), const Offset(80, 40));
        await waitUntil(t, () => asked > errorAsked, 'a refresh tile request');
        await idle(t, const Duration(milliseconds: 600));
        expect(
          find.textContaining('Δεν φορτώθηκαν τα οχήματα'),
          findsOneWidget,
        );
        expect(find.text('Φορτώνουμε τα οχήματα…'), findsNothing);
        refresh.complete(json({'error': 'boom'}, 500));
        await idle(t, const Duration(milliseconds: 300));
        expect(
          find.textContaining('Δεν φορτώθηκαν τα οχήματα'),
          findsOneWidget,
        );
        expect(find.text('Φορτώνουμε τα οχήματα…'), findsNothing);

        fail = false;
        hold = false;
        final before = asked;
        await t.tap(find.byKey(const ValueKey('mapLoadRetry')));
        await waitUntil(
          t,
          () => asked > before,
          'the retry vehicle tile request',
        );
        await waitFor(
          t,
          find.text('Φορτώνουμε τα οχήματα…'),
          timeout: const Duration(seconds: 5),
        );
        await beat(t);
        retry.complete(
          json({
            'updated_at': nowS(),
            'next_update_at': nowS() + 30,
            'vehicles': <Object>[],
          }),
        );
        await waitGone(t, find.text('Φορτώνουμε τα οχήματα…'));
        expect(find.textContaining('Δεν φορτώθηκαν τα οχήματα'), findsNothing);
        expect(find.text('Ξανά'), findsNothing);
      });
    },
  );
}
