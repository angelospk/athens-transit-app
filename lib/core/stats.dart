// Daily network statistics (athens-transit-rt docs/API.md "Daily statistics"), the "last day" figures.

import 'athens_time.dart';

const minLineHours =
    15.0; // vehicle-hours of speed samples before a line is ranked
const minLineTrips =
    20; // measured trips before a line is ranked by missed trips

int _i(Object? v) => (v as num?)?.toInt() ?? 0;
double _d(Object? v) => (v as num?)?.toDouble() ?? 0;
List<Map<String, dynamic>> _list(Object? v) => [
  for (final x in v as List? ?? const []) x as Map<String, dynamic>,
];

class HourStats {
  HourStats.fromJson(Map<String, dynamic> j)
    : h = _i(j['h']),
      fixes = _i(j['fixes']),
      vehicles = _i(j['vehicles']),
      lines = _i(j['lines']),
      distM = _d(j['dist_m']),
      timeS = _d(j['time_s']);
  final int h, fixes, vehicles, lines;
  final double distM, timeS;
}

class LineStats {
  LineStats.fromJson(Map<String, dynamic> j)
    : line = j['line'] as String,
      fixes = _i(j['fixes']),
      vehicles = _i(j['vehicles']),
      distM = _d(j['dist_m']),
      timeS = _d(j['time_s']);
  final String line;
  final int fixes, vehicles;
  final double distM, timeS;
}

class TripLine {
  TripLine.fromJson(Map<String, dynamic> j)
    : line = j['line'] as String,
      planned = _i(j['planned']),
      run = _i(j['run']),
      partial = _i(j['partial']),
      missed = _i(j['missed']),
      unmeasured = _i(j['unmeasured']),
      scheduleSource = j['schedule_source'] as String?;
  final String line;
  final int planned, run, partial, missed, unmeasured;
  final String? scheduleSource;
}

class TripStats {
  TripStats.fromJson(Map<String, dynamic> j)
    : gtfs = j['gtfs'] as String? ?? '',
      gtfsExpired = j['gtfs_expired'] == true,
      scheduleSource = j['schedule_source'] as String?,
      planned = _i(j['planned']),
      run = _i(j['run']),
      partial = _i(j['partial']),
      missed = _i(j['missed']),
      unmeasured = _i(j['unmeasured']),
      byLine = [for (final l in _list(j['by_line'])) TripLine.fromJson(l)];
  final String gtfs;
  final bool gtfsExpired;
  final String? scheduleSource;
  final int planned, run, partial, missed, unmeasured;
  final List<TripLine> byLine;

  /// The day used only a daily schedule or citybus timetables, or a mixed day with no GTFS lines:
  /// its expired-GTFS warning must not be shown.
  bool get expiredAgainstGtfs {
    if (!gtfsExpired) return false;
    final source = scheduleSource ?? 'gtfs';
    if (source == 'oasa_daily' || source == 'citybus_timetable') return false;
    if (source == 'mixed') {
      return byLine.any((l) => (l.scheduleSource ?? 'gtfs') == 'gtfs');
    }
    return true;
  }
}

/// How late a line's runs of the daily schedule left their first stop on one day (docs/API.md "Start delays").
/// [minutes]: `[floor(delay / 60), runs]` pairs, so several days add up.
class LineDelay {
  const LineDelay(this.line, this.runs, this.sumS, this.minutes);
  final String line;
  final int runs, sumS;
  final List<(int, int)> minutes;
}

bool _isInt(Object? v) => v is int;

/// The well-formed lines of a day's `start_delay`; none when the day has no such field. A line whose histogram
/// does not add up to its runs is dropped (its p90 would be made up), as on the web.
List<LineDelay> _delayLines(Object? j) {
  final by = j is Map ? j['by_line'] : null;
  if (by is! List) return const [];
  final out = <LineDelay>[];
  for (final l in by) {
    if (l is! Map || l['line'] is! String) continue;
    final runs = l['runs'], sum = l['sum_s'], mins = l['minutes'];
    if (!_isInt(runs) || runs <= 0 || !_isInt(sum) || mins is! List) continue;
    final pairs = <(int, int)>[];
    var ok = true;
    for (final m in mins) {
      if (m is List &&
          m.length >= 2 &&
          _isInt(m[0]) &&
          _isInt(m[1]) &&
          m[1] >= 0) {
        pairs.add((m[0] as int, m[1] as int));
      } else {
        ok = false;
        break;
      }
    }
    if (ok && pairs.fold(0, (s, p) => s + p.$2) == runs)
      out.add(LineDelay(l['line'] as String, runs, sum, pairs));
  }
  return out;
}

