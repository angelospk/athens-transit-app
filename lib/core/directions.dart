// A line's directions, as the web (src/lib/directions.ts): its variants grouped by last stop
// («→ ΣΥΝΤΑΓΜΑ»), not by headsign: OASA gives an alternative route («ΕΝΑΛΛΑΚΤΙΚΗ ΛΟΓΩ ΛΑΪΚΗΣ») its own
// headsign, and the variant's `direction` is 0 for every variant of some lines.

import 'dart:math';

import 'geo.dart' show Pt;
import 'models.dart';

// The web's distance (src/lib/stopfix.ts distM), so an end near the 1 km limit joins on both or neither.
double _flatM(Pt a, Pt b) => sqrt(pow((a.$2 - b.$2) * cos(a.$1 * pi / 180), 2) + pow(a.$1 - b.$1, 2)) * 111320;

// The variants in the web's order (a JS object lists integer keys first, ascending), so ties break alike.
final _intKey = RegExp(r'^(0|[1-9]\d{0,8})$');
List<String> _jsOrder(Iterable<String> keys) {
  final ints = [for (final k in keys) if (_intKey.hasMatch(k)) k]..sort((a, b) => int.parse(a).compareTo(int.parse(b)));
  return [...ints, for (final k in keys) if (!_intKey.hasMatch(k)) k];
}

typedef DirectionGroup = ({String to, Set<String> variants, String headsign});

List<DirectionGroup> directionGroups(LineStatic st) {
  final groups = <String, List<String>>{}; // last stop id -> variant ids, in order of first appearance
  for (final id in _jsOrder(st.variants.keys)) {
    final last = st.variants[id]!.stops.lastOrNull;
    if (last != null) (groups[last] ??= []).add(id);
  }
  // An alternative route can end at another stop near a terminus (831: ΠΑΝΕΠΙΣΤΗΜΙΟ ΔΥΤΙΚΗΣ ΑΤΤΙΚΗΣ,
  // ~400 m from ΑΙΓΑΛΕΩ). With more than two ends, the end with the fewest variants joins the nearest
  // end within 1 km, until two ends are left or none is near.
  Pt? at(String id) => switch (st.stops[id]) { final s? => (s.lat, s.lon), null => null };
  while (groups.length > 2) {
    (String, String, double)? best;
    final keys = groups.keys.toList();
    // A stable sort, as the web's: equal sizes keep their order.
    final bySize = [...keys]..sort((x, y) => switch (groups[x]!.length.compareTo(groups[y]!.length)) {
          0 => keys.indexOf(x).compareTo(keys.indexOf(y)),
          final c => c,
        });
    for (final a in bySize) {
      final pa = at(a);
      if (pa == null) continue;
      for (final b in groups.keys) {
        final pb = b == a ? null : at(b);
        final d = pb == null ? double.infinity : _flatM(pa, pb);
        if (d <= 1000 && (best == null || d < best.$3)) best = (a, b, d);
      }
      if (best != null) break;
    }
    if (best == null) break;
    groups[best.$2]!.addAll(groups.remove(best.$1)!);
  }
  String common(List<String> ids) {
    final n = <String, int>{};
    for (final id in ids) {
      final h = st.variants[id]!.headsign;
      n[h] = (n[h] ?? 0) + 1;
    }
    return n.entries.reduce((a, b) => b.value > a.value ? b : a).key;
  }

  final all = [
    for (final e in groups.entries)
      (to: st.stops[e.key]?.name ?? e.key, ids: e.value, first: st.variants[e.value.first]!.headsign),
  ];
  // Loops in both directions can end at stops with the same name: tell them apart.
  return [
    for (final g in all)
      (
        to: g.first.isNotEmpty && all.any((o) => o.to == g.to && !identical(o.ids, g.ids)) ? '${g.to} (${g.first})' : g.to,
        variants: g.ids.toSet(),
        headsign: common(g.ids),
      ),
  ];
}
