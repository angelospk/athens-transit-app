// A favourite with no chosen lines must show the same timetable as the stop panel.
import 'dart:convert';

import 'package:athens_transit/core/athens_time.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/stop_arrival_summary.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/menu.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'fixtures.g.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('favourite timetable and explicit widget stop selection', (
    t,
  ) async {
    final st = jsonDecode(fixtures['lines-040']!) as Map<String, dynamic>;
    final v = (st['variants'] as Map).values.first as Map;
    final id = (v['stops'] as List).first as String;
    final stop = (st['stops'] as Map)[id] as Map;
    final name = stop['name'] as String,
        lat = (stop['lat'] as num).toDouble(),
        lon = (stop['lon'] as num).toDouble();
    final net = athens()
      ..on(
        r'trips\.json$',
        (_) => json({
          'v': 'fav-schedule',
          's': [
            [name, lat, lon, id],
          ],
          'l': {
            '040': {
              'v': [0],
            },
          },
        }),
      )
      ..on(
        r'/v2/stops/',
        (_) => json({
          'stop': {'code': '040054'},
        }),
      )
      ..on(
        r'/v1/(?:lines/040|vehicles/tiles/\d+/\d+/\d+)$',
        (_) => json({
          'line': '040',
          'updated_at': nowS(),
          'next_update_at': nowS() + 30,
          'vehicles': [],
        }),
      )
      ..on(r'/v1/lines/040/schedule$', (_) {
        final w = athensWall(DateTime.now().toUtc());
        final minutes = w.hour * 60 + w.minute + 10;
        final time =
            '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';
        return json({
          'directions': [
            {
              'direction': v['direction'],
              'headsign': v['headsign'],
              'departures': [
                {'t': time},
              ],
            },
          ],
        });
      });
    await startApp(t, net, () async {
      await waitFor(t, find.byType(HomeBar));
      final d = Deps.of(t.element(find.byType(MapScreen)));
      d.store.addFav(
        FavStop(name: name, lat: lat, lon: lon),
      ); // [] means every line
      d.store.addFav(
        FavStop(
          name: 'ΔΕΥΤΕΡΗ ΣΤΑΣΗ',
          lat: lat + .01,
          lon: lon,
          lines: ['040'],
        ),
      );
      final favourites = find.byKey(const ValueKey('homeTab|Αγαπημένα'));
      final map = find.byType(MapScreen);
      final grip = find.byKey(const ValueKey('sheetGrip'));
      await waitFor(t, favourites.hitTestable());
      await t.tap(favourites);
      await waitFor(t, grip);
      // The sheet starts opening in a post-frame callback after tab layout.
      await t.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 20),
      );
      expect(
        t.getBottomLeft(map).dy - t.getTopLeft(grip).dy,
        closeTo(t.getSize(map).height / 2, 4),
      );
      final summary = find.byWidgetPredicate(
        (w) => w is StopArrivalSummary && w.name == name && w.lines.isEmpty,
      );
      final scheduled = find.byWidgetPredicate(
        (w) => w is EtaChip && w.tier == EtaTier.scheduled,
      );
      final favouriteTime = find.descendant(of: summary, matching: scheduled);
      await waitFor(t, favouriteTime);
      final clock = t.widget<EtaChip>(favouriteTime).text;
      expect(
        find.descendant(of: summary, matching: find.textContaining('~')),
        findsOneWidget,
      );
      expect(find.textContaining('Κωδ. 040054'), findsNothing);
      expect(find.textContaining('κανένα λεωφορείο με GPS'), findsNothing);
      await beat(t);
      mapSel.value = StopSel(
        StopRef(name: name, lat: lat, lon: lon, lines: ['040']),
      );
      await waitFor(t, find.byType(StopPanel));
      await waitFor(t, find.textContaining('~'));
      final stopTime = find.descendant(
        of: find.byType(StopPanel),
        matching: scheduled,
      );
      await waitFor(t, stopTime);
      expect(t.widget<EtaChip>(stopTime).text, clock);
      final list = find
          .descendant(
            of: find.byType(StopPanel),
            matching: find.byType(Scrollable),
          )
          .first;
      await t.scrollUntilVisible(
        find.textContaining('Κωδ. 040054'),
        150,
        scrollable: list,
      );
      expect(find.textContaining('Κωδ. 040054'), findsOneWidget);
      mapSel.value = null;
      openPage('Widgets', const WidgetsScreen());
      final widgetStops = find.byType(RadioListTile<String>);
      await waitFor(t, widgetStops);
      expect(widgetStops, findsNWidgets(2));
      final widgetStop = widgetStops.last;
      await t.ensureVisible(widgetStop);
      await waitFor(t, widgetStop.hitTestable());
      await t.tap(widgetStop);
      expect(d.store.widgetStop?.name, 'ΔΕΥΤΕΡΗ ΣΤΑΣΗ');
      await beat(t);
    });
  });
}
