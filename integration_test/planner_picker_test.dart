import 'dart:async';

import 'package:athens_transit/ui/map_sel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'a station that loads during address search can be selected without reopening',
    (t) async {
      final loadMetro = Completer<void>();
      addTearDown(() {
        if (!loadMetro.isCompleted) loadMetro.complete();
      });
      final net = athens()
        ..on(r'trips\.json$', (_) => json({'v': 'e2e', 's': [], 'l': {}}))
        ..on(r'metro\.json$', (_) async {
          await loadMetro.future;
          return json({
            'lines': [],
            'stations': [
              {
                'name': 'Σύνταγμα',
                'lat': 37.9756,
                'lon': 23.7356,
                'lines': ['M2', 'M3'],
              },
            ],
          });
        })
        ..on(r'geocode\.haroldpoi\.dev/api', (_) => json({'features': []}));

      await startApp(t, net, () async {
        showPlanner();
        await waitFor(t, find.text('Προς').hitTestable());
        await t.tap(find.text('Προς'));
        final search = find.byWidgetPredicate(
          (widget) =>
              widget is TextField &&
              widget.decoration?.hintText?.startsWith('Προς:') == true,
        );
        await waitFor(t, search.hitTestable());
        await t.enterText(search, 'Σύνταγμα');
        await t.pump();

        final station = find.ancestor(
          of: find.byIcon(Icons.subway_outlined),
          matching: find.widgetWithText(ListTile, 'Σύνταγμα'),
        );
        expect(station, findsNothing);
        loadMetro.complete();
        await waitFor(t, station.hitTestable());
        expect(t.widget<TextField>(search).controller!.text, 'Σύνταγμα');
        await t.tap(station);
        await waitGone(t, search);
        expect(find.text('Σύνταγμα'), findsOneWidget);
      });
    },
  );
}
