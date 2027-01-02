// Live vehicles of the lines the app watches, polled as the contract asks: at next_update_at + 1..3 s,
// never faster than every 5 s, backing off at least 10 s after 429/5xx/network errors. Without a network
// it falls back to the last saved copy, and the screens show estimates (the "~" times).

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../core/eta.dart';
import '../core/held.dart';
import '../core/live_quality.dart';
import '../core/models.dart';
import '../core/stop_match.dart';
export '../core/stop_match.dart' show stopIdsNear;
import 'api.dart';

class LiveHub extends ChangeNotifier {
  LiveHub(this.api, {this._clockMs}) {
    _wasNetUp = api.net.value;
    api.net.addListener(_onNet);
  }

  final Api api;
  final int Function()? _clockMs;
  bool _wasNetUp = true;

  void _onNet() {
    final up = api.net.value;
    final recovered = up && !_wasNetUp;
    _wasNetUp = up;
    if (recovered && !_paused) {
      final soon = DateTime.now().millisecondsSinceEpoch + 1500;
      for (final l in offline.toList()) {
        if (!_watched.contains(l) || _dead.contains(l)) continue;
        if ((_due[l] ?? 0) > soon) {
          _due[l] = soon;
          _pollWhenDue(l);
        }
      }
      final active = <String>{...lives.keys, ...offline, ..._watched};
      for (final l in active) {
        _notifyLine(l);
      }
      notifyListeners();
    }
  }

  int get nowMs => _clockMs?.call() ?? api.nowMs;
  final lives = <String, LineLive>{};
  final statics = <String, LineStatic>{};
  final _timers = <String, Timer>{};
  final _backoff = <String, int>{};
  final _due =
      <
        String,
        int
      >{}; // ms epoch: the earliest next poll, kept across pause/resume
  final _inFlight = <String>{};
  final _attempted =
      <
        String
      >{}; // lines that have already made at least one live network attempt
  final _dead = <String>{}; // lines that returned 404 unknown_line: never poll again until unwatched
  final _rng = Random();
  Set<String> _watched = {};
  bool _paused = false;
  Timer? _recount; // the times count down between polls, as on the live card (every 10 s)

  // Lines whose last fetch failed and whose data is the saved copy.
  final offline = <String>{};
  final _savedLines = <String>{};

  bool isLineLive(String line) =>
      api.net.value && !offline.contains(line) && !_savedLines.contains(line);
  int? lastOkAt; // Unix s of the last successful fetch

  /// Unix s of the newest data (the server's updated_at) of the watched lines, also the saved copy after a cold
  /// start; null without data. The offline note shows this, not the time of a fetch.
  int? get dataAt {
    var at = _outsideAt;
    for (final l in _watched) {
      final u = lives[l]?.updatedAt ?? 0;
      if (u > at) at = u;
    }
    return at > 0 ? at : null;
  }

  // Live levels of the lines in a line card (contract rev 23): the last good answer of each line, kept marked for
  // up to heldMaxMs while the backend fails or warms up (core/held.dart). A line is asked at most every 10 s,
  // whoever asks.
  final _quality = <String, Held<LineQuality>>{};
  final _qAsked = <String, int>{};
  final _qBusy = <String>{};
  bool _gone = false;
  int qualityVersion = 0; // changes with every answer: what is drawn from the levels redraws on it
  final _lineNotifiers = <String, _LineChannel>{};

  /// A [Listenable] that notifies only when one of [lines] updates in this hub.
  /// Idle per-line channels are removed and disposed when their last listener detaches.
  Listenable listenableForLines(Iterable<String> lines) {
    final ids = lines.toSet();
    if (ids.isEmpty) return _emptyListenable;
    return _ScopedLinesListenable(this, ids);
  }

  @visibleForTesting
  int get lineChannelCount => _lineNotifiers.length;

  @visibleForTesting
  void notifyLineForTest(String line) => _notifyLine(line);

