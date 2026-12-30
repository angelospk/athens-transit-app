// OASA writes names in capitals, with no accents: each word in capitals is shown as a name (its first letter up, the
// rest down), with its accent back (assets/accents.json, the web's src/lib/accents.json, built by its
// scripts/accents.py: «ΑΓΙΑΣ ΤΡΙΑΔΟΣ» → «Αγίας Τριάδος»); a word the table lacks stays without one. Acronyms stay in
// capitals. Port of the web's titleCase (src/lib/nearby.ts, v0.2.30). Search folds the accents away (nearby.dart fold).

import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/services.dart';

import 'nearby.dart' show fold, greeklish;

final _accented = RegExp('[ΆΈΉΊΌΎΏΪΫάέήίόύώϊϋΐΰ]');
final _word = RegExp(r'\p{L}+', unicode: true);

String _foldWord(String w) {
  final low = w.toLowerCase();
  final sb = StringBuffer();
  for (var i = 0; i < low.length; i++) {
    final cu = low.codeUnitAt(i);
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
  return sb.toString();
}

Map<String, String> _buildAccentsMap(String raw) {
  final list = (jsonDecode(raw) as List).cast<String>();
  return {for (final a in list) _foldWord(a): a};
}

Map<String, String>? _accents;
Map<String, String>? _greeklishDict;
final _titleCache = <String, String>{};
final _latinWord = RegExp(r'\b[A-Za-z]{3,}\b');

/// Builds a map from [greeklish] key to accented Greek word for words of length >= 3.
Map<String, String> buildGreeklishDict(Iterable<String> words) {
  final out = <String, String>{};
  for (final w in words) {
    if (w.length < 3) continue;
    out.putIfAbsent(greeklish(w), () => w);
  }
  return out;
}

/// Converts Latin tokens (length >= 3) in [query] to Greek using [dict] (keyed by [greeklish]).
/// Numbers, punctuation and Greek tokens are preserved. Returns null if nothing changed.
String? greeklishToGreekQuery(String query, Map<String, String> dict) {
  if (dict.isEmpty) return null;
  var changed = false;
  final out = query.replaceAllMapped(_latinWord, (m) {
    final tok = m[0]!;
    final hit = dict[greeklish(tok)];
    if (hit == null) return tok;
    changed = true;
    return hit;
  });
  return changed ? out : null;
}

/// The word table (accented, lower case). Null drops it.
void setAccents(List<String>? words) {
  _accents = words == null ? null : {for (final a in words) _foldWord(a): a};
  _greeklishDict = null;
  _titleCache.clear();
}

/// Loads assets/accents.json off the UI isolate; on a failure names show without accents.
Future<void> loadAccents() async {
  try {
    final raw = await rootBundle.loadString('assets/accents.json');
    _accents = await Isolate.run(() => _buildAccentsMap(raw));
    _greeklishDict = null;
    _titleCache.clear();
  } catch (_) {}
}

/// Lazily returns the greeklish -> Greek word map from the loaded accents table.
Future<Map<String, String>> loadGreeklishDict() async {
  if (_greeklishDict case final d?) return d;
  if (_accents == null) await loadAccents();
  return _greeklishDict = _accents == null
      ? const {}
      : buildGreeklishDict(_accents!.values);
}

const _acronyms = {
  'ΙΚΑ',
  'ΟΤΕ',
  'ΗΣΑΠ',
  'ΔΕΗ',
  'ΕΥΔΑΠ',
  'ΚΑΠΗ',
  'ΟΑΕΔ',
  'ΤΥΠΕΤ',
  'ΕΚΑΒ',
  'ΚΑΤ',
  'ΚΤΕΛ',
  'ΟΑΚΑ',
  'ΤΕΙ',
  'ΕΛΤΑ',
  'ΟΣΕ',
  'ΣΕΦ',
  'ΟΑΣΑ',
  'ΕΡΤ',
  'ΕΟΤ',
};

String titleCase(String s) {
  final hit = _titleCache[s];
  if (hit != null) return hit;
  final out = s.replaceAllMapped(_word, (m) {
    final w = m[0]!;
    if (w.length < 2 || w != w.toUpperCase() || _acronyms.contains(w)) return w;
    var low = w.toLowerCase();
    if (low.endsWith('σ')) low = '${low.substring(0, low.length - 1)}ς'; // Dart's lower case has no final sigma
    final a = _accented.hasMatch(w) ? low : _accents?[_foldWord(w)] ?? low;
    return a[0].toUpperCase() + a.substring(1);
  });
  if (_titleCache.length > 8000) _titleCache.clear();
  _titleCache[s] = out;
  return out;
}

const _greekVoiceless = {
  0x03B8, // θ
  0x03BA, // κ
  0x03BE, // ξ
  0x03C0, // π
  0x03C3, // σ
  0x03C4, // τ
  0x03C6, // φ
  0x03C7, // χ
  0x03C8, // ψ
};

bool _isGreekLetter(int c) => c >= 0x03B1 && c <= 0x03C9;

// ELOT 743 readable transcription, lower case, with accents folded and diaeresis kept as a break.
String _transliterateRaw(String s) {
  final low = s.toLowerCase();
  final chars = <int>[];
  final breaks = <bool>[];
  for (final cu in low.codeUnits) {
    final dia =
        cu == 0x03CA ||
        cu == 0x03CB ||
        cu == 0x0390 ||
        cu == 0x03B0 ||
        cu == 0x03AA ||
        cu == 0x03AB;
    final mapped = switch (cu) {
      0x03AC || 0x03B1 => 0x03B1, // ά/α -> α
      0x03AD || 0x03B5 => 0x03B5, // έ/ε -> ε
      0x03AE || 0x03B7 => 0x03B7, // ή/η -> η
      0x03AF ||
      0x03CA ||
      0x0390 ||
      0x03AA ||
      0x03B9 => 0x03B9, // ί/ϊ/ΐ/Ϊ/ι -> ι
      0x03CC || 0x03BF => 0x03BF, // ό/ο -> ο
      0x03CD ||
      0x03CB ||
      0x03B0 ||
      0x03AB ||
      0x03C5 => 0x03C5, // ύ/ϋ/ΰ/Ϋ/υ -> υ
      0x03CE || 0x03C9 => 0x03C9, // ώ/ω -> ω
      0x03C2 || 0x03C3 => 0x03C3, // ς/σ -> σ
      _ => cu,
    };
    chars.add(mapped);
    breaks.add(dia);
  }
  final n = chars.length;
  final out = StringBuffer();
  bool canJoin(int i) => i + 1 < n && !breaks[i] && !breaks[i + 1];
  bool wordStart(int i) => i == 0 || !_isGreekLetter(chars[i - 1]);
  bool openSyllable(int i) =>
      i + 2 >= n ||
      !_isGreekLetter(chars[i + 2]) ||
      !_greekVoiceless.contains(chars[i + 2]);
  for (var i = 0; i < n; i++) {
    final c = chars[i];
    if (!_isGreekLetter(c)) {
      out.writeCharCode(c);
      continue;
    }
    if (canJoin(i)) {
      final d = chars[i + 1];
      if ((c == 0x03B1 || c == 0x03B5 || c == 0x03B7) && d == 0x03C5) {
        // αυ/ευ/ηυ -> av/af, ev/ef, iv/if
        out.write(switch (c) {
          0x03B1 => 'a',
          0x03B5 => 'e',
          _ => 'i',
        });
        out.write(openSyllable(i) ? 'v' : 'f');
        i++;
        continue;
      }
      if ((c == 0x03B1 && d == 0x03B9) ||
          (c == 0x03B5 && d == 0x03B9) ||
          (c == 0x03BF && d == 0x03B9) ||
          (c == 0x03BF && d == 0x03C5) ||
          (c == 0x03C5 && d == 0x03B9)) {
        out.write(switch (c) {
          0x03B1 => 'ai',
          0x03B5 => 'ei',
          0x03BF => d == 0x03C5 ? 'ou' : 'oi',
          _ => 'yi',
        });
        i++;
        continue;
      }
      if (c == 0x03B3) {
        if (d == 0x03B3) {
          out.write('ng');
          i++;
          continue;
        }
        if (d == 0x03BA) {
          out.write('g');
          i++;
          continue;
        }
        if (d == 0x03C7) {
          out.write('nch');
          i++;
          continue;
        }
      }
      if (c == 0x03BC && d == 0x03C0) {
        out.write(wordStart(i) ? 'b' : 'mp');
        i++;
        continue;
      }
      if (c == 0x03BD && d == 0x03C4) {
        out.write(wordStart(i) ? 'd' : 'nt');
        i++;
        continue;
      }
      if (c == 0x03C4 && d == 0x03B6) {
        out.write('tz');
        i++;
        continue;
      }
      if (c == 0x03C4 && d == 0x03C3) {
        out.write('ts');
        i++;
        continue;
      }
    }
    out.write(switch (c) {
      0x03B1 => 'a',
      0x03B2 => 'v',
      0x03B3 => 'g',
      0x03B4 => 'd',
      0x03B5 => 'e',
      0x03B6 => 'z',
      0x03B7 => 'i',
      0x03B8 => 'th',
      0x03B9 => 'i',
      0x03BA => 'k',
      0x03BB => 'l',
      0x03BC => 'm',
      0x03BD => 'n',
      0x03BE => 'x',
      0x03BF => 'o',
      0x03C0 => 'p',
      0x03C1 => 'r',
      0x03C3 => 's',
      0x03C4 => 't',
      0x03C5 => 'y',
      0x03C6 => 'f',
      0x03C7 => 'ch',
      0x03C8 => 'ps',
      0x03C9 => 'o',
      _ => String.fromCharCode(c),
    });
  }
  return out.toString();
}

final _latinWordRun = RegExp(r'[A-Za-z]+');
final _translitAcronyms = {
  for (final a in _acronyms)
    _transliterateRaw(a): _transliterateRaw(a).toUpperCase(),
};
final _latinCache = <String, String>{};

/// ELOT-743 readable Latin transcription of a Greek name, in title case
/// («ΑΓΙΑΣ ΤΡΙΑΔΟΣ» → «Agias Triados», «ΟΜΟΝΟΙΑ» → «Omonoia»). Accents and
/// diaeresis are handled; known acronyms stay in capitals; Latin text is
/// title-cased too and digits/punctuation are kept.
String transliterateGreekToLatin(String s) {
  final hit = _latinCache[s];
  if (hit != null) return hit;
  final raw = _transliterateRaw(s);
  final out = raw.replaceAllMapped(_latinWordRun, (m) {
    final w = m[0]!;
    final acronym = _translitAcronyms[w];
    if (acronym != null) return acronym;
    return w[0].toUpperCase() + w.substring(1);
  });
  if (_latinCache.length > 8000) _latinCache.clear();
  _latinCache[s] = out;
  return out;
}

/// A stop's display name: the feed's English name when it has one, else a
/// transliteration for English or the Greek title case for Greek.
String displayStopName(String greek, {String? nameEn, required bool english}) {
  final en = nameEn?.trim();
  if (en != null && en.isNotEmpty) return nameEn!;
  return english ? transliterateGreekToLatin(greek) : titleCase(greek);
}

final _bracket = RegExp(r'\(([^)]*)\)');
final _dash = RegExp(
  r'\s+-\s*|\s*-\s+',
); // a dash between places; ΣΥΓΓΡΟΥ-ΦΙΞ is one place
const _days = {
  'δευτερα',
  'τριτη',
  'τεταρτη',
  'πεμπτη',
  'παρασκευη',
  'σαββατο',
  'κυριακη',
};

/// Where a bus goes, short: "ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ (22:00-06:00)" → (to: ΣΥΝΤΑΓΜΑ, note: 22:00-06:00). The
/// place after the last dash (as `returnsTo` and the timetable match read it); what the brackets say, and
/// a day at the end of a Thessaloniki variant, become the note. A day that is the only place stays.
({String to, String? note}) headsignTo(String headsign) {
  final notes = [for (final m in _bracket.allMatches(headsign)) m[1]!.trim()];
  final parts = headsign
      .replaceAll(_bracket, '')
      .split(_dash)
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .toList();
  while (parts.length > 2 && _days.contains(fold(parts.last))) {
    notes.insert(0, parts.removeLast());
  }
  return (
    to: parts.isEmpty ? headsign.trim() : parts.last,
    note: notes.isEmpty ? null : notes.where((n) => n.isNotEmpty).join(' · '),
  );
}
