// A place shared from Google Maps or another map app (share sheet, geo:) opens on the map as a destination.
// The parser reads each app's link; openSharedPlace follows a short link, geocodes a name, and switches city.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/core/shared_place.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/links.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/main.dart' show openLink, openSharedPlace;
import 'package:athens_transit/ui/map_sel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

SharedPlace? p(String raw, {String? subject}) => parseSharedPlace(raw, subject: subject);

const _kolonaki = 'https://www.google.com/maps/place/%CE%A0%CE%BB%CE%B1%CF%84%CE%B5%CE%AF%CE%B1+%CE%9A%CE%BF%CE%BB%CF%89%CE%BD%CE%B1%CE%BA%CE%AF%CE%BF%CF%85/'
    '@37.9760,23.7400,17z/data=!3m1!4b1!4m6!3m5!1s0x14a1bd3e:0x1!8m2!3d37.9773!4d23.7414!16s%2Fg%2F11';

void main() {
  group('geo:', () {
    test('coordinates', () => expect(p('geo:37.9773,23.7414'), const SharedPlace(lat: 37.9773, lon: 23.7414)));
    test('with an altitude and uncertainty', () => expect(p('geo:37.9773,23.7414,100;u=35')?.at, (37.9773, 23.7414)));
    test('with a zoom', () => expect(p('geo:37.9773,23.7414?z=17'), const SharedPlace(lat: 37.9773, lon: 23.7414)));
    test('0,0 with coordinates and a label in q', () {
      expect(p('geo:0,0?q=37.9773,23.7414(Πλατεία Κολωνακίου)'), const SharedPlace(lat: 37.9773, lon: 23.7414, name: 'Πλατεία Κολωνακίου'));
      expect(p('geo:0,0?q=37.9773%2C23.7414%28Kolonaki%20Square%29'), const SharedPlace(lat: 37.9773, lon: 23.7414, name: 'Kolonaki Square'));
    });
    test('coordinates and a label', () {
      expect(p('geo:37.9773,23.7414?q=Kolonaki+Square'), const SharedPlace(lat: 37.9773, lon: 23.7414, name: 'Kolonaki Square'));
    });
    test('0,0 and an address: geocoded', () {
      expect(p('geo:0,0?q=Σκουφά+10,+Αθήνα'), const SharedPlace(query: 'Σκουφά 10, Αθήνα'));
      expect(p('geo:0,0?q=1600%20Amphitheatre'), const SharedPlace(query: '1600 Amphitheatre'));
    });
    test('nothing in it', () {
      expect(p('geo:0,0'), isNull);
      expect(p('geo:'), isNull);
      expect(p('geo:200,23'), isNull);
    });
    test('upper case scheme', () => expect(p('GEO:37.9773,23.7414')?.at, (37.9773, 23.7414)));
  });

  group('Google Maps', () {
    test('/place/: the pin (!3d !4d), not the view (@), and the name', () {
      expect(p(_kolonaki), const SharedPlace(lat: 37.9773, lon: 23.7414, name: 'Πλατεία Κολωνακίου'));
    });
    test('/place/ with only the view', () {
      expect(p('https://www.google.com/maps/place/Syntagma/@37.9755,23.7348,15z'), const SharedPlace(lat: 37.9755, lon: 23.7348, name: 'Syntagma'));
    });
    test('/place/ with only a name: geocoded', () {
      expect(p('https://www.google.com/maps/place/Kolonaki+Square'), const SharedPlace(name: 'Kolonaki Square', query: 'Kolonaki Square'));
    });
    test('/place/ of a dropped pin: coordinates as the name', () {
      expect(p('https://www.google.com/maps/place/37%C2%B058%2738.3%22N/@37.9773,23.7414,17z/data=!4m4!3m3!8m2!3d37.97730!4d23.74140')?.at,
          (37.9773, 23.7414));
    });
    test('?q= ?ll= ?destination= ?query=', () {
      expect(p('https://maps.google.com/?q=37.9773,23.7414'), const SharedPlace(lat: 37.9773, lon: 23.7414));
      expect(p('https://maps.google.com/maps?ll=37.9773,23.7414&z=17'), const SharedPlace(lat: 37.9773, lon: 23.7414));
      expect(p('https://www.google.com/maps/dir/?api=1&destination=37.9773%2C23.7414'), const SharedPlace(lat: 37.9773, lon: 23.7414));
      expect(p('https://www.google.com/maps/search/?api=1&query=37.9773,23.7414'), const SharedPlace(lat: 37.9773, lon: 23.7414));
      expect(p('https://www.google.com/maps/search/?api=1&query=Kolonaki+Square'), const SharedPlace(query: 'Kolonaki Square'));
      expect(p('https://maps.google.com/?q=Σύνταγμα&ll=37.9755,23.7348'), const SharedPlace(lat: 37.9755, lon: 23.7348, name: 'Σύνταγμα'));
    });
    test('/maps/search/<text>/ and /maps/dir/ to a place', () {
      expect(p('https://www.google.com/maps/search/Kolonaki/@37.97,23.74,15z'), const SharedPlace(lat: 37.97, lon: 23.74, name: 'Kolonaki'));
      expect(p('https://www.google.gr/maps/dir//Syntagma+Square'), const SharedPlace(query: 'Syntagma Square'));
    });
    test('/maps/dir/ to a named place: the view (@) is not the destination, the name is geocoded', () {
      expect(p('https://www.google.com/maps/dir/Piraeus/Syntagma+Square/@37.95,23.68,13z'), const SharedPlace(query: 'Syntagma Square'));
      expect(p('https://www.google.com/maps/dir//Syntagma+Square/@37.95,23.68,13z/data=!4m2!4m1!3e3'), const SharedPlace(query: 'Syntagma Square'));
      // Its pin (!3d !4d) or coordinates as the destination: those.
      expect(p('https://www.google.com/maps/dir//Syntagma/@37.95,23.68,13z/data=!4m5!1m0!1m3!2m2!1d23.7348!2d37.9755!3d37.9755!4d23.7348')?.at, (37.9755, 23.7348));
      expect(p('https://www.google.com/maps/dir/Piraeus/37.9755,23.7348/@37.95,23.68,13z')?.at, (37.9755, 23.7348));
      // No destination named: the view is all there is.
      expect(p('https://www.google.com/maps/dir/@37.95,23.68,13z')?.at, (37.95, 23.68));
    });
    test('short links: followed later', () {
      for (final u in ['https://maps.app.goo.gl/xyz123', 'https://goo.gl/maps/AbC', 'https://g.co/kgs/q1w2']) {
        expect(p(u), SharedPlace(shortUrl: Uri.parse(u)), reason: u);
      }
    });
    test('the Android share text: the title and the short link', () {
      expect(p('Πλατεία Κολωνακίου\nhttps://maps.app.goo.gl/xyz123'),
          SharedPlace(name: 'Πλατεία Κολωνακίου', shortUrl: Uri.parse('https://maps.app.goo.gl/xyz123')));
      expect(p('Πλατεία Κολωνακίου\nΠλατεία Κολωνακίου, Αθήνα 106 73\nhttps://maps.app.goo.gl/xyz123'),
          SharedPlace(name: 'Πλατεία Κολωνακίου', shortUrl: Uri.parse('https://maps.app.goo.gl/xyz123')));
      expect(p('https://maps.app.goo.gl/xyz123', subject: 'Πλατεία Κολωνακίου'),
          SharedPlace(name: 'Πλατεία Κολωνακίου', shortUrl: Uri.parse('https://maps.app.goo.gl/xyz123')));
    });
    test('a dropped pin: its heading is not a name', () {
      expect(p('Shared pin\nNear Σύνταγμα\nhttps://maps.app.goo.gl/xyz123'),
          SharedPlace(name: 'Near Σύνταγμα', shortUrl: Uri.parse('https://maps.app.goo.gl/xyz123')));
      expect(p('Dropped pin\nhttps://maps.app.goo.gl/xyz123'), SharedPlace(shortUrl: Uri.parse('https://maps.app.goo.gl/xyz123')));
    });
    test('the long link in a share text, the text gives the name', () {
      expect(p('Kolonaki\n$_kolonaki'), const SharedPlace(lat: 37.9773, lon: 23.7414, name: 'Kolonaki'));
    });
    test('google.com that is not Maps is not a place', () => expect(p('https://www.google.com/search?q=37.9773,23.7414'), isNull));
  });

  group('other map apps', () {
    test('Apple Maps', () {
      expect(p('https://maps.apple.com/?ll=37.9773,23.7414&q=Kolonaki'), const SharedPlace(lat: 37.9773, lon: 23.7414, name: 'Kolonaki'));
      expect(p('https://maps.apple.com/?coordinate=37.9773,23.7414&name=Kolonaki'), const SharedPlace(lat: 37.9773, lon: 23.7414, name: 'Kolonaki'));
      expect(p('https://maps.apple.com/?address=Skoufa+10,+Athens'), const SharedPlace(query: 'Skoufa 10, Athens'));
      expect(p('https://maps.apple.com/?q=37.9773,23.7414'), const SharedPlace(lat: 37.9773, lon: 23.7414));
    });
    test('OpenStreetMap', () {
      expect(p('https://www.openstreetmap.org/?mlat=37.9773&mlon=23.7414#map=17/37.9770/23.7410'), const SharedPlace(lat: 37.9773, lon: 23.7414));
      expect(p('https://www.openstreetmap.org/#map=17/37.9773/23.7414'), const SharedPlace(lat: 37.9773, lon: 23.7414));
      expect(p('https://osm.org/go/xyz?m='), isNull);
    });
    test('Waze', () {
      expect(p('https://waze.com/ul?ll=37.9773,23.7414&navigate=yes'), const SharedPlace(lat: 37.9773, lon: 23.7414));
      expect(p('https://www.waze.com/ul?to=ll.37.9773%2C23.7414'), const SharedPlace(lat: 37.9773, lon: 23.7414));
      expect(p('https://ul.waze.com/ul?q=Kolonaki'), const SharedPlace(query: 'Kolonaki'));
      final h = p('https://waze.com/ul/hswbbh15pk')!.at!; // a geohash near Syntagma
      expect(h.$1, closeTo(37.9755, 0.001));
      expect(h.$2, closeTo(23.7348, 0.001));
    });
    test('HERE WeGo', () {
      expect(p('https://share.here.com/l/37.9773,23.7414,Kolonaki?z=16')?.at, (37.9773, 23.7414));
      expect(p('https://wego.here.com/?map=37.9773,23.7414,16,normal')?.at, (37.9773, 23.7414));
    });
    test('Organic Maps: the name', () {
      expect(p('Kolonaki\nhttps://omaps.app/c4Lm2bCAhQ/Πλατεία_Κολωνακίου'), const SharedPlace(name: 'Kolonaki', query: 'Πλατεία Κολωνακίου'));
    });
    test('plain coordinates', () {
      expect(p('37.9773, 23.7414'), const SharedPlace(lat: 37.9773, lon: 23.7414));
      expect(p('37.97730,23.74140'), const SharedPlace(lat: 37.9773, lon: 23.7414));
      expect(p('Συνάντηση εδώ: 37.9773, 23.7414'), const SharedPlace(lat: 37.9773, lon: 23.7414));
      expect(p('Kolonaki\n37.9773, 23.7414'), const SharedPlace(lat: 37.9773, lon: 23.7414, name: 'Kolonaki'));
    });
  });

  group('plain text and what is not a place', () {
    test('an address: geocoded', () {
      expect(p('Σκουφά 10, Αθήνα'), const SharedPlace(query: 'Σκουφά 10, Αθήνα'));
      expect(p('Πλατεία Κολωνακίου\nΑθήνα 106 73'), const SharedPlace(query: 'Πλατεία Κολωνακίου, Αθήνα 106 73'));
    });
    test('a staseis.gr link is the deep link\'s', () {
      expect(p('https://staseis.gr/athens/stop/oasa-60718'), isNull);
      expect(p('Στάση\nhttps://staseis.gr/athens/stop/oasa-60718'), isNull);
      expect(p('https://staseis.gr/?stop=oasa:1&q=37.9,23.7'), isNull);
    });
    test('another site', () {
      expect(p('https://example.com/a?q=37.9773,23.7414'), isNull);
      expect(p('Look at this https://www.youtube.com/watch?v=x'), isNull);
    });
    test('empty, numbers, a long message', () {
      expect(p(''), isNull);
      expect(p('   \n  '), isNull);
      expect(p('12345'), isNull);
      expect(p(List.filled(10, 'a line of a long message').join('\n')), isNull);
    });
    test('out of range coordinates', () => expect(p('95.1234, 23.7414'), isNull));
  });

  group('cityForPoint', () {
    test('a city\'s centre and its outskirts', () {
      expect(cityForPoint((37.9773, 23.7414)), City.athens);
      expect(cityForPoint((40.6264, 22.9484)), City.thessaloniki); // Λευκός Πύργος
      expect(cityForPoint((38.2466, 21.7346)), City.patras);
      expect(cityForPoint((35.3387, 25.1442)), City.heraklion);
    });
    test('outside every city', () {
      expect(cityForPoint((48.8584, 2.2945)), isNull); // Paris
      expect(cityForPoint((36.4, 28.2)), isNull); // Rhodes
    });
  });

  group('Links.shareOf', () {
    test('a map, a string, nothing', () {
      expect(Links.shareOf({'text': 'geo:1,2', 'subject': 'X'}), (text: 'geo:1,2', subject: 'X'));
      expect(Links.shareOf({'text': 'geo:1,2', 'subject': ' '}), (text: 'geo:1,2', subject: null));
      expect(Links.shareOf('geo:1,2'), (text: 'geo:1,2', subject: null));
      expect(Links.shareOf({'text': ''}), isNull);
      expect(Links.shareOf(42), isNull);
      expect(Links.shareOf(null), isNull);
    });
  });

  group('Api.resolveRedirect', () {
    Api api(Map<String, http.Response> answers, List<String> asked) => Api(
          cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
          client: MockClient((r) async {
            asked.add('${r.method} ${r.url}');
            expect(r.followRedirects, isFalse);
            return answers['${r.url}'] ?? http.Response('', 404);
          }),
        );

    test('follows a short link to the long one, without fetching it', () async {
      final asked = <String>[];
      final a = api({
        'https://maps.app.goo.gl/xyz123': http.Response('', 302, headers: {'location': _kolonaki}),
      }, asked);
      expect(await a.resolveRedirect(Uri.parse('https://maps.app.goo.gl/xyz123')), Uri.parse(_kolonaki));
      expect(asked, ['GET https://maps.app.goo.gl/xyz123']);
    });

    test('a chain, a relative location and the cookie wall', () async {
      final a = api({
        'https://goo.gl/maps/AbC': http.Response('', 301, headers: {'location': 'https://maps.app.goo.gl/next'}),
        'https://maps.app.goo.gl/next': http.Response('', 302, headers: {
          'location': 'https://consent.google.com/ml?continue=${Uri.encodeQueryComponent('https://maps.google.com/?q=37.9773,23.7414')}',
        }),
      }, []);
      expect(await a.resolveRedirect(Uri.parse('https://goo.gl/maps/AbC')), Uri.parse('https://maps.google.com/?q=37.9773,23.7414'));
    });

    test('another host, a loop, no redirect, offline: null', () async {
      final asked = <String>[];
      final a = api({
        'https://maps.app.goo.gl/evil': http.Response('', 302, headers: {'location': 'https://example.com/x'}),
        'https://maps.app.goo.gl/loop': http.Response('', 302, headers: {'location': 'https://maps.app.goo.gl/loop'}),
      }, asked);
      expect(await a.resolveRedirect(Uri.parse('https://maps.app.goo.gl/evil')), isNull);
      expect(await a.resolveRedirect(Uri.parse('https://maps.app.goo.gl/loop'), maxHops: 3), isNull);
      expect(asked.where((u) => u.endsWith('/loop')).length, 3);
      expect(await a.resolveRedirect(Uri.parse('https://maps.app.goo.gl/none')), isNull);
      expect(await a.resolveRedirect(Uri.parse('https://example.com/x')), isNull);
      expect(asked.any((u) => u.contains('example.com')), isFalse);
      final off = Api(
        cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
        client: MockClient((_) async => throw http.ClientException('offline')),
      );
      expect(await off.resolveRedirect(Uri.parse('https://maps.app.goo.gl/xyz123')), isNull);
    });
  });

  group('openSharedPlace', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    late AppStore store;
    late List<String> asked;
    var offline = false;

    Api api(City c) => Api(
          city: c,
          cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
          client: MockClient((r) async {
            asked.add('${r.url}');
            if (offline) throw http.ClientException('offline');
            final u = r.url.toString();
            if (u == 'https://maps.app.goo.gl/kolonaki') return http.Response('', 302, headers: {'location': _kolonaki});
            if (u == 'https://maps.app.goo.gl/pin') {
              return http.Response('', 302, headers: {'location': 'https://maps.google.com/?q=37.97550,23.73480'});
            }
            if (u == 'https://maps.app.goo.gl/nothing') return http.Response('', 302, headers: {'location': 'https://www.google.com/maps'});
            if (r.url.host == 'geocode.haroldpoi.dev') {
              final q = r.url.queryParameters['q'];
              final feats = q == 'Σκουφά 10, Αθήνα' || q == 'Αγνωστο Μέρος'
                  ? [
                      {
                        'geometry': {'coordinates': [23.7395, 37.9790]},
                        'properties': {'street': 'Σκουφά', 'housenumber': '10', 'city': 'Αθήνα'},
                      },
                    ]
                  : [];
              return http.Response(jsonEncode({'features': feats}), 200, headers: {'content-type': 'application/json; charset=utf-8'});
            }
            return http.Response('{}', 404);
          }),
        );

    setUp(() async {
      mapSel.value = null;
      asked = [];
      offline = false;
      SharedPreferences.setMockInitialValues({});
      store = AppStore(await SharedPreferences.getInstance());
    });

    PlaceSel sel() => mapSel.value as PlaceSel;

    test('a Google Maps share: the short link followed, the share\'s title kept', () async {
      expect(await openSharedPlace(store, 'Πλατεία Κολωνακίου\nhttps://maps.app.goo.gl/kolonaki', api: api), isTrue);
      expect((sel().name, sel().at), ('Πλατεία Κολωνακίου', (37.9773, 23.7414)));
      expect(store.city, City.athens);
    });

    test('a dropped pin: its "Near" line, the redirect\'s coordinates', () async {
      await openSharedPlace(store, 'Shared pin\nNear Σύνταγμα\nhttps://maps.app.goo.gl/pin', api: api);
      expect((sel().name, sel().at), ('Near Σύνταγμα', (37.9755, 23.7348)));
    });

    test('a pin without a name: its coordinates as the title', () async {
      await openSharedPlace(store, 'geo:37.9773,23.7414', api: api);
      expect((sel().name, sel().at), ('37.97730, 23.74140', (37.9773, 23.7414)));
      expect(asked, isEmpty);
    });

    test('a Thessaloniki pin from Athens switches the city first', () async {
      expect(store.city, City.athens);
      await openSharedPlace(store, 'Λευκός Πύργος\nhttps://www.google.com/maps/place/White+Tower/@40.62,22.94,17z/data=!3d40.6264!4d22.9484', api: api);
      expect(store.city, City.thessaloniki);
      expect((sel().name, sel().at), ('Λευκός Πύργος', (40.6264, 22.9484)));
    });

    test('an address is geocoded', () async {
      await openSharedPlace(store, 'Σκουφά 10, Αθήνα', api: api);
      expect((sel().name, sel().at), ('Σκουφά 10', (37.9790, 23.7395)));
    });

    test('a short link that leads nowhere: the title is geocoded', () async {
      await openSharedPlace(store, 'Αγνωστο Μέρος\nhttps://maps.app.goo.gl/nothing', api: api);
      expect((sel().name, sel().at), ('Αγνωστο Μέρος', (37.9790, 23.7395)));
    });

    test('a newer share while an older one still resolves: the newer one opens, the older nothing', () async {
      final hold = Completer<void>();
      Api slow(City c) => Api(
            city: c,
            cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
            client: MockClient((r) async {
              if (r.url.toString() == 'https://maps.app.goo.gl/kolonaki') {
                await hold.future;
                return http.Response('', 302, headers: {'location': _kolonaki});
              }
              return http.Response('{}', 404);
            }),
          );
      final older = openSharedPlace(store, 'Πλατεία Κολωνακίου\nhttps://maps.app.goo.gl/kolonaki', api: slow);
      expect(await openSharedPlace(store, 'Λευκός Πύργος\nhttps://www.google.com/maps/place/White+Tower/@40.62,22.94,17z/data=!3d40.6264!4d22.9484', api: slow), isTrue);
      hold.complete();
      expect(await older, isFalse);
      expect((sel().name, sel().at), ('Λευκός Πύργος', (40.6264, 22.9484)));
      expect(store.city, City.thessaloniki);
    });

    test('offline with a short link and no name: nothing opens, no throw', () async {
      offline = true;
      expect(await openSharedPlace(store, 'https://maps.app.goo.gl/kolonaki', api: api), isFalse);
      expect(mapSel.value, isNull);
      expect(store.city, City.athens);
    });

    test('a staseis.gr link shared to the app opens as the link', () async {
      expect(await openSharedPlace(store, 'Στάση\nhttps://staseis.gr/thessaloniki/', api: api), isTrue);
      expect(store.city, City.thessaloniki);
      expect(mapSel.value, isNull);
      expect(asked, isEmpty);
    });

    test('another site: not a place', () async {
      expect(await openSharedPlace(store, 'https://example.com/', api: api), isFalse);
      expect(mapSel.value, isNull);
      expect(asked, isEmpty);
    });

    test('openLink opens a map link, never geocodes plain text', () async {
      await openLink(store, 'geo:0,0?q=37.9773,23.7414(Kolonaki)', api: api);
      expect((sel().name, sel().at), ('Kolonaki', (37.9773, 23.7414)));
      mapSel.value = null;
      await openLink(store, 'Σκουφά 10, Αθήνα', api: api);
      expect(mapSel.value, isNull);
      expect(asked, isEmpty);
    });
  });
}
