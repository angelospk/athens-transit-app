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
  return _greeklishDict = _accents == null ? const {} : buildGreeklishDict(_accents!.values);
}

const _acronyms = {'ΙΚΑ', 'ΟΤΕ', 'ΗΣΑΠ', 'ΔΕΗ', 'ΕΥΔΑΠ', 'ΚΑΠΗ', 'ΟΑΕΔ', 'ΤΥΠΕΤ', 'ΕΚΑΒ', 'ΚΑΤ', 'ΚΤΕΛ', 'ΟΑΚΑ', 'ΤΕΙ', 'ΕΛΤΑ', 'ΟΣΕ', 'ΣΕΦ', 'ΟΑΣΑ', 'ΕΡΤ', 'ΕΟΤ'};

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

final _bracket = RegExp(r'\(([^)]*)\)');
final _dash = RegExp(r'\s+-\s*|\s*-\s+'); // a dash between places; ΣΥΓΓΡΟΥ-ΦΙΞ is one place
const _days = {'δευτερα', 'τριτη', 'τεταρτη', 'πεμπτη', 'παρασκευη', 'σαββατο', 'κυριακη'};

/// Where a bus goes, short: "ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ (22:00-06:00)" → (to: ΣΥΝΤΑΓΜΑ, note: 22:00-06:00). The
/// place after the last dash (as `returnsTo` and the timetable match read it); what the brackets say, and
/// a day at the end of a Thessaloniki variant, become the note. A day that is the only place stays.
({String to, String? note}) headsignTo(String headsign) {
  final notes = [for (final m in _bracket.allMatches(headsign)) m[1]!.trim()];
  final parts = headsign.replaceAll(_bracket, '').split(_dash).map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
  while (parts.length > 2 && _days.contains(fold(parts.last))) {
    notes.insert(0, parts.removeLast());
  }
  return (to: parts.isEmpty ? headsign.trim() : parts.last, note: notes.isEmpty ? null : notes.where((n) => n.isNotEmpty).join(' · '));
}
