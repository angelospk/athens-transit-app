// A loop line lists its first stop twice (first = last). The bell of a stop row must bind the pass of that row's
// bus (its stop index), not the first occurrence of the stop id.
import 'dart:io';

import 'package:athens_transit/core/eta.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/alert_sheet.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _stops = {
  's0': StopInfo(name: 'ΑΦΕΤΗΡΙΑ', lat: 37.9, lon: 23.9),
  's1': StopInfo(name: '1η ΚΟΜΒΟΣ', lat: 37.9005, lon: 23.905),
  's2': StopInfo(name: 'ΑΥΛΑΚΙ', lat: 37.9, lon: 23.92),
  's3': StopInfo(name: '2η ΚΟΜΒΟΣ', lat: 37.9, lon: 23.9052),
};
const _shape = [(37.9, 23.9), (37.9005, 23.9005), (37.9005, 23.92), (37.9, 23.92), (37.9, 23.9)];
const _loop = ['s0', 's1', 's2', 's3', 's0']; // s0 at index 0 and 4

final _st = LineStatic(
  id: 'L',
  variants: {'v': Variant(headsign: 'ΑΦΕΤΗΡΙΑ - ΑΥΛΑΚΙ', direction: 0, shape: _shape, stops: _loop)},
  stops: _stops,
);

// A bus past the turn, heading for the last stop (s3, then s0 again).
final _live = LineLive.fromJson({
  'line': 'L',
  'updated_at': 1000,
  'next_update_at': 1030,
  'vehicles': [
    {'id': 'b1', 'line': 'L', 'lat': 37.9, 'lon': 23.92, 'position_at': 1000, 'variant': 'v', 'next_stop_id': 's3'},
  ],
});

void main() {
  test('arrivalsAt carries the index of the pass it is for: the second s0 of a loop', () {
    final a = arrivalsAt('s0', {'L': _st}, {'L': _live}, 1000).single;
    expect(a.stopIndex, 4);
  });

  testWidgets('the bell of a loop\'s start stop opens the sheet on that pass, not the first one', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final api = Api(client: MockClient((_) async => http.Response('', 503)), cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
    final hub = LiveHub(api)..statics['L'] = _st;
    final arrival = arrivalsAt('s0', {'L': _st}, {'L': _live}, 1000).single;
    await t.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(Deps(
      store: AppStore(prefs),
      live: hub,
      api: api,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showAlertSheet(context, stop: const StopRef(name: 'ΑΦΕΤΗΡΙΑ', lat: 37.9, lon: 23.9, lines: ['L']), arrival: arrival),
              child: const Text('bell'),
            ),
          ),
        ),
      ),
    ));
    await t.tap(find.text('bell'));
    await t.pumpAndSettle();
    expect(t.widget<AlertSheet>(find.byType(AlertSheet)).stopIndex, 4);
    hub.dispose();
  });
}
