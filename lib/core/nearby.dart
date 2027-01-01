import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../l10n/l10n.dart';
import 'geo.dart';
import 'models.dart';

class NearbyStop {
  final String name;
  final double lat, lon, distM;
  final List<int> stopIndexes;
  final List<String> lines;

  /// Where the stop is from the searched point, degrees clockwise from north; null when the point is at the stop.
  final double? bearingDeg;

  /// Where the buses from this stop go: up to two terminus names (as OASA writes them), most lines first.
  final List<String> towards;

  /// The stop's GTFS id when the group is one platform; null for a merged group.
  final String? stopId;
  const NearbyStop({
    required this.name,
    required this.lat,
    required this.lon,
    required this.distM,
    required this.stopIndexes,
    required this.lines,
    this.bearingDeg,
    this.towards = const [],
    this.stopId,
  });
}

/// Closer than this, an arrow from the point to the stop says nothing: the user is at the stop.
const atStopM = 10.0;

/// The bearing from [from] to [to], or null when they are less than [atStopM] apart.
double? bearingOrNull(Pt from, Pt to, double m) =>
    m < atStopM ? null : bearingDeg(from, to);

/// The 8-point compass name of a bearing: Β, ΒΑ, Α … in Greek, N, NE, E … in English.
String compassLabel(double deg, AppLocalizations l) =>
    switch (((deg % 360 + 360) % 360 + 22.5) ~/ 45 % 8) {
      0 => l.compassN,
      1 => l.compassNE,
      2 => l.compassE,
      3 => l.compassSE,
      4 => l.compassS,
      5 => l.compassSW,
      6 => l.compassW,
      _ => l.compassNW,
    };

const _mergeM = 150.0;

/// Natural sort: numeric-leading ids by number then suffix, before letter-leading ids
/// (compared by code unit, digit runs by value).
List<String> sortLines(Iterable<String> lines) =>
    lines.toList()..sort(_cmpLine);

int _cmpLine(String a, String b) {
  final na = _lead(a), nb = _lead(b);
  if (na != null && nb != null) {
    if (na.$1 != nb.$1) return na.$1.compareTo(nb.$1);
    return _natural(na.$2, nb.$2);
  }
  if (na != null) return -1;
  if (nb != null) return 1;
  return _natural(a, b);
}

final _leadRe = RegExp(r'^(\d+)(.*)$', dotAll: true);
final _naturalRe = RegExp(r'\d+|\D+');
final _noZerosRe = RegExp(r'^0+(?=.)');

(int, String)? _lead(String s) {
  final m = _leadRe.firstMatch(s);
  return m == null ? null : (int.parse(m.group(1)!), m.group(2)!);
}

int _natural(String a, String b) {
  final pa = [for (final m in _naturalRe.allMatches(a)) m.group(0)!];
  final pb = [for (final m in _naturalRe.allMatches(b)) m.group(0)!];
  for (var i = 0; i < pa.length && i < pb.length; i++) {
    final x = pa[i], y = pb[i];
    final dx = int.tryParse(x), dy = int.tryParse(y);
    final c = dx != null && dy != null ? dx.compareTo(dy) : x.compareTo(y);
    if (c != 0) return c;
  }
  return pa.length.compareTo(pb.length);
}

final _linesOf = Expando<List<Set<String>>>();

List<Set<String>> _linesPerStop(TripIndex ix) {
  var m = _linesOf[ix];
  if (m == null) {
    m = [for (var _ in ix.s) <String>{}];
    for (final e in ix.l.entries) {
      for (final seq in e.value.values) {
        for (final k in seq) {
          if (k >= 0 && k < m.length) m[k].add(e.key);
        }
      }
    }
    _linesOf[ix] = m;
  }
  return m;
}

/// Stops within [radiusM] of [p], nearest first. Same-name stops within 150 m merge when on the same side
/// (within 25 m, or sharing a direction); opposite platforms with disjoint directions stay separate so each
/// keeps its own compass arrow, distance and boarding side.
List<NearbyStop> nearbyStops(
  TripIndex ix,
  Pt p, {
  double radiusM = 600,
  int max = 8,
}) {
  final dLat = radiusM / 110574.0 + 1e-5;
  final dLon =
      radiusM / (111320.0 * cos(p.$1 * pi / 180).abs().clamp(0.1, 1.0)) + 1e-5;
  final found = <(int, double)>[];
  for (var k = 0; k < ix.s.length; k++) {
    final s = ix.s[k];
    if ((s.$2 - p.$1).abs() > dLat || (s.$3 - p.$2).abs() > dLon) continue;
    final d = distM(p, (s.$2, s.$3));
    if (d <= radiusM) found.add((k, d));
  }
  found.sort((a, b) => a.$2.compareTo(b.$2));

  final dirsCache = <int, Set<String>>{};
  Set<String> dirsOf(int k) => dirsCache.putIfAbsent(
    k,
    () => {
      for (final n in _towardsOf(ix, [k], max: 4)) fold(n),
    },
  );

  final groups =
      <
        ({
          String name,
          int seed,
          double dist,
          List<int> members,
          Set<String> dirs,
        })
      >[];
  final byName =
      <
        String,
        List<
          ({
            String name,
            int seed,
            double dist,
            List<int> members,
            Set<String> dirs,
          })
        >
      >{};
  for (final (k, d) in found) {
    final s = ix.s[k];
    final name = s.$1;
    final here = (s.$2, s.$3);
    final kd = dirsOf(k);
    final list = byName[name];
    ({String name, int seed, double dist, List<int> members, Set<String> dirs})?
    hit;
    if (list != null) {
      for (final g in list) {
        final sep = distM((ix.s[g.seed].$2, ix.s[g.seed].$3), here);
        if (sep > _mergeM) continue;
        // Opposite sides of a road (> 25 m apart) serving disjoint destinations stay separate.
        if (sep > 25 &&
            g.dirs.isNotEmpty &&
            kd.isNotEmpty &&
            g.dirs.intersection(kd).isEmpty)
          continue;
        hit = g;
        break;
      }
    }
    if (hit == null) {
      final g = (
        name: name,
        seed: k,
        dist: d,
        members: [k],
        dirs: Set<String>.of(kd),
      );
      groups.add(g);
      (byName[name] ??= []).add(g);
    } else {
      hit.members.add(k);
      hit.dirs.addAll(kd);
    }
  }

  final perStop = _linesPerStop(ix);
  return [
    for (final g in groups.take(max))
      NearbyStop(
        name: g.name,
        lat: ix.s[g.seed].$2,
        lon: ix.s[g.seed].$3,
        distM: g.dist,
        stopIndexes: g.members,
        lines: sortLines({for (final k in g.members) ...perStop[k]}),
        bearingDeg: bearingOrNull(p, (
          ix.s[g.seed].$2,
          ix.s[g.seed].$3,
        ), g.dist),
        towards: _towardsOf(ix, g.members),
        stopId:
            g.members.length == 1 &&
                g.seed < ix.ids.length &&
                ix.ids[g.seed].isNotEmpty
            ? ix.ids[g.seed]
            : null,
      ),
  ];
}

