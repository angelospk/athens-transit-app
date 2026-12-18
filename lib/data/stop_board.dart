// A physical stop's shared live and timetable board. Empty selected lines means all lines here.
import '../core/athens_time.dart';
import '../core/city.dart';
import '../core/eta.dart';
import '../core/models.dart';
import '../core/nearby.dart';
import '../core/stop_arrivals.dart';
import '../l10n/l10n.dart';
import 'api.dart';
import 'live.dart';

/// Server rows first, then local rows for buses not already listed, soonest first.
List<Arrival> mergeArrivals(List<Arrival> server, List<Arrival> local) {
  final seen = <String>{};
  final out = <Arrival>[];
  for (final a in [...server, ...local]) {
    if (seen.add('${a.line}|${a.vehicleId}')) out.add(a);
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
  }) : _stopId = stopId;
  final LiveHub hub;
  final String? stopId;
  final String name;
  final double lat, lon;
  final List<String> selected;
  List<String> lines = [];
  final schedules = <String, Map<String, dynamic>>{};
  Map<String, LineLive> _nearby = {};
  bool loaded = false;
  String? code;
  String? _stopId;
  ServerStopBoard? server;

  Future<void> load() async {
    String? id;
    try {
      final ix = await hub.api.trips();
      id = stopIdAt(ix, name, lat, lon, stopId: _stopId);
      if (_stopId != null && id == null) {
        lines = const [];
      } else {
        _stopId = id;
        lines = selected.isEmpty ? linesAt(ix, name, lat, lon, stopId: id) : selected;
      }
      if (id != null) {
        try {
          code = await hub.api.publicStopCode(id);
        } catch (_) {
          /* no verified public code */
        }
      }
    } catch (_) {
      lines = selected;
    }
    await Future.wait([
      hub.loadStatics(lines),
      () async {
        if (id != null) server = await hub.api.stopBoard(id);
      }(),
      () async {
        final rest = lines.where((l) => !hub.lives.containsKey(l)).toList();
        if (rest.isNotEmpty && hub.api.city.service != Service.timetable) {
          _nearby = await hub.nearbyLives(lat, lon, rest);
        }
      }(),
      () async {
        for (var start = 0; start < lines.length; start += 6) {
          await Future.wait(
            lines.skip(start).take(6).map((l) async {
              final j = await hub.api.cachedSchedule(l);
              if (j != null && j['expired'] != true) {
                schedules[l] = j;
              } else {
                schedules.remove(l);
              }
            }),
          );
        }
      }(),
    ]);
    loaded = true;
  }

  bool get offline => !hub.api.net.value || (lines.isNotEmpty && lines.every(hub.offline.contains));

  /// Lines of this stop whose last live fetch failed: shown stale instead of silently dropped.
  Set<String> get offlineLines => {for (final l in lines) if (hub.offline.contains(l)) l};

  List<Arrival> _serverArrivals(int nowS) {
    final b = server;
    if (b == null) return const [];
    final out = <Arrival>[];
    for (final row in b.arrivals) {
      if (lines.isNotEmpty && !lines.contains(row.line)) continue;
      if (row.at < nowS - 60) continue;
      final a = row.toArrival(nowS);
      if (a != null) out.add(a);
    }
    return out;
  }

  List<Arrival> get arrivals {
    // Saved GPS fixes must not count down as if they were fresh live predictions.
    if (offline) return const [];
    final all = {..._nearby, ...hub.lives};
    final seen = <String>{};
    final out = <Arrival>[];
    for (final l in lines) {
      final st = hub.statics[l], live = all[l];
      if (st == null || live == null || hub.offline.contains(l)) continue;
      for (final id in stopIdsNear(st, name, lat, lon, stopId: _stopId)) {
        for (final a in arrivalsAt(id, {l: st}, {l: live}, hub.nowS)) {
          if (hub.nowS - a.positionAt <= maxFixAgeS && seen.add('${a.line}|${a.vehicleId}')) out.add(a);
        }
      }
    }
    return mergeArrivals(_serverArrivals(hub.nowS), out);
  }

  List<PlannedStop> get planned {
    final wall = athensWall(
      DateTime.fromMillisecondsSinceEpoch(hub.nowS * 1000, isUtc: true),
    );
    return plannedStopArrivals(
      stopId: _stopId,
      lines: lines,
      name: name,
      lat: lat,
      lon: lon,
      statics: hub.statics,
      schedules: schedules,
      live: arrivals,
      nowWallS: wall.hour * 3600 + wall.minute * 60 + wall.second,
      byStop: hub.api.city.service == Service.timetable,
      returnLabel: l10n.stopReturn,
    );
  }
}
