// What the user chose: saved stops (home, work), their lines, theme and alert rules. One JSON blob in
// shared_preferences; the background service reads the rules from it too.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/athens_time.dart';
import '../core/city.dart';
import '../core/geo.dart';
import '../core/marker.dart';
import '../core/rules.dart';
import '../core/nearby.dart';
import '../core/plan.dart' show PlanMode;
import '../l10n/l10n.dart' show appLocaleOverride;

const maxLines = 5; // the contract's per-client cap on watched lines
const stateKey = 'state_v1';
const cityKey = 'city'; // which city the app shows (the store below is open in a city by its caller)

/// The city the app last showed; a new install, or an unknown id, is Athens.
City cityOf(SharedPreferences p) => City.byId(p.getString(cityKey));

enum Place { home, work }

class FavStop {
  const FavStop({
    required this.name,
    required this.lat,
    required this.lon,
    this.place,
    this.lines = const [],
    this.stopId,
  });

  final String name;
  final double lat, lon;
  final Place? place;
  final List<String> lines; // the lines the user cares about here
  final String? stopId; // the platform's GTFS id, when known

  FavStop copyWith({
    Place? place,
    bool clearPlace = false,
    List<String>? lines,
    String? stopId,
  }) => FavStop(
    name: name,
    lat: lat,
    lon: lon,
    place: clearPlace ? null : place ?? this.place,
    lines: lines ?? this.lines,
    stopId: stopId ?? this.stopId,
  );

  String get key => '$legacyKey${stopId == null ? '' : '|$stopId'}';
  String get legacyKey =>
      '$name|${lat.toStringAsFixed(4)}|${lon.toStringAsFixed(4)}';

  Map<String, dynamic> toJson() => {
    'name': name,
    'lat': lat,
    'lon': lon,
    'place': place?.name,
    'lines': lines,
    'stopId': stopId,
  };
  factory FavStop.fromJson(Map<String, dynamic> j) => FavStop(
    name: j['name'] as String,
    lat: (j['lat'] as num).toDouble(),
    lon: (j['lon'] as num).toDouble(),
    place: Place.values.where((p) => p.name == j['place']).firstOrNull,
    lines: [for (final l in j['lines'] as List? ?? const []) l as String],
    stopId: j['stopId'] as String?,
  );
}

const homeName = 'Σπίτι', workName = 'Δουλειά';

/// Curated emojis offered for saved places («Μέρη»).
const placeEmojis = [
  '🏠',
  '💼',
  '🎓',
  '🏋️',
  '❤️',
  '☕',
  '🏥',
  '🛍️',
  '✈️',
  '📍',
];

/// A place of «Μέρη» (Σπίτι, Δουλειά, or any name): an address, an area, or a point snapped to a
/// ~250 m grid ([approx]), so nobody has to give the exact address. It stays on the phone.
class SavedPlace {
  const SavedPlace({
    this.name = homeName,
    required this.label,
    required this.lat,
    required this.lon,
    this.approx = false,
    this.emoji,
  });
  final String name, label;
  final double lat, lon;
  final bool approx;
  final String? emoji;

  String get defaultEmoji => name == homeName
      ? '🏠'
      : name == workName
      ? '💼'
      : '📍';
  String get displayEmoji =>
      (emoji != null && emoji!.isNotEmpty) ? emoji! : defaultEmoji;

  SavedPlace named(String n) => SavedPlace(
    name: n,
    label: label,
    lat: lat,
    lon: lon,
    approx: approx,
    emoji: emoji,
  );
  SavedPlace withEmoji(String? e) => SavedPlace(
    name: name,
    label: label,
    lat: lat,
    lon: lon,
    approx: approx,
    emoji: e,
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'label': label,
    'lat': lat,
    'lon': lon,
    if (approx) 'approx': true,
    if (emoji != null && emoji!.isNotEmpty) 'emoji': emoji,
  };
  factory SavedPlace.fromJson(Map<String, dynamic> j) => SavedPlace(
    name: j['name'] as String? ?? homeName,
    label: j['label'] as String,
    lat: (j['lat'] as num).toDouble(),
    lon: (j['lon'] as num).toDouble(),
    approx: j['approx'] == true,
    emoji: j['emoji'] as String?,
  );
}

const _grid = .0025; // degrees: ~280 m north-south, ~220 m east-west in Athens