class DayStats {
  DayStats.fromJson(Map<String, dynamic> j)
    : date = j['date'] as String,
      tz = j['tz'] as String? ?? '',
      generatedAt = _i(j['generated_at']),
      firstFix = _i(j['first_fix']),
      lastFix = _i(j['last_fix']),
      fixes = _i(j['fixes']),
      vehicles = _i(j['vehicles']),
      lines = _i(j['lines']),
      hours = [for (final h in _list(j['hours'])) HourStats.fromJson(h)],
      byLine = [for (final l in _list(j['by_line'])) LineStats.fromJson(l)],
      trips = j['trips'] == null
          ? null
          : TripStats.fromJson(j['trips'] as Map<String, dynamic>),
      startDelay = _delayLines(j['start_delay']);
  final String date, tz;
  final int generatedAt, firstFix, lastFix, fixes, vehicles, lines;
  final List<HourStats> hours;
  final List<LineStats> byLine;
  final TripStats? trips;
  final List<LineDelay> startDelay; // empty on a day without the field (days before the backend measured it, citybus.gr cities)

  // Pooled: all metres over all seconds, never a mean of hourly means.
  double? get kmh {
    final dist = hours.fold(0.0, (s, h) => s + h.distM);
    final time = hours.fold(0.0, (s, h) => s + h.timeS);
    return time > 0 ? dist / time * 3.6 : null;
  }
}

typedef Ranked = ({String line, double kmh, int km, int hours});

// The n slowest and n fastest lines with enough samples; a line is never in both lists.
({List<Ranked> slow, List<Ranked> fast, int eligible}) ranking(
  DayStats d,
  int n, {
  double minHours = minLineHours,
}) {
  final all =
      <Ranked>[
        for (final l in d.byLine)
          if (l.timeS >= minHours * 3600)
            (
              line: l.line,
              kmh: l.distM / l.timeS * 3.6,
              km: (l.distM / 1000).round(),
              hours: (l.timeS / 3600).round(),
            ),
      ]..sort((a, b) {
        final c = a.kmh.compareTo(b.kmh);
        return c != 0 ? c : a.line.compareTo(b.line);
      });
  final k = n < all.length ~/ 2 ? n : all.length ~/ 2;
  final from = all.length - n > k ? all.length - n : k;
  return (
    slow: all.sublist(0, k),
    fast: all.sublist(from).reversed.toList(),
    eligible: all.length,
  );
}

typedef Worst = ({String line, int missed, int measured});
typedef TripShare = ({
  double share,
  int run,
  int measured,
  bool expired,
  String source,
  int gtfsLines,
  String gtfs,
  List<Worst> worst,
  int unseen,
});

// Share of the measured scheduled trips that ran, and the n lines with the largest share never seen.
// A line with no trip seen at all is counted in `unseen`, not ranked: it may not have run at all,
// or its timetable changed (an expired GTFS still lists it).
TripShare? tripShare(DayStats d, {int n = 5}) {
  final t = d.trips;
  final measured = t == null ? 0 : t.planned - t.unmeasured;
  if (t == null || measured <= 0) return null;
  final worst =
      <Worst>[
        for (final l in t.byLine)
          if (l.run + l.partial > 0 &&
              l.missed > 0 &&
              l.planned - l.unmeasured >= minLineTrips)
            (
              line: l.line,
              missed: l.missed,
              measured: l.planned - l.unmeasured,
            ),
      ]..sort((a, b) {
        final c = (b.missed / b.measured).compareTo(a.missed / a.measured);
        return c != 0 ? c : a.line.compareTo(b.line);
      });
  final unseen = t.byLine
      .where((l) => l.planned > l.unmeasured && l.run + l.partial == 0)
      .length;
  // The expired-GTFS warning holds only for the lines still planned from it.
  final source = t.scheduleSource ?? 'gtfs';
  final gtfsLines = source == 'oasa_daily'
      ? 0
      : t.byLine.where((l) => (l.scheduleSource ?? 'gtfs') == 'gtfs').length;
  return (
    share: t.run / measured,
    run: t.run,
    measured: measured,
    expired: t.expiredAgainstGtfs,
    source: source,
    gtfsLines: gtfsLines,
    gtfs: t.gtfs,
    worst: worst.take(n).toList(),
    unseen: unseen,
  );
}

