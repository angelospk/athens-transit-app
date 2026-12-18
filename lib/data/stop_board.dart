// A physical stop's shared live and timetable board. Empty selected lines means all lines here.
import '../core/athens_time.dart';
import '../core/city.dart';
import '../core/eta.dart';
import '../core/models.dart';
import '../core/motion.dart' show offlineHorizonS;
import '../core/nearby.dart';
import '../core/stop_arrivals.dart';
import '../core/stop_match.dart' show platformStopIds;
import '../l10n/l10n.dart';
import 'live.dart';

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

  Future<void> load({void Function()? onUpdate}) async {
    final recoveries = hub.api.networkRecoveries;
    if (index == null && (!loaded || hub.api.net.value)) {
      await _resolve();
      onUpdate?.call();
    }
    await Future.wait([
      if (resolvedStopId case final id? when id != _codeFor)
        _loadCode(id).then((_) => onUpdate?.call()),
      hub.loadStatics(lines).then((_) => onUpdate?.call()),
      if (hub.api.city.service != Service.timetable)
        _loadPositions().then((_) => onUpdate?.call()),
      _loadSchedules(onUpdate),
    ]);
    // A tile or static request may establish connectivity after a warm cache
    // already returned its offline timetable in this refresh.
    if (hub.api.net.value && hub.api.networkRecoveries != recoveries) {
      await _loadSchedules(onUpdate);
    }
    loaded = true;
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
    final day = athensDay(_now);
    if (_scheduleDay != day) {
      schedules.clear();
      _scheduleDay = day;
    }
    for (var start = 0; start < lines.length; start += 6) {
      await Future.wait(
        lines.skip(start).take(6).map((line) async {
          final j = await hub.api.cachedSchedule(line);
          if (_scheduleDay != day || athensDay(_now) != day) return;
          if (j != null &&
              j['expired'] != true &&
              (j['date'] == null || j['date'] == day)) {
            schedules[line] = j;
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

  /// An empty result only confirms the absence of an approaching GPS bus when
  /// every line has current coverage.
  bool get hasLiveCoverage => _knowsLines && lines.every(_hasLineCoverage);

  bool get hasArrivalCoverage =>
      _knowsLines &&
      _scheduleDay == athensDay(_now) &&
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
    final at =
        hub.lives[line]?.updatedAt ??
        (_tileLines.contains(line) ? _tileCoverageAt : null);
    if (at == null) return false;
    final age = hub.nowS - at;
    return age >= 0 && age <= maxFixAgeS;
  }

  /// Foreground estimates are labelled. Background consumers use the live rows only.
  List<Arrival> get arrivals => _arrivals(includeEstimates: false);
  List<Arrival> get displayArrivals => _arrivals(includeEstimates: true);

  List<Arrival> _arrivals({required bool includeEstimates}) {
    final now = hub.nowS;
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
    return out..sort((a, b) => a.etaS.compareTo(b.etaS));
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
    final timetable = hub.api.city.service == Service.timetable;
    return plannedStopArrivals(
      stopId: resolvedStopId,
      lines: lines,
      name: name,
      lat: lat,
      lon: lon,
      statics: hub.statics,
      schedules: _scheduleDay == athensDay(now) ? schedules : const {},
      live: arrivals,
      nowWallS: wall.hour * 3600 + wall.minute * 60 + wall.second,
      byStop: (line) => timetable || !_hasLineCoverage(line),
      returnLabel: l10n.stopReturn,
      missed: offline ? null : missed,
    );
  }
}
