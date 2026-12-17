// «Γυρνάς σπίτι»: from where the user is to the «Σπίτι» place. The direct lines home (the planner's
// search), where to board each, and the last run of each past that stop today. Sorted, the first one
// is when the options start to vanish («το πρώτο από τα τελευταία»).

import 'eta.dart';
import 'last_bus.dart' show scheduleMomentUtc;
import 'geo.dart';
import 'models.dart';
import 'trip.dart';

typedef HomeBoard = ({String line, String variant, int i, String stop, Pt at, double min, String? stopId});

/// The direct ways home from [from]: per line its quickest variant and the stop to board at, best
/// first, at most [max].
List<HomeBoard> homeBoards(TripIndex ix, Pt from, Pt home, {Set<String>? known, int max = 4}) => [
      for (final l in findTrips(ix, [from], [home], walkM, known).take(max))
        if (l.variants.isNotEmpty)
          () {
            final v = l.variants.reduce((a, b) => b.min < a.min ? b : a);
            final s = ix.s[v.from];
            final id = v.from < ix.ids.length && ix.ids[v.from].isNotEmpty ? ix.ids[v.from] : null;
            return (line: l.line, variant: v.id, i: v.i, stop: s.$1, at: (s.$2, s.$3), min: l.min, stopId: id);
          }(),
    ];

/// [atS]: seconds after the midnight of the schedule's day (past 24 h after it); [at]: the same as a moment.
typedef HomeLast = ({String line, String stop, int atS, DateTime at});

/// The last run of each way home, when it passes the boarding stop; the earliest first. A line without
/// a timetable is left out. Each run counts from the midnight of its own schedule's day
/// ([scheduleMomentUtc]): a copy cached over midnight is yesterday's, the backend's new day turns at 00:00.
List<HomeLast> lastHome(List<HomeBoard> boards, Map<String, Map<String, dynamic>> schedules, Map<String, LineStatic> statics,
    {required DateTime now}) {
  final out = <HomeLast>[];
  for (final b in boards) {
    final j = schedules[b.line], st = statics[b.line];
    if (j == null || st == null) continue;
    final r = lastRun(j, st, b.variant, b.i);
    if (r != null) out.add((line: b.line, stop: b.stop, atS: r.atStopS, at: scheduleMomentUtc(j, r.atStopS, now)));
  }
  return out..sort((a, b) => a.at.compareTo(b.at));
}
