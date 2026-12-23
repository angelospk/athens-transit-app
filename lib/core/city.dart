// The cities the app knows (as the web's cities.ts / cityBases.ts): Athens, Thessaloniki, and the 28
// citybus.gr cities (web src/lib/citybus.ts). Each city has its own backend path, its own static files and
// its own stop index. Athens keeps the URLs it had; the others point elsewhere.
// The Athens-only features (metro/tram/rail, «Δημοτικά») are hidden in the other cities, so their URLs stay
// in api.dart. The citybus.gr cities plan on the backend's MOTIS (staseis-rt #211).

import '../l10n/l10n.dart';
import 'geo.dart';
import 'nearby.dart' show fold;

// `--dart-define=API_BASE=http://127.0.0.1:18095` points a debug build at a local backend (QA).
const apiBase = String.fromEnvironment('API_BASE', defaultValue: 'https://transit.haroldpoi.dev');
const staticBase = 'https://angelospk.github.io/staseis-rt/static/v1';
const tripsUrl = 'https://bus.haroldpoi.dev/trips.json';
/// One backend serves every citybus.gr city, one path per city code.
const citybusApi = 'https://staseis-rt.haroldpoi.dev';

/// How much of a city's service has live positions (web service.ts, measured 2026-11-07).
enum Service { live, partial, timetable, gaps }

class City {
  const City({
    required this.id,
    required this.name,
    required this.nameEn,
    required this.agency,
    required this.inName,
    required this.centre,
    required this.api,
    required this.static,
    required this.trips,
    required this.placesBox,
    required this.box,
    required this.mapBox,
    required this.radiusKm,
    required this.rail,
    required this.muni,
    required this.plan,
    required this.alerts,
    required this.stats,
    this.code,
    this.service = Service.live,
  });

  /// A citybus.gr city: buses only, on the shared backend under its [code]. [lng], [lat] is the centre;
  /// [s], [w], [n], [e] the box of its stops. The offline map is that box cut to the centre +-0.08 / 0.10 deg.
  const City.citybus(
    String slug,
    String code,
    this.name,
    this.inName,
    this.nameEn,
    double lng,
    double lat,
    this.radiusKm,
    double s,
    double w,
    double n,
    double e,
    this.service,
  )   : id = slug,
        code = code,
        agency = 'ΚΤΕΛ',
        centre = (lat, lng),
        api = '$citybusApi/$code',
        static = '$citybusApi/$code/static/v1',
        trips = 'https://staseis.gr/trips-$slug.json',
        placesBox = '$w,$s,$e,$n',
        box = (s: s, w: w, n: n, e: e),
        mapBox = (
          s: s > lat - 0.08 ? s : lat - 0.08,
          w: w > lng - 0.10 ? w : lng - 0.10,
          n: n < lat + 0.08 ? n : lat + 0.08,
          e: e < lng + 0.10 ? e : lng + 0.10,
        ),
        rail = false,
        muni = false,
        plan = true, // MOTIS behind /v2/plan plans on the timetable, so the timetable-only cities too
        // A timetable-only city has no vehicles: nothing to alert on, no GPS to measure (the web's STATS_DIRS).
        alerts = service != Service.timetable,
        stats = service != Service.timetable;

  static const athens = City(
    id: 'athens',
    name: 'Αθήνα',
    nameEn: 'Athens',
    agency: 'ΟΑΣΑ',
    inName: 'στην Αθήνα',
    centre: (37.9755, 23.7348),
    api: apiBase,
    static: staticBase,
    trips: tripsUrl,
    placesBox: '23.3,37.6,24.2,38.35',
    box: (s: 37.5, w: 22.9, n: 38.5, e: 24.5),
    mapBox: (s: 37.85, w: 23.55, n: 38.15, e: 24.05), // Piraeus to Kifisia and the airport: ~38 MB (z0-14, 2026-12)
    radiusKm: 70,
    rail: true,
    muni: true,
    plan: true,
    alerts: true,
    stats: true,
  );
  static const thessaloniki = City(
    id: 'thessaloniki',
    name: 'Θεσσαλονίκη',
    nameEn: 'Thessaloniki',
    agency: 'ΟΣΕΘ',
    inName: 'στη Θεσσαλονίκη',
    centre: (40.6325, 22.9409),
    api: 'https://transit-thess.haroldpoi.dev',
    static: 'https://transit-thess.haroldpoi.dev/static/v1',
    trips: 'https://staseis.gr/trips-thessaloniki.json',
    placesBox: '22.70,40.45,23.20,40.80',
    box: (s: 40.3, w: 22.6, n: 41.0, e: 23.4),
    mapBox: (s: 40.53, w: 22.83, n: 40.71, e: 23.05), // Kalamaria to Evosmos and the airport
    radiusKm: 40,
    rail: false,
    muni: false,
    plan: true,
    alerts: true,
    stats: true,
  );

