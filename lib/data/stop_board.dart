// A physical stop's shared live and timetable board. Empty selected lines means all lines here.
import 'dart:async';

import '../core/athens_time.dart';
import '../core/city.dart';
import '../core/eta.dart';
import '../core/models.dart';
import '../core/motion.dart' show offlineHorizonS;
import '../core/nearby.dart';
import '../core/stop_arrivals.dart';
import '../core/stop_match.dart' show platformStopIds;
import '../l10n/l10n.dart';
import 'api.dart';
import 'live.dart';

/// Server rows first, then local rows for buses not already listed, soonest first.
/// Preserves local route metadata (`back`, `stopIndex`, `stopsLeft`, `headsign`, `variant`) when a
/// server row matches the same `line|vehicleId`.
List<Arrival> mergeArrivals(List<Arrival> server, List<Arrival> local) {
  final localByKey = <String, Arrival>{
    for (final a in local) '${a.line}|${a.vehicleId}': a,
  };
  final seen = <String>{};
  final out = <Arrival>[];
  for (final s in server) {
    final key = '${s.line}|${s.vehicleId}';
    if (!seen.add(key)) continue;
    final l = localByKey[key];
    out.add(
      l == null
          ? s
          : Arrival(
              line: s.line,
              vehicleId: s.vehicleId,
              etaS: s.etaS,
              stopsLeft: s.stopsLeft ?? l.stopsLeft,
              delayS: s.delayS ?? l.delayS,
              headsign: s.headsign.isNotEmpty ? s.headsign : l.headsign,
              variant: s.variant.isNotEmpty ? s.variant : l.variant,
              stopIndex: l.stopIndex,
              positionAt: s.positionAt,
              back: l.back,
              distanceM: s.distanceM ?? l.distanceM,
              lowS: s.lowS,
              highS: s.highS,
              waiting: s.waiting,
            ),
    );
  }
  for (final l in local) {
    if (seen.add('${l.line}|${l.vehicleId}')) out.add(l);
  }
  return out..sort((a, b) => a.etaS.compareTo(b.etaS));
}

class StopBoard {
  StopBoard(
    this.hub, {
    required this.name,
    required this.lat,
    required this.lon,
    required this.selected,
    this.stopId,
    this.knownLines = const [],
  }) : lines = selected.isEmpty ? knownLines : selected,
       resolvedStopId = stopId;

  final LiveHub hub;
  final String? stopId;
  final String name;
  final double lat, lon;
  final List<String> selected, knownLines;
  List<String> lines;
  final schedules = <String, Map<String, dynamic>>{};
  Map<String, LineLive> _nearby = {};
  List<String> _tileLines = const [];
  int? _tileCoverageAt;
  Map<String, LineLive> _savedNearby = {};
  final _savedLines = <String, LineLive>{};
  bool loaded = false;
  bool _resolvedLines = false;
  String? _scheduleDay;
  String? code;
  String? _codeFor;
  String? resolvedStopId;
  TripIndex? index;
  ServerStopBoard? server;