// ---- Long-term: the stored days combined. Speeds are pooled (sum dist / sum time), never a mean of means.

const longDays = 28; // newest day files read for the long-term tab

double? _kmh(double distM, double timeS) =>
    timeS > 0 ? distM / timeS * 3.6 : null;

// The local hour of a unix time. The day files are always Athens time, so the tz field is not read.
int _athensHour(int unixS) =>
    athensWall(DateTime.fromMillisecondsSinceEpoch(unixS * 1000, isUtc: true))
        .hour;

// Hours the day is partial in: before its first fix or after its last (history started late,
// or the day's end is missing), and service hours (05:00-24:00) without a single fix (an outage).
// A citybus.gr city ([citybus]) runs its own hours (a day can start at 10:00 or end at 19:33 and be whole), so its
// day is partial only when the span between the first and the last fix is under 10 hours, or an hour from 05:00
// strictly between the first and the last fix has no fix.
List<int> gaps(DayStats d, {bool citybus = false}) {
  if (d.fixes == 0) return [for (final h in d.hours) h.h];
  final first = _athensHour(d.firstFix), last = _athensHour(d.lastFix);
  if (citybus) {
    final short = d.lastFix - d.firstFix < 10 * 3600;
    return [
      for (final h in d.hours)
        if ((short && (h.h < first || h.h > last)) ||
            (h.h >= 5 && h.h > first && h.h < last && h.fixes == 0))
          h.h,
    ];
  }
  return [
    for (final h in d.hours)
      if (h.h < first || h.h > last || (h.h >= 5 && h.fixes == 0)) h.h,
  ];
}

// A day without gaps; partial days are left out of every long-term figure.
bool complete(DayStats d, {bool citybus = false}) =>
    gaps(d, citybus: citybus).isEmpty;

// Saturday and Sunday, from the calendar date of the day file.
bool isWeekend(String date) =>
    DateTime.parse('${date}T12:00:00Z').weekday >= DateTime.saturday;

typedef ReliabilityPart = ({int missed, int measured});

/// The days a figure covers («29/11–26/12 · 24 πλήρεις μέρες»): Athens dates, and how many of them counted.
typedef ReliabilityWindow = ({String from, String to, int usedDays});
typedef LineReliabilityData = ({
  ReliabilityPart? weekday,
  ReliabilityPart? weekend,
  ReliabilityWindow? window,
});

/// The backend's `reliability.json` (Athens, version 1): each line's figures. Throws a [FormatException] for
/// another version or city, or a broken file, so the caller counts from the day files instead.
Map<String, LineReliabilityData> parseReliability(Object? body) {
  Never bad() => throw const FormatException('reliability: unknown format');
  bool count(Object? v) => v is int && v >= 0;
  if (body is! Map || body['version'] != 1 || body['city'] != 'athens') bad();
  final w = body['window'], lines = body['lines'];
  if (w is! Map || lines is! List) bad();
  final from = w['from'], to = w['to'], used = w['used_days'];
  if (from is! String || !_isoDayRe.hasMatch(from)) bad();
  if (to is! String || !_isoDayRe.hasMatch(to)) bad();
  if (used is! int || used < 0) bad();
  final window = (from: from, to: to, usedDays: used);
  ReliabilityPart? part(Object? p) {
    if (p == null) return null;
    if (p is! Map || !count(p['missed']) || !count(p['measured'])) bad();
    final missed = p['missed'] as int, measured = p['measured'] as int;
    if (measured == 0 || missed > measured) bad();
    return (missed: missed, measured: measured);
  }

  final out = <String, LineReliabilityData>{};
  for (final l in lines) {
    if (l is! Map) bad();
    final id = l['line'];
    if (id is! String) bad();
    out[id] = (
      weekday: part(l['weekday']),
      weekend: part(l['weekend']),
      window: window,
    );
  }
  return out;
}