  static const agrinio = City.citybus('agrinio', 'agq', 'Αγρίνιο', 'στο Αγρίνιο', 'Agrinio', 21.415, 38.617, 45, 38.49, 20.87, 38.81, 21.64, Service.partial);
  static const alexandroupoli = City.citybus('alexandroupoli', 'axd', 'Αλεξανδρούπολη', 'στην Αλεξανδρούπολη', 'Alexandroupoli', 25.875, 40.855, 24, 40.81, 25.65, 41.05, 26.08, Service.live);
  static const arta = City.citybus('arta', 'art', 'Άρτα', 'στην Άρτα', 'Arta', 20.983, 39.131, 20, 38.99, 20.83, 39.21, 21.12, Service.gaps);
  static const veroia = City.citybus('veroia', 'ver', 'Βέροια', 'στη Βέροια', 'Veria', 22.211, 40.538, 14, 40.43, 22.12, 40.64, 22.35, Service.partial);
  static const volos = City.citybus('volos', 'vol', 'Βόλος', 'στον Βόλο', 'Volos', 22.95, 39.367, 15, 39.27, 22.86, 39.42, 23.09, Service.live);
  static const drama = City.citybus('drama', 'dra', 'Δράμα', 'στη Δράμα', 'Drama', 24.143, 41.147, 13, 41.06, 24.04, 41.22, 24.26, Service.timetable);
  static const heraklion = City.citybus('heraklion', 'her', 'Ηράκλειο', 'στο Ηράκλειο', 'Heraklion', 25.135, 35.324, 14, 35.21, 25.02, 35.37, 25.24, Service.live);
  static const ioannina = City.citybus('ioannina', 'ioa', 'Ιωάννινα', 'στα Ιωάννινα', 'Ioannina', 20.847, 39.65, 20, 39.51, 20.69, 39.79, 21.0, Service.live);
  static const kavala = City.citybus('kavala', 'kva', 'Καβάλα', 'στην Καβάλα', 'Kavala', 24.404, 40.939, 12, 40.89, 24.35, 40.98, 24.47, Service.live);
  static const kastoria = City.citybus('kastoria', 'kso', 'Καστοριά', 'στην Καστοριά', 'Kastoria', 21.258, 40.512, 16, 40.45, 21.1, 40.6, 21.35, Service.timetable);
  static const katerini = City.citybus('katerini', 'kat', 'Κατερίνη', 'στην Κατερίνη', 'Katerini', 22.5, 40.27, 17, 40.13, 22.37, 40.37, 22.63, Service.partial);
  static const corfu = City.citybus('corfu', 'cfu', 'Κέρκυρα', 'στην Κέρκυρα', 'Corfu', 19.88, 39.614, 16, 39.5, 19.77, 39.74, 19.96, Service.live);
  static const kozani = City.citybus('kozani', 'kzi', 'Κοζάνη', 'στην Κοζάνη', 'Kozani', 21.79, 40.292, 20, 40.14, 21.67, 40.38, 21.94, Service.live);
  static const komotini = City.citybus('komotini', 'kom', 'Κομοτηνή', 'στην Κομοτηνή', 'Komotini', 25.401, 41.116, 18, 40.97, 25.25, 41.21, 25.56, Service.partial);
  static const lamia = City.citybus('lamia', 'lam', 'Λαμία', 'στη Λαμία', 'Lamia', 22.432, 38.894, 15, 38.78, 22.32, 38.97, 22.54, Service.live);
  static const larissa = City.citybus('larissa', 'lra', 'Λάρισα', 'στη Λάρισα', 'Larissa', 22.421, 39.631, 22, 39.53, 22.26, 39.8, 22.53, Service.live);
  static const mesologgi = City.citybus('mesologgi', 'mes', 'Μεσολόγγι', 'στο Μεσολόγγι', 'Messolonghi', 21.424, 38.394, 24, 38.32, 21.2, 38.53, 21.62, Service.partial);
  static const mitilini = City.citybus('mitilini', 'mjt', 'Μυτιλήνη', 'στη Μυτιλήνη', 'Mytilene', 26.543, 39.103, 20, 38.98, 26.38, 39.21, 26.65, Service.live);
  static const naousa = City.citybus('naousa', 'nao', 'Νάουσα', 'στη Νάουσα', 'Naoussa', 22.125, 40.635, 17, 40.57, 21.99, 40.75, 22.28, Service.timetable);
  static const xanthi = City.citybus('xanthi', 'xan', 'Ξάνθη', 'στην Ξάνθη', 'Xanthi', 24.898, 41.124, 12, 41.03, 24.82, 41.18, 24.98, Service.live);
  static const patras = City.citybus('patras', 'pat', 'Πάτρα', 'στην Πάτρα', 'Patras', 21.741, 38.23, 18, 38.12, 21.6, 38.34, 21.87, Service.live);
  static const ptolemaida = City.citybus('ptolemaida', 'pto', 'Πτολεμαΐδα', 'στην Πτολεμαΐδα', 'Ptolemaida', 21.675, 40.515, 20, 40.42, 21.51, 40.63, 21.88, Service.timetable);
  static const serres = City.citybus('serres', 'ser', 'Σέρρες', 'στις Σέρρες', 'Serres', 23.552, 41.087, 16, 40.96, 23.42, 41.14, 23.68, Service.partial);
  static const chalkida = City.citybus('chalkida', 'cha', 'Χαλκίδα', 'στη Χαλκίδα', 'Chalkida', 23.632, 38.459, 17, 38.33, 23.49, 38.55, 23.73, Service.timetable);
  static const chania = City.citybus('chania', 'chq', 'Χανιά', 'στα Χανιά', 'Chania', 24.029, 35.507, 12, 35.44, 23.92, 35.58, 24.12, Service.live);
  static const chios = City.citybus('chios', 'jkh', 'Χίος', 'στη Χίο', 'Chios', 26.132, 38.348, 13, 38.27, 26.05, 38.45, 26.19, Service.partial);
  static const salamina = City.citybus('salamina', 'sal', 'Σαλαμίνα', 'στη Σαλαμίνα', 'Salamina', 23.48, 37.958, 14, 37.85, 23.39, 38.03, 23.57, Service.live);
  static const skiathos = City.citybus('skiathos', 'jsi', 'Σκιάθος', 'στη Σκιάθο', 'Skiathos', 23.455, 39.152, 12, 39.11, 23.37, 39.22, 23.54, Service.timetable);

