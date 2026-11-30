// The line card's quality pill, as the web (athens-transit-map src/lib/quality.ts; agreed design in
// staseis-rt docs/QUALITY.md, «What the user sees»): one day's stats of the line on a 3-bar meter.
// A frequent direction: the wait at the stop and how even its buses ran (`headways`, cv_h). A sparse
// line: its share of runs that left the start on time (`origin_otp`). Yesterday's day file, or the day
// before while yesterday's is not written yet. No data, no pill.

import '../l10n/l10n.dart';
import 'nearby.dart' show fold;

/// Lit bars: 3 normal (green), 2 a little worse (yellow), 1 much worse (red).
typedef Level = int;

const minOtpRuns = 5; // measured runs of a line before its on-time share is shown

enum QualityKind { wait, otp }

class LineQuality {
  final QualityKind kind;
  final Level level;
  final String value; // «~4½′» (the wait) or «7» (runs on time out of 10)
  final String? usual; // the even-service wait «~3′» when the level is below 3; wait only
  final double raw; // the number the 7-day chart draws: wait_min (wait) or the on-time share 0..1 (otp)
  // What the day's detail reads: the direction's `headways` row and the day's from_h/to_h (wait), the line's
  // `origin_otp` row and the day's early_s/late_s (otp).
  final Map<String, dynamic>? row, limits;
  final int? fromH, toH;
  const LineQuality(this.kind, this.level, this.value, {this.usual, this.raw = 0, this.row, this.limits, this.fromH, this.toH});
}

/// Minutes to the nearest half: «4½», «7», «½».
String halfMin(double m) {
  final h = (m * 2).round() / 2, w = h.floor();
  return h == w ? '$w' : w == 0 ? '½' : '$w½';
}

Level waitLevel(double cvH) => cvH <= 0.39 ? 3 : cvH <= 0.74 ? 2 : 1;

Level otpLevel(double share) {
  final pct = (share * 100 + 1e-9).floor(); // whole percent rounded down, as the backend's band
  return pct >= 80 ? 3 : pct >= 70 ? 2 : 1;
}

double? _num(Object? v) => v is num && v.isFinite && v >= 0 ? v.toDouble() : null;

int? _hour(Object? v) => v is num && v.isFinite && v >= 0 && v <= 24 ? v.toInt() : null;

List<Map<String, dynamic>> _byLine(Object? section) => section is Map && section['by_line'] is List
    ? [for (final x in section['by_line'] as List) if (x is Map<String, dynamic>) x]
    : const [];

/// The pill for [line] (the stats id: «040») in [dir] (the stats direction; null when not known) from a
/// day file; null when that day has nothing to show for it.
LineQuality? lineQuality(Map<String, dynamic>? day, String line, int? dir) {
  if (day == null) return null;
  if (dir != null) {
    final h = _byLine(day['headways']).where((x) => x['line'] == line && x['dir'] == dir).firstOrNull;
    final cv = _num(h?['cv_h']), wait = _num(h?['wait_min']), mean = _num(h?['mean_headway_s']);
    if (cv != null && wait != null && mean != null) {
      final level = waitLevel(cv);
      final hw = day['headways'] as Map;
      return LineQuality(QualityKind.wait, level, '~${halfMin(wait)}′',
          usual: level == 3 ? null : '~${halfMin(mean / 2 / 60)}′', raw: wait, row: h, fromH: _hour(hw['from_h']), toH: _hour(hw['to_h']));
    }
  }
  final o = _byLine(day['origin_otp']).where((x) => x['line'] == line).firstOrNull;
  final measured = _num(o?['measured']), share = _num(o?['share']);
  if (measured != null && measured >= minOtpRuns && share != null && share <= 1) {
    final og = day['origin_otp'] as Map;
    return LineQuality(QualityKind.otp, otpLevel(share), '${(share * 10).round()}', raw: share, row: o, limits: {'early_s': og['early_s'], 'late_s': og['late_s']});
  }
  return null;
}

