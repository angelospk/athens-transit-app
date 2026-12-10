// A line's routes (UX v2 2D, 2E): its variants with different stops, each named by where it starts. A citybus
// line can run several routes to one terminus (Heraklion 12: from the airport, Καλλιθέα, Αμνισός, all to
// ΕΛΜΕΠΑ); the card lets the rider pick one, as a drawing of routes that join (a few) or a list (many).

import 'models.dart';
import 'nearby.dart' show fold;

/// One route: its name (the headsign without the terminus), the first stop that tells it from a route of the
/// same name ([via]), its variants (the same stops: one route) and its stops.
typedef LineRoute = ({String label, String? via, Set<String> variants, List<String> stops});

final _dash = RegExp(r'\s*[-–]\s*');
final _bracketed = RegExp(r'^\(.*\)$');
final _space = RegExp(r'\s+');

List<String> _words(String s) => fold(s).split(_space).where((w) => w.isNotEmpty).toList();

// «ΚΑΛΛΙΘΕΑ - ΕΙΘΕΙΑ ΒΙΠΕΗ - ΚΑΤΣΑΜΠΑ - ΕΛΜΕΠΑ» to ΤΣ ΕΛΜΕΠΑ → [ΚΑΛΛΙΘΕΑ, ΕΙΘΕΙΑ ΒΙΠΕΗ, ΚΑΤΣΑΜΠΑ];
// «ΑΕΡΟΔΡΟΜΙΟ ΕΛΜΕΠΑ» → [ΑΕΡΟΔΡΟΜΙΟ]; «ΑΕΡΟΔΡΟΜΙΟ - ΙΚΑ - (Μ)» to ΙΚΑ → [ΑΕΡΟΔΡΟΜΙΟ].
List<String> _parts(String headsign, String? terminus) {
  final parts = [for (final p in headsign.split(_dash)) if (p.trim().isNotEmpty && !_bracketed.hasMatch(p.trim())) p.trim()];
  if (terminus == null) return parts;
  final end = _words(terminus).toSet();
  bool isEnd(String p) => _words(p).every(end.contains);
  final n = parts.length;
  while (parts.length > 1 && isEnd(parts.last)) {
    parts.removeLast();
  }
  // No part was the terminus («ΑΕΡΟΔΡΟΜΙΟ ΕΛΜΕΠΑ»): its words leave the last part. Once a whole part went, the
  // rest is the start's own name («ΑΝΩ ΙΛΙΣΙΑ - ΙΛΙΣΙΑ» → ΑΝΩ ΙΛΙΣΙΑ).
  if (parts.length == n && parts.isNotEmpty) {
    final w = parts.last.split(_space);
    while (w.length > 1 && end.contains(fold(w.last))) {
      w.removeLast();
    }
    parts[parts.length - 1] = w.join(' ');
  }
  return parts;
}

/// The routes of the variants [ids] (in their order), with names. [terminus]: their common end, left out of the
/// names; null (routes to many ends): the whole headsign.
List<LineRoute> lineRoutes(LineStatic st, Iterable<String> ids, {String? terminus}) {
  final byStops = <String, ({String first, Set<String> variants, List<String> stops})>{};
  for (final id in ids) {
    final v = st.variants[id];
    if (v == null || v.stops.isEmpty) continue;
    final key = v.stops.join(',');
    final r = byStops[key];
    if (r == null) {
      byStops[key] = (first: id, variants: {id}, stops: v.stops);
    } else {
      r.variants.add(id);
    }
  }
  final rs = byStops.values.toList();
  List<String> parts(String id) {
    final p = _parts(st.variants[id]!.headsign, terminus);
    return p.isEmpty ? [st.stops[st.variants[id]!.stops.first]?.name ?? id] : p;
  }

  final labels = [for (final r in rs) terminus == null ? st.variants[r.first]!.headsign.trim() : parts(r.first).first];
  // Two routes of one name: the last place of the headsign («Καλλιθέα – Κατσαμπά»), else the first stop
  // only one of them passes («μέσω …»).
  final short = [...labels];
  for (var i = 0; i < rs.length; i++) {
    if (terminus == null) break;
    final p = parts(rs[i].first);
    if (p.length > 1 && short.where((l) => l == p.first).length > 1) labels[i] = '${p.first} – ${p.last}';
  }
  return [
    for (var i = 0; i < rs.length; i++)
      (
        label: labels[i],
        via: () {
          final same = [for (var j = 0; j < rs.length; j++) if (j != i && labels[j] == labels[i]) rs[j].stops.toSet()];
          if (same.isEmpty) return null;
          final own = rs[i].stops.firstWhere((s) => same.every((o) => !o.contains(s)), orElse: () => '');
          return own.isEmpty ? null : st.stops[own]?.name;
        }(),
        variants: rs[i].variants,
        stops: rs[i].stops,
      ),
  ];
}

/// More than one route, from more than one first stop: the rider picks where it starts.
bool manyStarts(LineStatic st, List<LineRoute> rs) =>
    rs.length > 1 && {for (final r in rs) fold(st.stops[r.stops.first]?.name ?? r.stops.first)}.length > 1;

/// The stop where the routes join: the first of the stops all of them end with.
String joinStop(List<LineRoute> rs) {
  var n = 0;
  while (rs.every((r) => r.stops.length > n) && {for (final r in rs) r.stops[r.stops.length - 1 - n]}.length == 1) {
    n++;
  }
  final s = rs.first.stops;
  return s[s.length - (n == 0 ? 1 : n)];
}

/// Where route [r] joins the others: the index of [joinStop] in its stops.
int joinAt(LineRoute r, String join) => r.stops.indexOf(join);