/// A point near [p], the same for every point in its grid cell (the cell's middle).
Pt approxPoint(Pt p) {
  double snap(double x) =>
      double.parse((((x / _grid).floor() + .5) * _grid).toStringAsFixed(5));
  return (snap(p.$1), snap(p.$2));
}

/// The language saved in [p]'s state: 'el', 'en', or null (the device's).
String? savedLocaleCode(SharedPreferences p) {
  try {
    final j = jsonDecode(p.getString(stateKey) ?? '{}');
    return switch (j is Map ? j['locale'] : null) {
      final String c when c == 'el' || c == 'en' => c,
      _ => null,
    };
  } catch (_) {
    return null;
  }
}

/// A background isolate (no AppStore): its notifications in the language the user chose in the app.
void useSavedLocale(SharedPreferences p) {
  final c = savedLocaleCode(p);
  appLocaleOverride = c == null ? null : Locale(c);
}

class AppStore extends ChangeNotifier {
  AppStore(this._prefs, {City city = City.athens}) {
    _city = city;
    _cities[City.athens.id] = (
      favs: [],
      myLines: [],
      hidden: {},
      onlyMine: false,
    );
    final raw = _prefs.getString(stateKey);
    if (raw != null) {
      try {
        _load(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {
        /* an unreadable state starts fresh */
      }
    }
    appLocaleOverride = locale;
  }

  final SharedPreferences _prefs;
  SharedPreferences get prefs => _prefs; // for small flags kept outside the state blob (stopfix_store.dart)

  /// The city this store is open in: the per-city fields below are its stops and lines.
  /// The other cities' slots are kept as loaded, and written back untouched.
  City get city => _city;
  City _city = City.athens;
  // Every city's own stops and lines: the current city's are the fields, the rest stay here
  // ('athens' is also the top level of the blob, which the alert service and the widget read).
  final Map<
    String,
    ({
      List<FavStop> favs,
      List<String> myLines,
      Set<String> hidden,
      bool onlyMine,
    })
  >
  _cities = {};

  final Map<String, String> _widgetStops = {};
  String? _widgetPlaceName;
  String? _widgetPlaceCity;

  SavedPlace? get widgetPlace =>
      _widgetPlaceName == null ? null : placeNamed(_widgetPlaceName!);
  String? get widgetPlaceCity => _widgetPlaceCity;

  void setWidgetPlace(SavedPlace place) {
    if (!places.any((p) => p.name == place.name)) return;
    _widgetPlaceName = place.name;
    _widgetPlaceCity = city.id;
    _save();
  }

  /// One explicit widget stop per city; deleting it falls back to the first saved stop.
  FavStop? get widgetStop =>
      favs.where((f) => f.key == _widgetStops[city.id]).firstOrNull ??
      favs.firstOrNull;

  void setWidgetStop(FavStop stop) {
    if (!favs.any((f) => f.key == stop.key)) return;
    _widgetStops[city.id] = stop.key;
    _save();
  }

  List<FavStop> favs = [];
  List<SavedPlace> places = []; // «Μέρη»
  List<String> myLines = [];
  Set<String> hiddenLines = {};
  bool onlyMine = false;
  ThemeMode theme = ThemeMode.system;
  String? localeCode; // the app's language: null follows the device, 'el' or 'en' is the user's choice
  List<Rule> rules = [];
  int walkMin = 4; // to the home stop, for "when to leave"
  bool showMetro = true, showTram = true, showRail = true; // stations by mode
  bool showTracks =
      false; // background rail lines; selected routes remain visible
  bool autoFrame = false; // «Όλη η γραμμή» toggle: opening a card frames the whole line on the map
  Others others =
      Others.dim; // the other buses stay subtly visible while one is open
  bool onlyFresh = false,
      onlyOnTime = false,
      showAges = false; // the map's filters and age labels
  bool liveDefault = true; // a new alert starts with its live card on
  bool offlineMap =
      true; // the city's map kept on the phone, downloaded on Wi-Fi (#59)
  bool planTimeline =
      false; // the planner's trips as a timeline (UX v2 7C), not rows (7A)
  Set<PlanMode> _planModes = PlanMode.all;
  Set<PlanMode> get planModes => _planModes;
  bool lastBusNudge =
      true; // Friday and Saturday evening: «το τελευταίο προς το σπίτι»

  void _load(Map<String, dynamic> j) {
    _widgetStops.clear();
    _widgetPlaceName = j['widgetPlace'] as String?;
    _widgetPlaceCity =
        j['widgetPlaceCity'] as String? ??
        (_widgetPlaceName == null ? null : City.athens.id);
    final widgetStops = j['widgetStops'];
    if (widgetStops is Map) {
      for (final e in widgetStops.entries) {
        if (e.key is String && e.value is String)
          _widgetStops[e.key as String] = e.value as String;
      }
    }
    // Athens is the top level ('favs', 'myLines', 'hidden', 'onlyMine'); the other cities are in 'cities'.
    _cities[City.athens.id] = (
      favs: [
        for (final f in j['favs'] as List? ?? const [])
          FavStop.fromJson(f as Map<String, dynamic>),
      ],
      myLines: [for (final l in j['myLines'] as List? ?? const []) l as String],
      hidden: {for (final l in j['hidden'] as List? ?? const []) l as String},
      onlyMine: j['onlyMine'] == true,
    );
    final saved = j['cities'];
    if (saved is Map<String, dynamic>) {
      for (final e in saved.entries) {
        final c = e.value;
        if (c is! Map<String, dynamic>) continue;
        _cities[e.key] = (
          favs: [
            for (final f in c['favs'] as List? ?? const [])
              FavStop.fromJson(f as Map<String, dynamic>),
          ],
          myLines: [
            for (final l in c['myLines'] as List? ?? const []) l as String,
          ],
          hidden: {
            for (final l in c['hidden'] as List? ?? const []) l as String,
          },
          onlyMine: c['onlyMine'] == true,
        );
      }
    }
    _showCity(city.id);
    places = [
      for (final p in j['places'] as List? ?? [?j['home']])
        SavedPlace.fromJson(p as Map<String, dynamic>), // 'home': before «Μέρη»
    ];
    theme =
        ThemeMode.values.where((t) => t.name == j['theme']).firstOrNull ??
        ThemeMode.system;
    localeCode = switch (j['locale']) {
      final String c when c == 'el' || c == 'en' => c,
      _ => null,
    };
    rules = [
      for (final r in j['rules'] as List? ?? const [])
        Rule.fromJson(r as Map<String, dynamic>),
    ];
    walkMin = j['walkMin'] as int? ?? 4;
    planTimeline = j['planTimeline'] == true;
    _planModes = Set.unmodifiable(PlanMode.fromSaved(j['planModes']));
    showMetro = j['showMetro'] != false;
    showTram = j['showTram'] != false;
    showRail = j['showRail'] != false;
    showTracks = j['showTracks'] == true;
    autoFrame = j['autoFrame'] == true;
    others =
        Others.values.where((o) => o.name == j['others']).firstOrNull ??
        Others.dim;
    onlyFresh = j['onlyFresh'] == true;
    onlyOnTime = j['onlyOnTime'] == true;
    showAges = j['showAges'] == true;
    liveDefault = j['liveDefault'] != false;
    offlineMap = j['offlineMap'] != false;
    lastBusNudge = j['lastBusNudge'] != false;
  }

  /// Shows [id]'s per-city fields (empty when it has none); the caller keeps the old ones in their slot.
  void _showCity(String id) {
    final c = _cities[id];
    favs = c == null ? [] : [...c.favs];
    myLines = c == null ? [] : [...c.myLines];
    hiddenLines = c == null ? {} : {...c.hidden};
    onlyMine = c?.onlyMine ?? false;
  }

  /// Athens's stops, whatever city is on screen (the last-bus alarm is Athens-only).
  List<FavStop> get athensFavs =>
      _city == City.athens ? favs : _cities[City.athens.id]!.favs;

  List<String> get athensMyLines =>
      _city == City.athens ? myLines : _cities[City.athens.id]!.myLines;

  void _keepCity() => _cities[_city.id] = (
    favs: favs,
    myLines: myLines,
    hidden: hiddenLines,
    onlyMine: onlyMine,
  );

  Map<String, dynamic> toJson() {
    _keepCity();
    final ath = _cities[City.athens.id]!;
    return {
      'favs': [for (final f in ath.favs) f.toJson()],
      'places': [for (final p in places) p.toJson()],
      'myLines': ath.myLines,
      'hidden': ath.hidden.toList(),
      'onlyMine': ath.onlyMine,
      if (_cities.length > 1)
        'cities': {
          for (final e in _cities.entries)
            if (e.key != City.athens.id)
              e.key: {
                'favs': [for (final f in e.value.favs) f.toJson()],
                'myLines': e.value.myLines,
                'hidden': e.value.hidden.toList(),
                'onlyMine': e.value.onlyMine,
              },
        },
      'widgetStops': _widgetStops,
      if (_widgetPlaceName != null) 'widgetPlace': _widgetPlaceName,
      if (_widgetPlaceCity != null) 'widgetPlaceCity': _widgetPlaceCity,
      'theme': theme.name,
      'locale': ?localeCode,
      'rules': [for (final r in rules) r.toJson()],
      'walkMin': walkMin,
      'planTimeline': planTimeline,
      'planModes': [
        for (final mode in PlanMode.values)
          if (planModes.contains(mode)) mode.name,
      ],
      'lastBusNudge': lastBusNudge,
      'showMetro': showMetro,
      'showTram': showTram,
      'showRail': showRail,
      'showTracks': showTracks,
      'autoFrame': autoFrame,
      'others': others.name,
      'onlyFresh': onlyFresh,
      'onlyOnTime': onlyOnTime,
      'showAges': showAges,
      'liveDefault': liveDefault,
      'offlineMap': offlineMap,
    };
  }

  Future<bool> _save() {
    final saved = _prefs.setString(stateKey, jsonEncode(toJson()));
    notifyListeners();
    return saved;
  }

  /// Shows another city: this one's stops and lines stay in their slot, the new one's come back.
  void setCity(City c) {
    _keepCity();
    _city = c;
    _showCity(c.id);
    _prefs.setString(cityKey, c.id);
    _save();
  }

  /// «Διαγραφή όλων των δεδομένων»: every saved choice and flag, as on a new install.
  Future<void> reset({String? pendingDeletionKey}) async {
    if (pendingDeletionKey == null || !_prefs.containsKey(pendingDeletionKey)) {
      await _prefs.clear();
    } else {
      // Never clear and restore the only key for a pending server deletion.
      for (final key in _prefs.getKeys()..remove(pendingDeletionKey)) {
        await _prefs.remove(key);
      }
    }
    _cities.clear();
    _city = City.athens;
    _load(const {});
    appLocaleOverride = null;
    notifyListeners();
  }

  bool isFav(String name, double lat, double lon, {String? stopId}) =>
      favNear(name, lat, lon, stopId: stopId) != null;

  FavStop? favNear(String name, double lat, double lon, {String? stopId}) {
    final k = FavStop(name: name, lat: lat, lon: lon, stopId: stopId).key;
    final legacy = FavStop(name: name, lat: lat, lon: lon).key;
    return favs.where((f) => f.key == k).firstOrNull ??
        (k == legacy ? null : favs.where((f) => f.key == legacy).firstOrNull);
  }

  SavedPlace? placeNamed(String name) =>
      places.where((p) => p.name == name).firstOrNull;
  SavedPlace? get home => placeNamed(homeName);
  SavedPlace? get work => placeNamed(workName);

  /// Adds a place, or replaces the one of the same name where it is.
  Future<bool> putPlace(SavedPlace p) {
    places = places.any((x) => x.name == p.name)
        ? [for (final x in places) x.name == p.name ? p : x]
        : [...places, p];
    return _save();
  }

  void removePlace(String name) {
    places = places.where((p) => p.name != name).toList();
    if (_widgetPlaceName == name) {
      _widgetPlaceName = null;
      _widgetPlaceCity = null;
    }
    _save();
  }

  void setHome(SavedPlace? h) =>
      h == null ? removePlace(homeName) : putPlace(h.named(homeName));

  /// Where «Σπίτι» is: the place, or else the saved stop marked «Σπίτι» (before places existed).
  Pt? get homePt => _placePt(home, Place.home);

  /// Where «Δουλειά» is: the place, or else the saved stop marked «Δουλειά».
  Pt? get workPt => _placePt(work, Place.work);

  Pt? _placePt(SavedPlace? p, Place mark) {
    if (p != null) return (p.lat, p.lon);
    final f = favs.where((f) => f.place == mark).firstOrNull;
    return f == null ? null : (f.lat, f.lon);
  }

  void addFav(FavStop f) {
    favs = [...favs.where((x) => x.key != f.key), f];
    for (final l in f.lines) {
      _addLine(l);
    }
    _widgetStops.putIfAbsent(city.id, () => favs.first.key);
    _save();
  }

  void removeFav(FavStop f) {
    favs = favs.where((x) => x.key != f.key).toList();
    if (_widgetStops[city.id] == f.key) {
      _widgetStops.remove(city.id);
      if (favs.isNotEmpty) _widgetStops[city.id] = favs.first.key;
    }
    _save();
  }

  void updateFav(FavStop f) {
    favs = [
      for (final x in favs)
        x.key == f.key
            ? f
            : (f.place != null && x.place == f.place
                  ? x.copyWith(clearPlace: true)
                  : x),
    ];
    for (final l in f.lines) {
      _addLine(l);
    }
    _save();
  }

  void _addLine(String l) {
    if (!myLines.contains(l) && myLines.length < maxLines)
      myLines = sortLines([...myLines, l]);
  }

  // false when the cap is reached
  bool toggleMyLine(String l) {
    if (myLines.contains(l)) {
      myLines = myLines.where((x) => x != l).toList();
      favs = [
        for (final f in favs)
          f.copyWith(lines: f.lines.where((x) => x != l).toList()),
      ];
      if (myLines.isEmpty)
        onlyMine = false; // the map hides its switch without lines
    } else {
      if (myLines.length >= maxLines) return false;
      _addLine(l);
    }
    _save();
    return true;
  }

  void toggleHidden(String l) {
    hiddenLines = hiddenLines.contains(l)
        ? ({...hiddenLines}..remove(l))
        : {...hiddenLines, l};
    _save();
  }

  // "Only my lines" starts with every line of mine shown; the user unticks the ones to hide.
  void setOnlyMine(bool v) {
    onlyMine = v;
    if (v) hiddenLines = {};
    _save();
  }

  void setRail({bool? metro, bool? tram, bool? rail, bool? tracks}) {
    showTracks = tracks ?? showTracks;
    showMetro = metro ?? showMetro;
    showTram = tram ?? showTram;
    showRail = rail ?? showRail;
    _save();
  }

  void setAutoFrame(bool v) {
    autoFrame = v;
    _save();
  }

  void setMapView({Others? others, bool? fresh, bool? onTime, bool? ages}) {
    this.others = others ?? this.others;
    onlyFresh = fresh ?? onlyFresh;
    onlyOnTime = onTime ?? onlyOnTime;
    showAges = ages ?? showAges;
    _save();
  }

  void setOfflineMap(bool v) {
    offlineMap = v;
    _save();
  }

  void setLiveDefault(bool v) {
    liveDefault = v;
    _save();
  }

  void setTheme(ThemeMode t) {
    theme = t;
    _save();
  }

  /// The app's language as the user chose it; null when the app follows the device.
  Locale? get locale => localeCode == null ? null : Locale(localeCode!);

  /// The app's language: 'el', 'en', or null to follow the device. Also the texts outside the widget tree.
  void setLocaleCode(String? code) {
    localeCode = code == 'el' || code == 'en' ? code : null;
    appLocaleOverride = locale;
    _save();
  }

  void setLastBusNudge(bool on) {
    lastBusNudge = on;
    _save();
  }

  void setWalkMin(int m) {
    walkMin = m.clamp(0, 30);
    _save();
  }

  void setPlanTimeline(bool v) {
    planTimeline = v;
    _save();
  }

  void togglePlanMode(PlanMode mode) {
    final selected = {..._planModes};
    if (!selected.add(mode)) selected.remove(mode);
    if (selected.isEmpty) return;
    _planModes = Set.unmodifiable(selected);
    _save();
  }

  void putRule(Rule r) {
    rules = rules.any((x) => x.id == r.id)
        ? [for (final x in rules) x.id == r.id ? r : x]
        : [...rules, r];
    _save();
  }

  void removeRule(String id) {
    rules = rules.where((r) => r.id != id).toList();
    _save();
  }

  // Morning (before 15:00, Athens) the home stop comes first, afternoon the work stop.
  List<FavStop> favsByTime(DateTime utc) {
    final first = athensWall(utc).hour < 15 ? Place.home : Place.work;
    int rank(FavStop f) => f.place == first
        ? 0
        : f.place == null
        ? 1
        : 2;
    return [...favs]..sort((a, b) => rank(a).compareTo(rank(b)));
  }
}

double distTo(FavStop f, double lat, double lon) =>
    distM((f.lat, f.lon), (lat, lon));
