// The web and the app share the static files built with the web deploy (metro.json and
// municipal-times.json). Pin the app to the same canonical source as the web's BASE_URL assets so a
// stale alias cannot split the two clients.
import 'dart:convert';

import 'package:athens_transit/data/api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'memory_cache.dart';

http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  test(
    'shared static transit files use the canonical web source on one host',
    () {
      expect(sharedStaticBase, 'https://staseis.gr');
      expect(metroUrl, 'https://staseis.gr/metro.json');
      expect(muniTimesUrl, 'https://staseis.gr/municipal-times.json');
      expect(
        {Uri.parse(metroUrl).origin, Uri.parse(muniTimesUrl).origin},
        {'https://staseis.gr'},
      );
    },
  );

  test(
    'metro and municipal timetables are requested from that canonical source',
    () async {
      final asked = <String>[];
      final api = Api(
        cache: MemoryCache(),
        client: MockClient((r) async {
          asked.add(r.url.toString());
          if (r.url.path == '/metro.json') {
            return _json({'lines': [], 'stations': []});
          }
          if (r.url.path.endsWith('/v2/municipal')) {
            return _json({
              'routes': [
                {
                  'id': 'osm:r1',
                  'ref': 'A',
                  'name': 'A',
                  'municipality': 'Δήμος',
                  'timetable_url': null,
                  'shape': [],
                  'stops': [],
                },
              ],
              'stops': <String, Object>{},
            });
          }
          if (r.url.path == '/municipal-times.json') {
            return _json({'v': 1, 'tables': []});
          }
          return http.Response('', 404);
        }),
      );
      await api.metro();
      await api.muni();
      expect(asked, contains(metroUrl));
      expect(asked, contains(muniTimesUrl));
      expect(asked.where((u) => u.contains('bus.haroldpoi.dev')), isEmpty);
    },
  );
}
