// A small gazetteer of Greek places shipped with the app (assets/places_el.json, built from OpenStreetMap by
// tool/build_places.py): areas, squares, hospitals, universities, museums, parks, stadiums, malls, ports,
// airports and landmarks per city, with the short names people type (ΚΠΙΣΝ, ΟΑΚΑ, ΑΠΘ). The search finds them
// in 0 ms, before Tachyon answers and without a network: accents and case ignored, Greeklish too.

import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/services.dart';

import 'address_rules.dart' show AddressCheck;
import 'geo.dart' show Pt;
import 'nearby.dart'
    show fold, greeklishFromFolded, greeklishKeys, keepsDoubles, splitWords;

/// A place of the gazetteer, as the search shows it (the same record as the API's Place).
typedef LocalPlace = ({
  String name,
  String detail,
  double lat,
  double lon,
  AddressCheck? address,
  String? number,
  String? requested,
  List<Pt>? candidates,
});

class _Entry {
  factory _Entry(
    String name,
    String detail,
    double lat,
    double lon,
    List<String> aliases,
  ) {
    final terms = [name, ...aliases];
    final folded = [for (final t in terms) fold(t)];
    final words = [for (final f in folded) splitWords(f)];
    final keys = [for (final f in folded) greeklishFromFolded(f)];
    final doubledKeys = [
      for (final f in folded) greeklishFromFolded(f, doubles: true),
    ];
    return _Entry._(
      name,
      detail,
      lat,
      lon,
      aliases,
      terms,
      folded,
      words,
      keys,
      doubledKeys,
    );
  }

  const _Entry._(
    this.name,
    this.detail,
    this.lat,
    this.lon,
    this.aliases,
    this.terms,
    this.folded,
    this.words,
    this.keys,
    this.doubledKeys,
  );

  final String name, detail;
  final double lat, lon;
  final List<String> aliases;
  final List<String> terms;
  final List<String> folded;
  final List<List<String>> words;
  final List<String> keys;
  final List<String> doubledKeys;

  LocalPlace get place => (
    name: name,
    detail: detail,
    lat: lat,
    lon: lon,
    address: null,
    number: null,
    requested: null,
    candidates: null,
  );
}

final _latin = RegExp('[a-z]');

class PlacesIndex {
  PlacesIndex(this._byCity);

  /// The gazetteer from the asset's JSON: `{"<city id>": [[name, detail, lat, lon, [aliases]?], ...]}`, most
  /// important first. A broken row is left out.
  factory PlacesIndex.parse(String raw) {
    final j = jsonDecode(raw) as Map<String, dynamic>;
    final byCity = <String, List<_Entry>>{};
    for (final MapEntry(:key, :value) in j.entries) {
      byCity[key] = [
        for (final r in value as List)
          if (r is List &&
              r.length >= 4 &&
              r[0] is String &&
              r[2] is num &&
              r[3] is num)
            _Entry(
              r[0] as String,
              r[1] as String? ?? '',
              (r[2] as num).toDouble(),
              (r[3] as num).toDouble(),
              [
                if (r.length > 4 && r[4] is List)
                  for (final a in r[4] as List)
                    if (a is String) a,
              ],
            ),
      ];
    }
    return PlacesIndex(byCity);
  }

  static final empty = PlacesIndex(const {});

  final Map<String, List<_Entry>> _byCity;

  Iterable<String> get cities => _byCity.keys;

  /// Every place of [cityId], most important first.
  List<LocalPlace> all(String cityId) => [
    for (final e in _byCity[cityId] ?? const <_Entry>[]) e.place,
  ];

  /// The aliases of a place of [cityId] by its name (empty when none).
  List<String> aliasesOf(String cityId, String name) =>
      (_byCity[cityId] ?? const <_Entry>[])
          .where((e) => e.name == name)
          .firstOrNull
          ?.aliases ??
      const [];