/// The nearby [nearbyStops] groups expanded into one row per GTFS platform: each stop gets its own id,
/// distance, lines and direction, nearest first. A stop without a GTFS id (an old index) keeps its row
/// with a null id. [max] limits the platform rows, not the merged groups before the split.
List<NearbyStop> nearbyPlatforms(
  TripIndex ix,
  Pt p, {
  double radiusM = 600,
  int max = 8,
}) {
  final perStop = _linesPerStop(ix);
  final seenIds = <String>{};
  final rows = <(int, NearbyStop)>[];
  for (final g in nearbyStops(ix, p, radiusM: radiusM, max: ix.s.length)) {
    for (final k in g.stopIndexes) {
      final s = ix.s[k];
      final id = k < ix.ids.length && ix.ids[k].isNotEmpty ? ix.ids[k] : null;
      if (id != null && !seenIds.add(id)) continue;
      final at = (s.$2, s.$3);
      final d = distM(p, at);
      rows.add((
        rows.length,
        NearbyStop(
          name: s.$1,
          lat: s.$2,
          lon: s.$3,
          distM: d,
          stopIndexes: [k],
          lines: sortLines(perStop[k]),
          bearingDeg: bearingOrNull(p, at, d),
          towards: _towardsOf(ix, [k]),
          stopId: id,
        ),
      ));
    }
  }
  rows.sort((a, b) {
    final c = a.$2.distM.compareTo(b.$2.distM);
    return c != 0 ? c : a.$1.compareTo(b.$1);
  });
  return [for (final r in rows.take(max)) r.$2];
}

// The names a group of stops heads to: the backend's (trips.json `d`, as the stop card and the web show)
// when it has them, else from the line variants (stopDirections).
List<String> _towardsOf(TripIndex ix, List<int> members, {int max = 2}) {
  final out = <String>[];
  final seen = <String>{};
  for (final k in members) {
    for (final n in towardOf(ix, k)?.names ?? const <String>[]) {
      if (out.length < max && seen.add(fold(n))) out.add(n);
    }
  }
  return out.isNotEmpty ? out : stopDirections(ix, members, max: max);
}

// Per stop, the termini of the variants that leave it: folded name -> (name, lines, variants).
typedef _End = ({String name, Set<String> lines, int runs});

List<Map<String, _End>> _endsOf(TripIndex ix) {
  final meta = _metaOf(ix);
  final cached = meta.ends;
  if (cached != null) return cached;
  final n = ix.s.length;
  final ends = [for (var i = 0; i < n; i++) <String, _End>{}];
  for (final e in ix.l.entries) {
    for (final seq in e.value.values) {
      if (seq.length < 2) continue;
      final last = seq.last;
      if (last < 0 || last >= n) continue;
      final name = ix.s[last].$1;
      final key = meta.folded[last];
      final done = <int>{};
      for (var p = 0; p < seq.length - 1; p++) {
        final k = seq[p];
        if (k < 0 || k >= n || !done.add(k) || meta.folded[k] == key)
          continue; // a stop of the terminus's name: no direction
        final m = ends[k];
        final o = m[key];
        if (o == null) {
          m[key] = (name: name, lines: {e.key}, runs: 1);
        } else {
          o.lines.add(e.key);
          m[key] = (name: o.name, lines: o.lines, runs: o.runs + 1);
        }
      }
    }
  }
  return meta.ends = ends;
}

/// Where the buses leaving the stops [stopIndexes] go: the last stop of each variant that passes them (a variant
/// that ends there leaves nobody), one entry per name (accents and case aside), the terminus named as the stop
/// itself left out, ranked by how many lines go there, then by variants. At most [max] names, as in ix.s.
List<String> stopDirections(
  TripIndex ix,
  List<int> stopIndexes, {
  int max = 2,
}) {
  final ends = _endsOf(ix);
  final merged = <String, _End>{};
  for (final k in stopIndexes) {
    if (k < 0 || k >= ends.length) continue;
    for (final e in ends[k].entries) {
      final o = merged[e.key];
      merged[e.key] = o == null
          ? (name: e.value.name, lines: {...e.value.lines}, runs: e.value.runs)
          : (
              name: o.name,
              lines: o.lines..addAll(e.value.lines),
              runs: o.runs + e.value.runs,
            );
    }
  }
  final ranked = merged.values.toList();
  // List.sort is not stable: the first-met order breaks ties.
  final order = {for (final (i, e) in ranked.indexed) e.name: i};
  ranked.sort(
    (a, b) => a.lines.length != b.lines.length
        ? b.lines.length.compareTo(a.lines.length)
        : a.runs != b.runs
        ? b.runs.compareTo(a.runs)
        : order[a.name]!.compareTo(order[b.name]!),
  );
  return [for (final e in ranked.take(max)) e.name];
}

final _foldCache = <String, String>{};

/// For search: lower case, no Greek accents, final sigma as σ. A decomposed accent (α + U+0301, as some
/// keyboards and pasted text give) is dropped too, so it folds as the precomposed «ά».
String fold(String s) {
  if (s.isEmpty) return '';
  final hit = _foldCache[s];
  if (hit != null) return hit;
  final low = s.toLowerCase();
  final sb = StringBuffer();
  for (var i = 0; i < low.length; i++) {
    final cu = low.codeUnitAt(i);
    if (cu >= 0x0300 && cu <= 0x036F) continue; // a combining mark
    final mapped = switch (cu) {
      0x03AC => 0x03B1, // ά → α
      0x03AD => 0x03B5, // έ → ε
      0x03AE => 0x03B7, // ή → η
      0x03AF || 0x03CA || 0x0390 => 0x03B9, // ί ϊ ΐ → ι
      0x03CC => 0x03BF, // ό → ο
      0x03CD || 0x03CB || 0x03B0 => 0x03C5, // ύ ϋ ΰ → υ
      0x03CE => 0x03C9, // ώ → ω
      0x03C2 => 0x03C3, // ς → σ
      _ => cu,
    };
    sb.writeCharCode(mapped);
  }
  final out = sb.toString();
  if (_foldCache.length > 50000) _foldCache.clear();
  _foldCache[s] = out;
  return out;
}

