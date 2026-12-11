// An alert's bus that ended its run (citybus cities give each run its own id): the panel says so and offers
// the alert's stop, one tap away; opened without a stop, only the line.
import 'dart:io';

import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/stop_screen.dart' show StopRef;
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/vehicle_screen.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _stop = StopRef(name: 'ΣΥΝΤΑΓΜΑ', lat: 37.975, lon: 23.735, lines: ['040']);

Future<void> _pump(WidgetTester t, {StopRef? stop}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final client = MockClient((r) async {
    final f = r.url.host == 'transit.haroldpoi.dev' ? 'line-040.json' : 'lines-040.json'; // live : static
    return http.Response(File('test/fixtures/$f').readAsStringSync(), 200, headers: {'content-type': 'application/json; charset=utf-8'});
  });
  final api = Api(client: client, cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
  await t.pumpWidget(Deps(
    store: AppStore(prefs),
    live: LiveHub(api, clockMs: () => (1791187847 + 20) * 1000),
    api: api,
    child: MaterialApp(
      theme: buildTheme(Brightness.light),
      home: Scaffold(body: VehiclePanel(line: '040', vehicleId: 'gone-1', stop: stop, scroll: ScrollController())),
    ),
  ));
  for (var i = 0; i < 200 && find.textContaining('δεν στέλνει θέση').evaluate().isEmpty; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await t.pump();
  }
}

void main() {
  setUp(() => mapSel.value = null);

  testWidgets('a bus gone from the line, opened from a stop: «Δες τη στάση» opens that stop', (t) async {
    await _pump(t, stop: _stop);
    expect(find.textContaining('δεν στέλνει θέση'), findsOneWidget);
    expect(find.text('Δες τα λεωφορεία του 040'), findsOneWidget);
    final btn = find.byKey(const ValueKey('vehicleSeeStop'));
    expect(btn, findsOneWidget);
    expect(find.descendant(of: btn, matching: find.textContaining('Δες τη στάση Σ')), findsOneWidget);
    await t.tap(btn);
    await t.pump();
    final sel = mapSel.value;
    expect(sel, isA<StopSel>());
    expect((sel as StopSel).stop.name, 'ΣΥΝΤΑΓΜΑ');
  });

  testWidgets('a bus gone from the line, opened without a stop: only the line', (t) async {
    await _pump(t);
    expect(find.textContaining('δεν στέλνει θέση'), findsOneWidget);
    expect(find.byKey(const ValueKey('vehicleSeeStop')), findsNothing);
  });
}