  Future<void> load({void Function()? onUpdate}) async {
    var notifyScheduled = false;
    var dirty = false;
    void notify() {
      if (onUpdate == null) return;
      dirty = true;
      if (notifyScheduled) return;
      notifyScheduled = true;
      scheduleMicrotask(() {
        notifyScheduled = false;
        if (dirty) {
          dirty = false;
          onUpdate();
        }
      });
    }

    final recoveries = hub.api.networkRecoveries;
    if (index == null && (!loaded || hub.api.net.value)) {
      await _resolve();
      notify();
    }
    final id = resolvedStopId ?? stopId;
    final serverFuture = id != null
        ? hub.api.stopBoard(id)
        : Future<ServerStopBoard?>.value(null);
    // Start independent tasks immediately; wait for server board before deciding on code & tile fan-out.
    final staticsFuture = hub.loadStatics(lines).then((_) => notify());
    final schedulesFuture = _loadSchedules(notify);
    server = await serverFuture;
    final serverSettledOnline =
        hub.api.net.value && server != null && !server!.pending;
    if (server?.code case final c? when c.isNotEmpty && id != null) {
      code = c;
      _codeFor = id;
    }
    final followUps = <Future<void>>[
      staticsFuture,
      schedulesFuture,
      if (id != null && id != _codeFor) _loadCode(id).then((_) => notify()),
      if (hub.api.city.service != Service.timetable && !serverSettledOnline)
        _loadPositions().then((_) => notify()),
    ];
    await Future.wait(followUps);
    // A tile or static request may establish connectivity after a warm cache
    // already returned its offline timetable in this refresh.
    if (hub.api.net.value && hub.api.networkRecoveries != recoveries) {
      await _loadSchedules(notify);
    }
    loaded = true;
    dirty = false;
    onUpdate?.call();
  }

  Future<void> _resolve() async {
    try {
      final ix = await hub.api.trips();
      index = ix;
      final k = stopIndexAt(ix, name, lat, lon, stopId: stopId);
      resolvedStopId = stopIdAt(ix, name, lat, lon, stopId: stopId) ?? stopId;
      if (k != null) {
        _resolvedLines = true;
        final served = linesOfStop(ix, k);
        lines = selected.isEmpty ? served : selected;
      } else if (stopId != null) {
        lines = knownLines;
      }
    } catch (_) {
      // Retain the saved or previously resolved membership until the index is available.
    }
  }

  /// Lines of this stop whose last live fetch failed and have no fresh server arrival.
  Set<String> get offlineLines {
    final liveServer = {for (final a in _serverArrivals(hub.nowS)) a.line};
    return {
      for (final l in lines)
        if (hub.offline.contains(l) && !liveServer.contains(l)) l,
    };
  }

  List<Arrival> _serverArrivals(int nowS, {bool estimate = false}) {
    final b = server;
    if (b == null) return const [];
    final out = <Arrival>[];
    for (final row in b.arrivals) {
      if (lines.isNotEmpty && !lines.contains(row.line)) continue;
      if (row.at < nowS - 60) continue;
      final a = row.toArrival(nowS, estimate: estimate);
      if (a != null) out.add(a);
    }
    return out;
  }

  Future<void> _loadCode(String id) async {
    // When the code is already on disk it is available even on the first offline load.
    if (loaded && !hub.api.net.value) return;
    try {
      code = await hub.api.publicStopCode(id);
      _codeFor = id;
    } catch (_) {
      if (hub.api.net.value) _codeFor = id;
    }
  }

  Future<void> _loadPositions() async {
    final rest = lines.where((l) => !hub.lives.containsKey(l)).toList();
    if (rest.isEmpty) return;
    final nearby = await hub.nearbyLives(lat, lon, rest);
    _nearby = nearby.live;
    _savedNearby = nearby.saved;
    _tileLines = rest;
    _tileCoverageAt = nearby.completeAt;
    if (!hub.api.net.value) {
      await Future.wait(
        rest.map((line) async {
          try {
            if (await hub.api.savedLive(line) case final saved?) {
              _savedLines[line] = saved;
            }
          } catch (_) {
            // A missing or unreadable cache does not affect the lines or their schedules.
          }
        }),
      );
    }
  }