  void _addLineListener(String line, VoidCallback listener) {
    if (_gone) return;
    (_lineNotifiers[line] ??= _LineChannel()).addListener(listener);
  }

  void _removeLineListener(String line, VoidCallback listener) {
    final ch = _lineNotifiers[line];
    if (ch == null) return;
    ch.removeListener(listener);
    if (!ch.hasListeners) {
      _lineNotifiers.remove(line);
      ch.dispose();
    }
  }

  void _notifyLine(String line) {
    if (_gone) return;
    _lineNotifiers[line]?.fire();
  }

  /// The held levels of [line], null when there are none or the last good answer is too old to be "now".
  Held<LineQuality>? qualityOf(String line) {
    final h = _quality[line];
    return h != null && nowMs - h.at < heldMaxMs ? h : null;
  }

  Future<void> loadQuality(Iterable<String> lines) async {
    // Live quality exists only in Athens and Thessaloniki (the web's hasLiveQuality).
    if (api.city.id != 'athens' && api.city.id != 'thessaloniki') return;
    final now = nowMs;
    var updated = false;
    await Future.wait([
      for (final l in lines.toSet())
        if (!_qBusy.contains(l) && now - (_qAsked[l] ?? 0) >= 10000)
          () async {
            _qBusy.add(l);
            _qAsked[l] = now;
            try {
              final r = await api.lineQualityRaw(l);
              if (_gone) return; // the city changed while this was asked: nobody listens any more
              final h = refreshHeld(
                _quality[l],
                r.status,
                r.body,
                LineQuality.tryParse,
                nowMs,
              );
              if (h == null) {
                _quality.remove(l);
              } else {
                _quality[l] = h;
              }
              updated = true;
            } finally {
              _qBusy.remove(l);
            }
          }(),
    ]);
    if (updated && !_gone) {
      qualityVersion++;
      notifyListeners();
    }
  }

  bool get isOffline => _watched.isNotEmpty && offline.containsAll(_watched);

  int get nowS => nowMs ~/ 1000;

  void watch(Iterable<String> lines) {
    _recount ??= Timer.periodic(const Duration(seconds: 10), (_) {
      if (!_paused && lives.isNotEmpty) {
        for (final l in lives.keys.toList()) {
          _notifyLine(l);
        }
        notifyListeners();
      }
    });
    final next = lines.toSet();
    final removed = _watched.difference(next);
    for (final l in removed) {
      _timers.remove(l)?.cancel();
      lives.remove(l); // no longer polled: a screen showing it polls it itself
      offline.remove(l);
      _attempted.remove(l);
      _dead.remove(l);
      _savedLines.remove(l);
    }
    final added = next.difference(_watched);
    _watched = next;
    for (final l in removed) {
      _notifyLine(l);
    }
    for (final l in added) {
      _start(l);
    }
  }

  // App in the background: stop polling (the foreground service watches alerts on its own).
  void pause(bool p) {
    if (p == _paused) return;
    _paused = p;
    if (p) {
      for (final t in _timers.values) {
        t.cancel();
      }
      _timers.clear();
    } else {
      for (final l in _watched) {
        _pollWhenDue(l);
      }
    }
  }

  Future<void> _start(String line) async {
    try {
      statics[line] ??= await api.lineStatic(line);
    } catch (_) {
      /* retried with the next poll */
    }
    if (!lives.containsKey(line)) {
      final saved = await api.savedLive(line);
      if (saved != null &&
          _watched.contains(line) &&
          !lives.containsKey(line)) {
        _savedLines.add(line);
        lives[line] = saved;
        _notifyLine(line);
        notifyListeners();
      }
    }
    _pollWhenDue(line);
  }

  // Never before the line's deadline, so a quick pause/resume or re-watch stays within the contract.
  void _pollWhenDue(String line) {
    if (_dead.contains(line)) return;
    final wait = max(
      0,
      (_due[line] ?? 0) - DateTime.now().millisecondsSinceEpoch,
    );
    _timers[line]?.cancel();
    _timers[line] = Timer(Duration(milliseconds: wait), () => _poll(line));
  }

