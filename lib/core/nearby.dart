import 'dart:math';

import '../l10n/l10n.dart';
import 'geo.dart';
import 'models.dart';

class NearbyStop {
  final String name;
  final double lat, lon, distM;
  final List<int> stopIndexes;
  final List<String> lines;
  const NearbyStop({
    required this.name,
    required this.lat,
    required this.lon,
    required this.distM,
    required this.stopIndexes,
    required this.lines,
  });
}

const _mergeM = 150.0;

/// Natural sort: numeric-leading ids by number then suffix, before letter-leading ids
/// (compared by code unit, digit runs by value).
List<String> sortLines(Iterable<String> lines) => lines.toList()..sort(_cmpLine);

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

(int, String)? _lead(String s) {
  final m = RegExp(r'^(\d+)(.*)$', dotAll: true).firstMatch(s);
  return m == null ? null : (int.parse(m.group(1)!), m.group(2)!);
}

int _natural(String a, String b) {
  final re = RegExp(r'\d+|\D+');
  final pa = re.allMatches(a).map((m) => m.group(0)!).toList();
  final pb = re.allMatches(b).map((m) => m.group(0)!).toList();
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

/// Stops within [radiusM] of [p], nearest first. Stops of one name within 150 m merge into one entry.
List<NearbyStop> nearbyStops(TripIndex ix, Pt p, {double radiusM = 600, int max = 8}) {
  final found = <(int, double)>[];
  for (var k = 0; k < ix.s.length; k++) {
    final d = distM(p, (ix.s[k].$2, ix.s[k].$3));
    if (d <= radiusM) found.add((k, d));
  }
  found.sort((a, b) => a.$2.compareTo(b.$2));

  final groups = <({String name, int seed, double dist, List<int> members})>[];
  for (final (k, d) in found) {
    final name = ix.s[k].$1;
    final here = (ix.s[k].$2, ix.s[k].$3);
    final g = groups.where((g) => g.name == name && distM((ix.s[g.seed].$2, ix.s[g.seed].$3), here) <= _mergeM);
    if (g.isEmpty) {
      groups.add((name: name, seed: k, dist: d, members: [k]));
    } else {
      g.first.members.add(k);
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
      ),
  ];
}

const _plain = {'ά': 'α', 'έ': 'ε', 'ή': 'η', 'ί': 'ι', 'ϊ': 'ι', 'ΐ': 'ι', 'ό': 'ο', 'ύ': 'υ', 'ϋ': 'υ', 'ΰ': 'υ', 'ώ': 'ω', 'ς': 'σ'};

/// For search: lower case, no Greek accents, final sigma as σ.
String fold(String s) => s.toLowerCase().split('').map((c) => _plain[c] ?? c).join();

// Greeklish, as on the web (athens-transit-map src/lib/search.ts): a Greek name and a Latin query fold to
// one rough Latin key, so «syntagma», «sintagma» and «Σύνταγμα» are one. Sounds written in more than one
// way fold to one letter (η ι υ ει οι → i, ω → o, αι → e, θ th → q (not 8: «8η» is a number), χ ch h x ξ ks → x,
// β b μπ mp → v, ντ nt δ → d, γγ γκ ng → g); double letters are one. Rough on purpose: a few more names
// match, never fewer.
const _greek = {
  'α': 'a', 'β': 'v', 'γ': 'g', 'δ': 'd', 'ε': 'e', 'ζ': 'z', 'η': 'i', 'θ': 'th', 'ι': 'i', 'κ': 'k', 'λ': 'l', 'μ': 'm',
  'ν': 'n', 'ξ': 'ks', 'ο': 'o', 'π': 'p', 'ρ': 'r', 'σ': 's', 'τ': 't', 'υ': 'y', 'φ': 'f', 'χ': 'ch', 'ψ': 'ps', 'ω': 'o',
};
const _latin = {
  'th': 'q', 'ch': 'x', 'kh': 'x', 'ks': 'x', 'ph': 'f', 'gh': 'g', 'dh': 'd', 'ou': 'u', 'au': 'av', 'eu': 'ev',
  'ai': 'e', 'ei': 'i', 'oi': 'i', 'mp': 'v', 'mb': 'v', 'nt': 'd', 'gg': 'g', 'gk': 'g', 'ng': 'g', 'b': 'v',
  'c': 'k', 'h': 'x', 'w': 'o', 'y': 'i',
};
final _latinRe = RegExp((_latin.keys.toList()..sort((a, b) => b.length - a.length)).join('|'));
final _greekDiphthong = RegExp('[αε]υ|ου');
final _greekLetter = RegExp('[α-ω]');
final _afBeforeConsonant = RegExp(r'([ae])f(?=[^aeiouy\s])');
final _doubled = RegExp(r'(\p{L})\1+', unicode: true);
final _keys = <String, String>{};

/// The Greeklish key of [s] (see above); cached, the cache is cleared above 50 000 entries.
String greeklish(String s) {
  final cached = _keys[s];
  if (cached != null) return cached;
  final k = fold(s)
      .replaceAllMapped(_greekDiphthong, (m) => '${_greek[m[0]![0]]}u') // the υ of αυ ευ ου is not an i
      .replaceAllMapped(_greekLetter, (m) => _greek[m[0]!] ?? m[0]!)
      .replaceAll('ph', 'f')
      .replaceAllMapped(_afBeforeConsonant, (m) => '${m[1]}v') // «efkarpia» = «eukarpia»
      .replaceAllMapped(_latinRe, (m) => _latin[m[0]!]!)
      .replaceAllMapped(_doubled, (m) => m[1]!);
  if (_keys.length > 50000) _keys.clear();
  _keys[s] = k;
  return k;
}

/// A query with a Latin letter is matched by its Greeklish key.
bool _hasLatin(String q) => _latinLetter.hasMatch(q);

final _latinLetter = RegExp('[a-z]', caseSensitive: false);

// What a last typed letter may still become with the next one («syn» may be «synt», ΣΥΝΤ = sid).
const _pairStart = {
  'n': ['d', 'g'], 'm': ['v'], 'o': ['u', 'i'], 'a': ['e'], 'e': ['i'], 't': ['q'], 'c': ['x'], 'k': ['x'], 'p': ['f', 'v'], 'f': ['v'],
};
final _aeF = RegExp(r'[ae]f$');

/// The keys of a query being typed: its own, and those its last letter may still turn into.
List<String> greeklishKeys(String query) {
  final q = fold(query.trim());
  final full = greeklish(q);
  final next = q.isEmpty ? null : _pairStart[q.substring(q.length - 1)];
  // «aph» may go on as «aphr» (ΑΦΡ = avr) or «aphi» (ΑΦΙ = afi).
  final out = _aeF.hasMatch(full) ? [full, '${full.substring(0, full.length - 1)}v'] : [full];
  if (next == null) return _midWord(out);
  final head = greeklish(q.substring(0, q.length - 1));
  return _midWord([...out, head + greeklish(q.substring(q.length - 1)), for (final c in next) head + c]);
}

// A query typed from the middle of a word may start with the second half of ντ μπ γκ: «tagma» is in
// ΣΥΝΤΑΓΜΑ (sidagma) as «dagma».
const _secondHalf = {'t': 'd', 'p': 'v', 'k': 'g'};
List<String> _midWord(List<String> keys) => {
      ...keys,
      for (final k in keys)
        if (k.isNotEmpty && _secondHalf[k[0]] != null) '${_secondHalf[k[0]]}${k.substring(1)}',
    }.toList();

/// For search: [query] is in [name] without accents and case; a query in Latin letters («syntagma»)
/// also matches the Greek name.
bool nameMatches(String name, String query) => fold(name).contains(fold(query.trim())) || latinMatches(name, query);

/// A query in Latin letters («syntagma», also half typed) in a Greek name; false for a Greek query.
bool latinMatches(String name, String query) {
  if (!_hasLatin(fold(query.trim()))) return false;
  final g = greeklish(name);
  return greeklishKeys(query).any(g.contains);
}

const _lookalike = {
  'A': 'Α', 'B': 'Β', 'E': 'Ε', 'Z': 'Ζ', 'H': 'Η', 'I': 'Ι', 'K': 'Κ', 'M': 'Μ', 'N': 'Ν', 'O': 'Ο', 'P': 'Ρ', 'T': 'Τ', 'Y': 'Υ', 'X': 'Χ',
};

// A line id as typed: capitals, Latin look-alike letters as Greek.
String _normalizeLineId(String id) => id.trim().toUpperCase().split('').map((c) => _lookalike[c] ?? c).join();

String _noZeros(String s) => s.replaceFirst(RegExp(r'^0+(?=.)'), '');

/// Every line that stops at a stop named [name] within 200 m of the point (both sides of the street,
/// and same-name stops the 150 m merge keeps apart).
List<String> linesAt(TripIndex ix, String name, double lat, double lon) {
  final per = _linesPerStop(ix);
  final out = <String>{};
  for (var i = 0; i < ix.s.length; i++) {
    final s = ix.s[i];
    if (s.$1 == name && distM((s.$2, s.$3), (lat, lon)) <= 200) out.addAll(per[i]);
  }
  return sortLines(out);
}

Pt _at(TripIndex ix, int k) => (ix.s[k].$2, ix.s[k].$3);

// Degrees clockwise from north. marker.dart has this, but nearby -> marker -> models -> nearby is a cycle.
double _bearing(Pt a, Pt b) {
  final dx = (b.$2 - a.$2) * cos(a.$1 * pi / 180), dy = b.$1 - a.$1;
  return (atan2(dx, dy) * 180 / pi + 360) % 360;
}

double _angleDiff(double a, double b) => ((a - b + 540) % 360 - 180).abs();

// Which way each line runs at stop [k]: per line, the bearing from the stop before to the stop after, per pass.
Map<String, List<double>> _headingsAt(TripIndex ix, int k) {
  final out = <String, List<double>>{};
  for (final e in ix.l.entries) {
    for (final seq in e.value.values) {
      if (seq.length < 2) continue;
      for (var p = 0; p < seq.length; p++) {
        if (seq[p] != k) continue;
        final a = seq[max(0, p - 1)], b = seq[min(seq.length - 1, p + 1)];
        if (a == b || a < 0 || a >= ix.s.length || b < 0 || b >= ix.s.length) continue;
        (out[e.key] ??= <double>[]).add(_bearing(_at(ix, a), _at(ix, b)));
      }
    }
  }
  return out;
}

// One stop right after the other on some variant: the next stop the same way, never the one across.
bool _adjacent(TripIndex ix, int a, int b) {
  for (final vs in ix.l.values) {
    for (final seq in vs.values) {
      for (var p = 1; p < seq.length; p++) {
        final x = seq[p], y = seq[p - 1];
        if ((x == a && y == b) || (x == b && y == a)) return true;
      }
    }
  }
  return false;
}

/// The stop across the road from the card of [name] at (lat, lon), when OASA gives it another name (a loop
/// line's «1η/2η ΚΟΜΒΟΣ»): another name within 100 m, not the next stop on any variant, where a line of both
/// runs the other way. As on the web (twins, v0.2.6). m is the distance, in metres.
({String name, double lat, double lon, int m})? acrossStop(TripIndex ix, String name, double lat, double lon) {
  final key = fold(name);
  final members = <int>[];
  for (var k = 0; k < ix.s.length; k++) {
    final s = ix.s[k];
    if (s.$1 == name && distM((s.$2, s.$3), (lat, lon)) <= 200) members.add(k);
  }
  if (members.isEmpty) return null;

  var bestJ = -1;
  var bestM = double.infinity;
  final memberHeads = <int, Map<String, List<double>>>{};
  for (var j = 0; j < ix.s.length; j++) {
    if (members.contains(j)) continue; // the same name is this card already
    final sj = ix.s[j];
    if (fold(sj.$1) == key) continue;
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
      if (_adjacent(ix, k, j)) {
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
  return (name: s.$1, lat: s.$2, lon: s.$3, m: bestM.round());
}


/// Which way the buses leave a stop: the bearing to the next stop (null when the lines disagree) and up to
/// two terminus names.
typedef Toward = ({int? bearing, List<String> names});

const _bare = {'Ά': 'Α', 'Έ': 'Ε', 'Ή': 'Η', 'Ί': 'Ι', 'Ϊ': 'Ι', 'Ό': 'Ο', 'Ύ': 'Υ', 'Ϋ': 'Υ', 'Ώ': 'Ω'};

/// Capitals without accents, as OASA writes names (the web does the same: accentless capitals are correct Greek).
String greekCaps(String s) => s.toUpperCase().split('').map((c) => _bare[c] ?? c).join();

/// Stop [k]'s direction from the index (trips.json `d`), or null with no data.
Toward? towardOf(TripIndex ix, int k) {
  if (k < 0 || k >= ix.ds.length || ix.ds[k].isEmpty) return null;
  final e = ix.ds[k];
  final names = [for (final x in e.skip(1)) if (x != null && x >= 0 && x < ix.dn.length) greekCaps(ix.dn[x])];
  if (e.first == null && names.isEmpty) return null;
  return (bearing: e.first, names: names);
}

/// The stop named [name] nearest to the point, within 40 m (one side of the road): its index, or null.
int? stopIndexAt(TripIndex ix, String name, double lat, double lon) {
  int? best;
  var bestM = 40.0;
  for (var i = 0; i < ix.s.length; i++) {
    final s = ix.s[i];
    if (s.$1 != name) continue;
    final m = distM((s.$2, s.$3), (lat, lon));
    if (m <= bestM) (best, bestM) = (i, m);
  }
  return best;
}

/// The direction of the stop at the point (see [stopIndexAt]).
Toward? towardAt(TripIndex ix, String name, double lat, double lon) {
  final k = stopIndexAt(ix, name, lat, lon);
  return k == null ? null : towardOf(ix, k);
}

/// The GTFS id of the stop at the point (see [stopIndexAt]), or null.
String? stopIdAt(TripIndex ix, String name, double lat, double lon) {
  final k = stopIndexAt(ix, name, lat, lon);
  return k == null || k >= ix.ids.length || ix.ids[k].isEmpty ? null : ix.ids[k];
}

String towardText(Toward t) => t.names.isEmpty ? '' : l10n.coreToward(t.names.join(' · '));

/// The lines of stop [k] alone (not its twin across the road).
List<String> linesOfStop(TripIndex ix, int k) => k < 0 || k >= ix.s.length ? const [] : sortLines(_linesPerStop(ix)[k]);

// True when a word of [name] starts with [q] (a word begins after any non-letter, non-digit).
bool _wordStarts(String name, String q) {
  for (var i = name.indexOf(q); i >= 0; i = name.indexOf(q, i + 1)) {
    if (i == 0 || !_letterOrDigit.hasMatch(name[i - 1])) return true;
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

/// Lines for a search query, as on the web (finder.ts findLines): the line number exactly (with or without
/// leading zeros) first, then a number that starts with it, then a name that has it (Greek, English or
/// Greeklish; only from 2 letters).
List<LineInfo> lineHits(List<LineInfo> lines, String q) {
  final fq = fold(q.trim());
  if (fq.isEmpty) return [];
  final qid = fold(_normalizeLineId(q));
  final qz = _noZeros(qid);
  final gq = _hasLatin(fq) ? greeklishKeys(fq) : const <String>[];
  int rank(LineInfo l) {
    final id = fold(_normalizeLineId(l.id));
    final iz = _noZeros(id);
    if (id == qid || iz == qz) return 0;
    if (id.startsWith(qid) || iz.startsWith(qz)) return 1;
    if (fq.length < 2) return -1;
    if (fold(l.name).contains(fq) || (l.nameEn.isNotEmpty && fold(l.nameEn).contains(fq))) return 2;
    if (gq.isNotEmpty) {
      final g = greeklish(l.name);
      if (gq.any(g.contains)) return 2;
    }
    return -1;
  }

  return _rankSort(lines, rank);
}

/// Search: the stops whose name matches [q], best first: the name starts with it, a word starts with it, then
/// the name has it (a Latin query is matched as Greeklish). Each side of the road its own hit: each hit pulls
/// in the same-name stops within 150 m of it. At most [max], cut after the ranking.
List<int> stopHits(TripIndex ix, String q, {int max = 6}) {
  final raw = fold(q.trim());
  if (raw.length < 2) return [];
  final latin = _hasLatin(raw);
  final qs = latin ? greeklishKeys(raw) : [raw];
  int rank(int i) {
    final name = latin ? greeklish(ix.s[i].$1) : fold(ix.s[i].$1);
    var best = -1;
    for (final k in qs) {
      final r = name.startsWith(k) ? 0 : (_wordStarts(name, k) ? 2 : (name.contains(k) ? 4 : -1));
      if (r >= 0 && (best < 0 || r < best)) best = r;
    }
    return best;
  }

  final ranked = _rankSort([for (var i = 0; i < ix.s.length; i++) i], rank);
  final out = <int>[];
  final taken = <int>{};
  for (final i in ranked) {
    if (out.length >= max) break;
    final s = ix.s[i];
    if (taken.contains(i)) continue;
    for (var k = i; k < ix.s.length && out.length < max; k++) {
      final o = ix.s[k];
      if (o.$1 == s.$1 && !taken.contains(k) && distM((o.$2, o.$3), (s.$2, s.$3)) <= 150) {
        taken.add(k);
        out.add(k);
      }
    }
  }
  return out;
}