// Greeklish, as on the web (athens-transit-map src/lib/search.ts): a Greek name and a Latin query fold to
// one rough Latin key, so «syntagma», «sintagma» and «Σύνταγμα» are one. Sounds written in more than one
// way fold to one letter (η ι υ ει οι → i, ω → o, αι → e, θ th → q (not 8: «8η» is a number), χ ch h x ξ ks → x,
// β b μπ mp → v, ντ nt δ → d, γγ γκ ng → g); double letters are one. Rough on purpose: a few more names
// match, never fewer.
final _unicodeLetter = RegExp(r'\p{L}', unicode: true);
final _doubleVowel = RegExp(r'([aeiouy])\1');
final _tripleLetter = RegExp(r'(\p{L})\1\1+', unicode: true);
final _doubleOneLetter = RegExp(r'^(\p{L})\1$', unicode: true);
final _keys = <String, String>{};
final _doubledKeys = <String, String>{};

@visibleForTesting
int debugGreeklishComputeCount = 0;

@visibleForTesting
int debugWordSplitCount = 0;

@visibleForTesting
void debugClearGreeklishCache() {
  _keys.clear();
  _doubledKeys.clear();
}

bool _isLetterCodeUnit(int cu) {
  if (cu < 0x80) {
    return (cu >= 0x61 && cu <= 0x7A) || (cu >= 0x41 && cu <= 0x5A);
  }
  if (cu >= 0x03B1 && cu <= 0x03C9) return true;
  return _unicodeLetter.hasMatch(String.fromCharCode(cu));
}

bool _isVowelOrSpace(int cu) {
  if (cu < 0x80) {
    return cu == 0x20 ||
        cu == 0x61 || // a
        cu == 0x65 || // e
        cu == 0x69 || // i
        cu == 0x6F || // o
        cu == 0x75 || // u
        cu == 0x79 || // y
        (cu >= 0x09 && cu <= 0x0D);
  }
  return cu == 0x00A0 ||
      cu == 0x1680 ||
      (cu >= 0x2000 && cu <= 0x200A) ||
      cu == 0x2028 ||
      cu == 0x2029 ||
      cu == 0x202F ||
      cu == 0x205F ||
      cu == 0x3000 ||
      cu == 0xFEFF;
}

/// Converts an already-folded string [f] into its rough Greeklish search key.
String greeklishFromFolded(String f, {bool doubles = false}) {
  assert(() {
    debugGreeklishComputeCount++;
    return true;
  }());
  final n = f.length;
  if (n == 0) return '';

  // Pass 1: Greek diphthongs ([αεο]υ -> [aeo]u) + Greek letters ([α-ω]) + streaming 'ph' -> 'f'.
  final buf = Uint16List(n * 2);
  var len = 0;

  void push(int cu) {
    if (cu == 0x68 && len > 0 && buf[len - 1] == 0x70) {
      // 'ph' -> 'f'
      buf[len - 1] = 0x66;
    } else {
      buf[len++] = cu;
    }
  }

  for (var i = 0; i < n; i++) {
    final cu = f.codeUnitAt(i);
    if (cu >= 0x03B1 && cu <= 0x03C9) {
      if ((cu == 0x03B1 || cu == 0x03B5 || cu == 0x03BF) &&
          i + 1 < n &&
          f.codeUnitAt(i + 1) == 0x03C5) {
        // αυ -> au, ευ -> eu, ου -> ou (the υ is not an i)
        push(
          cu == 0x03B1
              ? 0x61
              : cu == 0x03B5
              ? 0x65
              : 0x6F,
        );
        push(0x75);
        i++;
        continue;
      }
      switch (cu) {
        case 0x03B1: // α -> a
          push(0x61);
        case 0x03B2: // β -> v
          push(0x76);
        case 0x03B3: // γ -> g
          push(0x67);
        case 0x03B4: // δ -> d
          push(0x64);
        case 0x03B5: // ε -> e
          push(0x65);
        case 0x03B6: // ζ -> z
          push(0x7A);
        case 0x03B7: // η -> i
          push(0x69);
        case 0x03B8: // θ -> th
          push(0x74);
          push(0x68);
        case 0x03B9: // ι -> i
          push(0x69);
        case 0x03BA: // κ -> k
          push(0x6B);
        case 0x03BB: // λ -> l
          push(0x6C);
        case 0x03BC: // μ -> m
          push(0x6D);
        case 0x03BD: // ν -> n
          push(0x6E);
        case 0x03BE: // ξ -> ks
          push(0x6B);
          push(0x73);
        case 0x03BF: // ο -> o
          push(0x6F);
        case 0x03C0: // π -> p
          push(0x70);
        case 0x03C1: // ρ -> r
          push(0x72);
        case 0x03C2: // ς (unchanged if present)
          push(0x03C2);
        case 0x03C3: // σ -> s
          push(0x73);
        case 0x03C4: // τ -> t
          push(0x74);
        case 0x03C5: // υ -> y
          push(0x79);
        case 0x03C6: // φ -> f
          push(0x66);
        case 0x03C7: // χ -> ch
          push(0x63);
          push(0x68);
        case 0x03C8: // ψ -> ps
          push(0x70);
          push(0x73);
        case 0x03C9: // ω -> o
          push(0x6F);
      }
    } else {
      push(cu);
    }
  }

  // Pass 2: ([ae])f(?=[^aeiouy\s]) -> \1v («efkarpia» = «eukarpia», «aphr» = «avr»).
  for (var i = 0; i + 2 < len; i++) {
    final c0 = buf[i];
    if ((c0 == 0x61 || c0 == 0x65) &&
        buf[i + 1] == 0x66 &&
        !_isVowelOrSpace(buf[i + 2])) {
      buf[i + 1] = 0x76;
    }
  }

  // Pass 3: Latin digraphs and single-letter folding + optional duplicate-letter collapsing.
  final out = StringBuffer();
  var prev = -1;
  void emit(int cu) {
    if (!doubles && cu == prev && _isLetterCodeUnit(cu)) return;
    out.writeCharCode(cu);
    prev = cu;
  }

  for (var i = 0; i < len; i++) {
    final c0 = buf[i];
    final c1 = i + 1 < len ? buf[i + 1] : 0;
    switch (c0) {
      case 0x74: // t
        if (c1 == 0x68) {
          emit(0x71); // th -> q
          i++;
        } else {
          emit(c0);
        }
      case 0x63: // c
        if (c1 == 0x68) {
          emit(0x78); // ch -> x
          i++;
        } else {
          emit(0x6B); // c -> k
        }
      case 0x6B: // k
        if (c1 == 0x68 || c1 == 0x73) {
          emit(0x78); // kh, ks -> x
          i++;
        } else {
          emit(c0);
        }
      case 0x67: // g
        if (c1 == 0x68 || c1 == 0x67 || c1 == 0x6B) {
          emit(0x67); // gh, gg, gk -> g
          i++;
        } else {
          emit(c0);
        }
      case 0x64: // d
        if (c1 == 0x68) {
          emit(0x64); // dh -> d
          i++;
        } else {
          emit(c0);
        }
      case 0x6F: // o
        if (c1 == 0x75) {
          emit(0x75); // ou -> u
          i++;
        } else if (c1 == 0x69) {
          emit(0x69); // oi -> i
          i++;
        } else {
          emit(c0);
        }
      case 0x61: // a
        if (c1 == 0x75) {
          emit(0x61); // au -> av
          emit(0x76);
          i++;
        } else if (c1 == 0x69) {
          emit(0x65); // ai -> e
          i++;
        } else {
          emit(c0);
        }
      case 0x65: // e
        if (c1 == 0x75) {
          emit(0x65); // eu -> ev
          emit(0x76);
          i++;
        } else if (c1 == 0x69) {
          emit(0x69); // ei -> i
          i++;
        } else {
          emit(c0);
        }
      case 0x6D: // m
        if (c1 == 0x70 || c1 == 0x62) {
          emit(0x76); // mp, mb -> v
          i++;
        } else {
          emit(c0);
        }
      case 0x6E: // n
        if (c1 == 0x74) {
          emit(0x64); // nt -> d
          i++;
        } else if (c1 == 0x67) {
          emit(0x67); // ng -> g
          i++;
        } else {
          emit(c0);
        }
      case 0x62: // b -> v
        emit(0x76);
      case 0x68: // h -> x
        emit(0x78);
      case 0x77: // w -> o
        emit(0x6F);
      case 0x79: // y -> i
        emit(0x69);
      default:
        emit(c0);
    }
  }
  return out.toString();
}

