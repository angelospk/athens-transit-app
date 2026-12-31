// A place shared from Google Maps (Android's share sheet: the title and a maps.app.goo.gl short link) opens on the
// map as a searched place does: its pin, the stops near it and «Διαδρομή προς εδώ», which plans the trip to it.
// The share comes over the app's links channel as the native side sends it (MainActivity.kt "share").
import 'package:athens_transit/data/links.dart';
import 'package:athens_transit/main.dart';
import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

const _long =
    'https://www.google.com/maps/place/%CE%A0%CE%BB%CE%B1%CF%84%CE%B5%CE%AF%CE%B1+%CE%9A%CE%BF%CE%BB%CF%89%CE%BD%CE%B1%CE%BA%CE%AF%CE%BF%CF%85/'
    '@37.9760,23.7400,17z/data=!3m1!4b1!4m6!3m5!1s0x14a1bd3e:0x1!8m2!3d37.9773!4d23.7414!16s';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'a place shared from Google Maps opens with «Διαδρομή προς εδώ»',
    (t) async {
      final net = athens()
        ..on(
          r'trips\.json$',
          (_) => json({
            'v': 'e2e',
            's': [
              ['ΚΟΛΩΝΑΚΙ', 37.9776, 23.7418, '060101'],
              ['ΠΛ. ΚΟΛΩΝΑΚΙΟΥ', 37.9769, 23.7409, '060102'],
            ],
            'l': {
              '060': {
                '1': [0, 1],
              },
              '025': {
                '1': [0, 1],
              },
            },
          }),
        )
        ..on(r'metro\.json$', (_) => json({'stations': []}))
        ..on(
          r'^https://maps\.app\.goo\.gl/kolonaki$',
          (_) => http.Response('', 302, headers: {'location': _long}),
        );

      await startApp(t, net, () async {
        await beat(t);
        await waitFor(t, find.byType(MapScreen));
        final store = t
            .element(find.byType(MapScreen))
            .findAncestorWidgetOfExactType<Deps>()!
            .store;
        await Links.init(
          (url) => openLink(store, url),
          onShare: (text, subject) =>
              openSharedPlace(store, text, subject: subject),
        );

        // Google Maps' share text, as MainActivity sends it while the app runs.
        const codec = StandardMethodCodec();
        await t.binding.defaultBinaryMessenger.handlePlatformMessage(
          'gr.staseis.app/links',
          codec.encodeMethodCall(
            const MethodCall('share', {
              'text': 'Πλατεία Κολωνακίου\nhttps://maps.app.goo.gl/kolonaki',
              'subject': null,
            }),
          ),
          (_) {},
        );

        // The short link is followed (no page fetched), and the place sheet opens at the pin with its stops.
        await waitFor(t, find.byKey(const ValueKey('placePlanTo')));
        expect(
          net.asked.where((u) => u.contains('maps.app.goo.gl')),
          hasLength(1),
        );
        expect(net.asked.where((u) => u.contains('google.com/maps')), isEmpty);
        expect(find.text('Πλατεία Κολωνακίου'), findsWidgets);
        expect(find.text('Διαδρομή προς εδώ'), findsOneWidget);
        expect(find.text('Στάσεις κοντά'), findsOneWidget);
        await waitFor(t, find.text('Κολωνάκι'));
        await idle(t, const Duration(seconds: 1));

        // «Διαδρομή προς εδώ»: the planner, with the shared place as the destination.
        await t.tap(find.byKey(const ValueKey('placePlanTo')));
        await waitFor(t, find.text('Διαδρομή'));
        await waitFor(t, find.text('Πλατεία Κολωνακίου'));
      });
    },
  );
}
