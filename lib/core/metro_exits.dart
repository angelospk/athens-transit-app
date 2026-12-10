// The exits of the Athens metro stations, offline (assets/metro_exits.json, © OpenStreetMap contributors, ODbL):
// each exit's place, its name («Πλατεία Συντάγματος») and whether it has a lift. The station panel lists them;
// the route screen and trip focus name the exit nearest to where the trip goes on («Έξοδος: …»).
//
// The file's station names are as OSM has them («ΣΥΝΤΑΓΜΑ», «Σύνταγμα (Κέντρο)», «Ν.ΚΟΣΜΟΣ»), so a name is looked
// up in a normal form (capitals, no accents, no «ΣΤ.» before it, no «(…)» after it); a short word matches the long
// one it starts («Ν. ΚΟΣΜΟΣ» is «ΝΕΟΣ ΚΟΣΜΟΣ»). A name that still misses, given the station's place, takes the
// station whose exits are within [_nearM] of it.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'geo.dart';

class MetroExit {
  const MetroExit({required this.lat, required this.lon, this.name, this.wheelchair = false});
  final double lat, lon;
  final String? name;
  final bool wheelchair; // a lift (OSM wheelchair=yes)
  Pt get at => (lat, lon);
}

const _nearM = 300.0; // a station's place this close to an exit: that station's exits

const _accents = {
  'Ά': 'Α', 'Έ': 'Ε', 'Ή': 'Η', 'Ί': 'Ι', 'Ϊ': 'Ι', 'Ό': 'Ο', 'Ύ': 'Υ', 'Ϋ': 'Υ', 'Ώ': 'Ω', //
  'ΐ': 'Ι', 'ΰ': 'Υ', 'ς': 'Σ',
};
final _paren = RegExp(r'\([^)]*\)');
final _punct = RegExp(r'[.\-/,]');
final _space = RegExp(r'\s+');
final _prefix = RegExp(r'^(ΣΤΑΘΜΟΣ|ΜΕΤΡΟ|ΣΤ)\s+');

/// A station name in the form the lookup compares: «Στ. Σύνταγμα (Κέντρο)» → «ΣΥΝΤΑΓΜΑ».
String normStation(String name) {
  final up = name.toUpperCase();
  final b = StringBuffer();
  for (final r in up.runes) {
    if (r >= 0x300 && r <= 0x36F) continue; // a combining accent (ΐ upper-cased is Ι + ̈ + ́)
    final c = String.fromCharCode(r);
    b.write(_accents[c] ?? c);
  }
  var s = b.toString().replaceAll(_paren, ' ').replaceAll(_punct, ' ').replaceAll(_space, ' ').trim();
  final cut = s.replaceFirst(_prefix, '');
  if (cut.isNotEmpty) s = cut;
  return s;
}

// Two normal names are the same station when they have as many words and each word of one starts the other's
// («Ν ΚΟΣΜΟΣ» and «ΝΕΟΣ ΚΟΣΜΟΣ», «ΑΓ ΔΗΜΗΤΡΙΟΣ» and «ΑΓΙΟΣ ΔΗΜΗΤΡΙΟΣ»).
bool _sameWords(String a, String b) {
  final x = a.split(' '), y = b.split(' ');
  if (x.length != y.length) return false;
  for (var i = 0; i < x.length; i++) {
    if (!x[i].startsWith(y[i]) && !y[i].startsWith(x[i])) return false;
  }
  return true;
}

class MetroExits {
  MetroExits._(this._byStation);

  static final empty = MetroExits._(const {});

  /// The asset's JSON: {"stations": {"ΣΥΝΤΑΓΜΑ": [{"lat", "lon", "name"?, "wheelchair"?}, …]}}. Two names of one
  /// station («ΣΥΝΤΑΓΜΑ» and «Σύνταγμα (Κέντρο)», «Ν.ΚΟΣΜΟΣ» and «Νέος Κόσμος») join; the same exit twice stays once.
  factory MetroExits.parse(String raw) {
    final j = jsonDecode(raw) as Map<String, dynamic>;
    final by = <String, List<MetroExit>>{};
    for (final e in ((j['stations'] as Map<String, dynamic>?) ?? const {}).entries) {
      final key = normStation(e.key);
      final list = by.putIfAbsent(by.keys.where((k) => _sameWords(k, key)).firstOrNull ?? key, () => []);
      for (final x in (e.value as List? ?? const []).cast<Map<String, dynamic>>()) {
        final lat = (x['lat'] as num?)?.toDouble(), lon = (x['lon'] as num?)?.toDouble();
        if (lat == null || lon == null) continue;
        final name = (x['name'] as String?)?.trim();
        if (list.any((o) => o.lat == lat && o.lon == lon)) continue;
        list.add(MetroExit(lat: lat, lon: lon, name: name == null || name.isEmpty ? null : name, wheelchair: x['wheelchair'] == true));
      }
    }
    return MetroExits._(by);
  }

  final Map<String, List<MetroExit>> _byStation;

  bool get isEmpty => _byStation.isEmpty;

  /// Every exit of [station]; [at], the station's place, finds it when the name does not.
  List<MetroExit> exitsOf(String station, {Pt? at}) {
    final key = normStation(station);
    if (key.isEmpty) return const [];
    final exact = _byStation[key];
    if (exact != null) return exact;
    for (final e in _byStation.entries) {
      if (_sameWords(key, e.key)) return e.value;
    }
    if (at == null) return const [];
    List<MetroExit>? best;
    var bestM = _nearM;
    for (final list in _byStation.values) {
      for (final x in list) {
        final d = distM(at, x.at);
        if (d <= bestM) {
          bestM = d;
          best = list;
        }
      }
    }
    return best ?? const [];
  }

  /// The exits of [station] with a name, each name once (an exit with a lift first, so its place is the one kept).
  List<MetroExit> namedExitsOf(String station, {Pt? at}) {
    final out = <String, MetroExit>{};
    for (final x in exitsOf(station, at: at)) {
      final n = x.name;
      if (n == null) continue;
      final had = out[n];
      if (had == null || (!had.wheelchair && x.wheelchair)) out[n] = x;
    }
    return out.values.toList();
  }

  /// The named exit of [station] nearest to [target]; null when the station has none.
  MetroExit? bestExit(String station, Pt target, {Pt? at}) {
    MetroExit? best;
    var bestM = double.infinity;
    for (final x in exitsOf(station, at: at)) {
      if (x.name == null) continue;
      final d = distM(target, x.at);
      if (d < bestM) {
        bestM = d;
        best = x;
      }
    }
    return best;
  }
}

MetroExits? _cache;
Future<MetroExits>? _loading;

/// The exits once loaded; null before.
MetroExits? get cachedMetroExits => _cache;

@visibleForTesting
void setMetroExitsForTest(MetroExits? value) {
  _cache = value;
  _loading = null;
}

/// The asset, read once. Without it (a widget test without the bundle, a broken file): none, never an error.
Future<MetroExits> loadMetroExits() {
  if (_cache case final c?) return Future.value(c);
  return _loading ??= () async {
    MetroExits got;
    try {
      got = MetroExits.parse(await rootBundle.loadString('assets/metro_exits.json'));
    } catch (_) {
      got = MetroExits.empty;
    }
    _cache = got;
    _loading = null;
    return got;
  }();
}