/// True when a query's doubled letters look intentional: a doubled Latin vowel, any letter three or
/// more times, or one letter typed twice. As on the web (athens-transit-map src/lib/search.ts).
bool keepsDoubles(String query) {
  final q = fold(query.trim());
  return _doubleVowel.hasMatch(q) ||
      _tripleLetter.hasMatch(q) ||
      _doubleOneLetter.hasMatch(q);
}

/// The Greeklish key of [s] (see above); cached, the cache is cleared above 50 000 entries.
String greeklish(String s, {bool doubles = false}) {
  final cache = doubles ? _doubledKeys : _keys;
  final cached = cache[s];
  if (cached != null) return cached;
  final k = greeklishFromFolded(fold(s), doubles: doubles);
  if (cache.length > 50000) cache.clear();
  cache[s] = k;
  return k;
}

/// A query with a Latin letter is matched by its Greeklish key.
bool _hasLatin(String q) => _latinLetter.hasMatch(q);

final _latinLetter = RegExp('[a-z]', caseSensitive: false);

// What a last typed letter may still become with the next one («syn» may be «synt», ΣΥΝΤ = sid).
const _pairStart = {
  'n': ['d', 'g'],
  'm': ['v'],
  'o': ['u', 'i'],
  'a': ['e'],
  'e': ['i'],
  't': ['q'],
  'c': ['x'],
  'k': ['x'],
  'p': ['f', 'v'],
  'f': ['v'],
};
final _aeF = RegExp(r'[ae]f$');

/// The keys of a query being typed: its own, and those its last letter may still turn into.
List<String> greeklishKeys(String query) {
  final q = fold(query.trim());
  final doubles = keepsDoubles(query);
  final full = greeklish(q, doubles: doubles);
  final next = q.isEmpty ? null : _pairStart[q.substring(q.length - 1)];
  // «aph» may go on as «aphr» (ΑΦΡ = avr) or «aphi» (ΑΦΙ = afi).
  final out = _aeF.hasMatch(full)
      ? [full, '${full.substring(0, full.length - 1)}v']
      : [full];
  if (next == null) return _midWord(out);
  final head = greeklish(q.substring(0, q.length - 1), doubles: doubles);
  return _midWord([
    ...out,
    head + greeklish(q.substring(q.length - 1), doubles: doubles),
    for (final c in next) head + c,
  ]);
}

// A query typed from the middle of a word may start with the second half of ντ μπ γκ: «tagma» is in
// ΣΥΝΤΑΓΜΑ (sidagma) as «dagma».
const _secondHalf = {'t': 'd', 'p': 'v', 'k': 'g'};
List<String> _midWord(List<String> keys) => {
  ...keys,
  for (final k in keys)
    if (k.isNotEmpty && _secondHalf[k[0]] != null)
      '${_secondHalf[k[0]]}${k.substring(1)}',
}.toList();

/// For search: [query] is in [name] without accents and case; a query in Latin letters («syntagma»)
/// also matches the Greek name.
bool nameMatches(String name, String query) =>
    fold(name).contains(fold(query.trim())) || latinMatches(name, query);

/// A query in Latin letters («syntagma», also half typed) in a Greek name; false for a Greek query.
bool latinMatches(String name, String query) {
  final q = fold(query.trim());
  if (!_hasLatin(q)) return false;
  final doubles = keepsDoubles(query);
  final g = greeklish(name, doubles: doubles);
  if (greeklishKeys(query).any(g.contains)) return true;
  // A drawn-out Latin query («syntagmaaa») falls back to 1-edit word matching with doubles collapsed,
  // as stopHits does. Ordinary queries stay exact/prefix/substring so cached places drop cleanly.
  if (!doubles || q.length < 4) return false;
  final gq = greeklish(query);
  if (gq.length < 4) return false;
  return _words(greeklish(name)).any((w) => withinOneEdit(w, gq));
}

// A line id as typed: capitals, Latin look-alike letters as Greek.
String _normalizeLineId(String id) {
  final up = id.trim().toUpperCase();
  final sb = StringBuffer();
  for (var i = 0; i < up.length; i++) {
    final cu = up.codeUnitAt(i);
    final mapped = switch (cu) {
      0x41 => 0x0391, // A → Α
      0x42 => 0x0392, // B → Β
      0x45 => 0x0395, // E → Ε
      0x5A => 0x0396, // Z → Ζ
      0x48 => 0x0397, // H → Η
      0x49 => 0x0399, // I → Ι
      0x4B => 0x039A, // K → Κ
      0x4D => 0x039C, // M → Μ
      0x4E => 0x039D, // N → Ν
      0x4F => 0x039F, // O → Ο
      0x50 => 0x03A1, // P → Ρ
      0x54 => 0x03A4, // T → Τ
      0x59 => 0x03A5, // Y → Υ
      0x58 => 0x03A7, // X → Χ
      _ => cu,
    };
    sb.writeCharCode(mapped);
  }
  return sb.toString();
}

String _noZeros(String s) => s.replaceFirst(_noZerosRe, '');

