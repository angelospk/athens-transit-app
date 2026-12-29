import 'dart:convert';

import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/planner_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_cache.dart';

// «Μετρό, τραμ, προαστιακός» changes nothing while the backend's timed trips show (they hold the metro already): no chip then.
// With no timed trips (the planner fails) the chip stays: the metro estimate is still shown.
Future<void> _planner(WidgetTester tester, {required bool timedTrips}) async {
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(await SharedPreferences.getInstance());
  final nowS = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final plan = {
    'itineraries': [
      {
        'depart_at': nowS + 300,
        'arrive_at': nowS + 1500,
        'duration_s': 1200,
        'transfers': 0,
        'walk_m': 100,
        'legs': [
          {
            'kind': 'walk',
            'depart_at': nowS + 300,
            'arrive_at': nowS + 1500,
            'from': {'lat': 37.97, 'lon': 23.72},
            'to': {'lat': 37.98, 'lon': 23.73},
          },
        ],
      },
    ],
  };
  final api = Api(
    client: MockClient((r) async {
      final u = r.url.toString();
      if (u.contains('/v2/plan'))
        return timedTrips
            ? http.Response(jsonEncode(plan), 200)
            : http.Response('', 404);
      if (u.endsWith('trips.json'))
        return http.Response(jsonEncode({'v': '1', 's': [], 'l': {}}), 200);
      if (u.endsWith('lines.json')) return http.Response('[]', 200);
      if (u.endsWith('metro.json'))
        return http.Response(jsonEncode({'stations': []}), 200);
      return http.Response('', 404);
    }),
    cache: MemoryCache(),
  );
  planRequest.value = (
    from: (label: 'Α', pts: [(37.97, 23.72)]),
    to: (label: 'Β', pts: [(37.98, 23.73)]),
  );
  await tester.pumpWidget(
    Deps(
      store: store,
      live: LiveHub(api),
      api: api,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        home: const Scaffold(body: PlannerScreen()),
      ),
    ),
  );
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
}

void main() {
  testWidgets('timed trips shown: no «Μετρό, τραμ, προαστιακός» chip', (
    tester,
  ) async {
    await _planner(tester, timedTrips: true);
    expect(find.text('Επόμενες διαδρομές'), findsOneWidget);
    expect(find.text('Μετρό, τραμ, προαστιακός'), findsNothing);
  });

  testWidgets('no timed trips: the «Μετρό, τραμ, προαστιακός» chip stays', (
    tester,
  ) async {
    await _planner(tester, timedTrips: false);
    expect(find.text('Επόμενες διαδρομές'), findsNothing);
    expect(find.text('Μετρό, τραμ, προαστιακός'), findsOneWidget);
  });
}
