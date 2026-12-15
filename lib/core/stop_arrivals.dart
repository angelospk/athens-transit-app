// The same timetable projection for the stop panel, favourites and home widget.
import 'eta.dart';
import 'models.dart';
import 'names.dart';
import 'stop_match.dart';
import 'nearby.dart';

typedef PlannedStop = ({String line, String head, List<int> etas});
typedef MissedStop = ({
  String line,
  String headsign,
  String t,
  ({String label, List<(double, double)> pts}) end,
});

List<PlannedStop> plannedStopArrivals({
  String? stopId,
  required Iterable<String> lines,
  required String name,
  required double lat,
  required double lon,
  required Map<String, LineStatic> statics,
  required Map<String, Map<String, dynamic>> schedules,
  required List<Arrival> live,
  required int nowWallS,
  required bool byStop,
  required String Function(String) returnLabel,
  List<MissedStop>? missed,
  int Function(String line, String head)? lastDelay,
}) {
  final by = <String, PlannedStop>{};
  for (final l in lines) {
    final j = schedules[l], st = statics[l];
    if (j == null || st == null || j['expired'] == true) continue;
    final ids = stopIdsNear(st, name, lat, lon, stopId: stopId).toSet();
    final best = <String, (String, int)>{};
    for (final e in st.variants.entries) {
      final i = e.value.stops.indexWhere(ids.contains);
      if (i < 0 || i == e.value.stops.length - 1) continue;
      final b = best[e.value.headsign];
      if (b == null || st.variants[b.$1]!.stops.length < e.value.stops.length) {
        best[e.value.headsign] = (e.key, i);
      }
    }
    final used = <Map<String, dynamic>>{};
    final byLength = best.entries.toList()
      ..sort(
        (a, b) => st.variants[b.value.$1]!.stops.length.compareTo(
          st.variants[a.value.$1]!.stops.length,
        ),
      );
    for (final MapEntry(key: h, value: (vid, i)) in byLength) {
      final dir = directionFor(j, st.variants[vid]!);
      if (dir == null || !used.add(dir)) continue;
      final deps = departuresFor(j, st.variants[vid]!)!;
      if (missed != null) {
        final end = st.stops[st.variants[vid]!.stops.last];
        for (final m in missedRuns(j, st, vid, i, nowWallS)) {
          if (end != null) {
            missed.add((
              line: l,
              headsign: h,
              t: m.atStop,
              end: (label: end.name, pts: [(end.lat, end.lon)]),
            ));
          }
        }
      }
      final after = live
          .where((a) => a.line == l && a.headsign == h)
          .fold<int?>(null, (m, a) => m == null || a.etaS > m ? a.etaS : m);
      final back = st.returnsTo(vid, i);
      final shown = back == null
          ? headsignTo(h).to
          : returnLabel(titleCase(back));
      final late = lastDelay?.call(l, h) ?? 0;
      final etas = plannedEtas(
        deps,
        st,
        vid,
        i,
        nowWallS - late,
        afterS: after,
        byStop: byStop,
      ).take(3);
      if (etas.isEmpty) continue;
      final key = '$l|${fold(shown)}';
      final had = by[key];
      by[key] = (
        line: l,
        head: shown,
        etas: ({...?had?.etas, ...etas}.toList()..sort()).take(3).toList(),
      );
    }
  }
  return by.values.toList()
    ..sort((a, b) => a.etas.first.compareTo(b.etas.first));
}