  Future<void> _poll(String line) async {
    if (!_watched.contains(line) ||
        _paused ||
        _dead.contains(line) ||
        !_inFlight.add(line))
      return;
    int delayMs;
    var pollingLive = false;
    try {
      statics[line] ??= await api.lineStatic(line);
      pollingLive = true;
      final first = _attempted.add(line);
      final l = await api.live(
        line,
        timeout: first ? const Duration(seconds: 5) : null,
      );
      if (!_watched.contains(line))
        return; // unwatched while the request ran: its screen polls it now
      lives[line] = l;
      offline.remove(line);
      _savedLines.remove(line);
      _backoff.remove(line);
      lastOkAt = nowS;
      final wait = (l.nextUpdateAt - nowS) * 1000 + 1000 + _rng.nextInt(2000);
      delayMs = max(wait, 5000);
      if (delayMs > 300000) delayMs = 300000;
    } catch (e) {
      if (pollingLive && e is ApiError && e.status == 404) {
        // Unknown line: no retry can succeed. Stop polling it until unwatched.
        _dead.add(line);
        _timers.remove(line)?.cancel();
        lives.remove(line);
        _backoff.remove(line);
        _due.remove(line);
        offline.remove(line);
        _notifyLine(line);
        notifyListeners();
        return;
      }
      if (e is ApiError && e.warmingUp) {
        // The backend is warming up: keep the line online and retry at a fixed short delay.
        offline.remove(line);
        delayMs = 10000 + _rng.nextInt(2000);
      } else {
        offline.add(line);
        final b = _backoff[line] = min((_backoff[line] ?? 5000) * 2, 120000);
        delayMs = max(b, 10000);
      }
    } finally {
      _inFlight.remove(line);
    }
    _due[line] = DateTime.now().millisecondsSinceEpoch + delayMs;
    _notifyLine(line);
    notifyListeners();
    if (!_watched.contains(line) || _paused) return;
    _timers[line]?.cancel();
    _timers[line] = Timer(Duration(milliseconds: delayMs), () => _poll(line));
  }

  // Arrivals at a saved stop (matched by name and place in each line's static file).
  List<Arrival> arrivalsNear(
    String name,
    double lat,
    double lon, {
    Iterable<String>? only,
    String? stopId,
  }) {
    final out = <Arrival>[];
    final seen = <String>{};
    for (final line in only ?? lives.keys) {
      final st = statics[line], live = lives[line];
      if (st == null || live == null) continue;
      for (final id in stopIdsNear(st, name, lat, lon, stopId: stopId)) {
        for (final a in arrivalsAt(id, {line: st}, {line: live}, nowS)) {
          if (seen.add('${a.line}|${a.vehicleId}')) out.add(a);
        }
      }
    }
    return out..sort((a, b) => a.etaS.compareTo(b.etaS));
  }

  // Static data of lines with no bus near: a stop's runs that have not started yet need the route.
  Future<void> loadStatics(Iterable<String> lines) async {
    final pending = <Future<void>>[];
    for (final l in lines) {
      if (statics.containsKey(l)) continue;
      pending.add(
        _loadingStatics[l] ??= api
            .lineStatic(l)
            .then<void>((s) {
              statics[l] ??= s;
            })
            .catchError((_) {})
            .whenComplete(() {
              _loadingStatics.remove(l);
            }),
      );
    }
    await Future.wait(pending);
  }

  final _loadingStatics = <String, Future<void>>{};

  // Every line near a point from the citywide snapshot tiles (z 13, ~3.9 km): arrivals for lines the
  // user does not watch, without asking the backend to watch them. No next_stop_id there, so the stop
  // counts are unknown and the ETA comes from the position alone.
  /// A fetch outside the hub's own polling worked (a stop's other lines, a line card's line): the time
  /// «Τελευταία ενημέρωση» shows.
  /// [dataAt]: that answer's updated_at, so the offline note has a clock also for a line the hub does not poll.
  void markOk({int? dataAt}) {
    lastOkAt = nowS;
    if (dataAt != null && dataAt > _outsideAt) _outsideAt = dataAt;
    notifyListeners();
  }

