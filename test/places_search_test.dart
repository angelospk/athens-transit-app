// The 0 ms place search: the bundled gazetteer (assets/places_el.json), Tachyon's per-query cache with
// prefix filtering, the merge of the two lists, and the autocomplete suffix.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/address_rules.dart';
import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/core/names.dart' show buildGreeklishDict, greeklishToGreekQuery, setAccents;
import 'package:athens_transit/core/nearby.dart' show fold;
import 'package:athens_transit/core/places_index.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart' show AppStore;
import 'package:athens_transit/ui/map_screen.dart' show AreaSearch;
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/planner_screen.dart' show askPlace;
import 'package:athens_transit/ui/search.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _tachyon(List<(String, double, double)> ps) => http.Response(
  jsonEncode({
    'features': [
      for (final (n, lat, lon) in ps)
        {
          'properties': {'name': n, 'city': 'Αθήνα'},
          'geometry': {
            'coordinates': [lon, lat],
          },
        },
    ],
  }),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Api _api(http.Client c) => Api(
  client: c,
  cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
);

void main() {
  late PlacesIndex ix;
  late Map<String, dynamic> raw;

  tearDown(() {
    mapSel.value = null;
    addressPin.value = null;
  });

  setUpAll(() {
    final s = File('assets/places_el.json').readAsStringSync();
    raw = jsonDecode(s) as Map<String, dynamic>;
    ix = PlacesIndex.parse(s);
  });

  group('assets/places_el.json', () {
    test('is small and covers every city', () {
      expect(File('assets/places_el.json').lengthSync(), lessThanOrEqualTo(150 * 1024));
      for (final c in City.values) {
        expect((raw[c.id] as List?)?.length ?? 0, greaterThanOrEqualTo(5), reason: '${c.id} has (almost) no places');
      }
      expect((raw['athens'] as List).length, greaterThanOrEqualTo(150));
      expect((raw['thessaloniki'] as List).length, greaterThanOrEqualTo(60));
    });

    test('every row has a name and a point inside its city', () {
      for (final MapEntry(:key, :value) in raw.entries) {
        final c = City.values.firstWhere((c) => c.id == key);
        final b = c.box;
        for (final r in value as List) {
          r as List;
          expect(r[0], isA<String>().having((s) => s.trim(), 'name', isNotEmpty), reason: '$key $r');
          expect(r[1], isA<String>(), reason: '$key $r');
          final lat = (r[2] as num).toDouble(), lon = (r[3] as num).toDouble();
          expect(lat >= b.s && lat <= b.n && lon >= b.w && lon <= b.e, isTrue, reason: '$key ${r[0]} at $lat,$lon is outside ${c.id}');
          if (r.length > 4) {
            expect(r[4], everyElement(isA<String>()), reason: '$key $r');
          }
        }
      }
    });

    test('names are not repeated in one spot', () {
      for (final MapEntry(:key, :value) in raw.entries) {
        final seen = <String>{};
        for (final r in value as List) {
          final k = '${r[0]}|${(r[2] as num).toStringAsFixed(2)}|${(r[3] as num).toStringAsFixed(2)}';
          expect(seen.add(k), isTrue, reason: '$key: ${r[0]} twice');
        }
      }
    });
  });

  group('searchLocalPlaces', () {
    String? first(String city, String q) => ix.search(city, q).firstOrNull?.name;

    test('short names people type find the place first', () {
      expect(first('athens', 'ΚΠΙΣΝ'), contains('Νιάρχος'));
      expect(first('athens', 'κπισν'), contains('Νιάρχος'));
      expect(first('athens', 'νιαρχ'), contains('Νιάρχος'));
      expect(first('athens', 'snfcc'), contains('Νιάρχος'));
      expect(first('athens', 'ΟΑΚΑ'), startsWith('Ολυμπιακό'));
      expect(first('athens', 'oaka'), startsWith('Ολυμπιακό'));
      expect(first('athens', 'ΣΕΦ'), contains('Ειρήνης'));
      expect(first('athens', 'ΚΑΤ'), contains('ΚΑΤ'));
      expect(first('athens', 'ΕΚΠΑ'), isNotNull);
      expect(first('athens', 'ΕΜΠ'), contains('Πολυτεχνείο'));
      expect(first('thessaloniki', 'ΑΠΘ'), startsWith('Αριστοτέλειο'));
      expect(first('thessaloniki', 'apth'), startsWith('Αριστοτέλειο'));
    });

    test('accents and case are ignored', () {
      expect(first('athens', 'αεροδρομιο'), contains('Αερολιμένας'));
      expect(first('athens', 'ΕΞΑΡΧΕΙΑ'), 'Εξάρχεια');
      expect(first('athens', 'εξαρ'), 'Εξάρχεια');
      expect(first('athens', 'κουκακι'), 'Κουκάκι');
      expect(first('athens', 'Κολωνάκι'), 'Κολωνάκι');
      expect(first('thessaloniki', 'λευκος'), 'Λευκός Πύργος');
      expect(first('thessaloniki', 'Λαδαδικα'), 'Λαδάδικα');
    });

    test('Greeklish, whole and half typed', () {
      expect(first('athens', 'kolonaki'), 'Κολωνάκι');
      expect(first('athens', 'kolon'), 'Κολωνάκι');
      expect(first('athens', 'exarch'), 'Εξάρχεια');
      expect(first('athens', 'aerodr'), contains('Αερολιμένας'));
      expect(first('athens', 'pagkrati'), 'Παγκράτι');
      expect(first('athens', 'glyfada'), 'Γλυφάδα');
      expect(first('thessaloniki', 'lefkos'), 'Λευκός Πύργος');
      expect(first('thessaloniki', 'kalamaria'), 'Καλαμαριά');
    });

    test('the start of a name ranks above a word inside it', () {
      final hits = ix.search('athens', 'πλακ', max: 10).map((p) => p.name).toList();
      expect(hits.first, 'Πλάκα');
    });

    test('one letter, an unknown city or no match: nothing', () {
      expect(ix.search('athens', 'κ'), isEmpty);
      expect(ix.search('nowhere', 'κολωνακι'), isEmpty);
      expect(ix.search('athens', 'qqqzzz'), isEmpty);
    });

    test('a place of another city is not found here', () {
      expect(ix.search('athens', 'Λευκός Πύργος').map((p) => p.name), isNot(contains('Λευκός Πύργος')));
    });

    test('the loaded index answers through searchLocalPlaces', () async {
      await loadPlacesIndex();
      expect(searchLocalPlaces('athens', 'ΚΠΙΣΝ').first.name, contains('Νιάρχος'));
      expect(searchLocalPlaces('athens', 'κολ', max: 2), hasLength(2));
    });
  });

  group('autocompleteSuggestion', () {
    test('the rest of the first name that starts with the query', () {
      expect(autocompleteSuggestion('Κολω', ['Κολωνάκι']), 'νάκι');
      expect(autocompleteSuggestion('κολω', ['Κολωνός', 'Κολωνάκι']), 'νός');
      expect(autocompleteSuggestion('ΕΞΑΡ', ['Εξάρχεια']), 'χεια');
      expect(autocompleteSuggestion('εξαρ', ['Πλατεία Εξαρχείων', 'Εξάρχεια']), 'χεια');
    });

    test('a query with decomposed accents (α + U+0301) cuts after its letters', () {
      expect(autocompleteSuggestion('Κολωνα\u0301', ['Κολωνάκι']), 'κι');
      expect(autocompleteSuggestion('Εξα\u0301ρ', ['Εξάρχεια']), 'χεια');
      expect(autocompleteSuggestion('Πλα\u0301κα', ['Πλάκα']), isNull); // the whole name
      // A name with a decomposed accent: no cut (it would fall inside a letter).
      expect(autocompleteSuggestion('Κολω', ['Κολωνα\u0301κι']), isNull);
    });

    test('fold: a decomposed accent folds as the precomposed one', () {
      expect(fold('Κολωνα\u0301κι'), fold('Κολωνάκι'));
      expect(fold('Κολωνα\u0301κι'), 'κολωνακι');
      expect(fold('ι\u0308\u0301'), 'ι');
    });

    test('none: no candidate starts with it, the whole name, or an empty query', () {
      expect(autocompleteSuggestion('Πλάκα', ['Πλάκα']), isNull);
      expect(autocompleteSuggestion('xyz', ['Κολωνάκι']), isNull);
      expect(autocompleteSuggestion('', ['Κολωνάκι']), isNull);
      expect(autocompleteSuggestion('kolon', ['Κολωνάκι']), isNull); // Greeklish: no letters to show after it
    });
  });

  group('Api.cachedPlaces', () {
    test('Volos ignores Athens results even when Tachyon ignores bbox', () async {
      final client = MockClient((r) async => _tachyon([('Δημαρχείο Αθήνας', 37.98, 23.73), ('Δημαρχείο Βόλου', 39.366, 22.946)]));
      final api = Api(
        city: City.volos,
        client: client,
        cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
      );
      expect((await api.places('δημαρχ')).map((p) => p.name), ['Δημαρχείο Βόλου']);
      expect(api.cachedPlaces('δημαρχ')!.map((p) => p.name), ['Δημαρχείο Βόλου']);
    });

    test('nothing before a request; the same query after it, without asking again', () async {
      var asked = 0;
      final api = _api(
        MockClient((r) async {
          asked++;
          return _tachyon([('Κολωνάκι', 37.9776, 23.7418), ('Κολωνός', 37.9950, 23.7130)]);
        }),
      );
      expect(api.cachedPlaces('κολω'), isNull);
      await api.places('κολω');
      expect(api.cachedPlaces('κολω')!.map((p) => p.name), ['Κολωνάκι', 'Κολωνός']);
      expect(api.cachedPlaces('ΚΟΛΩ ')!.map((p) => p.name), ['Κολωνάκι', 'Κολωνός']); // folded and trimmed
      await api.places('Κολω');
      expect(asked, 1);
    });

    test('a longer query gets the places of a shorter one that still match', () async {
      final api = _api(MockClient((r) async => _tachyon([('Κολωνάκι', 37.9776, 23.7418), ('Κολωνός', 37.9950, 23.7130)])));
      await api.places('κολω');
      expect(api.cachedPlaces('κολων')!.map((p) => p.name), ['Κολωνάκι', 'Κολωνός']);
      expect(api.cachedPlaces('κολωνα')!.map((p) => p.name), ['Κολωνάκι']);
      expect(api.cachedPlaces('κολωνακια'), isEmpty);
      expect(api.cachedPlaces('παγκ'), isNull); // no earlier query it goes on from
    });

    test('Tachyon receives query, city bias, bounds, limit and the address layer; houses keep their number', () async {
      final api = _api(MockClient((r) async {
        expect(r.url.toString().split('?').first, 'https://geocode.haroldpoi.dev/api');
        expect(r.url.queryParameters, {
          'q': 'Σκουφα 10',
          'lat': '37.9755',
          'lon': '23.7348',
          'bbox': City.athens.placesBox,
          'limit': '8',
          'layer': 'address',
          'hint': '1',
        });
        const house = {'type': 'house', 'osm_key': 'place', 'street': 'Σκουφά', 'housenumber': '10', 'locality': 'Κολωνάκι'};
        return http.Response.bytes(utf8.encode(jsonEncode({
          'features': [
            {'properties': house, 'geometry': {'coordinates': []}},
            {'properties': house, 'geometry': {'coordinates': [23.74035, 37.97787]}},
            {'properties': {...house, 'name': 'Βιβλιοπωλείο'}, 'geometry': {'coordinates': [23.74035, 37.97787]}},
          ],
        })), 200);
      }));
      expect(await api.places('Σκουφα 10'), [
        (name: 'Σκουφά 10', detail: 'Κολωνάκι', lat: 37.97787, lon: 23.74035, address: AddressCheck.ambiguous, number: null, requested: null, candidates: null),
        (name: 'Βιβλιοπωλείο', detail: 'Σκουφά 10, Κολωνάκι', lat: 37.97787, lon: 23.74035, address: AddressCheck.ambiguous, number: null, requested: null, candidates: null),
      ]);
    });

    test('numbered address: use the structured point, not the street, another number or a different city', () async {
      final api = Api(
        city: City.thessaloniki,
        cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
        client: MockClient((r) async => http.Response.bytes(utf8.encode(jsonEncode({
          'features': [
            for (final (number, lon) in [('10', 22.95), ('10Α', 22.96), ('10Α', 23.73)])
              {
                'properties': {'street': 'Τσιμισκή', 'housenumber': number, 'city': 'Θεσσαλονίκη'},
                'geometry': {'coordinates': [lon, 40.63]},
              },
          ],
        })), 200)),
      );
      const q = 'Τσιμισκη 10 Α, Θεσσαλονικη';
      final p = (await api.places(q)).single;
      expect((p.lat, p.lon), (40.63, 22.96));
      expect(api.checkAddress(q, p), isFalse);
      expect(api.checkAddress('Τσιμισκή 10', p), isTrue);
      expect(await api.sharedDestination(q), p);
      expect(await api.sharedDestination('Τσιμισκή 10-12'), isNull);
      expect(await api.sharedDestination('Τσιμισκή 10, Αθήνα'), isNull);
      expect(await api.sharedDestination('Εγνατία 10'), isNull);
    });

    test('Greeklish street, locality and Latin suffix match the Greek structured address', () async {
      final api = _api(MockClient((_) async => http.Response.bytes(utf8.encode(jsonEncode({
        'features': [
          for (final (number, lon) in [('15', 23.726), ('15Α', 23.727)])
            {
              'properties': {'type': 'house', 'street': 'Ερμού', 'housenumber': number, 'city': 'Αθήνα'},
              'geometry': {'coordinates': [lon, 37.977]},
            },
        ],
      })), 200)));
      for (final (q, expected) in [
        ('Ermou 15', (37.977, 23.726)),
        ('Ermou 15, Athina', (37.977, 23.726)),
        ('Ερμού 15', (37.977, 23.726)),
        ('Ermou 15A', (37.977, 23.727)),
        ('Ερμού 15Α', (37.977, 23.727)),
      ]) {
        final p = (await api.places(q)).single;
        expect((p.lat, p.lon), expected, reason: q);
        expect(api.checkAddress(q, p), isFalse, reason: q);
        expect(await api.sharedDestination(q), p, reason: q);
      }
    });

    test('conflicting points with identical labels need a choice before a share can open', () async {
      final api = _api(MockClient((_) async => http.Response.bytes(utf8.encode(jsonEncode({
        'features': [
          for (final lon in [23.74, 23.746])
            {
              'properties': {'street': 'Ριζάρη', 'housenumber': '2', 'city': 'Αθήνα'},
              'geometry': {'coordinates': [lon, 37.98]},
            },
        ],
      })), 200)));
      final hits = await api.places('Ριζάρη 2');
      expect(hits, hasLength(2));
      expect(hits.every((p) => p.address == AddressCheck.ambiguous), isTrue);
      expect(hits.every((p) => api.checkAddress('Ριζάρη 2', p)), isTrue);
      expect(await api.sharedDestination('Ριζάρη 2'), isNull);
      expect(api.numberedPlaces('Ριζάρη 2'), hasLength(2));
    });

    test('never trust interpolated, name-only or ambiguous address formats; no GPS in address requests', () async {
      final api = _api(MockClient((r) async {
        expect(r.url.queryParameters['lat'], '${City.athens.centre.$1}');
        expect(r.url.queryParameters['lon'], '${City.athens.centre.$2}');
        return http.Response.bytes(utf8.encode(jsonEncode({
          'features': [
            for (final fields in [
              {'street': 'Ερμού', 'housenumber': '15', 'interpolated': true},
              {'street': 'Ερμού', 'housenumber': '15', 'match': {'interpolated': true}},
              {'street': 'Ερμού', 'housenumber': '15', 'osm_key': 'boundary'},
              {'street': 'Ερμού', 'housenumber': '15', 'osm_value': 'bus_stop'},
              {'type': 'street', 'street': 'Ερμού', 'housenumber': '15'},
              {'name': 'Ερμού 15'},
              {'street': 'Ερμού', 'housenumber': '150'},
              {'street': 'Ερμού', 'housenumber': '15Α'},
              {'street': 'Ερμού', 'housenumber': '15-17'},
            ])
              {
                'properties': {'type': 'house', ...fields},
                'geometry': {'coordinates': [23.74, 37.98]},
              },
          ],
        })), 200);
      }));
      for (final q in ['ΕΡΜΟΥ 15', 'Ermou 15', 'Ερμού 15 Αθήνα', 'Ερμού 15, Αθήνα, Ελλάδα', 'Ερμού 9876']) {
        final hits = await api.places(q);
        expect(hits, isNotEmpty);
        expect(hits.every((p) => api.checkAddress(q, p)), isTrue, reason: q);
        expect(await api.sharedDestination(q), isNull, reason: q);
      }
      expect(await api.sharedDestination('Ερμού'), isNotNull);
    });

    test('a leading ordinal names a street but trailing suffixes name a house', () async {
      final requests = <(String, String?)>[];
      final api = _api(MockClient((r) async {
        final q = r.url.queryParameters['q']!;
        requests.add((q, r.url.queryParameters['layer']));
        if (q.startsWith('28') && !q.endsWith('30')) return _tachyon([(q, 37.98, 23.74)]);
        final (street, number) = q.endsWith('30')
          ? ('28ης Οκτωβρίου', '30')
          : ('Σταδίου', q.endsWith('Ο') ? '30O' : '30H');
        return http.Response.bytes(utf8.encode(jsonEncode({
          'features': [
            {
              'properties': {'type': 'house', 'street': street, 'housenumber': number},
              'geometry': {'coordinates': [23.74, 37.98]},
            },
          ],
        })), 200);
      }));
      for (final q in ['28η Οκτωβρίου', '28ης Οκτωβρίου']) {
        final p = (await api.places(q)).single;
        expect(api.checkAddress(q, p), isFalse, reason: q);
      }
      for (final q in ['Σταδίου 30Η', 'Σταδίου 30Ο', '28ης Οκτωβρίου 30']) {
        expect(await api.sharedDestination(q), isNotNull, reason: q);
      }
      expect(requests, [
        ('28η Οκτωβρίου', null), ('28ης Οκτωβρίου', null),
        ('Σταδίου 30Η', 'address'), ('Σταδίου 30Ο', 'address'),
        ('28ης Οκτωβρίου 30', 'address'), ('Πατησίων 30', 'address'),
      ]);
    });

    test('a house suffix matches the written letter, not Greeklish pronunciation', () async {
      final api = _api(MockClient((_) async => http.Response.bytes(utf8.encode(jsonEncode({
        'features': [
          {
            'properties': {'type': 'house', 'street': 'Σταδίου', 'housenumber': '30Ι'},
            'geometry': {'coordinates': [23.74, 37.98]},
          },
        ],
      })), 200)));
      expect(await api.sharedDestination('Stadiou 30I'), isNotNull);
      expect(await api.sharedDestination('Stadiou 30Y'), isNull);
    });

    test('an empty numbered reply can only fall back to a checked preview, never a shared destination', () async {
      final queries = <(String, String?)>[];
      final api = _api(MockClient((r) async {
        queries.add((r.url.queryParameters['q']!, r.url.queryParameters['layer']));
        return http.Response.bytes(utf8.encode(jsonEncode({
          'features': [
            if (r.url.queryParameters['layer'] == null)
              {
                'properties': {'type': 'house', 'street': 'Ερμού', 'housenumber': '9876'},
                'geometry': {'coordinates': [23.74, 37.98]},
              },
          ],
        })), 200);
      }));
      const q = 'Ερμού 9876';
      final hit = (await api.places(q)).single;
      expect(hit.address, AddressCheck.unconfirmed);
      expect(hit.number, '9876');
      expect(hit.requested, q);
      expect(api.checkAddress(q, hit), isTrue);
      expect(api.numberedPlaces(q), [hit]);
      expect(await api.sharedDestination(q), isNull);
      expect(queries, [(q, 'address'), ('Ερμού', null)]);
    });

    test('a miss in the address layer falls back to the street once, keeping the requested number preview-only', () async {
      final queries = <(String, String?)>[];
      final api = _api(MockClient((r) async {
        final q = r.url.queryParameters['q']!, layer = r.url.queryParameters['layer'];
        queries.add((q, layer));
        return http.Response.bytes(utf8.encode(jsonEncode({
          'features': [
            if (layer == null)
              {
                'properties': {'name': 'Πανεπιστημίου', 'osm_key': 'highway', 'type': 'street', 'city': 'Αθήνα'},
                'geometry': {'coordinates': [23.72989, 37.98367]},
              },
          ],
        })), 200);
      }));
      const q = 'Πανεπιστημίου 30';
      final hit = (await api.places(q)).single;
      expect(queries, [(q, 'address'), ('Πανεπιστημίου', null)]);
      expect(hit.name, 'Πανεπιστημίου');
      expect(hit.address, AddressCheck.unconfirmed);
      expect(hit.number, '30');
      expect(hit.requested, q);
      expect(api.checkAddress(q, hit), isTrue);
      expect(api.numberInQuery('30 Πανεπιστημίου'), '30');
      expect(api.numberInQuery('Πανεπιστημίου 30 Αθήνα'), '30');
      for (final extra in ['30 Πανεπιστημίου', 'Πανεπιστημίου 30 Αθήνα']) {
        final found = (await api.places(extra)).single;
        expect(found.address, AddressCheck.unconfirmed, reason: extra);
        expect(found.number, '30', reason: extra);
        expect(found.requested, extra, reason: extra);
      }
    });

    test('explicit road and avenue classes never match each other', () async {
      final api = _api(MockClient((_) async => http.Response.bytes(utf8.encode(jsonEncode({
        'features': [
          {
            'properties': {'type': 'house', 'street': 'Οδός Στρατού', 'housenumber': '4', 'city': 'Αθήνα'},
            'geometry': {'coordinates': [23.74, 37.98]},
          },
        ],
      })), 200)));
      final found = (await api.places('Λεωφόρος Στρατού 4')).single;
      expect(found.address, AddressCheck.unconfirmed);
      expect(api.checkAddress('Λεωφόρος Στρατού 4', found), isTrue);
    });

    test('a one-sided descriptor matches the base street, but conflicting classes and other streets stay out', () async {
      final api = _api(MockClient((_) async => http.Response.bytes(utf8.encode(jsonEncode({
        'features': [
          for (final (street, lon) in [
            ('Στρατού', 23.74),
            ('Λεωφόρος Στρατού', 23.741),
            ('Αεροπορίας Στρατού', 23.742),
            ('Οδός Στρατού', 23.743),
          ])
            {
              'properties': {'type': 'house', 'street': street, 'housenumber': '2', 'city': 'Αθήνα'},
              'geometry': {'coordinates': [lon, 37.98]},
            },
        ],
      })), 200)));
      final found = await api.places('Λεωφόρος Στρατού 2');
      expect(found.map((p) => [p.address, p.lon]), [
        [AddressCheck.ambiguous, 23.74],
        [AddressCheck.ambiguous, 23.741],
      ]);
    });

    test('curated Athens alias retries the canonical street with the literal number and locality', () async {
      final requests = <(String, String?)>[];
      Map<String, Object> house(String street, String number, String city, double lat, double lon) => {
        'properties': {'type': 'house', 'street': street, 'housenumber': number, 'city': city},
        'geometry': {'coordinates': [lon, lat]},
      };
      final api = _api(MockClient((r) async {
        final q = r.url.queryParameters['q']!;
        requests.add((q, r.url.queryParameters['layer']));
        return http.Response.bytes(utf8.encode(jsonEncode({
          'features': switch (q) {
            'Πατησίων 44, Αθήνα' => [house('Πατησίων', '44', 'Αθήνα', 37.98, 23.733)],
            '28ης Οκτωβρίου 44, Αθήνα' => [
                house('28ης Οκτωβρίου', '44', 'Νέα Ιωνία', 38.03, 23.754),
                house('28ης Οκτωβρίου', '44', 'Σαλαμίνα', 37.96, 23.419),
              ],
            _ => const <Object>[],
          },
        })), 200);
      }));
      const q = '28ης Οκτωβρίου 44, Αθήνα';
      final found = (await api.places(q)).single;
      expect(requests, [(q, 'address'), ('Πατησίων 44, Αθήνα', 'address')]);
      expect(found.name, 'Πατησίων 44');
      expect(found.address, AddressCheck.matched);
      expect((found.lat, found.lon), (37.98, 23.733));
      expect(api.checkAddress(q, found), isFalse);
    });

    test('curated aliases stay in their own city and keep every municipality as a choice', () async {
      Map<String, Object> house(String street, String city, double lat, double lon) => {
        'properties': {'type': 'house', 'street': street, 'housenumber': '44', 'city': city},
        'geometry': {'coordinates': [lon, lat]},
      };
      final thessRequests = <String>[];
      final thess = Api(
        city: City.thessaloniki,
        cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
        client: MockClient((r) async {
          thessRequests.add(r.url.queryParameters['q']!);
          return http.Response.bytes(utf8.encode(jsonEncode({'features': const <Object>[]})), 200);
        }),
      );
      expect(await thess.places('28ης Οκτωβρίου 44'), isEmpty);
      expect(thessRequests, ['28ης Οκτωβρίου 44', '28ης Οκτωβρίου']);
      expect(thessRequests, isNot(contains('Πατησίων 44')));

      final athens = _api(MockClient((r) async {
        final q = r.url.queryParameters['q']!;
        return http.Response.bytes(utf8.encode(jsonEncode({
          'features': switch (q) {
            'Πατησίων 44' => [house('Πατησίων', 'Αθήνα', 37.98, 23.733)],
            _ => [
                house('28ης Οκτωβρίου', 'Νέα Ιωνία', 38.03, 23.754),
                house('28ης Οκτωβρίου', 'Σαλαμίνα', 37.96, 23.419),
              ],
          },
        })), 200);
      }));
      final both = await athens.places('28ης Οκτωβρίου 44');
      expect(both, hasLength(3));
      expect(both.every((p) => p.address == AddressCheck.ambiguous), isTrue);

      final thessAlias = Api(
        city: City.thessaloniki,
        cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
        client: MockClient((_) async => http.Response.bytes(utf8.encode(jsonEncode({
          'features': [
            house('Μανώλη Ανδρόνικου', 'Θεσσαλονίκη', 40.63, 22.94),
          ],
        })), 200)),
      );
      final manoli = (await thessAlias.places('Μανόλη Ανδρόνικου 44')).single;
      expect(manoli.address, AddressCheck.matched);
    });

    test('curated regnal alias uses one descriptor-free retry and keeps the Β sibling out', () async {
      final requests = <String>[];
      Map<String, Object> house(String street, String city, double lat, double lon) => {
        'properties': {'type': 'house', 'street': street, 'housenumber': '1', 'city': city},
        'geometry': {'coordinates': [lon, lat]},
      };
      final api = Api(
        city: City.thessaloniki,
        cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
        client: MockClient((r) async {
          final q = r.url.queryParameters['q']!;
          requests.add(q);
          return http.Response.bytes(utf8.encode(jsonEncode({
            'features': switch (q) {
              'Βασιλέως Γεωργίου 1' => [house('Βασιλέως Γεωργίου', 'Θεσσαλονίκη', 40.62349, 22.95389)],
              'Λεωφόρος Βασιλέως Γεωργίου Α’ 1' => [house("Βασιλέως Γεωργίου Β'", 'Κολχικό', 40.75817, 23.13357)],
              _ => const <Object>[],
            },
          })), 200);
        }),
      );
      const q = 'Λεωφόρος Βασιλέως Γεωργίου Α’ 1';
      final found = (await api.places(q)).single;
      expect(requests, [q, 'Βασιλέως Γεωργίου 1']);
      expect(found.name, 'Βασιλέως Γεωργίου 1');
      expect(found.address, AddressCheck.matched);
      expect((found.lat, found.lon), (40.62349, 22.95389));
    });

    test('Cadastre declaration keeps all valid candidates, starts at the first and stays preview-only', () async {
      Map<String, Object> declaration({
        Object? decl = const {
          'source': 'cadastre',
          'count': 2,
          'candidates': [
            [37.961782, 23.726719],
            [37.961842, 23.726593],
          ],
        },
        String type = 'street',
        String name = 'Φωτομάρα',
        String? street,
        String? housenumber,
      }) =>
          {
            'properties': {
              if (name.isNotEmpty) 'name': name,
              'street': ?street,
              'housenumber': ?housenumber,
              'osm_key': 'highway',
              'type': type,
              'city': 'Αθήνα',
              'declaration': decl,
            },
            'geometry': {'coordinates': [23.72563, 37.96083]},
          };
      Future<List<Place>> withFeatures(List<Map<String, Object>> features) => _api(MockClient((_) async =>
          http.Response.bytes(utf8.encode(jsonEncode({'features': features})), 200))).places('Φωτομάρα 56, Αθήνα');

      final hit = (await withFeatures([declaration()])).single;
      expect(hit.name, 'Φωτομάρα');
      expect(hit.address, AddressCheck.unconfirmed);
      expect(hit.number, '56');
      expect(hit.requested, 'Φωτομάρα 56, Αθήνα');
      expect((hit.lat, hit.lon), (37.961782, 23.726719));
      expect(hit.candidates, [(37.961782, 23.726719), (37.961842, 23.726593)]);
      expect(hit.detail, isNot(contains('Κτηματολόγιο')));
      expect(hit.name, isNot(contains('Κτηματολόγιο')));

      final malformed = (await withFeatures([
        declaration(decl: const {'source': 'cadastre', 'count': 1, 'candidates': [[37.961782]]}),
      ])).single;
      expect((malformed.lat, malformed.lon), (37.96083, 23.72563));
      expect(malformed.address, AddressCheck.unconfirmed);

      final oneValid = (await withFeatures([
        declaration(decl: const {
          'source': 'cadastre',
          'count': 1,
          'candidates': [
            [37.961782, 23.726719],
            [null, null],
          ],
        }),
      ])).single;
      expect(oneValid.candidates, [(37.961782, 23.726719)]);

      final house = (await withFeatures([
        declaration(type: 'house', name: '', street: 'Φωτομάρα', housenumber: '56'),
      ])).single;
      expect(house.address, AddressCheck.matched);
      expect(house.candidates, isNull);
      expect((house.lat, house.lon), (37.96083, 23.72563));

      final other = (await withFeatures([
        declaration(decl: const {
          'source': 'other',
          'count': 1,
          'candidates': [
            [37.961782, 23.726719],
          ],
        }),
      ])).single;
      expect(other.address, AddressCheck.unconfirmed);
      expect(other.candidates, isNull);
      expect((other.lat, other.lon), (37.96083, 23.72563));

      expect(
        await withFeatures([
          declaration(decl: const {
            'source': 'cadastre',
            'count': 1,
            'candidates': [
              [40.64, 22.94],
            ],
          }),
        ]),
        isEmpty,
      );
    });

    test('a failed request is not kept', () async {
      var fail = true;
      final api = _api(
        MockClient((r) async {
          if (fail) throw const SocketException('offline');
          return _tachyon([('Πλάκα', 37.9715, 23.7300)]);
        }),
      );
      await expectLater(api.places('πλακ'), throwsA(anything));
      expect(api.cachedPlaces('πλακ'), isNull);
      fail = false;
      expect((await api.places('πλακ')).single.name, 'Πλάκα');
    });

    test('the cache keeps the last queries only', () async {
      final api = _api(MockClient((r) async => _tachyon([('X', 37.97, 23.73)])));
      for (var i = 0; i < Api.placeCacheMax + 5; i++) {
        await api.places('q$i');
      }
      expect(api.cachedPlaces('q0'), isNull);
      expect(api.cachedPlaces('q${Api.placeCacheMax + 4}'), isNotNull);
    });
  });

  group('Greeklish query fallback', () {
    setUp(() {
      final raw = File('assets/accents.json').readAsStringSync();
      setAccents((jsonDecode(raw) as List).cast<String>());
    });

    tearDown(() => setAccents(null));

    test('greeklishToGreekQuery transliterates Latin words and leaves Greek/numbers alone', () {
      final raw = File('assets/accents.json').readAsStringSync();
      final dict = buildGreeklishDict((jsonDecode(raw) as List).cast<String>());
      expect(greeklishToGreekQuery('Eschilou alimos', dict), 'αισχύλου άλιμος');
      expect(greeklishToGreekQuery('Eschilou 12 alimos', dict), 'αισχύλου 12 άλιμος');
      expect(greeklishToGreekQuery('Αισχύλου Άλιμος', dict), isNull);
      expect(greeklishToGreekQuery('12', dict), isNull);
      expect(greeklishToGreekQuery('ab cd', dict), isNull);
    });

    test('greeklish lookup finds a word added in the synced accents table', () {
      final raw = File('assets/accents.json').readAsStringSync();
      final dict = buildGreeklishDict((jsonDecode(raw) as List).cast<String>());
      expect(greeklishToGreekQuery('spata gerakas', dict), 'σπάτα γέρακας');
    });

    test('Api.places retries once with Greek query when Latin query returns empty', () async {
      final queries = <String>[];
      final api = _api(MockClient((r) async {
        final q = r.url.queryParameters['q']!;
        queries.add(q);
        if (q == 'αισχύλου άλιμος') return _tachyon([('Αισχύλου', 37.915, 23.719)]);
        return _tachyon([]);
      }));
      final hits = await api.places('Eschilou alimos');
      expect(queries, ['Eschilou alimos', 'αισχύλου άλιμος']);
      expect(hits.single.name, 'Αισχύλου');
    });

    test('numbered Greeklish fallback keeps structured verification intact', () async {
      final queries = <(String, String?)>[];
      final api = _api(MockClient((r) async {
        final q = r.url.queryParameters['q']!;
        final layer = r.url.queryParameters['layer'];
        queries.add((q, layer));
        if (q == 'αισχύλου 12 άλιμος' && layer == 'address') {
          return http.Response.bytes(utf8.encode(jsonEncode({
            'features': [
              {
                'properties': {'type': 'house', 'street': 'Αισχύλου', 'housenumber': '12', 'city': 'Άλιμος'},
                'geometry': {'coordinates': [23.719, 37.915]},
              },
            ],
          })), 200);
        }
        return _tachyon([]);
      }));
      final hits = await api.places('Eschilou 12 alimos');
      expect(queries, [('Eschilou 12 alimos', 'address'), ('αισχύλου 12 άλιμος', 'address')]);
      // Extra locality without comma stays unconfirmed, never auto-selected as matched.
      expect(hits.single.address, AddressCheck.unconfirmed);
    });
  });

  group('mergePlaces', () {
    Place p(String n, double lat, double lon, [String d = '']) =>
        (name: n, detail: d, lat: lat, lon: lon, address: null, number: null, requested: null, candidates: null);

    test('local first, then the remote places that are new', () {
      final out = mergePlaces(
        [p('Κολωνάκι', 37.9787, 23.7445, 'Γειτονιά')],
        [p('Κολωνάκι', 37.9776, 23.7418, 'Αθήνα'), p('Κολωνακίου 5', 37.9770, 23.7410), p('Lidl', 37.97, 23.72)],
      );
      expect(out.map((x) => x.name), ['Κολωνάκι', 'Κολωνακίου 5', 'Lidl']);
      expect(out.first.detail, 'Γειτονιά');
    });

    test('the same name with other accents or case is one place', () {
      final out = mergePlaces([p('Πλατεία Συντάγματος', 37.9755, 23.7348)], [p('ΠΛΑΤΕΙΑ ΣΥΝΤΑΓΜΑΤΟΣ', 37.9756, 23.7350)]);
      expect(out, hasLength(1));
    });

    test('a nearby place with a word of the name in common is one place', () {
      final out = mergePlaces(
        [p('Κέντρο Πολιτισμού Ίδρυμα Σταύρος Νιάρχος', 37.9401, 23.6919)],
        [p('Ίδρυμα Σταύρος Νιάρχος', 37.9402, 23.6920), p('Κέντρο Υγείας', 37.9403, 23.6921)],
      );
      expect(out.map((x) => x.name), ['Κέντρο Πολιτισμού Ίδρυμα Σταύρος Νιάρχος', 'Κέντρο Υγείας']);
    });

    test('two squares near each other stay two (only a common word like «Πλατεία»)', () {
      final out = mergePlaces([p('Πλατεία Κολωνακίου', 37.9775, 23.7413)], [p('Πλατεία Δεξαμενής', 37.9776, 23.7414)]);
      expect(out, hasLength(2));
    });

    test('the same name far apart is two places; two remote shops of a chain stay two', () {
      expect(mergePlaces([p('Άγιος Νικόλαος', 37.94, 23.64)], [p('Άγιος Νικόλαος', 38.05, 23.80)]), hasLength(2));
      expect(mergePlaces([], [p('Lidl', 37.97, 23.72), p('Lidl', 37.9701, 23.7201)]), hasLength(2));
    });

    test('distinct same-name campuses ~1.7 km apart in the gazetteer stay two rows (Volos UTH)', () {
      final out = mergePlaces([p('Πανεπιστήμιο Θεσσαλίας', 39.35764, 22.95072, 'Πανεπιστήμιο'), p('Πανεπιστήμιο Θεσσαλίας', 39.35975, 22.93087, 'Πανεπιστήμιο')], const []);
      expect(out, hasLength(2));
    });

    test('at most max', () {
      final out = mergePlaces([for (var i = 0; i < 4; i++) p('L$i', 37 + i / 10, 23)], [for (var i = 0; i < 4; i++) p('R$i', 38 + i / 10, 23)], max: 6);
      expect(out.map((x) => x.name), ['L0', 'L1', 'L2', 'L3', 'R0', 'R1']);
    });
  });

  group('the map search', () {
    Future<void> pumpSearch(WidgetTester t, Api api, {Widget field = const SearchField(ix: null)}) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await t.runAsync(loadPlacesIndex);
      await t.pumpWidget(
        Deps(
          store: AppStore(prefs),
          live: LiveHub(api),
          api: api,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: Scaffold(
              body: SafeArea(child: Column(children: [field])),
            ),
          ),
        ),
      );
    }

    testWidgets('nearby area search pins the selected point and dismisses input', (t) async {
      final api = _api(MockClient((_) async => _tachyon([('Ιπποκράτους', 37.979, 23.757)])));
      (double, double)? pin;
      await pumpSearch(t, api, field: AreaSearch(onPin: (point) => pin = point));
      await t.enterText(find.byType(TextField), 'Ιπποκρ');
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      await t.tap(find.text('Ιπποκράτους'));
      await t.pumpAndSettle();
      expect(pin, (37.979, 23.757));
      expect(find.text('Ιπποκράτους'), findsNothing);
      expect(t.testTextInput.isVisible, isFalse);
    });

    testWidgets('no direct route button for a street when the user asked for a number', (t) async {
      final api = _api(MockClient((r) async => r.url.host == 'geocode.haroldpoi.dev'
          ? _tachyon([('Οδός Δοκιμής', 37.9790, 23.7570)])
          : http.Response('{"lines": []}', 200)));
      await pumpSearch(t, api);
      await t.enterText(find.byType(TextField), 'Οδός Δοκιμής 11');
      await t.pump(const Duration(milliseconds: 150));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump();
      expect(find.textContaining('Δεν επιβεβαιώθηκε ο αριθμός 11'), findsOneWidget);
      expect(find.byIcon(Icons.directions), findsNothing);
    });

    testWidgets('switching Athens to Volos rejects a delayed Athens reply for the same query', (t) async {
      final athensReply = Completer<http.Response>();
      final athensApi = _api(
        MockClient((r) async {
          if (r.url.host == 'geocode.haroldpoi.dev') return athensReply.future;
          return http.Response('{"lines": []}', 200);
        }),
      );
      final volosApi = Api(
        city: City.volos,
        cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
        client: MockClient((r) async {
          if (r.url.host == 'geocode.haroldpoi.dev') {
            return _tachyon([('Οδός Δοκιμής Βόλου', 39.366, 22.946)]);
          }
          return http.Response('{"lines": []}', 200);
        }),
      );
      await pumpSearch(t, athensApi);
      await t.enterText(find.byType(TextField), 'Οδός Δοκιμής');
      await t.pump(const Duration(milliseconds: 150));
      await pumpSearch(t, volosApi);
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
      await t.enterText(find.byType(TextField), 'Οδός Δοκιμής');
      await t.pump(const Duration(milliseconds: 150));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await t.pump();
      expect(find.textContaining('Οδός Δοκιμής Βόλου', findRichText: true), findsOneWidget);
      athensReply.complete(_tachyon([('Οδός Δοκιμής Αθήνας', 37.98, 23.73)]));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await t.pump();
      expect(find.textContaining('Οδός Δοκιμής Αθήνας', findRichText: true), findsNothing);
      expect(find.textContaining('Οδός Δοκιμής Βόλου', findRichText: true), findsOneWidget);
    });

    testWidgets('an alias shows its place at once, before Tachyon and without a network', (t) async {
      final api = _api(
        MockClient((r) async {
          if (r.url.path.endsWith('lines.json')) {
            return http.Response('{"lines": []}', 200);
          }
          throw const SocketException('offline');
        }),
      );
      await pumpSearch(t, api);
      await t.enterText(find.byType(TextField), 'ΚΠΙΣΝ');
      await t.pump(); // no timer, no request: the gazetteer
      expect(find.textContaining('Νιάρχος', findRichText: true), findsOneWidget);
      await t.pump(const Duration(milliseconds: 200));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump();
      expect(find.textContaining('Νιάρχος', findRichText: true), findsOneWidget, reason: 'offline keeps the local place');
      expect(find.text('Χωρίς σύνδεση · Τοπικά αποτελέσματα'), findsOneWidget);
    });

    testWidgets('one more letter keeps the places that still match; Tachyon then adds its own', (t) async {
      final asked = <String>[];
      final api = _api(
        MockClient((r) async {
          if (r.url.path.endsWith('lines.json')) {
            return http.Response('{"lines": []}', 200);
          }
          final q = r.url.queryParameters['q']!;
          asked.add(q);
          return q == 'Οδός Ζω'
              ? _tachyon([('Οδός Ζωναράδων', 37.9790, 23.7570), ('Οδός Ζωοδόχου', 37.9800, 23.7600)])
              : _tachyon([('Οδός Ζωναράδων', 37.9790, 23.7570), ('Οδός Ζωναράδων 12', 37.9791, 23.7571)]);
        }),
      );
      await pumpSearch(t, api);
      await t.enterText(find.byType(TextField), 'Οδός Ζω');
      await t.pump(const Duration(milliseconds: 150)); // the debounce: 150 ms
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump();
      expect(find.textContaining('Ζωναράδων', findRichText: true), findsOneWidget);
      expect(find.textContaining('Ζωοδόχου', findRichText: true), findsOneWidget);

      await t.enterText(find.byType(TextField), 'Οδός Ζων');
      await t.pump(); // 0 ms: what still matches stays, what does not goes
      expect(find.textContaining('Ζωναράδων', findRichText: true), findsOneWidget);
      expect(find.textContaining('Ζωοδόχου', findRichText: true), findsNothing);

      await t.pump(const Duration(milliseconds: 150));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump();
      expect(find.textContaining('Ζωναράδων 12', findRichText: true), findsOneWidget);
      expect(asked, ['Οδός Ζω', 'Οδός Ζων']);
    });

    testWidgets('two letters already ask Tachyon', (t) async {
      final asked = <String>[];
      final api = _api(
        MockClient((r) async {
          if (r.url.path.endsWith('lines.json')) {
            return http.Response('{"lines": []}', 200);
          }
          asked.add(r.url.queryParameters['q']!);
          return _tachyon([]);
        }),
      );
      await pumpSearch(t, api);
      await t.enterText(find.byType(TextField), 'Ζω');
      await t.pump(const Duration(milliseconds: 150));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump();
      expect(asked, ['Ζω']);
    });

    testWidgets('the planner\'s place picker finds a short name at once, offline', (t) async {
      final api = _api(MockClient((r) async => throw const SocketException('offline')));
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await t.runAsync(loadPlacesIndex);
      await t.pumpWidget(
        Deps(
          store: AppStore(prefs),
          live: LiveHub(api),
          api: api,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: Scaffold(
              body: Builder(
                builder: (c) => TextButton(onPressed: () => askPlace(c, 'Δουλειά'), child: const Text('ask')),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('ask'));
      for (var i = 0; i < 50 && find.byType(TextField).evaluate().isEmpty; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20))); // the trip index fails: offline
        await t.pump(const Duration(milliseconds: 50));
      }
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'οακα');
      await t.pump();
      expect(find.textContaining('Ολυμπιακό Αθλητικό Κέντρο'), findsOneWidget);
      await t.tap(find.byIcon(Icons.north_west).first);
      await t.pump();
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text, startsWith('Ολυμπιακό Αθλητικό Κέντρο'));
      await t.pump(const Duration(milliseconds: 200));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump();
    });

    testWidgets('the planner\'s place picker: «Αναζήτηση…» while Tachyon answers, then «not found»', (t) async {
      var offline = false;
      final api = _api(
        MockClient((r) async {
          if (r.url.host == 'geocode.haroldpoi.dev') {
            if (offline) throw const SocketException('offline');
            return _tachyon([]);
          }
          throw const SocketException('offline');
        }),
      );
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await t.runAsync(loadPlacesIndex);
      await t.pumpWidget(
        Deps(
          store: AppStore(prefs),
          live: LiveHub(api),
          api: api,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: Scaffold(
              body: Builder(
                builder: (c) => TextButton(onPressed: () => askPlace(c, 'Δουλειά'), child: const Text('ask')),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('ask'));
      for (var i = 0; i < 50 && find.byType(TextField).evaluate().isEmpty; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await t.pump(const Duration(milliseconds: 50));
      }
      await t.pumpAndSettle();
      Future<void> type(String q) async {
        await t.enterText(find.byType(TextField), q);
        await t.pump();
        expect(find.text('Αναζήτηση…'), findsOneWidget);
        await t.pump(const Duration(milliseconds: 150));
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await t.pump();
      }

      await type('ζζξξψψ'); // Tachyon finds nothing
      expect(find.text('Αναζήτηση…'), findsNothing);
      expect(find.text('Αθήνα · Δεν βρέθηκε μέρος με αυτό το όνομα.'), findsOneWidget);
      offline = true;
      await type('ψψξξζζ'); // Tachyon cannot be reached
      expect(find.text('Χωρίς σύνδεση · Τοπικά αποτελέσματα'), findsOneWidget);
      expect(find.text('Αναζήτηση…'), findsNothing);
      expect(find.text('Αθήνα · Δεν βρέθηκε μέρος με αυτό το όνομα.'), findsOneWidget);
    });

    testWidgets('the planner picker refuses an uncertain street number and sends the user to search', (t) async {
      final api = _api(
        MockClient((r) async {
          if (r.url.host == 'geocode.haroldpoi.dev') {
            return http.Response.bytes(utf8.encode(jsonEncode({
              'features': [
                {
                  'properties': {'type': 'house', 'street': 'Δοκιμής', 'housenumber': '13', 'city': 'Αθήνα'},
                  'geometry': {'coordinates': [23.74, 37.98]},
                },
              ],
            })), 200);
          }
          throw const SocketException('offline');
        }),
      );
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await t.runAsync(loadPlacesIndex);
      String? picked;
      await t.pumpWidget(
        Deps(
          store: AppStore(prefs),
          live: LiveHub(api),
          api: api,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: Scaffold(
              body: Builder(
                builder: (c) => TextButton(
                  onPressed: () async => picked = (await askPlace(c, 'Δουλειά'))?.label,
                  child: const Text('ask'),
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('ask'));
      for (var i = 0; i < 50 && find.byType(TextField).evaluate().isEmpty; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await t.pump(const Duration(milliseconds: 50));
      }
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'Δοκιμής 11');
      await t.pump();
      await t.pump(const Duration(milliseconds: 150));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump();
      expect(find.textContaining('Δεν επιβεβαιώθηκε ο αριθμός 11'), findsOneWidget);
      final row = find.ancestor(of: find.byIcon(Icons.place_outlined), matching: find.byType(ListTile));
      await t.tap(row);
      await t.pump();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Δεν επιβεβαιώθηκε ο αριθμός 11. Άνοιξε την αναζήτηση και επίλεξε σημείο στον χάρτη.'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      expect(picked, isNull);
      await t.enterText(find.byType(TextField), '');
      await t.pump();
      expect(find.byKey(const ValueKey('plannerPickerError')), findsNothing);
    });

    testWidgets('an unconfirmed numbered result opens as a draft and is not saved to recents', (t) async {
      final api = _api(
        MockClient((r) async {
          if (r.url.host == 'geocode.haroldpoi.dev') {
            return r.url.queryParameters['layer'] == 'address'
                ? _tachyon([])
                : _tachyon([('Πανεπιστημίου', 37.98367, 23.72989)]);
          }
          return http.Response('{"lines": []}', 200);
        }),
      );
      await pumpSearch(t, api);
      await t.enterText(find.byType(TextField), 'Πανεπιστημίου 30');
      await t.pump(const Duration(milliseconds: 150));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump();
      expect(find.textContaining('Δεν επιβεβαιώθηκε ο αριθμός 30'), findsOneWidget);
      expect(find.byIcon(Icons.directions), findsNothing);
      await t.tap(find.ancestor(of: find.byIcon(Icons.place_outlined), matching: find.byType(ListTile)));
      await t.pump();
      final sel = mapSel.value as PlaceSel;
      expect(sel.name, 'Πανεπιστημίου');
      expect(sel.needsPin, isTrue);
      expect(sel.address, AddressCheck.unconfirmed);
      expect(sel.number, '30');
      expect(sel.requested, 'Πανεπιστημίου 30');
      expect(sel.at, (37.98367, 23.72989));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('search.recent.athens'), isNull);
    });

    testWidgets('a matched address keeps its direct route action and has no warning', (t) async {
      final api = _api(
        MockClient((r) async {
          if (r.url.host == 'geocode.haroldpoi.dev') {
            return http.Response.bytes(utf8.encode(jsonEncode({
              'features': [
                {
                  'properties': {'type': 'house', 'street': 'Σκουφά', 'housenumber': '10', 'locality': 'Κολωνάκι'},
                  'geometry': {'coordinates': [23.74035, 37.97787]},
                },
              ],
            })), 200);
          }
          return http.Response('{"lines": []}', 200);
        }),
      );
      await pumpSearch(t, api);
      await t.enterText(find.byType(TextField), 'Σκουφα 10');
      await t.pump(const Duration(milliseconds: 150));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump();
      expect(find.textContaining('Δεν επιβεβαιώθηκε'), findsNothing);
      expect(find.textContaining('Έλεγξε το σημείο'), findsNothing);
      expect(find.byIcon(Icons.directions), findsOneWidget);
    });

    testWidgets('the planner picker refuses an ambiguous address and names it', (t) async {
      final api = _api(
        MockClient((r) async {
          if (r.url.host == 'geocode.haroldpoi.dev') {
            return http.Response.bytes(utf8.encode(jsonEncode({
              'features': [
                for (final lon in [23.74, 23.746])
                  {
                    'properties': {'type': 'house', 'street': 'Ριζάρη', 'housenumber': '2', 'city': 'Αθήνα'},
                    'geometry': {'coordinates': [lon, 37.98]},
                  },
              ],
            })), 200);
          }
          throw const SocketException('offline');
        }),
      );
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await t.runAsync(loadPlacesIndex);
      String? picked;
      await t.pumpWidget(
        Deps(
          store: AppStore(prefs),
          live: LiveHub(api),
          api: api,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: Scaffold(
              body: Builder(
                builder: (c) => TextButton(
                  onPressed: () async => picked = (await askPlace(c, 'Δουλειά'))?.label,
                  child: const Text('ask'),
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('ask'));
      for (var i = 0; i < 50 && find.byType(TextField).evaluate().isEmpty; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await t.pump(const Duration(milliseconds: 50));
      }
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'Ριζάρη 2');
      await t.pump();
      await t.pump(const Duration(milliseconds: 150));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump();
      expect(find.textContaining('Έλεγξε το σημείο'), findsWidgets);
      await t.tap(find.ancestor(of: find.byIcon(Icons.place_outlined), matching: find.byType(ListTile)).first);
      await t.pump();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Έλεγξε το σημείο. Άνοιξε την αναζήτηση και επίλεξε σημείο στον χάρτη.'), findsOneWidget);
      expect(picked, isNull);
    });

    testWidgets('the planner picker accepts a matched address as an endpoint', (t) async {
      final api = _api(
        MockClient((r) async {
          if (r.url.host == 'geocode.haroldpoi.dev') {
            return http.Response.bytes(utf8.encode(jsonEncode({
              'features': [
                {
                  'properties': {'type': 'house', 'street': 'Δοκιμής', 'housenumber': '13', 'city': 'Αθήνα'},
                  'geometry': {'coordinates': [23.74, 37.98]},
                },
              ],
            })), 200);
          }
          throw const SocketException('offline');
        }),
      );
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await t.runAsync(loadPlacesIndex);
      String? picked;
      await t.pumpWidget(
        Deps(
          store: AppStore(prefs),
          live: LiveHub(api),
          api: api,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: Scaffold(
              body: Builder(
                builder: (c) => TextButton(
                  onPressed: () async => picked = (await askPlace(c, 'Δουλειά'))?.label,
                  child: const Text('ask'),
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('ask'));
      for (var i = 0; i < 50 && find.byType(TextField).evaluate().isEmpty; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await t.pump(const Duration(milliseconds: 50));
      }
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'Δοκιμής 13');
      await t.pump();
      await t.pump(const Duration(milliseconds: 150));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump();
      expect(find.textContaining('Δεν επιβεβαιώθηκε'), findsNothing);
      expect(find.textContaining('Έλεγξε το σημείο'), findsNothing);
      await t.tap(find.ancestor(of: find.byIcon(Icons.place_outlined), matching: find.byType(ListTile)));
      await t.pumpAndSettle();
      expect(picked, 'Δοκιμής 13');
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('the complete arrow puts the name in the field and searches it', (t) async {
      final api = _api(
        MockClient((r) async {
          if (r.url.path.endsWith('lines.json')) {
            return http.Response('{"lines": []}', 200);
          }
          throw const SocketException('offline');
        }),
      );
      await pumpSearch(t, api);
      await t.enterText(find.byType(TextField), 'εξαρ');
      await t.pump();
      expect(find.byIcon(Icons.north_west), findsWidgets);
      expect(find.byIcon(Icons.directions), findsWidgets, reason: 'the route button stays');
      await t.tap(find.byIcon(Icons.north_west).first);
      await t.pump();
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text, 'Εξάρχεια');
      await t.pump(const Duration(milliseconds: 200));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump();
    });
  });
}