// Cached per-TripIndex reverse structures: exact-name lookup, stop-id lookup, folded stop names, adjacency and directional passes.
class _StopMeta {
  final Map<String, List<int>> byName;
  final Map<String, int> byId;
  final List<String> folded;
  final Map<int, Set<int>> adj;
  final Map<int, List<(String, int, int)>> passes;
  List<Map<String, _End>>? ends; // built on first use (stopDirections)
  late final List<List<String>> words = _buildWords(
    folded,
  ); // built on first use (stopHits)
  late final List<String> greeklishNames = _buildGreeklishNames();
  late final List<String> doubledGreeklishNames = _buildGreeklishNames(
    doubles: true,
  );
  late final List<List<String>> greeklishWords = _buildWords(greeklishNames);

  static List<List<String>> _buildWords(List<String> names) {
    final seen = <String, List<String>>{};
    return [
      for (final name in names) seen.putIfAbsent(name, () => _words(name)),
    ];
  }

  List<String> _buildGreeklishNames({bool doubles = false}) {
    final seen = <String, String>{};
    return [
      for (final f in folded)
        seen.putIfAbsent(f, () => greeklishFromFolded(f, doubles: doubles)),
    ];
  }

  _StopMeta(this.byName, this.byId, this.folded, this.adj, this.passes);
}

final _stopMetaCache = Expando<_StopMeta>();
_StopMeta _metaOf(TripIndex ix) {
  var meta = _stopMetaCache[ix];
  if (meta != null) return meta;
  final byName = <String, List<int>>{};
  final byId = <String, int>{};
  final folded = List<String>.filled(ix.s.length, '');
  for (var i = 0; i < ix.s.length; i++) {
    final name = ix.s[i].$1;
    (byName[name] ??= []).add(i);
    folded[i] = fold(name);
    if (i < ix.ids.length) {
      final id = ix.ids[i];
      if (id.isNotEmpty) byId.putIfAbsent(id, () => i);
    }
  }
  final adj = <int, Set<int>>{};
  final passes = <int, List<(String, int, int)>>{};
  final n = ix.s.length;
  for (final e in ix.l.entries) {
    final line = e.key;
    for (final seq in e.value.values) {
      if (seq.length < 2) continue;
      for (var p = 0; p < seq.length; p++) {
        final k = seq[p];
        if (p > 0) {
          final prev = seq[p - 1];
          (adj[k] ??= <int>{}).add(prev);
          (adj[prev] ??= <int>{}).add(k);
        }
        final a = seq[max(0, p - 1)], b = seq[min(seq.length - 1, p + 1)];
        if (a != b && a >= 0 && a < n && b >= 0 && b < n) {
          (passes[k] ??= []).add((line, a, b));
        }
      }
    }
  }
  return _stopMetaCache[ix] = _StopMeta(byName, byId, folded, adj, passes);
}

/// The lines of the nearest physical stop, as on its search-result row.
List<String> linesAt(
  TripIndex ix,
  String name,
  double lat,
  double lon, {
  String? stopId,
}) {
  final k = stopIndexAt(ix, name, lat, lon, stopId: stopId);
  return k == null ? const [] : linesOfStop(ix, k);
}

Pt _at(TripIndex ix, int k) => (ix.s[k].$2, ix.s[k].$3);

double _angleDiff(double a, double b) => ((a - b + 540) % 360 - 180).abs();

// Which way each line runs at stop [k]: per line, the bearing from the stop before to the stop after, per pass.
Map<String, List<double>> _headingsAt(TripIndex ix, int k) {
  final out = <String, List<double>>{};
  for (final (line, a, b)
      in _metaOf(ix).passes[k] ?? const <(String, int, int)>[]) {
    (out[line] ??= <double>[]).add(bearingDeg(_at(ix, a), _at(ix, b)));
  }
  return out;
}

/// The stop across the road from the card of [name] at (lat, lon), when OASA gives it another name (a loop
/// line's «1η/2η ΚΟΜΒΟΣ»): another name within 100 m, not the next stop on any variant, where a line of both
/// runs the other way. With an explicit [stopId] the card is one platform, so its same-name opposite
/// platform can be across the road too. As on the web (twins, v0.2.6). m is the distance, in metres.
({String name, double lat, double lon, int m, String? stopId})? acrossStop(
  TripIndex ix,
  String name,
  double lat,
  double lon, {
  String? stopId,
}) {
  final meta = _metaOf(ix);
  final key = fold(name);
  final members = <int>[];
  if (stopId != null) {
    final k = stopIndexAt(ix, name, lat, lon, stopId: stopId);
    if (k != null) members.add(k);
  } else {
    for (final k in meta.byName[name] ?? const <int>[]) {
      final s = ix.s[k];
      if (distM((s.$2, s.$3), (lat, lon)) <= 200) members.add(k);
    }
  }
  if (members.isEmpty) return null;

  // Bounding box covering 100 m around every member stop (at most 300 m from (lat, lon)).
  final dLat = 310.0 / 110574.0;
  final dLon = 310.0 / (111320.0 * cos(lat * pi / 180).abs().clamp(0.1, 1.0));
  var bestJ = -1;
  var bestM = double.infinity;
  final memberHeads = <int, Map<String, List<double>>>{};
  for (var j = 0; j < ix.s.length; j++) {
    final sj = ix.s[j];
    if ((sj.$2 - lat).abs() > dLat || (sj.$3 - lon).abs() > dLon) continue;
    if (members.contains(j)) continue; // the same name is this card already
    if (stopId == null && meta.folded[j] == key) continue;
    final pj = (sj.$2, sj.$3);
    var near = double.infinity;
    for (final k in members) {
      final d = distM(_at(ix, k), pj);
      if (d < near) near = d;
    }
    if (near > 100) continue; // the check below is costly: distance first
    if (near >= bestM) continue; // a nearer one is across the road already
    // The card's stops are one place: a next stop of any of them runs the same way, not across.
    var nextSameWay = false;
    for (final k in members) {
      if (meta.adj[k]?.contains(j) ?? false) {
        nextSameWay = true;
        break;
      }
    }
    if (nextSameWay) continue;
    Map<String, List<double>>? theirs;
    var opposite = false;
    for (final k in members) {
      if (distM(_at(ix, k), pj) > 100) continue;
      theirs ??= _headingsAt(ix, j);
      final mine = memberHeads[k] ??= _headingsAt(ix, k);
      for (final e in mine.entries) {
        final other = theirs[e.key];
        if (other == null) continue;
        if (e.value.any((a) => other.any((b) => _angleDiff(a, b) > 120))) {
          opposite = true;
          break;
        }
      }
      if (opposite) break;
    }
    if (!opposite) continue;
    bestJ = j;
    bestM = near;
  }
  if (bestJ < 0) return null;
  final s = ix.s[bestJ];
  final id = bestJ < ix.ids.length && ix.ids[bestJ].isNotEmpty
      ? ix.ids[bestJ]
      : null;
  return (name: s.$1, lat: s.$2, lon: s.$3, m: bestM.round(), stopId: id);
}