  Future<void> _loadSchedules(void Function()? onUpdate) async {
    final now = _now;
    final day = _serviceDay(now);
    final early = athensWall(now).hour < 3;
    final calendarDay = athensDay(now);
    if (_scheduleDay != day) {
      schedules.clear();
      _scheduleDay = day;
    }
    for (var start = 0; start < lines.length; start += 6) {
      await Future.wait(
        lines.skip(start).take(6).map((line) async {
          final j = await hub.api.cachedSchedule(line);
          if (_scheduleDay != day || _serviceDay(_now) != day) return;
          if (j != null && j['expired'] != true) {
            final date = j['date'];
            if (date == null || date == day) {
              schedules[line] = early && date == null
                  ? _shiftEarlyRuns(j, dropLate: false, shiftDay: false)
                  : j;
            } else if (early && date == calendarDay) {
              // The backend serves the calendar day's schedule from 00:00; the
              // service day that still runs is the previous one. Keep its
              // remaining 24:xx runs when loaded, else use this calendar day's
              // runs shifted a day into the running service day's clock.
              schedules.putIfAbsent(
                line,
                () => _shiftEarlyRuns(j, dropLate: true, shiftDay: true),
              );
            } else if (!early || !schedules.containsKey(line)) {
              schedules.remove(line);
            }
          } else {
            schedules.remove(line);
          }
        }),
      );
      onUpdate?.call();
    }
  }

  bool get offline =>
      !hub.api.net.value ||
      (lines.isNotEmpty && lines.every(hub.offline.contains));

  /// The freshest Unix epoch timestamp (seconds) among this stop's server board and cached line snapshots.
  int? get dataAt {
    int? best;
    void take(int? t) {
      if (t != null && t > 0 && (best == null || t > best!)) best = t;
    }

    take(server?.updatedAt);
    for (final line in lines) {
      take(hub.lives[line]?.updatedAt);
      take(_nearby[line]?.updatedAt);
      take(_savedNearby[line]?.updatedAt);
      take(_savedLines[line]?.updatedAt);
    }
    return best;
  }

  /// An empty result only confirms the absence of an approaching GPS bus when
  /// every line has current coverage.
  bool get hasLiveCoverage => _knowsLines && lines.every(_hasLineCoverage);

  bool get hasArrivalCoverage =>
      _knowsLines &&
      _scheduleDay == _serviceDay(_now) &&
      lines.every(schedules.containsKey) &&
      (hub.api.city.service == Service.timetable
          ? lines.every(_hasPlatform)
          : hasLiveCoverage);

  bool get _knowsLines =>
      lines.isNotEmpty && (selected.isNotEmpty || _resolvedLines);

  bool _hasPlatform(String line) {
    final st = hub.statics[line];
    return st != null &&
        platformStopIds(st, name, lat, lon, stopId: resolvedStopId).isNotEmpty;
  }

  bool _hasLineCoverage(String line) {
    if (!hub.isLineLive(line) || !_hasPlatform(line)) return false;
    final serverAt =
        !offline && server != null && !server!.pending && server!.updatedAt > 0
        ? server!.updatedAt
        : null;
    final at =
        hub.lives[line]?.updatedAt ??
        (_tileLines.contains(line) ? _tileCoverageAt : null) ??
        serverAt;
    if (at == null) return false;
    final age = hub.nowS - at;
    return age >= 0 && age <= maxFixAgeS;
  }

  /// Foreground estimates are labelled. Background consumers use the live rows only.
  List<Arrival> get arrivals => _arrivals(includeEstimates: false);
  List<Arrival> get displayArrivals => _arrivals(includeEstimates: true);

