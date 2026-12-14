// The 28 citybus.gr cities (app#61), as the web has them (athens-transit-map src/lib/citybus.ts,
// cities.ts, cityBases.ts, service.ts). One staseis-rt instance serves all of them, one path per city code.
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

City _by(String id) => City.values.singleWhere((c) => c.id == id);

void main() {
  final el = lookupAppLocalizations(const Locale('el'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('30 cities: Athens and Thessaloniki first, then the 28 citybus.gr cities, each id once', () {
    expect(City.values.length, 30);
    expect(City.values.take(2), [City.athens, City.thessaloniki]);
    expect({for (final c in City.values) c.id}.length, 30);
    expect([for (final c in City.values.skip(2)) c.id], [
      'agrinio', 'alexandroupoli', 'arta', 'veroia', 'volos', 'drama', 'heraklion', 'ioannina', 'kavala', //
      'kastoria', 'katerini', 'corfu', 'kozani', 'komotini', 'lamia', 'larissa', 'mesologgi', 'mitilini', //
      'naousa', 'xanthi', 'patras', 'ptolemaida', 'serres', 'chalkida', 'chania', 'chios', 'salamina', 'skiathos',
    ]);
    // A saved id comes back as the same city (favourites and settings are kept by id).
    for (final c in City.values) {
      expect(identical(City.byId(c.id), c), isTrue, reason: c.id);
    }
    expect(City.byId('patras').name, 'Πάτρα');
    expect(City.byId('nowhere'), City.athens);
  });

  test('a citybus city: its own path on the shared backend, its static files there, its stop index', () {
    final p = _by('patras');
    expect(p.code, 'pat');
    expect(p.citybus, isTrue);
    expect(p.api, 'https://staseis-rt.haroldpoi.dev/pat');
    expect(p.static, 'https://staseis-rt.haroldpoi.dev/pat/static/v1');
    expect(p.trips, 'https://staseis.gr/trips-patras.json');
    expect(p.name, 'Πάτρα');
    expect(p.inName, 'στην Πάτρα');
    expect(p.agency, 'ΚΤΕΛ');
    expect(p.centre, (38.23, 21.741)); // the web's [lng, lat], turned round
    expect(p.radiusKm, 18);
    expect(p.box, (s: 38.12, w: 21.6, n: 38.34, e: 21.87));
    expect(p.placesBox, '21.6,38.12,21.87,38.34'); // Tachyon: west,south,east,north
    // The offline street map: the city's stops box, never more than ~0.08° lat / 0.10° lon from the centre.
    final m = p.mapBox;
    expect(m.s >= p.box.s && m.n <= p.box.n && m.w >= p.box.w && m.e <= p.box.e, isTrue);
    expect(m.n - m.s, lessThanOrEqualTo(0.16 + 1e-9));
    expect(m.e - m.w, lessThanOrEqualTo(0.20 + 1e-9));
    expect(m.s < p.centre.$1 && p.centre.$1 < m.n && m.w < p.centre.$2 && p.centre.$2 < m.e, isTrue);

    expect(City.athens.code, isNull);
    expect(City.athens.citybus, isFalse);
    expect(City.thessaloniki.citybus, isFalse);

    // Every citybus city: buses only, with the planner (MOTIS behind /v2/plan, staseis-rt #211; the timetable
    // is enough to plan, so the timetable-only cities too). Stop alerts and statistics only where buses send GPS
    // (not the timetable-only cities: the web's STATS_DIRS).
    for (final c in City.values.where((c) => c.citybus)) {
      final live = c.service != Service.timetable;
      expect([c.rail, c.muni, c.plan, c.alerts, c.stats], [false, false, true, live, live], reason: c.id);
      expect(c.api, 'https://staseis-rt.haroldpoi.dev/${c.code}', reason: c.id);
      expect(c.trips, 'https://staseis.gr/trips-${c.id}.json', reason: c.id);
      expect(c.box.s < c.centre.$1 && c.centre.$1 < c.box.n && c.box.w < c.centre.$2 && c.centre.$2 < c.box.e, isTrue, reason: c.id);
    }
  });

  test('service: what the web measured (2026-11-07); Athens and Thessaloniki are live', () {
    expect(City.athens.service, Service.live);
    expect(City.thessaloniki.service, Service.live);
    expect(_by('patras').service, Service.live);
    expect(_by('drama').service, Service.timetable);
    expect(_by('skiathos').service, Service.timetable);
    expect(_by('veroia').service, Service.partial);
    expect(_by('chios').service, Service.partial);
    expect(_by('arta').service, Service.gaps);
    expect(City.values.where((c) => c.service == Service.timetable).length, 6);
    expect(City.values.where((c) => c.service == Service.partial).length, 7);
  });

  test('service tag and note: a timetable is never shown as live', () {
    expect(serviceTag(Service.live, el), isNull);
    expect(serviceTag(Service.partial, el), 'λίγα live');
    expect(serviceTag(Service.timetable, el), 'μόνο πρόγραμμα');
    expect(serviceTag(Service.gaps, el), 'ελλιπές πρόγραμμα');
    expect(serviceTag(Service.timetable, en), isNotNull);

    expect(serviceNote(City.athens, el), isNull);
    expect(serviceNote(_by('patras'), el), isNull);
    expect(serviceNote(_by('drama'), el), 'Στη Δράμα τα λεωφορεία δεν στέλνουν θέση. Βλέπεις μόνο τις ώρες του προγράμματος.');
    expect(serviceNote(_by('veroia'), el), 'Στη Βέροια μόνο μερικά λεωφορεία στέλνουν θέση. Οι υπόλοιπες ώρες είναι από το πρόγραμμα.');
    expect(serviceNote(_by('arta'), el), 'Στην Άρτα το πρόγραμμα του citybus.gr είναι ελλιπές. Μπορεί να λείπουν δρομολόγια.');
    expect(serviceNote(_by('drama'), en), contains('Drama'));
  });

  test('names in the app\'s language: Greek from the data, English from its Latin name', () {
    final p = _by('patras');
    expect(cityName(p, el), 'Πάτρα');
    expect(cityInName(p, el), 'στην Πάτρα');
    expect(cityAgency(p, el), 'ΚΤΕΛ');
    expect(cityName(p, en), 'Patras');
    expect(cityInName(p, en), 'in Patras');
    expect(cityAgency(p, en), 'KTEL');
    expect(cityName(City.athens, en), 'Athens');
    expect(cityName(City.thessaloniki, el), 'Θεσσαλονίκη');
    for (final c in City.values) {
      expect(c.nameEn, isNotEmpty, reason: c.id);
    }
  });

  test('nearest city: the closest centre whose radius holds the fix, as the web; null far from all', () {
    expect(nearestCity(37.9755, 23.7348), City.athens); // Syntagma
    expect(nearestCity(40.6401, 22.9444), City.thessaloniki);
    expect(nearestCity(38.2466, 21.7346), _by('patras')); // Patras, Plateia Georgiou
    expect(nearestCity(39.6650, 20.8537), _by('ioannina'));
    expect(nearestCity(35.3387, 25.1442), _by('heraklion'));
    expect(nearestCity(37.94, 23.64), City.athens); // Piraeus: Athens's centre is closer than Salamina's
    expect(nearestCity(37.965, 23.49), _by('salamina'));
    expect(nearestCity(38.83, 20.70), isNull); // Lefkada
    expect(nearestCity(37.4219, -122.084), isNull); // the emulator's default
    expect(inAnyCity(38.2466, 21.7346), isTrue);
    expect(inAnyCity(38.83, 20.70), isFalse);
  });

  test('the picker\'s search: every city but the two big ones, by Greek name, accents and case ignored', () {
    final all = findCities('');
    expect(all.length, 28);
    expect(all.contains(City.athens) || all.contains(City.thessaloniki), isFalse);
    expect(all.first.name, 'Αγρίνιο');
    expect(all[1].name, 'Αλεξανδρούπολη');
    expect(all[2].name, 'Άρτα'); // «Ά» sorts as «Α»
    expect(all.last.name, 'Χίος');
    expect(findCities('πατρα'), [_by('patras')]);
    expect(findCities('ΠΆΤΡΑ'), [_by('patras')]);
    expect(findCities('patr'), [_by('patras')]); // its Latin id or name
    expect(findCities('corfu'), [_by('corfu')]);
    expect(findCities('Χαν'), [_by('chania')]);
    expect(findCities('zzz'), isEmpty);
  });

  test('Api asks the citybus city\'s path; its disk copies are its own', () async {
    final asked = <String>[];
    final dir = Directory.systemTemp.createTempSync();
    final api = Api(
      city: _by('patras'),
      client: MockClient((r) async {
        asked.add(r.url.toString());
        return http.Response(jsonEncode({'gtfs_version': 'x', 'lines': []}), 200, headers: {'content-type': 'application/json'});
      }),
      cache: DiskCache(dir: dir),
    );
    await api.lines();
    await api.lineSchedule('101');
    expect(asked, [
      'https://staseis-rt.haroldpoi.dev/pat/static/v1/lines.json',
      'https://staseis-rt.haroldpoi.dev/pat/v1/lines/101/schedule',
    ]);
    expect(File('${dir.path}/lines.json').existsSync(), isFalse); // Athens's file name stays Athens's
    expect(File('${dir.path}/patras_lines.json').existsSync(), isTrue);
  });

  test('the store keeps a citybus city\'s stops in its own slot; Athens is untouched', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    const ath = FavStop(name: 'ΣΥΝΤΑΓΜΑ', lat: 37.975, lon: 23.735, lines: ['040']);
    const pat = FavStop(name: 'ΜΑΤΘΑΙΟΥ', lat: 38.2713, lon: 21.7439, lines: ['101']);
    final store = AppStore(prefs)..addFav(ath);
    store.setCity(_by('patras'));
    expect(store.favs, isEmpty);
    store.addFav(pat);
    expect(cityOf(prefs), _by('patras'));
    final again = AppStore(prefs, city: cityOf(prefs));
    expect(again.favs.single.name, 'ΜΑΤΘΑΙΟΥ');
    again.setCity(City.athens);
    expect(again.favs.single.name, 'ΣΥΝΤΑΓΜΑ');
    final blob = jsonDecode(prefs.getString(stateKey)!) as Map<String, dynamic>;
    expect([for (final f in blob['favs'] as List) f['name']], ['ΣΥΝΤΑΓΜΑ']);
    expect([for (final f in blob['cities']['patras']['favs'] as List) f['name']], ['ΜΑΤΘΑΙΟΥ']);
  });

  // QA on a phone (app#61): after the offline pack saved a line, the map asked for it and got a type error.
  test('a line the offline pack saved opens from memory as a LineStatic', () async {
    final api = Api(
      city: _by('patras'),
      client: MockClient((_) async =>
          http.Response(jsonEncode({'id': '101', 'variants': {}, 'stops': {}}), 200, headers: {'content-type': 'application/json'})),
      cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
    );
    await api.saveLineStatic('101');
    expect((await api.lineStatic('101')).id, '101');
  });
}