/// Which way the buses leave a stop: the bearing to the next stop (null when the lines disagree) and up to
/// two terminus names.
typedef Toward = ({int? bearing, List<String> names});

/// Capitals without accents, as OASA writes names (the web does the same: accentless capitals are correct Greek).
String greekCaps(String s) {
  final up = s.toUpperCase();
  final sb = StringBuffer();
  for (var i = 0; i < up.length; i++) {
    final cu = up.codeUnitAt(i);
    final mapped = switch (cu) {
      0x0386 => 0x0391, // Ά → Α
      0x0388 => 0x0395, // Έ → Ε
      0x0389 => 0x0397, // Ή → Η
      0x038A || 0x03AA => 0x0399, // Ί Ϊ → Ι
      0x038C => 0x039F, // Ό → Ο
      0x038E || 0x03AB => 0x03A5, // Ύ Ϋ → Υ
      0x038F => 0x03A9, // Ώ → Ω
      _ => cu,
    };
    sb.writeCharCode(mapped);
  }
  return sb.toString();
}

/// Stop [k]'s direction from the index (trips.json `d`), or null with no data.
Toward? towardOf(TripIndex ix, int k) {
  if (k < 0 || k >= ix.ds.length || ix.ds[k].isEmpty) return null;
  final e = ix.ds[k];
  final names = [
    for (final x in e.skip(1))
      if (x != null && x >= 0 && x < ix.dn.length) greekCaps(ix.dn[x]),
  ];
  if (e.first == null && names.isEmpty) return null;
  return (bearing: e.first, names: names);
}

/// The stop named [name] nearest to the point, within 40 m (one side of the road): its index, or null.
/// With [stopId], only the platform with that id, or null when the index does not know it.
int? stopIndexAt(
  TripIndex ix,
  String name,
  double lat,
  double lon, {
  String? stopId,
}) {
  if (stopId != null) {
    if (stopId.isEmpty) return null;
    final k = _metaOf(ix).byId[stopId];
    return k != null && k < ix.s.length ? k : null;
  }
  int? best;
  var bestM = 40.0;
  for (final i in _metaOf(ix).byName[name] ?? const <int>[]) {
    final s = ix.s[i];
    final m = distM((s.$2, s.$3), (lat, lon));
    if (m <= bestM) (best, bestM) = (i, m);
  }
  return best;
}

/// The direction of the stop at the point (see [stopIndexAt]).
Toward? towardAt(
  TripIndex ix,
  String name,
  double lat,
  double lon, {
  String? stopId,
}) {
  final k = stopIndexAt(ix, name, lat, lon, stopId: stopId);
  return k == null ? null : towardOf(ix, k);
}

/// The GTFS id of the stop at the point (see [stopIndexAt]), or null.
String? stopIdAt(
  TripIndex ix,
  String name,
  double lat,
  double lon, {
  String? stopId,
}) {
  final k = stopIndexAt(ix, name, lat, lon, stopId: stopId);
  return k == null || k >= ix.ids.length || ix.ids[k].isEmpty
      ? null
      : ix.ids[k];
}

String towardText(Toward t) =>
    t.names.isEmpty ? '' : l10n.coreToward(t.names.join(' · '));

/// The lines of stop [k] alone (not its twin across the road).
List<String> linesOfStop(TripIndex ix, int k) =>
    k < 0 || k >= ix.s.length ? const [] : sortLines(_linesPerStop(ix)[k]);

/// True when [cu] is an ASCII letter/digit, a folded Greek letter, or another Unicode letter/digit.
bool isWordCodeUnit(int cu) {
  if (cu < 0x80) {
    return (cu >= 0x61 && cu <= 0x7A) ||
        (cu >= 0x30 && cu <= 0x39) ||
        (cu >= 0x41 && cu <= 0x5A);
  }
  if (cu >= 0x03B1 && cu <= 0x03C9) return true;
  return _letterOrDigit.hasMatch(String.fromCharCode(cu));
}

// True when a word of [name] starts with [q] (a word begins after any non-letter, non-digit).
bool _wordStarts(String name, String q) {
  for (var i = name.indexOf(q); i >= 0; i = name.indexOf(q, i + 1)) {
    if (i == 0 || !isWordCodeUnit(name.codeUnitAt(i - 1))) return true;
  }
  return false;
}

final _letterOrDigit = RegExp(r'[\p{L}\p{N}]', unicode: true);

/// Items ranked by [rank], best first; equal ranks keep their order; rank -1 is dropped.
List<T> _rankSort<T>(List<T> items, int Function(T) rank) {
  final r = <(int, int, T)>[];
  for (var i = 0; i < items.length; i++) {
    final x = rank(items[i]);
    if (x >= 0) r.add((x, i, items[i]));
  }
  r.sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
  return [for (final e in r) e.$3];
}

/// Parsed query tokens for smarter search: cleaned [text], optional mode boost
/// (`'bus'`, `'metro'`, `'tram'`, `'rail'`), and optional target [direction] (folded).
typedef ParsedSearch = ({String text, String? mode, String? direction});

const _modeTokens = <String, String>{
  'λεωφορειο': 'bus',
  'λεωφορεια': 'bus',
  'bus': 'bus',
  'buses': 'bus',
  'μετρο': 'metro',
  'metro': 'metro',
  'ησαπ': 'metro',
  'isap': 'metro',
  'υπογειο': 'metro',
  'τραμ': 'tram',
  'tram': 'tram',
  'προαστιακοσ': 'rail',
  'προαστιακο': 'rail',
  'suburban': 'rail',
  'train': 'rail',
  'τρενο': 'rail',
};

final _dirTokenRe = RegExp(
  r'(?:^|\s)(?:προς|πρωσ|για|towards?|to)\s+(.+)$',
  caseSensitive: false,
);

/// Parses mode words (e.g. `μετρό`, `τραμ`, `metro`) and direction phrases (e.g. `προς πειραιά`).
ParsedSearch parseSearchQuery(String raw) {
  var rest = raw.trim();
  if (rest.isEmpty) return (text: '', mode: null, direction: null);

  String? direction;
  final foldedRest = fold(rest);
  final dirMatch = _dirTokenRe.firstMatch(foldedRest);
  if (dirMatch != null) {
    final dirRaw = dirMatch.group(1)?.trim() ?? '';
    if (dirRaw.isNotEmpty) {
      direction = dirRaw;
      rest = rest.substring(0, dirMatch.start).trim();
    }
  }

  String? mode;
  final parts = rest.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  final kept = <String>[];
  for (final p in parts) {
    final m = mode == null ? _modeTokens[fold(p)] : null;
    if (m != null) {
      mode = m;
    } else {
      kept.add(p);
    }
  }
  return (text: kept.join(' ').trim(), mode: mode, direction: direction);
}