final _isoDayRe = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// Missed scheduled runs for one line over complete OASA daily files ([days] oldest first), split by weekday
/// type: the same figures as the central file ([parseReliability]), counted on the phone.
/// A day is ignored when the whole day's measurement is unreliable. An expired GTFS feed does not matter:
/// a counted row was planned from the OASA daily timetable (schedule_source).
LineReliabilityData lineReliability(
  List<DayStats> days,
  String line, {
  int minMeasured = 20,
  bool citybus = false,
}) {
  var wdMissed = 0, wdMeasured = 0, weMissed = 0, weMeasured = 0, used = 0;
  for (final day in days) {
    if (!complete(day, citybus: citybus)) continue;
    final trips = day.trips;
    if (trips == null) continue;
    final totalMeasured = trips.planned - trips.unmeasured;
    if (totalMeasured <= 0 || trips.missed / totalMeasured > .25) continue;
    if (trips.byLine.any((x) => x.scheduleSource == 'oasa_daily')) used++;
    final row = trips.byLine.where((x) => x.line == line).firstOrNull;
    if (row == null ||
        row.scheduleSource != 'oasa_daily' ||
        row.unmeasured > 0 ||
        row.run + row.partial <= 0)
      continue;
    final measured = row.planned - row.unmeasured;
    if (measured <= 0 || row.missed > measured) continue;
    if (isWeekend(day.date)) {
      weMissed += row.missed;
      weMeasured += measured;
    } else {
      wdMissed += row.missed;
      wdMeasured += measured;
    }
  }
  return (
    weekday: wdMeasured >= minMeasured
        ? (missed: wdMissed, measured: wdMeasured)
        : null,
    weekend: weMeasured >= minMeasured
        ? (missed: weMissed, measured: weMeasured)
        : null,
    window: days.isEmpty
        ? null
        : (from: days.first.date, to: days.last.date, usedDays: used),
  );
}

typedef WorstOver = ({List<Worst> missed, List<Ranked> slow, int expiredDays});

// The worst lines over several days: the largest share of missed trips (summed per line, only on
// days the line was seen at all, as in tripShare) and the slowest pooled speed. expiredDays: days
// whose trips were measured against an expired timetable, so "missed" may be a changed timetable.
WorstOver worstOver(List<DayStats> days, {int n = 5}) {
  final missed = <String, int>{}, measured = <String, int>{};
  final dist = <String, double>{}, time = <String, double>{};
  var expired = 0;
  for (final d in days) {
    final t = d.trips;
    if (t != null && t.expiredAgainstGtfs) expired++;
    for (final l in t?.byLine ?? const <TripLine>[]) {
      if (l.run + l.partial == 0) continue;
      missed[l.line] = (missed[l.line] ?? 0) + l.missed;
      measured[l.line] = (measured[l.line] ?? 0) + l.planned - l.unmeasured;
    }
    for (final l in d.byLine) {
      dist[l.line] = (dist[l.line] ?? 0) + l.distM;
      time[l.line] = (time[l.line] ?? 0) + l.timeS;
    }
  }
  final worst =
      <Worst>[
        for (final e in missed.entries)
          if (e.value > 0 && measured[e.key]! >= minLineTrips)
            (line: e.key, missed: e.value, measured: measured[e.key]!),
      ]..sort((a, b) {
        final c = (b.missed / b.measured).compareTo(a.missed / a.measured);
        return c != 0 ? c : a.line.compareTo(b.line);
      });
  final slow =
      <Ranked>[
        for (final e in time.entries)
          if (e.value >= minLineHours * 3600)
            (
              line: e.key,
              kmh: dist[e.key]! / e.value * 3.6,
              km: (dist[e.key]! / 1000).round(),
              hours: (e.value / 3600).round(),
            ),
      ]..sort((a, b) {
        final c = a.kmh.compareTo(b.kmh);
        return c != 0 ? c : a.line.compareTo(b.line);
      });
  return (
    missed: worst.take(n).toList(),
    slow: slow.take(n).toList(),
    expiredDays: expired,
  );
}

