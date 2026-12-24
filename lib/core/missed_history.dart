import 'athens_time.dart';
import 'stats.dart';

/// A future departure that was not seen on at least four of the five usable days.
class MissedDeparture {
  const MissedDeparture({required this.direction, required this.time});

  final int direction;
  final String time;

  @override
  bool operator ==(Object other) => other is MissedDeparture && other.direction == direction && other.time == time;

  @override
  int get hashCode => Object.hash(direction, time);
}

int _number(Object? value) => value is num ? value.toInt() : 0;

String? _date(Object? value) => value is String && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value) ? value : null;

int? _minute(Object? value) {
  if (value is! String) return null;
  final p = value.split(':');
  if (p.length < 2) return null;
  final h = int.tryParse(p[0]);
  final m = int.tryParse(p[1]);
  if (h == null || m == null || h < 0 || h >= 24 || m < 0 || m >= 60) return null;
  return h * 60 + m;
}

String _clock(int minute) => '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';

Map<String, dynamic>? _lineTrip(Map<String, dynamic> day, String line) {
  final trips = day['trips'];
  final byLine = trips is Map ? trips['by_line'] : null;
  if (byLine is! List) return null;
  for (final item in byLine) {
    if (item is Map && item['line'] == line) return item.cast<String, dynamic>();
  }
  return null;
}

bool _usable(Map<String, dynamic> day, String date, String line) {
  if (!validDay(day, date)) return false;
  try {
    if (!complete(DayStats.fromJson(day))) return false;
  } catch (_) {
    return false;
  }
  final trips = day['trips'];
  if (trips is! Map) return false;
  final denominator = _number(trips['planned']) - _number(trips['unmeasured']);
  if (denominator <= 0 || _number(trips['missed']) / denominator > .25) return false;
  final lineTrip = _lineTrip(day, line);
  if (lineTrip == null || lineTrip['schedule_source'] != 'oasa_daily') return false;
  return _number(lineTrip['run']) + _number(lineTrip['partial']) > 0 && _number(lineTrip['unmeasured']) == 0;
}

int usableMissedHistoryDays({required Iterable<Map<String, dynamic>> dayFiles, required String line, required DateTime now}) {
  final today = athensDay(now.toUtc());
  return dayFiles.where((day) {
    final date = _date(day['date']);
    if (date == null || date.compareTo(today) >= 0) return false;
    final parsed = DateTime.tryParse('${date}T12:00:00Z');
    return parsed != null && parsed.weekday <= DateTime.friday && _usable(day, date, line);
  }).length;
}

/// Finds repeated departures from the five newest usable Monday-Friday day files.
/// [dayFiles] may contain up to ten candidate files, newest or oldest in any order.
/// [now] is an instant in UTC. The returned times are Athens wall-clock `HH:MM` values.
List<MissedDeparture> missedHistory({
  required Iterable<Map<String, dynamic>> dayFiles,
  required String line,
  required Map<String, dynamic> schedule,
  required DateTime now,
}) {
  final wall = athensWall(now.toUtc());
  if (wall.weekday > DateTime.friday || schedule['source'] != 'oasa-daily' || schedule['expired'] == true) return const [];
  final today = athensDay(now.toUtc());
  final candidates = <(String, Map<String, dynamic>)>[];
  for (final day in dayFiles) {
    final date = _date(day['date']);
    if (date == null || date.compareTo(today) >= 0) continue;
    final parsed = DateTime.tryParse('${date}T12:00:00Z');
    if (parsed == null || parsed.weekday > DateTime.friday || !_usable(day, date, line)) continue;
    candidates.add((date, day));
  }
  candidates.sort((a, b) => b.$1.compareTo(a.$1));
  if (candidates.length < 5) return const [];
  final days = candidates.take(5).map((e) => e.$2).toList();

  final missedDays = <(int, int), int>{};
  for (final day in days) {
    final seenThisDay = <(int, int)>{};
    final lineTrip = _lineTrip(day, line);
    final entries = lineTrip?['missed_trips'];
    if (entries is! List) continue;
    for (final entry in entries) {
      if (entry is! String) continue;
      final p = entry.trim().split(RegExp(r'\s+'));
      if (p.length != 2) continue;
      final direction = p[0] == 'go' ? 0 : p[0] == 'come' ? 1 : -1;
      final minute = _minute(p[1]);
      if (direction < 0 || minute == null || !seenThisDay.add((direction, minute))) continue;
    }
    for (final key in seenThisDay) missedDays[key] = (missedDays[key] ?? 0) + 1;
  }

  final out = <MissedDeparture>{};
  final nowMinute = wall.hour * 60 + wall.minute;
  final directions = schedule['directions'];
  if (directions is! List) return const [];
  for (final rawDirection in directions) {
    if (rawDirection is! Map) continue;
    final direction = rawDirection['direction'];
    if (direction is! int || direction < 0 || direction > 1) continue;
    final departures = rawDirection['departures'];
    if (departures is! List) continue;
    for (final rawDeparture in departures) {
      if (rawDeparture is! Map || rawDeparture['seen'] != null) continue;
      final minute = _minute(rawDeparture['t']);
      if (minute == null || minute <= nowMinute || (missedDays[(direction, minute)] ?? 0) < 4) continue;
      out.add(MissedDeparture(direction: direction, time: _clock(minute)));
    }
  }
  final sorted = out.toList()..sort((a, b) => a.time.compareTo(b.time));
  return sorted;
}