/// Lightweight Damerau-Levenshtein check: true when [a] and [b] are at most 1 edit apart
/// (insertion, deletion, substitution, or adjacent transposition). Zero allocations.
bool withinOneEdit(String a, String b) {
  final la = a.length, lb = b.length;
  if ((la - lb).abs() > 1) return false;
  if (a == b) return true;
  if (la == lb) {
    var first = -1;
    for (var i = 0; i < la; i++) {
      if (a.codeUnitAt(i) != b.codeUnitAt(i)) {
        if (first < 0) {
          first = i;
        } else if (i == first + 1 &&
            a.codeUnitAt(first) == b.codeUnitAt(i) &&
            a.codeUnitAt(i) == b.codeUnitAt(first)) {
          // Verify remaining suffix matches exactly.
          for (var j = i + 1; j < la; j++) {
            if (a.codeUnitAt(j) != b.codeUnitAt(j)) return false;
          }
          return true;
        } else {
          return false;
        }
      }
    }
    return true;
  }
  final s = la < lb ? a : b;
  final l = la < lb ? b : a;
  var i = 0, j = 0, diff = 0;
  while (i < s.length && j < l.length) {
    if (s.codeUnitAt(i) == l.codeUnitAt(j)) {
      i++;
      j++;
    } else {
      diff++;
      if (diff > 1) return false;
      j++;
    }
  }
  return true;
}

/// True when any word in [foldedName] is within 1 Damerau-Levenshtein edit of [foldedQuery]
/// (query length >= 4 avoids noisy matches on short strings).
bool fuzzyWordMatches(String foldedName, String foldedQuery) {
  if (foldedQuery.length < 4) return false;
  for (final w in _words(foldedName)) {
    if (withinOneEdit(w, foldedQuery)) return true;
  }
  return false;
}

/// Lines for a search query, as on the web (finder.ts findLines): the line number exactly (with or without
/// leading zeros) first, then a number that starts with it, then a name that has it (Greek, English or
/// Greeklish; only from 2 letters). Optional [direction] boosts lines whose name mentions that destination.
/// Falls back to a 1-edit Damerau-Levenshtein check when exact/prefix/substring returns empty.
List<LineInfo> lineHits(List<LineInfo> lines, String q, {String? direction}) {
  final fq = fold(q.trim());
  final fdir = direction == null ? '' : fold(direction.trim());
  if (fq.isEmpty && fdir.isEmpty) return [];
  final effectiveQ = fq.isEmpty ? fdir : fq;
  final qid = fold(_normalizeLineId(effectiveQ));
  final qz = _noZeros(qid);
  final gq = _hasLatin(effectiveQ)
      ? greeklishKeys(effectiveQ)
      : const <String>[];
  final doubles = keepsDoubles(effectiveQ);
  int dirBoost(LineInfo l) {
    if (fdir.isEmpty) return 0;
    return nameMatches(l.name, fdir) ||
            (l.nameEn.isNotEmpty && nameMatches(l.nameEn, fdir))
        ? -1
        : 0;
  }

  int rank(LineInfo l) {
    final id = fold(_normalizeLineId(l.id));
    final iz = _noZeros(id);
    if (id == qid || iz == qz) return 0 + dirBoost(l);
    if (id.startsWith(qid) || iz.startsWith(qz)) return 2 + dirBoost(l);
    if (effectiveQ.length < 2) return -1;
    if (fold(l.name).contains(effectiveQ) ||
        (l.nameEn.isNotEmpty && fold(l.nameEn).contains(effectiveQ))) {
      return 4 + dirBoost(l);
    }
    if (gq.isNotEmpty) {
      final g = greeklish(l.name, doubles: doubles);
      if (gq.any(g.contains)) return 4 + dirBoost(l);
    }
    if (fq.isNotEmpty && fdir.isNotEmpty && dirBoost(l) < 0) return -1;
    return -1;
  }

  final direct = _rankSort(lines, rank);
  if (direct.isNotEmpty || effectiveQ.length < 4) return direct;
  return _rankSort(
    lines,
    (l) =>
        fuzzyWordMatches(fold(l.name), effectiveQ) ||
            (l.nameEn.isNotEmpty &&
                fuzzyWordMatches(fold(l.nameEn), effectiveQ))
        ? 0 + dirBoost(l)
        : -1,
  );
}

// The words OASA and OSETH write short in stop names, folded: each full form and the short one read as one
// word («Πλατεία Κολωνακίου» = «ΠΛ. ΚΟΛΩΝΑΚΙΟΥ», «Σταθμός» = «ΣΤ.», «Άγιος» = «ΑΓ.», «Λεωφόρος» = «Λ.»).
const _abbrevs = {
  'πλ': ['πλατεια', 'πλατειασ', 'πλατ'],
  'στ': ['σταθμοσ', 'σταθμου', 'σταθ'],
  'αγ': ['αγιοσ', 'αγιου', 'αγια', 'αγιασ', 'αγιοι', 'αγιων'],
  'λ': ['λεωφοροσ', 'λεωφορου', 'λεωφ'],
  'οδ': ['οδοσ', 'οδου'],
};
final _abbrevOf = {
  for (final e in _abbrevs.entries) ...{
    e.key: e.key,
    for (final w in e.value) w: e.key,
  },
};
final _endingRe = RegExp('[αεηιουωσ]+\$');

/// Splits [folded] into non-empty runs of letter/digit code units without Unicode regex overhead.
List<String> splitWords(String folded) {
  assert(() {
    debugWordSplitCount++;
    return true;
  }());
  final n = folded.length;
  if (n == 0) return const [];
  final out = <String>[];
  var start = -1;
  for (var i = 0; i < n; i++) {
    if (isWordCodeUnit(folded.codeUnitAt(i))) {
      if (start < 0) start = i;
    } else if (start >= 0) {
      out.add(folded.substring(start, i));
      start = -1;
    }
  }
  if (start >= 0) out.add(folded.substring(start, n));
  return out;
}

List<String> _words(String folded) => splitWords(folded);

// The short form a query word stands for: one of the table, or (from 3 letters) the start of a full form
// still being typed («πλατ», «λεωφ»).
String? _abbrevQuery(String w) {
  final hit = _abbrevOf[w];
  if (hit != null || w.length < 3) return hit;
  for (final e in _abbrevs.entries) {
    if (e.value.any((f) => f.startsWith(w))) return e.key;
  }
  return null;
}

// A query word in a name word: the same short form, or the name word starts with it, or with its stem (the
// word without its ending: «ευαγγελισμοσ» and «ευαγγελισμου» are «ευαγγελισμ»). A lone letter only as a
// short form.
bool _wordMatches(String q, String stem, String? qa, String n) {
  if (qa != null && qa == _abbrevOf[n]) return true;
  if (q.length < 2) return false;
  return n.startsWith(q) || (stem.length >= 4 && n.startsWith(stem));
}