  int _outsideAt = 0; // the newest updated_at of a line fetched outside the hub (a line card, a bus card)

  // Keep the last successful stop-area tiles in memory so summary and detail can
  // use the same positions if a request fails. The board bounds the fix age.
  final _stopTiles = <(int, int), VehicleTile>{};

  static (int, int) _tileXY(double lat, double lon) {
    const n = 1 << 13;
    final x = ((lon + 180) / 360 * n).floor();
    final latR = lat * pi / 180;
    final y = ((1 - log(tan(latR) + 1 / cos(latR)) / pi) / 2 * n).floor();
    return (x, y);
  }

  Future<(VehicleTile?, bool)> _loadStopTile(int x, int y) async {
    final key = (x, y);
    try {
      final tile = await api.tile(13, x, y);
      _stopTiles.remove(key);
      _stopTiles[key] = tile;
      if (_stopTiles.length > 64) _stopTiles.remove(_stopTiles.keys.first);
      return (tile, true);
    } catch (_) {
      return (_stopTiles[key], false);
    }
  }

  static ({
    Map<String, LineLive> live,
    Map<String, LineLive> saved,
    int? completeAt,
  })
  _mergeTiles(List<(VehicleTile?, bool)> tiles, Set<String> want) {
    final live = <String, LineLive>{}, saved = <String, LineLive>{};
    final best = <String, ({Vehicle v, bool fresh, int at})>{};
    var liveUpdated = 0, liveNext = 0, savedUpdated = 0, savedNext = 0;
    for (final (tile, fresh) in tiles) {
      if (tile == null) continue;
      if (fresh) {
        liveUpdated = max(liveUpdated, tile.updatedAt);
        liveNext = max(liveNext, tile.nextUpdateAt);
      } else {
        savedUpdated = max(savedUpdated, tile.updatedAt);
        savedNext = max(savedNext, tile.nextUpdateAt);
      }
      for (final v in tile.vehicles) {
        final line = v.line;
        if (line == null || !want.contains(line)) continue;
        // One vehicle once per line, also when fresh and cached tiles both carry it: fresh wins, then newer
        // position, then newer tile. Keyed with line so trip-slot ids reused across lines never collide.
        final key = '$line|${v.id}';
        final b = best[key];
        if (b == null ||
            (fresh && !b.fresh) ||
            (fresh == b.fresh &&
                (v.positionAt > b.v.positionAt ||
                    (v.positionAt == b.v.positionAt &&
                        tile.updatedAt > b.at)))) {
          best[key] = (v: v, fresh: fresh, at: tile.updatedAt);
        }
      }
    }
    for (final b in best.values) {
      final line = b.v.line!;
      final target = b.fresh ? live : saved;
      target
          .putIfAbsent(
            line,
            () => LineLive(
              line: line,
              updatedAt: b.fresh ? liveUpdated : savedUpdated,
              nextUpdateAt: b.fresh ? liveNext : savedNext,
              vehicles: [],
            ),
          )
          .vehicles
          .add(b.v);
    }
    final completeAt = tiles.isNotEmpty && tiles.every((t) => t.$2)
        ? tiles.map((t) => t.$1!.updatedAt).reduce(min)
        : null;
    return (live: live, saved: saved, completeAt: completeAt);
  }