  /// Athens, Thessaloniki, then the citybus.gr cities in the web's order.
  static const List<City> values = [
    athens,
    thessaloniki,
    agrinio,
    alexandroupoli,
    arta,
    veroia,
    volos,
    drama,
    heraklion,
    ioannina,
    kavala,
    kastoria,
    katerini,
    corfu,
    kozani,
    komotini,
    lamia,
    larissa,
    mesologgi,
    mitilini,
    naousa,
    xanthi,
    patras,
    ptolemaida,
    serres,
    chalkida,
    chania,
    chios,
    salamina,
    skiathos,
  ];

  final String id, name, nameEn, agency, inName; // [nameEn]: the Latin name, for English
  final String? code; // the citybus.gr city code (its path on the shared backend); null for Athens and Thessaloniki
  final (double, double) centre; // (lat, lon): where the map starts without a location
  final String api, static, trips; // backend, static files, stop index (trips.json)
  final String placesBox; // the search's bbox 'west,south,east,north' (Tachyon)
  final ({double s, double w, double n, double e}) box; // where its backend has vehicle tiles (web cities.ts)
  final ({double s, double w, double n, double e}) mapBox; // the street map kept offline (#59): the urban area
  final double radiusKm; // how far from the centre a fix still counts as this city
  final Service service;
  final bool rail, muni, plan, alerts, stats; // rail and muni: only Athens; the rest: where the backend has the data