/// Search: the stops whose name matches [q], best first: the name starts with it, a word starts with it, the
/// name has it, then every word of it is in the name in a full or short form or another ending («Πλατεία
/// Κολωνακίου» finds «ΠΛ. ΚΟΛΩΝΑΚΙΟΥ»). A Latin query is matched as Greeklish. Each side of the road its own
/// hit: each hit pulls in the same-name stops within 150 m of it. Optional [near] tie-breaks equal-rank
/// hits by distance. Optional [direction] boosts stops whose buses head toward that place. Falls back to
/// 1-edit Damerau-Levenshtein fuzzy word matching when exact/prefix/substring search returns empty.
/// At most [max], cut after the ranking.
List<int> stopHits(
  TripIndex ix,
  String q, {
  int max = 6,
  Pt? near,
  String? direction,
}) {
  final fdir = direction == null ? '' : fold(direction.trim());
  final raw = fold(q.trim());
  if (raw.length < 2 && fdir.length < 2) return [];
  final query = raw.length >= 2 ? raw : fdir;
  final latin = _hasLatin(query);
  final meta = _metaOf(ix);
  final b0 = <int>[], b2 = <int>[], b4 = <int>[], b6 = <int>[];
  if (!latin) {
    final folded = meta.folded;
    final qw = _words(query);
    final qa = [for (final w in qw) _abbrevQuery(w)];
    final stems = [for (final w in qw) w.replaceFirst(_endingRe, '')];
    for (var i = 0; i < folded.length; i++) {
      final name = folded[i];
      final idx = name.indexOf(query);
      if (idx < 0) {
        if (qw.isEmpty) continue;
        final nw = meta.words[i];
        var all = true;
        for (var k = 0; k < qw.length && all; k++) {
          all = nw.any((n) => _wordMatches(qw[k], stems[k], qa[k], n));
        }
        if (all) b6.add(i);
        continue;
      }
      if (idx == 0) {
        b0.add(i);
      } else if (!isWordCodeUnit(name.codeUnitAt(idx - 1)) ||
          _wordStarts(name, query)) {
        b2.add(i);
      } else {
        b4.add(i);
      }
    }
  } else {
    final qs = greeklishKeys(query);
    final gnames = keepsDoubles(query)
        ? meta.doubledGreeklishNames
        : meta.greeklishNames;
    for (var i = 0; i < gnames.length; i++) {
      final name = gnames[i];
      var best = 99;
      for (final k in qs) {
        final idx = name.indexOf(k);
        if (idx < 0) continue;
        final r = idx == 0
            ? 0
            : (!isWordCodeUnit(name.codeUnitAt(idx - 1)) || _wordStarts(name, k)
                  ? 2
                  : 4);
        if (r < best) {
          best = r;
          if (best == 0) break;
        }
      }
      if (best == 0) {
        b0.add(i);
      } else if (best == 2) {
        b2.add(i);
      } else if (best == 4) {
        b4.add(i);
      }
    }
  }

  final dirCache = <int, bool>{};
  bool matchesDir(int i) {
    if (fdir.isEmpty) return false;
    return dirCache.putIfAbsent(i, () {
      final tw = towardOf(ix, i)?.names;
      if (tw != null && tw.any((n) => nameMatches(n, fdir))) return true;
      return _towardsOf(ix, [i]).any((n) => nameMatches(n, fdir));
    });
  }

  void orderBucket(List<int> bucket) {
    final n = bucket.length;
    if (n < 2 || (near == null && fdir.isEmpty)) return;
    final dir = fdir.isNotEmpty
        ? [for (var i = 0; i < n; i++) matchesDir(bucket[i])]
        : null;
    Float64List? dist;
    if (near != null) {
      dist = Float64List(n);
      for (var i = 0; i < n; i++) {
        final s = ix.s[bucket[i]];
        dist[i] = distM(near, (s.$2, s.$3));
      }
    }
    final order = List<int>.generate(n, (i) => i)
      ..sort((i, j) {
        if (dir != null && dir[i] != dir[j]) return dir[i] ? -1 : 1;
        if (dist != null) {
          final c = dist[i].compareTo(dist[j]);
          if (c != 0) return c;
        }
        return i.compareTo(j);
      });
    final snapshot = List<int>.of(bucket);
    for (var i = 0; i < n; i++) {
      bucket[i] = snapshot[order[i]];
    }
  }

  // If the user typed only a direction (e.g. `προς πειραιά`), also include stops pointing toward it.
  if (raw.isEmpty && fdir.length >= 2) {
    final seen = {...b0, ...b2, ...b4, ...b6};
    for (var i = 0; i < ix.s.length && b6.length < max * 4; i++) {
      if (!seen.contains(i) && matchesDir(i)) b0.add(i);
    }
  }

  // Lightweight 1-edit Damerau-Levenshtein fallback when exact/prefix/substring returns empty.
  // Latin queries compare their Greeklish keys with each stop's Greeklish name, so an English
  // spelling like «acropolis» still finds ΑΚΡΟΠΟΛΗ.
  final fuzzy = <int>[];
  if (b0.isEmpty &&
      b2.isEmpty &&
      b4.isEmpty &&
      b6.isEmpty &&
      query.length >= 4) {
    if (latin) {
      final key = greeklish(query);
      if (key.length >= 4) {
        final gwords = meta.greeklishWords;
        for (var i = 0; i < gwords.length; i++) {
          if (gwords[i].any((w) => withinOneEdit(w, key))) fuzzy.add(i);
        }
      }
    } else {
      for (var i = 0; i < meta.folded.length; i++) {
        if (meta.words[i].any((w) => withinOneEdit(w, query))) fuzzy.add(i);
      }
    }
  }

  final out = <int>[];
  final taken = <int>{};
  void takeFrom(List<int> bucket) {
    if (bucket.isEmpty || out.length >= max) return;
    orderBucket(bucket);
    for (final i in bucket) {
      if (out.length >= max) return;
      if (taken.contains(i)) continue;
      final s = ix.s[i];
      for (final k in meta.byName[s.$1] ?? const <int>[]) {
        if (out.length >= max) return;
        if (k < i || taken.contains(k)) continue;
        final o = ix.s[k];
        if (distM((o.$2, o.$3), (s.$2, s.$3)) <= 150) {
          taken.add(k);
          out.add(k);
        }
      }
    }
  }

  takeFrom(b0);
  if (out.length < max) takeFrom(b2);
  if (out.length < max) takeFrom(b4);
  if (out.length < max) takeFrom(b6);
  if (out.length < max) takeFrom(fuzzy);
  return out;
}
