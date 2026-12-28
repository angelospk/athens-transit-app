// The map's initial vehicle loading: plain bar text after 400 ms, then gone when tiles arrive.
import 'dart:async';

import 'package:athens_transit/ui/map_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('initial map vehicles show plain text and hide on success', (
    t,
  ) async {
    final tiles = Completer<http.Response>();
    var asked = 0;
    final net = athens()
      ..on(r'/v1/vehicles/tiles/', (_) {
        asked++;
        return tiles.future;
      });
    await startApp(t, net, () async {
      await waitFor(t, find.byType(HomeBar));
      await waitUntil(t, () => asked > 0, 'the first vehicle tile request');
      await waitFor(
        t,
        find.text('Φορτώνουμε τα οχήματα…'),
        timeout: const Duration(seconds: 5),
      );
      await beat(t);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      await idle(t, const Duration(seconds: 2));

      tiles.complete(
        json({
          'updated_at': nowS(),
          'next_update_at': nowS() + 30,
          'vehicles': <Object>[],
        }),
      );
      await waitGone(t, find.text('Φορτώνουμε τα οχήματα…'));
      expect(find.textContaining('Δεν φορτώθηκαν τα οχήματα'), findsNothing);
    });
  });
}