  /// Check geocoder results again because upstream may ignore bbox.
  bool containsPlace(Pt point) {
    final b = placesBox.split(',').map(double.parse).toList();
    return point.$1 >= b[1] && point.$1 <= b[3] && point.$2 >= b[0] && point.$2 <= b[2];
  }

  bool get citybus => code != null;

  /// The source prefix of this city's ids in the backend's /v2 API: «oasa:122» (Athens), «oseth:10» (Thessaloniki,
  /// staseis-rt#229), «pat:101» (the citybus.gr cities: their city code).
  String get ns => code ?? (this == City.thessaloniki ? 'oseth' : 'oasa');

  /// True when [prefix] is a valid bus namespace for this city (Thessaloniki accepts both `oseth` and legacy `oasa`).
  bool isBusNs(String prefix) => prefix == ns || (this == City.thessaloniki && (prefix == 'oseth' || prefix == 'oasa'));

  /// The city's name, its transit agency and "in the city", in the device's language (the const fields
  /// [name], [agency], [inName] stay the Greek ones).
  String get localName => cityName(this);
  String get localAgency => cityAgency(this);
  String get localInName => cityInName(this);

  /// The city of a saved id; a city this version does not know is Athens.
  static City byId(String? id) => values.where((c) => c.id == id).firstOrNull ?? athens;
}

/// The city whose centre is closest to the fix, if the fix is inside that city's radius; else null.
City? nearestCity(double lat, double lon) {
  City? best;
  var bestKm = double.infinity;
  for (final c in City.values) {
    final km = distM(c.centre, (lat, lon)) / 1000;
    if (km <= c.radiusKm && km < bestKm) {
      best = c;
      bestKm = km;
    }
  }
  return best;
}

/// The city a place belongs to (a shared map pin): the nearest centre within its radius, else the smallest box of
/// stops that holds it; null outside every city.
City? cityForPoint(Pt p) {
  final near = nearestCity(p.$1, p.$2);
  if (near != null) return near;
  City? best;
  var bestArea = double.infinity;
  for (final c in City.values) {
    final b = c.box;
    if (p.$1 < b.s || p.$1 > b.n || p.$2 < b.w || p.$2 > b.e) continue;
    final area = (b.n - b.s) * (b.e - b.w);
    if (area < bestArea) {
      best = c;
      bestArea = area;
    }
  }
  return best;
}

/// A location inside one of the cities: elsewhere (an emulator's default, abroad) it says nothing useful.
bool inAnyCity(double lat, double lon) =>
    nearestCity(lat, lon) != null ||
    City.values.any((c) => lat >= c.box.s && lat <= c.box.n && lon >= c.box.w && lon <= c.box.e);

/// Spellings Android must deliver to the app, in addition to the canonical city paths.
const cityAliases = {
  City.athens: ['ath', 'athina', 'athena', 'Αθήνας'],
  City.thessaloniki: ['skg', 'thess', 'salonika', 'thesaloniki', 'Θεσσαλονίκης'],
  City.patras: ['patra', 'Πάτρας'],
};

/// Exact city component of a link or picker query. Keep partial matches for the picker only.
City? resolveCity(String? value) {
  if (value == null || value.trim().isEmpty) return null;
  final key = fold(value.trim());
  return City.values.where((c) => c.id == key || c.ns == key || fold(c.name) == key ||
      (cityAliases[c]?.any((alias) => fold(alias) == key) ?? false)).firstOrNull;
}

