// The bot's alert payload (web src/lib/tglink.ts, ported as is): which lines, variants and boarding stops to
// watch, in at most 64 characters of [0-9a-z]. Indexes refer to the city's trip index (trips.json), whose
// version the payload carries: the bot refuses a payload made from other data. The iPhone sends it to
// push.staseis.gr (background/ios_push.dart), which watches the alert and pushes each hit.
//
// With stop suspensions, "3"/"4" replace "1"/"2" and carry a 13-digit FNV-1a 64 fingerprint
// of the full ASCII version. Plain dates keep their original wire format.
//   "1" · version (3, base36 days since 2020-01-01) · n (1) · entries of 5:
//   line (2, index in the sorted line ids) · variant (1, index in the line's sorted variant ids) · i (2)
//
// A recurring alert starts with "2" instead and has a schedule before the entries:
//   "2" · version (3) · n (1) · days (2, bit 0 = Monday … bit 6 = Sunday) · start/5 (2, minutes after midnight,
//   Athens) · len/15 (1, minutes) · entries of 5, as above

import 'dart:math' show pow;

import 'models.dart';
import 'rules.dart';

const maxPayload = 64;

/// How many stops ahead an alert may fire (one base-36 digit holds up to 35).
const maxN = 7;

final _epoch = DateTime.utc(2020);
final _version = RegExp(r'^(\d{4}-\d{2}-\d{2})(?:-closed-(.+))?$');
final _alphabet = RegExp(r'^[0-9a-z]+$');

String? _b36(int n, int w) => n >= 0 && n < pow(36, w) ? n.toRadixString(36).padLeft(w, '0') : null;

int? _un36(String s) => _alphabet.hasMatch(s) ? int.parse(s, radix: 36) : null;

String? _ver(String v) {
  final match = _version.firstMatch(v);
  if (match == null) return null;
  final d = DateTime.tryParse('${match[1]}T00:00:00Z');
  if (d == null || d.toIso8601String().substring(0, 10) != match[1]) return null;
  if (match[2] != null) {
    var hash = BigInt.parse('cbf29ce484222325', radix: 16);
    final prime = BigInt.from(0x100000001b3);
    for (final c in v.codeUnits) {
      hash = ((hash ^ BigInt.from(c)) * prime).toUnsigned(64);
    }
    return hash.toRadixString(36).padLeft(13, '0');
  }
  return _b36((d.difference(_epoch).inMilliseconds / 86400000).round(), 3);
}

// JS sorts strings by UTF-16 code units, as Dart's compareTo does.
List<String> _lineIds(TripIndex ix) => ix.l.keys.toList()..sort();
List<String> _variantIds(TripIndex ix, String line) => ix.l[line]!.keys.toList()..sort();

/// A line and the boarding stop of each of its variants (index into the variant's stops).
class AlertLines {
  const AlertLines(this.line, this.variants);
  final String line;
  final List<({String id, int i})> variants;

  @override
  bool operator ==(Object other) =>
      other is AlertLines &&
      other.line == line &&
      other.variants.length == variants.length &&
      [for (var k = 0; k < variants.length; k++) other.variants[k] == variants[k]].every((x) => x);

  @override
  int get hashCode => Object.hash(line, Object.hashAll(variants));

  @override
  String toString() => 'AlertLines($line, $variants)';
}

/// When a recurring alert watches: on the days of the bit set, from [start] for [len] minutes.
typedef Rep = ({int days, int start, int len});

bool _validRep(Rep r) =>
    r.days >= 1 && r.days <= 127 && r.start >= 0 && r.start % 5 == 0 && r.len >= 15 && r.len <= 240 && r.len % 15 == 0 && r.start + r.len <= 1440;

/// The payload, or null when nothing can be encoded. [max]: the room the payload has.
String? encodeAlert(TripIndex ix, int n, List<AlertLines> lines, {Rep? rep, int max = maxPayload}) {
  final v = _ver(ix.v);
  if (v == null || n < 1 || n > maxN) return null;
  var head = '${v.length == 3 ? 1 : 3}$v$n';
  if (rep != null) {
    if (!_validRep(rep)) return null;
    head = '${v.length == 3 ? 2 : 4}$v$n${_b36(rep.days, 2)}${_b36(rep.start ~/ 5, 2)}${_b36(rep.len ~/ 15, 1)}';
  }
  final ids = _lineIds(ix);
  final out = StringBuffer(head);
  var entries = 0;
  for (final l in lines) {
    final li = _b36(ids.indexOf(l.line), 2);
    if (li == null) continue;
    final vids = _variantIds(ix, l.line);
    for (final x in l.variants) {
      final vi = _b36(vids.indexOf(x.id), 1), seq = ix.l[l.line]![x.id];
      final i = seq != null && x.i < seq.length ? _b36(x.i, 2) : null;
      if (vi == null || i == null || out.length + 5 > max) continue;
      out.write('$li$vi$i');
      entries++;
    }
  }
  return entries > 0 ? out.toString() : null;
}

typedef Decoded = ({bool ok, String? why, int n, List<AlertLines> lines, Rep? rep});

Decoded _bad(String why) => (ok: false, why: why, n: 0, lines: const [], rep: null);