const minDelayRuns =
    20; // measured runs in the period before a line is ranked by start delay

typedef SlowStart = ({String line, int runs, double meanS, int p90Min});

// The lines whose runs left latest on average over [days] (the web's slowLines, athens-transit-map#32). Mean =
// sum of sum_s / sum of runs. p90Min: 9 in 10 runs left less than this many minutes late, read from the days'
// minute histograms added up (the first minute whose running total reaches ceil(0.9 * runs), plus 1). Days
// without the field are skipped; `days` counts the ones with it. Ties: higher p90, then line id.
({List<SlowStart> rows, int days, int runs, int eligible}) slowStarts(
  List<DayStats> days, {
  int n = 5,
  int minRuns = minDelayRuns,
}) {
  final runs = <String, int>{}, sums = <String, int>{};
  final hist = <String, Map<int, int>>{};
  var measured = 0, total = 0;
  for (final d in days) {
    if (d.startDelay.isEmpty) continue;
    measured++;
    for (final l in d.startDelay) {
      runs[l.line] = (runs[l.line] ?? 0) + l.runs;
      sums[l.line] = (sums[l.line] ?? 0) + l.sumS;
      total += l.runs;
      final h = hist[l.line] ??= {};
      for (final (m, k) in l.minutes) {
        h[m] = (h[m] ?? 0) + k;
      }
    }
  }
  final all = <SlowStart>[];
  for (final e in runs.entries) {
    if (e.value < minRuns) continue;
    final need = (0.9 * e.value).ceil();
    var seen = 0, p90 = 0;
    for (final m in (hist[e.key]!.keys.toList()..sort())) {
      seen += hist[e.key]![m]!;
      if (seen >= need) {
        p90 = m + 1;
        break;
      }
    }
    all.add((
      line: e.key,
      runs: e.value,
      meanS: sums[e.key]! / e.value,
      p90Min: p90,
    ));
  }
  all.sort((a, b) {
    final c = b.meanS.compareTo(a.meanS);
    if (c != 0) return c;
    final p = b.p90Min.compareTo(a.p90Min);
    return p != 0 ? p : a.line.compareTo(b.line);
  });
  return (
    rows: all.take(n).toList(),
    days: measured,
    runs: total,
    eligible: all.length,
  );
}

typedef HourBand = ({int h, double? kmh, double? min, double? max, int n});

// Per local hour: pooled km/h over the days, the slowest and fastest day, and the days with a speed.
List<HourBand> hourBand(List<DayStats> days) => [
  for (var h = 0; h < 24; h++) _band(h, days),
];

HourBand _band(int h, List<DayStats> days) {
  var dist = 0.0, time = 0.0, n = 0;
  double? min, max;
  for (final d in days) {
    final x = d.hours[h];
    final v = _kmh(x.distM, x.timeS);
    if (v == null) continue;
    dist += x.distM;
    time += x.timeS;
    n++;
    if (min == null || v < min) min = v;
    if (max == null || v > max) max = v;
  }
  return (h: h, kmh: _kmh(dist, time), min: min, max: max, n: n);
}

typedef TypeHour = ({int h, double? vehicles, double? kmh});
typedef DayType = ({int days, double? kmh, List<TypeHour> hours});

// Weekdays and weekend apart: vehicles per hour as a plain mean of the days (a count), speed pooled.
({DayType weekday, DayType weekend}) byDayType(List<DayStats> days) {
  DayType group(List<DayStats> ds) => (
    days: ds.length,
    kmh: _kmh(
      ds.fold(0.0, (s, d) => s + d.hours.fold(0.0, (t, x) => t + x.distM)),
      ds.fold(0.0, (s, d) => s + d.hours.fold(0.0, (t, x) => t + x.timeS)),
    ),
    hours: [
      for (var h = 0; h < 24; h++)
        (
          h: h,
          vehicles: ds.isEmpty
              ? null
              : ds.fold(0, (s, d) => s + d.hours[h].vehicles) / ds.length,
          kmh: _kmh(
            ds.fold(0.0, (s, d) => s + d.hours[h].distM),
            ds.fold(0.0, (s, d) => s + d.hours[h].timeS),
          ),
        ),
    ],
  );
  return (
    weekday: group([
      for (final d in days)
        if (!isWeekend(d.date)) d,
    ]),
    weekend: group([
      for (final d in days)
        if (isWeekend(d.date)) d,
    ]),
  );
}

