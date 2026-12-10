// A line's stops, folded: the first and the last stop, and a few around the stop that matters (the
// rider's, else the one the card came from, else the front bus), with the runs between them as one
// «⋯ N στάσεις» row that opens them. A long line fits on the screen without scrolling end to end.

/// One row: a stop (its index) or a fold of the stops [from]..[to] (inclusive).
typedef StopRow = ({int? stop, int from, int to});

/// The rows of a line of [n] stops around [focus]: [before] stops before it and [after] after it,
/// with the first and the last, and [keep] (the stops around each bus: UX v2 2C). A fold of a single stop shows
/// that stop. A short line shows all.
List<StopRow> stopWindow(int n, {int? focus, int before = 2, int after = 4, int all = 12, Set<int> keep = const {}}) {
  if (n <= all) return [for (var i = 0; i < n; i++) (stop: i, from: i, to: i)];
  final f = (focus ?? 0).clamp(0, n - 1);
  final shown = <int>{0, n - 1, for (var i = f - before; i <= f + after; i++) if (i >= 0 && i < n) i, for (final k in keep) if (k >= 0 && k < n) k};
  final out = <StopRow>[];
  var i = 0;
  while (i < n) {
    if (shown.contains(i)) {
      out.add((stop: i, from: i, to: i));
      i++;
      continue;
    }
    var j = i;
    while (j + 1 < n && !shown.contains(j + 1)) {
      j++;
    }
    out.add(j == i ? (stop: i, from: i, to: i) : (stop: null, from: i, to: j));
    i = j + 1;
  }
  return out;
}