/// The payload read back (the bot's side; here for the tests).
Decoded decodeAlert(TripIndex ix, String p) {
  final weekly = p.startsWith('2') || p.startsWith('4');
  final pos = p.startsWith('3') || p.startsWith('4') ? 14 : 4;
  final head = pos + (weekly ? 6 : 1);
  if (!RegExp(r'^[1-4]').hasMatch(p) || p.length > maxPayload || p.length < head + 5 || (p.length - head) % 5 != 0 || !_alphabet.hasMatch(p)) return _bad('bad');
  if (p.substring(1, pos) != _ver(ix.v)) return _bad('old');
  final n = _un36(p[pos]) ?? 0;
  if (n < 1 || n > maxN) return _bad('bad');
  Rep? rep;
  if (weekly) {
    rep = (days: _un36(p.substring(pos + 1, pos + 3))!, start: _un36(p.substring(pos + 3, pos + 5))! * 5, len: _un36(p[pos + 5])! * 15);
    if (!_validRep(rep)) return _bad('bad');
  }
  final ids = _lineIds(ix);
  final lines = <String, List<({String id, int i})>>{};
  for (var k = head; k < p.length; k += 5) {
    final li = _un36(p.substring(k, k + 2))!;
    final line = li < ids.length ? ids[li] : null;
    final vids = line == null ? const <String>[] : _variantIds(ix, line);
    final vi = _un36(p[k + 2])!;
    final id = vi < vids.length ? vids[vi] : null;
    final i = _un36(p.substring(k + 3, k + 5))!;
    if (line == null || id == null || i >= ix.l[line]![id]!.length) return _bad('bad');
    (lines[line] ??= []).add((id: id, i: i));
  }
  return (ok: true, why: null, n: n, lines: [for (final e in lines.entries) AlertLines(e.key, e.value)], rep: rep);
}

/// A weekly rule's window as the payload carries it: the start down to 5 minutes, the length up to 15
/// (15 to 240) and within the day. Null for a one-off rule or one without days.
Rep? repOf(Rule r) {
  if (r.untilS != null || r.days & 0x7F == 0) return null;
  final start = (r.startMin.clamp(0, 1435) ~/ 5) * 5;
  var len = ((r.endMin - start + 14) ~/ 15 * 15).clamp(15, 240);
  while (start + len > 1440) {
    len -= 15;
  }
  return len < 15 ? null : (days: r.days & 0x7F, start: start, len: len);
}

/// The bot alerts by stops ahead (1 to [maxN]). A rule in stops keeps its number; a rule in minutes
/// (also «Φύγε εγκαίρως») counts the stops the bus covers in that time at the typical speed (4.2 m/s, as
/// the alert sheet's «Τι σημαίνει τώρα»), from the metres along the variant ([offsets], LineStatic.offsetsFor),
/// or about two minutes a stop without them.
int stopsAhead(Rule r, {List<double>? offsets}) {
  if (r.mode == AlertMode.stops) return r.n.clamp(1, maxN);
  final i = r.stopIndex;
  if (offsets != null && i < offsets.length && i > 0 && offsets[i] > 0) { // all 0: no shape to measure
    final back = r.n * 60 * 4.2;
    for (var k = i - 1; k >= 0; k--) {
      if (offsets[i] - offsets[k] >= back) return (i - k).clamp(1, maxN);
    }
    return i.clamp(1, maxN); // the time reaches past the line's start: every stop before
  }
  return (r.n / 2).ceil().clamp(1, maxN);
}

/// The payload for a stop rule ([Rule.kind] arrive or leave): its line, variant and stop in the city's
/// trip index, the stops ahead, and the weekly window of a weekly rule. The stop is the rule's index
/// when the index's stop id there agrees (or the index has no ids), else the first place of that stop id.
/// Null when the index lacks the line, the variant or the stop (also when its ids no longer have the stop there).
/// When [allowExactWindow] is true (iOS push v3, which sends the exact weekly window in `rule.window`),
/// a weekly window that does not fit the quantized `2...` format (e.g. 23:55–23:59) falls back to a `1...` link.
String? encodeRule(TripIndex ix, Rule r, {List<double>? offsets, bool allowExactWindow = false}) {
  final seq = ix.l[r.line]?[r.variant];
  if (seq == null) return null;
  var i = r.stopIndex;
  String? idAt(int k) => k >= 0 && k < seq.length && seq[k] < ix.ids.length ? ix.ids[seq[k]] : null;
  final here = idAt(i);
  if (here != null && here.isNotEmpty && here != r.stopId) {
    final k = [for (var k = 0; k < seq.length; k++) k].where((k) => idAt(k) == r.stopId).firstOrNull;
    if (k == null) return null; // the stop left the variant: index i is another stop now, never alert there
    i = k;
  }
  if (i < 0 || i >= seq.length) return null;
  final rep = repOf(r);
  if (r.untilS == null && rep == null) {
    final validExact = allowExactWindow && r.days & 0x7F != 0 && r.startMin >= 0 && r.endMin > r.startMin && r.endMin <= 1440;
    if (!validExact) return null;
  }
  return encodeAlert(ix, stopsAhead(r, offsets: offsets), [AlertLines(r.line, [(id: r.variant, i: i)])], rep: rep);
}
