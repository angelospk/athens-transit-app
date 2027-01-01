// #147 parity with web 0962857: «Στείλε το στο Telegram» sends the trip link (?from=&to=&fn=&tn= on the
// city's page) and each ride's departure time, as the bot lists them.
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/plan_rows.dart' show PlanRow;
import 'package:athens_transit/ui/route_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

const _stopId = '100';
const _start = (38.0766, 23.8102),
    _board = (38.0737, 23.8083),
    _off = (37.9842, 23.7281),
    _end = (37.9754, 23.7354);

Map<String, dynamic> _leg(
  String kind,
  String? a,
  String? b,
  (double, double) p,
  (double, double) q,
  int dep,
  int arr, {
  String? line,
  String? mode,
  String? head,
  int? hops,
  int? dist,
}) => {
  'kind': kind,
  'from': {'stop': a, 'lat': p.$1, 'lon': p.$2},
  'to': {'stop': b, 'lat': q.$1, 'lon': q.$2},
  'depart_at': dep,
  'arrive_at': arr,
  'shape': [
    [p.$1, p.$2],
    [q.$1, q.$2],
  ],
  'line': ?line,
  'mode': ?mode,
  'headsign': ?head,
  'hops': ?hops,
  'distance_m': ?dist,
};

Map<String, dynamic> _plan(int n) => {
  'service_day': '2026-12-10',
  'after': n,
  'last': false,
  'walk_only': null,
  'sources': [],
  'lines': {
    'oasa:040': {
      'id': 'oasa:040',
      'label': '040',
      'mode': 'bus',
      'color': '#1122AA',
      'text_color': '#FFFFFF',
    },
  },
  'stops': {
    'oasa:$_stopId': {'id': 'oasa:$_stopId', 'name': 'ΑΡΧΗ'},
    'oasa:200': {'id': 'oasa:200', 'name': 'ΤΕΛΟΣ'},
  },
  'itineraries': [
    {
      'depart_at': n,
      'arrive_at': n + 1700,
      'duration_s': 1700,
      'transfers': 0,
      'walk_m': 500,
      'legs': [
        _leg(
          'walk',
          null,
          'oasa:$_stopId',
          _start,
          _board,
          n,
          n + 300,
          dist: 400,
        ),
        _leg(
          'ride',
          'oasa:$_stopId',
          'oasa:200',
          _board,
          _off,
          n + 420,
          n + 1500,
          line: 'oasa:040',
          mode: 'bus',
          head: 'ΤΕΛΟΣ',
          hops: 8,
        ),
        _leg(
          'walk',
          'oasa:200',
          null,
          _off,
          _end,
          n + 1500,
          n + 1700,
          dist: 200,
        ),
      ],
    },
  ],
};

String _hm(int seconds) =>
    RouteScreen.hm(DateTime.fromMillisecondsSinceEpoch(seconds * 1000));

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a planned trip shares its link and per-ride departure times', (
    t,
  ) async {
    // Refreshes across a minute boundary must return the same trip.
    final departAt = nowS() ~/ 60 * 60 + 120;
    final net = athens()
      ..on(
        r'trips\.json$',
        (_) => json({
          'v': 'e2e',
          's': [
            ['ΑΡΧΗ', _board.$1, _board.$2, _stopId],
            ['ΤΕΛΟΣ', _off.$1, _off.$2, '200'],
          ],
          'l': {
            '040': {
              '040-out': [0, 1],
            },
          },
        }),
      )
      ..on(r'metro\.json$', (_) => json({'stations': []}))
      ..on(r'/v2/plan\?', (_) => json(_plan(departAt)))
      ..on(
        '/v1/stops/$_stopId\$',
        (_) => json({
          'stop': {
            'id': _stopId,
            'name': 'ΑΡΧΗ',
            'lat': _board.$1,
            'lon': _board.$2,
          },
          'lines': ['040'],
          'arrivals': <Object>[],
          'usual': <Object>[],
          'warming': false,
          'refreshing': false,
          'updated_at': nowS(),
        }),
      );

    Map<String, Object?>? sentTrip;
    String? sentCity;
    final opened = <Uri>[];
    final previousRequester = tripTelegramRequester;
    final previousLauncher = tripShareLauncher;
    tripTelegramRequester = (trip, city) async {
      sentTrip = trip;
      sentCity = city;
      return null; // falls back to t.me/share/url, which the test launcher records
    };
    tripShareLauncher = (url) async {
      opened.add(url);
      return true;
    };
    addTearDown(() {
      tripTelegramRequester = previousRequester;
      tripShareLauncher = previousLauncher;
    });

    await startApp(t, net, () async {
      await beat(t);
      showPlanner(
        from: (label: 'Κηφισιά', pts: [_start]),
        to: (label: 'Σύνταγμα', pts: [_end]),
      );
      await waitFor(t, find.text('Επόμενες διαδρομές'));
      final row = find.byType(PlanRow);
      await waitFor(t, row);
      await t.tap(row.first);
      await waitFor(t, find.byType(RouteScreen));

      await waitFor(t, find.byKey(const ValueKey('routeShareTelegram')));
      await t.tap(find.byKey(const ValueKey('routeShareTelegram')));
      await waitUntil(
        t,
        () => sentTrip != null && opened.isNotEmpty,
        'the Telegram share',
      );

      expect(sentCity, 'athens');
      final trip = sentTrip!;
      final u = Uri.parse(trip['url']! as String);
      expect(u.scheme, 'https');
      expect(u.host, 'staseis.gr');
      expect(u.pathSegments, ['athens']);
      expect(u.queryParameters, {
        'from': '38.0766,23.8102',
        'fn': 'Κηφισιά',
        'to': '37.9754,23.7354',
        'tn': 'Σύνταγμα',
      });
      final rides = (trip['rides']! as List).cast<Map<String, Object?>>();
      expect(rides.map((r) => r['line']), ['040']);
      expect(rides.single['at'], _hm(departAt + 420));
      expect(opened.single.host, 't.me');
      await idle(t, const Duration(seconds: 1));
    });
  });
}