typedef Trend = ({String line, double kmh, double base, double change});

// The newest day's lines against the earlier days of the same type (weekday or weekend), pooled.
// Both sides need minHours of speed samples. null: fewer than 2 earlier days of that type.
({
  String date,
  bool weekend,
  int baseDays,
  int eligible,
  List<Trend> slower,
  List<Trend> faster,
})?
lineTrends(List<DayStats> days, int n, {double minHours = minLineHours}) {
  final sorted = [...days]..sort((a, b) => a.date.compareTo(b.date));
  if (sorted.isEmpty) return null;
  final latest = sorted.last;
  final weekend = isWeekend(latest.date);
  final base = [
    for (final d in sorted.take(sorted.length - 1))
      if (isWeekend(d.date) == weekend) d,
  ];
  if (base.length < 2) return null;
  final sums = <String, ({double dist, double time})>{};
  for (final d in base) {
    for (final l in d.byLine) {
      final s = sums[l.line] ?? (dist: 0.0, time: 0.0);
      sums[l.line] = (dist: s.dist + l.distM, time: s.time + l.timeS);
    }
  }
  final all = <Trend>[];
  for (final l in latest.byLine) {
    final s = sums[l.line];
    if (s == null ||
        l.timeS < minHours * 3600 ||
        s.time < minHours * 3600 ||
        s.dist <= 0)
      continue;
    final now = l.distM / l.timeS * 3.6, was = s.dist / s.time * 3.6;
    all.add((line: l.line, kmh: now, base: was, change: now / was - 1));
  }
  int byChange(Trend a, Trend b, {required bool up}) {
    final c = up ? b.change.compareTo(a.change) : a.change.compareTo(b.change);
    return c != 0 ? c : a.line.compareTo(b.line);
  }

  final slower = [
    for (final t in all)
      if (t.change < 0) t,
  ]..sort((a, b) => byChange(a, b, up: false));
  final faster = [
    for (final t in all)
      if (t.change > 0) t,
  ]..sort((a, b) => byChange(a, b, up: true));
  return (
    date: latest.date,
    weekend: weekend,
    baseDays: base.length,
    eligible: all.length,
    slower: slower.take(n).toList(),
    faster: faster.take(n).toList(),
  );
}

/// A copy of a day file with [prefix] cut from the front of every `line` id («pat:101» -> «101»), at any depth
/// (by_line, headways, origin_otp, frequency, trips). Other values are kept as they are.
Object? stripLinePrefix(Object? j, String prefix) {
  if (j is List) return [for (final x in j) stripLinePrefix(x, prefix)];
  if (j is! Map) return j;
  return <String, dynamic>{
    for (final e in j.entries)
      '${e.key}':
          e.key == 'line' &&
              e.value is String &&
              (e.value as String).startsWith(prefix)
          ? (e.value as String).substring(prefix.length)
          : stripLinePrefix(e.value, prefix),
  };
}

bool _num(Object? v) => v is num && v.isFinite && v >= 0;

// A day file as docs/API.md describes it, and the day that was asked for. The zone is always
// Europe/Athens: gaps() reads the local hour without a timezone database.
bool validDay(Map<String, dynamic> j, String date) {
  if (j['version'] != 1 || j['date'] != date || j['tz'] != 'Europe/Athens')
    return false;
  if (![j['first_fix'], j['last_fix'], j['fixes']].every(_num)) return false;
  final hours = j['hours'], byLine = j['by_line'];
  if (hours is! List || hours.length != 24 || byLine is! List) return false;
  for (var i = 0; i < 24; i++) {
    final h = hours[i];
    if (h is! Map<String, dynamic> || h['h'] != i) return false;
    if (![h['fixes'], h['vehicles'], h['dist_m'], h['time_s']].every(_num))
      return false;
  }
  for (final l in byLine) {
    if (l is! Map<String, dynamic> || l['line'] is! String) return false;
    if (![l['dist_m'], l['time_s']].every(_num)) return false;
  }
  return true;
}
