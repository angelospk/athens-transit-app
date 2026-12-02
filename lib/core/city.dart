// The cities the app knows (as the web's cities.ts / cityBases.ts). Each city has its own backend, its
// own static files and its own stop index. Athens keeps the URLs it had; the others point elsewhere.
// The Athens-only features (metro/tram/rail, «Δημοτικά») are hidden in the other cities, so their URLs stay
// in api.dart.

import '../l10n/l10n.dart';

// `--dart-define=API_BASE=http://127.0.0.1:18095` points a debug build at a local backend (QA).
const apiBase = String.fromEnvironment('API_BASE', defaultValue: 'https://transit.haroldpoi.dev');
const staticBase = 'https://angelospk.github.io/staseis-rt/static/v1';
const tripsUrl = 'https://bus.haroldpoi.dev/trips.json';

enum City {
  athens(
    id: 'athens',
    name: 'Αθήνα',
    agency: 'ΟΑΣΑ',
    inName: 'στην Αθήνα',
    centre: (37.9755, 23.7348),
    api: apiBase,
    static: staticBase,
    trips: tripsUrl,
    placesBox: '23.3,37.6,24.2,38.35',
    box: (s: 37.5, w: 22.9, n: 38.5, e: 24.5),
    mapBox: (s: 37.85, w: 23.55, n: 38.15, e: 24.05), // Piraeus to Kifisia and the airport: ~38 MB (z0-14, 2026-12)
    rail: true,
    muni: true,
    plan: true,
    alerts: true,
    stats: true,
  ),
  thessaloniki(
    id: 'thessaloniki',
    name: 'Θεσσαλονίκη',
    agency: 'ΟΣΕΘ',
    inName: 'στη Θεσσαλονίκη',
    centre: (40.6325, 22.9409),
    api: 'https://transit-thess.haroldpoi.dev',
    static: 'https://transit-thess.haroldpoi.dev/static/v1',
    trips: 'https://staseis.gr/trips-thessaloniki.json',
    placesBox: '22.70,40.45,23.20,40.80',
    box: (s: 40.3, w: 22.6, n: 41.0, e: 23.4),
    mapBox: (s: 40.53, w: 22.83, n: 40.71, e: 23.05), // Kalamaria to Evosmos and the airport
    rail: false,
    muni: false,
    plan: true,
    alerts: true,
    stats: true,
  );

  const City({
    required this.id,
    required this.name,
    required this.agency,
    required this.inName,
    required this.centre,
    required this.api,
    required this.static,
    required this.trips,
    required this.placesBox,
    required this.box,
    required this.mapBox,
    required this.rail,
    required this.muni,
    required this.plan,
    required this.alerts,
    required this.stats,
  });

  final String id, name, agency, inName;
  final (double, double) centre; // (lat, lon): where the map starts without a location
  final String api, static, trips; // backend, static files (GitHub Pages), stop index (trips.json)
  final String placesBox; // the search's bbox 'west,south,east,north' (Photon)
  final ({double s, double w, double n, double e}) box; // where its backend has vehicle tiles (web cities.ts)
  final ({double s, double w, double n, double e}) mapBox; // the street map kept offline (#59): the urban area
  final bool rail, muni, plan, alerts, stats; // rail and muni: only Athens; the rest: where the backend has the data

  /// The city's name, its transit agency and "in the city", in the device's language (the const fields
  /// [name], [agency], [inName] stay the Greek ones).
  String get localName => cityName(this);
  String get localAgency => cityAgency(this);
  String get localInName => cityInName(this);

  /// The city of a saved id; a city this version does not know is Athens.
  static City byId(String? id) => values.where((c) => c.id == id).firstOrNull ?? athens;
}

/// A location inside one of the cities' boxes: elsewhere (an emulator's default, abroad) it says nothing useful.
bool inAnyCity(double lat, double lon) =>
    City.values.any((c) => lat >= c.box.s && lat <= c.box.n && lon >= c.box.w && lon <= c.box.e);

/// The name of [c] in the app's language ([t]: a widget's `context.l10n`; else the device's).
String cityName(City c, [AppLocalizations? t]) {
  final l = t ?? l10n;
  return switch (c) { City.athens => l.cityAthensName, City.thessaloniki => l.cityThessalonikiName };
}

/// The transit agency of [c] in the app's language: «ΟΑΣΑ» / "OASA".
String cityAgency(City c, [AppLocalizations? t]) {
  final l = t ?? l10n;
  return switch (c) { City.athens => l.cityAthensAgency, City.thessaloniki => l.cityThessalonikiAgency };
}

/// "In the city" in the app's language: «στην Αθήνα» / "in Athens".
String cityInName(City c, [AppLocalizations? t]) {
  final l = t ?? l10n;
  return switch (c) { City.athens => l.cityAthensIn, City.thessaloniki => l.cityThessalonikiIn };
}