  Future<
    List<
      ({
        Map<String, LineLive> live,
        Map<String, LineLive> saved,
        int? completeAt,
        bool anyFresh,
      })
    >
  >
  nearbyLivesBatch(
    List<({double lat, double lon, Iterable<String> lines})> stops,
  ) async {
    if (stops.isEmpty) return const [];
    final uniqueKeys = <(int, int)>[];
    final seen = <(int, int)>{};
    final centers = <(int, int)>[];
    for (final s in stops) {
      final c = _tileXY(s.lat, s.lon);
      centers.add(c);
      for (var dx = -1; dx <= 1; dx++) {
        for (var dy = -1; dy <= 1; dy++) {
          final k = (c.$1 + dx, c.$2 + dy);
          if (seen.add(k)) uniqueKeys.add(k);
        }
      }
    }
    final fetched = await Future.wait([
      for (final (x, y) in uniqueKeys) _loadStopTile(x, y),
    ]);
    final tileMap = <(int, int), (VehicleTile?, bool)>{
      for (var i = 0; i < uniqueKeys.length; i++) uniqueKeys[i]: fetched[i],
    };
    final results =
        <
          ({
            Map<String, LineLive> live,
            Map<String, LineLive> saved,
            int? completeAt,
            bool anyFresh,
          })
        >[];
    final discovered = <String>{};
    for (var i = 0; i < stops.length; i++) {
      final (cx, cy) = centers[i];
      final neighborhood = <(VehicleTile?, bool)>[
        for (var dx = -1; dx <= 1; dx++)
          for (var dy = -1; dy <= 1; dy++) tileMap[(cx + dx, cy + dy)]!,
      ];
      final merged = _mergeTiles(neighborhood, stops[i].lines.toSet());
      discovered.addAll(merged.live.keys);
      discovered.addAll(merged.saved.keys);
      results.add((
        live: merged.live,
        saved: merged.saved,
        completeAt: merged.completeAt,
        anyFresh: neighborhood.any((t) => t.$2),
      ));
    }
    await loadStatics(discovered);
    if (fetched.any((t) => t.$2)) markOk();
    return results;
  }

  Future<
    ({Map<String, LineLive> live, Map<String, LineLive> saved, int? completeAt})
  >
  nearbyLives(double lat, double lon, Iterable<String> lines) async {
    final res = (await nearbyLivesBatch([(lat: lat, lon: lon, lines: lines)]))
        .single;
    return (live: res.live, saved: res.saved, completeAt: res.completeAt);
  }

  @override
  void dispose() {
    _gone = true;
    api.net.removeListener(_onNet);
    _recount?.cancel();
    for (final t in _timers.values) {
      t.cancel();
    }
    for (final ch in _lineNotifiers.values) {
      ch.dispose();
    }
    _lineNotifiers.clear();
    super.dispose();
  }
}

class _LineChannel extends ChangeNotifier {
  void fire() => notifyListeners();
}

class _EmptyListenable extends Listenable {
  const _EmptyListenable();
  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}
}

const _emptyListenable = _EmptyListenable();

class _ScopedLinesListenable extends Listenable {
  _ScopedLinesListenable(this._hub, this._lines);
  final LiveHub _hub;
  final Set<String> _lines;

  @override
  void addListener(VoidCallback listener) {
    for (final line in _lines) {
      _hub._addLineListener(line, listener);
    }
  }

  @override
  void removeListener(VoidCallback listener) {
    for (final line in _lines) {
      _hub._removeLineListener(line, listener);
    }
  }
}

// Stop ids of a line at a named place: same name within 200 m (both sides of the street), else the
// nearest stop within 60 m (the trip index and the static file may spell a name differently).
/// The buses of one variant of [line] coming to a stop (name, lat, lon), soonest first, from the
/// citywide tiles around it. Empty without data.
Future<List<Arrival>> nextArrivalsAt(
  LiveHub live,
  String line,
  String variant,
  (String, double, double) stop, {
  String? stopId,
}) async {
  final (name, lat, lon) = stop;
  final lives = (await live.nearbyLives(lat, lon, [line])).live;
  final st = live.statics[line];
  if (st == null || lives[line] == null) return <Arrival>[];
  return [
      for (final id in stopIdsNear(st, name, lat, lon, stopId: stopId))
        ...arrivalsAt(id, {line: st}, {line: lives[line]!}, live.nowS),
    ].where((a) => a.variant == variant).toList()
    ..sort((a, b) => a.etaS.compareTo(b.etaS));
}