  List<Arrival> _arrivals({required bool includeEstimates}) {
    final now = hub.nowS;
    final serverOffline = offline || (server?.fromCache ?? false);
    final serverRows = serverOffline
        ? (includeEstimates
              ? _serverArrivals(now, estimate: true)
              : const <Arrival>[])
        : _serverArrivals(now);
    final out = <Arrival>[];
    for (final line in lines) {
      final st = hub.statics[line];
      if (st == null) continue;
      final network = hub.api.net.value;
      final watched = hub.lives[line], nearby = _nearby[line];
      final live = hub.isLineLive(line) ? watched ?? nearby : null;
      var data = live;
      if (data == null && includeEstimates) {
        final saved = [
          ?watched,
          if (!network) ?nearby,
          ?_savedNearby[line],
          if (!network) ?_savedLines[line],
        ];
        for (final snapshot in saved) {
          if (data == null || snapshot.updatedAt > data.updatedAt) {
            data = snapshot;
          }
        }
      }
      if (data == null) continue;
      final estimate = live == null;
      final seen = <String>{};
      for (final id in platformStopIds(
        st,
        name,
        lat,
        lon,
        stopId: resolvedStopId,
      )) {
        for (final a in arrivalsAt(
          id,
          {line: st},
          {line: data},
          now,
          estimate: estimate,
        )) {
          final age = now - a.positionAt;
          if (age < 0 || (!estimate && age > maxFixAgeS)) continue;
          if (estimate && (a.etaS <= 0 || age + a.etaS > offlineHorizonS)) {
            continue;
          }
          if (seen.add(a.vehicleId)) out.add(a);
        }
      }
    }
    return mergeArrivals(serverRows, out);
  }

  List<PlannedStop> get planned => plannedAfter(arrivals);

  DateTime get _now =>
      DateTime.fromMillisecondsSinceEpoch(hub.nowS * 1000, isUtc: true);

  List<PlannedStop> plannedAfter(
    List<Arrival> arrivals, {
    List<MissedStop>? missed,
  }) {
    final now = _now;
    final wall = athensWall(now);
    final wallS = wall.hour * 3600 + wall.minute * 60 + wall.second;
    final timetable = hub.api.city.service == Service.timetable;
    return plannedStopArrivals(
      stopId: resolvedStopId,
      lines: lines,
      name: name,
      lat: lat,
      lon: lon,
      statics: hub.statics,
      schedules: _scheduleDay == _serviceDay(now) ? schedules : const {},
      live: arrivals,
      nowWallS: wall.hour < 3 ? wallS + 24 * 3600 : wallS,
      byStop: (line) => timetable || !_hasLineCoverage(line),
      returnLabel: l10n.stopReturn,
      missed: offline ? null : missed,
    );
  }

  // The Athens service day runs 03:00 to 03:00; before 03:00 the previous
  // calendar day's schedule still holds its remaining 24:xx runs.
  static String _serviceDay(DateTime utc) {
    final w = athensWall(utc);
    final d = DateTime.utc(w.year, w.month, w.day);
    if (w.hour < 3) {
      final p = d.subtract(const Duration(days: 1));
      return '${p.year}-${p.month.toString().padLeft(2, '0')}-${p.day.toString().padLeft(2, '0')}';
    }
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  // Fold a calendar-day timetable into the running 03:00 service day: its
  // runs before 03:00 become 24:xx-26:xx of the service day that started
  // before (and, when taken as the whole calendar day, later runs move a day
  // ahead too so the next morning stays visible).
  static Map<String, dynamic> _shiftEarlyRuns(
    Map<String, dynamic> j, {
    required bool dropLate,
    required bool shiftDay,
  }) {
    final rawDirs = j['directions'];
    if (rawDirs is! List) return j;
    final dirs = <Map<String, dynamic>>[];
    for (final d in rawDirs) {
      if (d is! Map) continue;
      final copy = Map<String, dynamic>.from(d);
      final rawDeps = d['departures'];
      if (rawDeps is List) {
        final deps = <Map<String, dynamic>>[];
        for (final x in rawDeps) {
          if (x is! Map) continue;
          final dep = Map<String, dynamic>.from(x);
          final t = dep['t'];
          if (t is String) {
            final p = t.split(':');
            final h = p.length >= 2 ? int.tryParse(p[0]) : null;
            if (h != null) {
              if (h >= 24) {
                if (dropLate) continue;
              } else if (h < 3 || shiftDay) {
                dep['t'] = '${h + 24}:${p[1]}';
              }
            }
          }
          deps.add(dep);
        }
        copy['departures'] = deps;
      }
      dirs.add(copy);
    }
    return {...j, 'directions': dirs};
  }
}