/// [n] dates ending at [end] («2026-11-03»), oldest first.
List<String> lastDates(String end, int n) {
  final t = DateTime.parse('${end}T12:00:00Z');
  return [for (var i = 0; i < n; i++) t.subtract(Duration(days: n - 1 - i)).toIso8601String().substring(0, 10)];
}

/// One day of the 7-day chart: the wait in minutes or the on-time share 0..1, and its level.
typedef DayBar = ({String date, double value, int level});

/// A bar per day for [line] in [dir]; a day with no file, nothing for the line, or the other [kind] is null.
List<DayBar?> dayBars(List<(String, Map<String, dynamic>?)> days, QualityKind kind, String line, int? dir) => [
      for (final (date, day) in days)
        if (lineQuality(day, line, dir) case final q? when q.kind == kind) (date: date, value: q.raw, level: q.level) else null,
    ];

// Minutes of [s] seconds with one decimal when not whole: «5», «1,5» (Greek) / «1.5».
String _minutes(double s, AppLocalizations t) {
  final m = (s / 6).round() / 10;
  final x = m == m.truncate() ? '${m.truncate()}' : '$m';
  return t.localeName == 'el' ? x.replaceAll('.', ',') : x;
}

/// The on-time window of `origin_otp` as a phrase: «από 1′ νωρίτερα έως 5′ αργότερα». An old day file has
/// neither limit: from the scheduled time to 5 minutes after.
String onTimeWindow(Map<String, dynamic>? limits, [AppLocalizations? t]) {
  final l = t ?? l10n;
  final late = _num(limits?['late_s']), early = _num(limits?['early_s']);
  final lateS = late ?? 300.0, earlyS = early ?? 0;
  return earlyS > 0 ? l.qualityWindowEarly(_minutes(earlyS, l), _minutes(lateS, l)) : l.qualityWindowOnTime(_minutes(lateS, l));
}

final _day = RegExp(r'\s*-\s*(δευτερα|τριτη|τεταρτη|πεμπτη|παρασκευη|σαββατο|κυριακη)\s*$');

// "ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ(ΠΡΟΣΩΡΙΝΗ ΛΟΓΩ ΕΡΓΩΝ)" → "συνταγμα": the part after the last dash, no brackets,
// accents or spaces. Days at the end of an OASTH variant are left out unless the day is the only place.
String _endOf(String headsign) {
  var s = fold(headsign.replaceAll(RegExp(r'\([^)]*\)'), ''));
  for (var m = _day.firstMatch(s); m != null && s.substring(0, m.start).contains('-'); m = _day.firstMatch(s)) {
    s = s.substring(0, m.start);
  }
  return s.substring(s.lastIndexOf('-') + 1).replaceAll(RegExp(r'\s+'), '');
}

/// The timetable direction (`/v1/lines/{id}/schedule` directions) going where [headsign] goes: the same
/// last place, else the one direction whose name contains it or is in it; a timetable of one direction
/// is every variant's. Its `direction` number, or null.
int? matchDirection(List<Map<String, dynamic>> dirs, String headsign) {
  final a = _endOf(headsign);
  final ends = [for (final d in dirs) _endOf(d['headsign'] as String? ?? '')];
  Map<String, dynamic>? hit;
  if (a.isNotEmpty) {
    final exact = [for (var i = 0; i < dirs.length; i++) if (ends[i] == a) dirs[i]];
    final part = [for (var i = 0; i < dirs.length; i++) if (ends[i].isNotEmpty && (a.contains(ends[i]) || ends[i].contains(a))) dirs[i]];
    hit = exact.firstOrNull ?? (part.length == 1 ? part.first : null);
  }
  hit ??= dirs.length == 1 ? dirs.first : null;
  final d = hit?['direction'];
  return d is num ? d.toInt() : null;
}