  /// The places of [cityId] that match [query], best first: the whole name, then the start of the name, the
  /// start of a word, inside the name; a short name (alias) ranks one step below the name. A query in Latin
  /// letters matches by Greeklish. Under 2 letters: none (one letter matches half the city).
  List<LocalPlace> search(String cityId, String query, {int max = 6}) {
    final list = _byCity[cityId];
    final f = fold(query.trim());
    if (list == null || f.length < 2 || max <= 0) return const [];
    final latin = _latin.hasMatch(f) ? greeklishKeys(query) : null;
    final doubles = latin != null && keepsDoubles(query);
    final ranked = <(int, int)>[];
    for (var i = 0; i < list.length; i++) {
      final s = _score(list[i], f, latin, doubles);
      if (s != null) ranked.add((s, i));
    }
    ranked.sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
    return [for (final r in ranked.take(max)) list[r.$2].place];
  }

  static int? _score(_Entry e, String f, List<String>? latin, bool doubles) {
    int? best;
    for (var t = 0; t < e.terms.length; t++) {
      var s = _termScore(e.folded[t], e.words[t], f);
      if (s == null && latin != null) {
        s = _latinScore(doubles ? e.doubledKeys[t] : e.keys[t], latin);
      }
      if (s == null) continue;
      if (t > 0 && s > 0) s += 1; // an alias: just below the name, unless typed whole (ΚΠΙΣΝ, ΟΑΚΑ)
      if (best == null || s < best) best = s;
      if (best == 0) break;
    }
    return best;
  }

  static int? _termScore(String term, List<String> words, String f) {
    if (term == f) return 0;
    if (term.startsWith(f)) return 1;
    if (words.any((w) => w.startsWith(f))) return 2;
    if (f.length >= 3 && term.contains(f)) return 4;
    return null;
  }

  static int? _latinScore(String key, List<String> qs) {
    int? best;
    for (final q in qs) {
      if (q.isEmpty) continue;
      final s = key == q
          ? 0
          : key.startsWith(q)
          ? 2
          : key.split(' ').any((w) => w.startsWith(q))
          ? 3
          : q.length >= 4 && key.contains(q)
          ? 5
          : null;
      if (s != null && (best == null || s < best)) best = s;
    }
    return best;
  }
}

PlacesIndex? _index;
Future<PlacesIndex>? _loading;

/// The gazetteer once loaded (null before [loadPlacesIndex] has finished).
PlacesIndex? get placesIndex => _index;

const _bigPlacesBytes = 64 * 1024;

Future<PlacesIndex> _parsePlacesOff(String raw) => raw.length > _bigPlacesBytes
    ? Isolate.run(() => PlacesIndex.parse(raw))
    : Future.value(PlacesIndex.parse(raw));

/// Loads the gazetteer once, off the first keystroke (the search asks for it when it opens). A missing or
/// broken asset gives an empty index: the search then waits for Tachyon as before.
Future<PlacesIndex> loadPlacesIndex({AssetBundle? bundle}) =>
    _loading ??= () async {
      try {
        final raw = await (bundle ?? rootBundle).loadString(
          'assets/places_el.json',
        );
        return _index = await _parsePlacesOff(raw);
      } catch (_) {
        return _index = PlacesIndex.empty;
      }
    }();

/// The places of the gazetteer in [cityId] that match [query], in 0 ms; none while it is still loading.
List<LocalPlace> searchLocalPlaces(
  String cityId,
  String query, {
  int max = 6,
}) => _index?.search(cityId, query, max: max) ?? const [];

/// What completes [query] to the first of [candidates] that starts with it (accents and case ignored):
/// «Κολω» and «Κολωνάκι» give «νάκι». Null when none does, or the query is already the whole name.
String? autocompleteSuggestion(String query, Iterable<String> candidates) {
  final q = query.trimLeft();
  if (q.trim().isEmpty) return null;
  // The cut falls after the folded query: a decomposed accent in the query (α + U+0301) is one letter less.
  final f = fold(q);
  for (final c in candidates) {
    if (c.length <= f.length) continue;
    final fc = fold(c);
    if (fc.length != c.length) continue; // a letter that folds to two (or a decomposed accent): the cut would fall in the wrong place
    if (fc.startsWith(f)) return c.substring(f.length);
  }
  return null;
}
