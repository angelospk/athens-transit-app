// #59: what works without a network. The user's lines (starred, on saved stops, in alerts) are saved once
// a day: the line's static file (stops, shapes), the stop index, and 8 days of timetables (today..+7, as
// far as the backend serves). Small: about 8 KB a timetable day, so it runs on any network. A new GTFS
// reaches the disk with the next day's run (the static files also refresh behind every read).

import 'dart:convert';

import '../core/athens_time.dart';
import 'api.dart';
import 'store.dart';

const packDays = 8;
const maxRecentOfflineLines = 10;

/// Recently visited lines (and lines serving recently visited stops) from search history.
List<String> _recentLines(AppStore s) {
  final out = <String>[];
  final seen = <String>{};
  void add(String line) {
    if (line.isNotEmpty && seen.add(line) && out.length < maxRecentOfflineLines) {
      out.add(line);
    }
  }

  try {
    final raw = s.prefs.getString('search.recent.${s.city.id}');
    if (raw == null) return out;
    final decoded = jsonDecode(raw);
    if (decoded is! List) return out;
    for (final item in decoded) {
      if (item is! Map) continue;
      final kind = item['k'];
      if (kind == 'line') {
        final line = item['l'];
        if (line is String) add(line);
      } else if (kind == 'stop') {
        final lines = item['ls'];
        if (lines is List) {
          for (final l in lines) {
            if (l is String) add(l);
          }
        }
      }
      if (out.length >= maxRecentOfflineLines) break;
    }
  } catch (_) {/* ignore unreadable history */}
  return out;
}

/// The lines to keep: starred, on saved stops, in alerts, and recently visited lines/stops.
Set<String> offlineLines(AppStore s) => {
      ...s.myLines,
      for (final f in s.favs) ...f.lines,
      for (final r in s.rules)
        if (r.city == s.city.id) r.line,
      ..._recentLines(s),
    };

bool _busy = false;
int _epoch = 0; // «Διαγραφή όλων» moves it on: a run in progress stops before its next line

/// «Διαγραφή όλων»: a run in progress saves nothing more, and a queued one is dropped.
void cancelOfflinePack() {
  _epoch++;
  _pending = null;
}
({Api api, Set<String> lines, String cityId})? _pending; // asked while one ran: the latest, run after it

/// Saves [lines] for offline use. false: nothing to do (done today for these lines) or no network.
Future<bool> prefetchOffline(Api api, Set<String> lines, {required String cityId}) async {
  if (_busy) {
    _pending = (api: api, lines: lines, cityId: cityId);
    return false;
  }
  _busy = true;
  try {
    return await _prefetch(api, lines, cityId);
  } finally {
    _busy = false;
    if (_pending case final p?) {
      _pending = null;
      prefetchOffline(p.api, p.lines, cityId: p.cityId).ignore();
    }
  }
}

Future<bool> _prefetch(Api api, Set<String> lines, String cityId) async {
  final w = athensWall(DateTime.now().toUtc());
  final today = athensDay(DateTime.now().toUtc());
  // Days gone by: their timetables are no use.
  for (final k in await api.savedKeys('sched_')) {
    final d = k.substring(k.length - 10);
    if (d.compareTo(today) < 0) await api.removeSaved(k);
  }
  if (lines.isEmpty) return false;
  final mark = await api.readSaved('offline_pack');
  final done = mark is Map && mark['day'] == today && mark['city'] == cityId ? {...(mark['lines'] as List? ?? const []).cast<String>()} : <String>{};
  final todo = lines.difference(done);
  if (todo.isEmpty) return false;
  // Calendar days from the Athens date (not 24-hour steps, which skip a day across a clock change).
  // A citybus.gr city's backend answers today's timetable whatever `?date=` asks (app#61): today only.
  final days = [for (var i = 0; i < (api.city.citybus ? 1 : packDays); i++) athensDay(DateTime.utc(w.year, w.month, w.day + i, 12))];
  try {
    await api.trips(); // the stop index: every stop and its lines
  } catch (_) {
    return false; // no network: the next start tries again
  }
  final ok = <String>{};
  final epoch = _epoch;
  for (final l in todo) {
    if (epoch != _epoch) return false;
    try {
      await api.saveLineStatic(l);
      for (final d in days) {
        await api.lineSchedule(l, date: d);
      }
      ok.add(l);
    } catch (_) {/* this line next time */}
  }
  if (epoch != _epoch) return false;
  await api.writeSaved('offline_pack', {'day': today, 'city': cityId, 'lines': [...done, ...ok]});
  return ok.isNotEmpty;
}