/// The picker's list: every city but Athens and Thessaloniki, by Greek name; [q] matches the Greek name
/// (accents and case ignored), the id or the Latin name.
List<City> findCities(String q) {
  if (resolveCity(q) case final city?) return [city];
  final raw = q.trim().toLowerCase();
  final f = fold(q.trim());
  final list = City.values.where((c) => raw.isNotEmpty || c != City.athens && c != City.thessaloniki).toList()
    ..sort((a, b) => fold(a.name).compareTo(fold(b.name)));
  if (raw.isEmpty) return list;
  return [
    for (final c in list)
      if (fold(c.name).contains(f) || c.id.contains(raw) || c.nameEn.toLowerCase().contains(raw)) c,
  ];
}

/// A searched city name as a switch suggestion for the search: other cities only, whole names and aliases
/// (as findCities), matched without accents or case.
List<City> findCitySuggestions(String q, City current) {
  final raw = q.trim();
  if (raw.isEmpty) return const [];
  final exact = resolveCity(raw);
  if (exact != null) return exact == current ? const [] : [exact];
  final f = fold(raw), low = raw.toLowerCase();
  return [
    for (final c in City.values)
      if (c != current &&
          (fold(c.name).contains(f) ||
              c.id.contains(low) ||
              c.nameEn.toLowerCase().contains(low) ||
              (cityAliases[c]?.any((a) => fold(a).contains(f)) ?? false)))
        c,
  ];
}

/// The name of [c] in the app's language ([t]: a widget's `context.l10n`; else the device's).
String cityName(City c, [AppLocalizations? t]) {
  final l = t ?? l10n;
  if (c == City.athens) return l.cityAthensName;
  if (c == City.thessaloniki) return l.cityThessalonikiName;
  return l.localeName == 'el' ? c.name : c.nameEn;
}

/// The transit agency of [c] in the app's language: «ΟΑΣΑ» / "OASA", «ΚΤΕΛ» / "KTEL".
String cityAgency(City c, [AppLocalizations? t]) {
  final l = t ?? l10n;
  if (c == City.athens) return l.cityAthensAgency;
  if (c == City.thessaloniki) return l.cityThessalonikiAgency;
  return l.cityCitybusAgency;
}

/// "In the city" in the app's language: «στην Αθήνα» / "in Athens".
String cityInName(City c, [AppLocalizations? t]) {
  final l = t ?? l10n;
  if (c == City.athens) return l.cityAthensIn;
  if (c == City.thessaloniki) return l.cityThessalonikiIn;
  return l.localeName == 'el' ? c.inName : l.cityCitybusIn(c.nameEn);
}

/// Compact capability pills shown in the city picker before switching cities.
enum CityCapability { liveGps, metro, routes, timetableOnly }

/// Derives capability badges from [city] flags.
List<CityCapability> cityCapabilities(City city) => [
      if (city.service == Service.timetable) CityCapability.timetableOnly else CityCapability.liveGps,
      if (city.rail) CityCapability.metro,
      if (city.plan) CityCapability.routes,
    ];

/// Localized label for a city capability pill.
String cityCapabilityLabel(CityCapability cap, [AppLocalizations? t]) {
  final l = t ?? l10n;
  return switch (cap) {
    CityCapability.liveGps => l.cityCapLiveGps,
    CityCapability.metro => l.commonMetro,
    CityCapability.routes => l.cityCapRoutes,
    CityCapability.timetableOnly => l.cityCapTimetableOnly,
  };
}

/// The short tag beside a city whose buses do not all send a position; null when it is live.
String? serviceTag(Service s, [AppLocalizations? t]) {
  final l = t ?? l10n;
  return switch (s) {
    Service.live => null,
    Service.partial => l.serviceTagPartial,
    Service.timetable => l.serviceTagTimetable,
    Service.gaps => l.serviceTagGaps,
  };
}

/// The sentence that says what the city's service is ("In Drama the buses send no position..."); null when live.
String? serviceNote(City c, [AppLocalizations? t]) {
  final l = t ?? l10n;
  final n = cityInName(c, l);
  final inName = n.isEmpty ? n : n[0].toUpperCase() + n.substring(1);
  return switch (c.service) {
    Service.live => null,
    Service.partial => l.serviceNotePartial(inName),
    Service.timetable => l.serviceNoteTimetable(inName),
    Service.gaps => l.serviceNoteGaps(inName),
  };
}
