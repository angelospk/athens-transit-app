// Screen 2 · Στάση: arrivals at one stop, the user's starred lines first, one number (the minutes) a row. It is the
// content of the map's sheet: a bus opens in the same sheet.

import 'dart:async';

import 'package:flutter/material.dart';

import '../background/service.dart' show AlertService;
import '../core/city.dart';
import '../core/athens_time.dart';
import '../core/eta.dart';
import '../core/models.dart';
import '../core/nearby.dart';
import '../core/rules.dart';
import '../core/stop_arrivals.dart';
import '../data/api.dart' show ServerStopBoard;
import '../data/live.dart';
import '../data/stop_board.dart' show mergeArrivals;
import '../data/stopfix_store.dart';
import '../data/store.dart';
import '../l10n/l10n.dart';
import 'alert_sheet.dart';
import 'lines_picker.dart';
import 'theme.dart';
import 'map_sel.dart';
import 'stopfix_bar.dart';
import 'stop_arrival_summary.dart' show StopCode;
import 'widgets.dart';

class StopRef {
  const StopRef({required this.name, required this.lat, required this.lon, required this.lines, this.stopId});
  final String name;
  final double lat, lon;
  final List<String> lines; // every line that stops here
  final String? stopId; // the platform's GTFS id, when known
}

class StopPanel extends StatefulWidget {
  const StopPanel({super.key, required this.stop, required this.scroll});
  final StopRef stop;
  final ScrollController scroll;

  @override
  State<StopPanel> createState() => _StopPanelState();
}

/// The timetable bell's note (a city whose buses send no position): asks for the notification permission,
/// then sets one note at [utc]. False: no permission. Tests put a fake here (the platform plugins are absent).
@visibleForTesting
Future<bool> Function(BuildContext context, DateTime utc, String title, String body) setTimetableNote = _setNote;

Future<bool> _setNote(BuildContext context, DateTime utc, String title, String body) async {
  if (!await AlertService.ensurePermissions(context)) return false;
  await AlertService.noteAt(utc, title, body);
  return true;
}

/// Planned rows shown before «Περισσότερα»: a busy stop never grows long.
const plannedCap = 4;

class _StopPanelState extends State<StopPanel> {
  bool all = false;
  bool _allPlanned = false;
  Map<String, LineLive> others = {};
  Map<String, Map<String, dynamic>> _schedules = {}; // line -> today's timetable, when the backend has it
  Timer? _timer;
  TripIndex? _ix;
  String? _code;
  ({String name, double lat, double lon, int m, String? stopId})? _across; // the stop across the road, another name
  bool _askedAcross = false;
  StopRef? _schedFor; // the stop whose timetables are loading: a second call for it waits for that one
  ServerStopBoard? _server;
  Timer? _boardTimer;
  int _boardQuick = 0;
  String? _boardId;

  StopRef get s => widget.stop;
  String? get _stopId => s.stopId ?? (_ix == null ? null : stopIdAt(_ix!, s.name, s.lat, s.lon));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The timetable too, now and then: a run that did not start is known only some minutes after it.
    _timer ??= Timer.periodic(const Duration(seconds: 20), (t) {
      _loadOthers();
      if (t.tick % 15 == 0) _loadSchedules();
    });
    if (!_askedAcross) {
      _askedAcross = true;
      _warmStatics();
      _loadAcross();
    }
    if (others.isEmpty) _loadOthers();
    if (_schedules.isEmpty) _loadSchedules();
    _syncBoard();
  }

  // The backend's stop board: every 20 s, or again in 2 s while warming/refreshing, at most 3 quick retries
  // in a row. The local arrivals stay the fallback when the board is unavailable.
  void _syncBoard() {
    final id = _stopId;
    if (id == null || id == _boardId) return;
    _boardTimer?.cancel();
    _boardId = id;
    _boardQuick = 0;
    _server = null;
    _pollBoard();
  }

  Future<void> _pollBoard() async {
    final id = _boardId;
    if (id == null || !mounted) return;
    final d = Deps.of(context);
    final b = await d.api.stopBoard(id);
    if (!mounted || id != _boardId) return;
    if (_server != b) setState(() => _server = b);
    final int wait;
    if (b?.pending == true && _boardQuick < 3) {
      _boardQuick++;
      wait = 2;
    } else {
      _boardQuick = 0;
      wait = 20;
    }
    _boardTimer?.cancel();
    _boardTimer = Timer(Duration(seconds: wait), _pollBoard);
  }

  // Every line's route, asked at once beside the tiles and the timetables: the planned rows and the
  // other lines' arrivals need it, and it is usually on disk.
  void _warmStatics() => unawaited(Deps.of(context).live.loadStatics(s.lines));

  // The stop across the road, from the planner's index: one fetch, and only this stop's few neighbours.
  Future<void> _loadAcross() async {
    final stop = s;
    try {
      final ix = await Deps.of(context).api.trips();
      if (!mounted || stop != s) return;
      setState(() {
        _ix = ix;
        _across = acrossStop(ix, stop.name, stop.lat, stop.lon, stopId: stop.stopId);
      });
      _syncBoard();
      final id = stopIdAt(ix, stop.name, stop.lat, stop.lon, stopId: stop.stopId);
      if (id != null) {
        final code = await Deps.of(context).api.publicStopCode(id);
        if (mounted && stop == s) setState(() => _code = code);
      }
    } catch (_) {
      // No index: the card keeps its line count alone.
    }
  }

  // Each batch shows as soon as it and its routes are in: the first lines' runs do not wait for the last.
  Future<void> _loadSchedules() async {
    final stop = s;
    if (_schedFor == stop) return;
    _schedFor = stop;
    final d = Deps.of(context);
    final lines = stop.lines.toList();
    try {
      for (var k = 0; k < lines.length; k += 6) {
        // A few at a time: the server queues at most 16 OASA calls, and a refused one falls back to the old GTFS.
        final batch = lines.skip(k).take(6).toList();
        final js = await Future.wait(batch.map(d.api.cachedSchedule));
        final got = <String, Map<String, dynamic>>{
          for (final (i, j) in js.indexed)
            if (j != null && j['expired'] != true) batch[i]: j, // an expired timetable is not today's
        };
        await d.live.loadStatics(got.keys); // no bus near: the route still places the stop
        if (!mounted || stop != s) return;
        setState(() => _schedules = {..._schedules}
          ..removeWhere((l, _) => batch.contains(l))
          ..addAll(got));
      }
    } finally {
      if (_schedFor == stop) _schedFor = null;
    }
  }

  // Runs not started yet, from today's timetable: one direction per headsign, after the last live bus
  // of that direction. One entry per line and place it heads to, with its next runs at this stop (eta s, up
  // to 3), the soonest first. Into [missed]: the runs that did not start and would be here about now (line,
  // headsign, their time at this stop, the line's end).
  List<_Planned> _planned(List<String> lines, List<Arrival> live, [List<_Missed>? missed]) {
    final d = Deps.of(context);
    final w = athensWall(DateTime.now().toUtc());
    final nowWall = w.hour * 3600 + w.minute * 60 + w.second;
    return plannedStopArrivals(
      stopId: _stopId, lines: lines, name: s.name, lat: s.lat, lon: s.lon,
      statics: d.live.statics, schedules: _schedules, live: live,
      nowWallS: nowWall, byStop: d.store.city.service == Service.timetable,
      returnLabel: context.l10n.stopReturn, missed: missed,
      lastDelay: d.live.isOffline || !d.api.net.value ? _lastDelay : null,
    );
  }

  // The timetable bell (a city whose buses send no position): a note 5′ before the run is due here, from the
  // timetable, never live. Under 6′ away, a minute from now; a run about to pass needs none.
  Future<void> _remindPlanned(_Planned p) async {
    final tx = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final eta = p.etas.first;
    if (eta <= 60) {
      messenger.showSnackBar(SnackBar(content: Text(tx.stopPlannedNoteNow(p.line))));
      return;
    }
    final now = DateTime.now().toUtc();
    final fireIn = eta - 300 >= 60 ? eta - 300 : 60;
    final at = clockIn(eta);
    final ok = await setTimetableNote(
      context,
      now.add(Duration(seconds: fireIn)),
      tx.stopPlannedNoteTitle(p.line, titleCase(p.head)),
      tx.stopPlannedNoteBody(titleCase(s.name), ((eta - fireIn) / 60).round(), at),
    );
    if (!mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(ok ? tx.stopPlannedNoteSet(clockIn(fireIn), p.line, at) : tx.commonNoNotificationPermission)));
  }

  // Offline: the timetable runs as late as the line's buses did last (median delay of that direction,
  // from a live copy under 2 hours old); 0 without one.
  int _lastDelay(String line, String headsign) {
    final d = Deps.of(context);
    final live = d.live.lives[line], st = d.live.statics[line];
    if (live == null || st == null || d.live.nowS - live.updatedAt > 7200) return 0;
    final ds = [
      for (final v in live.vehicles)
        if (v.delayS != null && st.variants[v.variant]?.headsign == headsign) v.delayS!,
    ]..sort();
    return ds.isEmpty ? 0 : ds[ds.length ~/ 2].clamp(0, 3600);
  }

  Future<void> _loadOthers() async {
    final d = Deps.of(context);
    final rest = s.lines.where((l) => !d.store.myLines.contains(l));
    if (rest.isEmpty) return;
    final got = await d.live.nearbyLives(s.lat, s.lon, rest);
    if (mounted) setState(() => others = got);
  }

  @override
  void didUpdateWidget(StopPanel old) {
    super.didUpdateWidget(old);
    if (old.stop != widget.stop) {
      all = false;
      _allPlanned = false;
      others = {};
      _schedules = {};
      _ix = null;
      _code = null;
      _across = null;
      _boardTimer?.cancel();
      _boardId = null;
      _boardQuick = 0;
      _server = null;
      _warmStatics();
      _loadOthers();
      _loadSchedules();
      _loadAcross();
      _syncBoard();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _boardTimer?.cancel();
    super.dispose();
  }

  List<Arrival> _arrivals(bool everything) {
    final d = Deps.of(context);
    final mine = s.lines.where(d.store.myLines.contains).toList();
    final out = d.live.arrivalsNear(s.name, s.lat, s.lon, only: mine, stopId: _stopId);
    if (everything) {
      final now = d.live.nowS;
      for (final e in others.entries) {
        final st = d.live.statics[e.key];
        if (st == null) continue;
        for (final id in stopIdsNear(st, s.name, s.lat, s.lon, stopId: _stopId)) {
          out.addAll(arrivalsAt(id, {e.key: st}, {e.key: e.value}, now));
        }
      }
    }
    final server = <Arrival>[];
    final b = _server;
    if (b != null && d.api.net.value && !d.live.isOffline) {
      final now = d.live.nowS;
      for (final row in b.arrivals) {
        if (!everything && !mine.contains(row.line)) continue;
        if (row.at < now - 60) continue;
        final a = row.toArrival(now);
        if (a != null) server.add(a);
      }
    }
    return mergeArrivals(server, out);
  }

  // The row's bell: outlined with no alert for its line at this stop, filled with one. It opens the alert sheet
  // of this arrival (as the line card's stop box does).
  Widget _bell(BuildContext context, StopRef s, Arrival a) {
    final d = Deps.of(context);
    final on = hasAlert(d.store.rules, a.line, s.name, d.live.nowS, city: d.store.city.id);
    return IconButton(
      tooltip: on ? context.l10n.stopBellOn(a.line) : context.l10n.stopBellOff(a.line),
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      icon: Icon(on ? Icons.notifications_active : Icons.notifications_outlined, size: 22, color: on ? context.tones.ink : context.tones.muted),
      onPressed: () => showAlertSheet(context, stop: s, arrival: a),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = Deps.of(context);
    final t = context.tones;
    final tx = context.l10n;
    return ListenableBuilder(
      listenable: Listenable.merge([d.store, d.live, d.api.net]),
      builder: (context, _) {
        final fav = d.store.favNear(s.name, s.lat, s.lon, stopId: _stopId);
        // The stop as trips.json has it (GTFS id, position): one O(1) lookup feeds both direction and «Λάθος θέση στάσης;».
        final k = _ix == null ? null : stopIndexAt(_ix!, s.name, s.lat, s.lon, stopId: _stopId);
        final toward = k == null ? null : towardOf(_ix!, k);
        // The report's #stopfix line names no city: Athens only, as the web's stop ids are Athens's.
        final fix = k == null || d.store.city != City.athens || k >= _ix!.ids.length || _ix!.ids[k].isEmpty
            ? null
            : StopFix(id: _ix!.ids[k], name: s.name, from: (_ix!.s[k].$2, _ix!.s[k].$3), at: (_ix!.s[k].$2, _ix!.s[k].$3));
        final arrivals = _arrivals(true);
        final groups = groupArrivals(arrivals);
        // One list: the starred lines pinned on top, the others by arrival, 6 rows until «Όλες».
        final rows = stopRows(groups, d.store.myLines.toSet(), all: all);
        final estimate = d.live.isOffline;
        final quiet = s.lines.where((l) => !groups.any((g) => g.$1.line == l)).toList();
        final missed = <_Missed>[];
        final planned = _planned(s.lines, arrivals, missed);
        final timetable = d.store.city.service == Service.timetable;
        final shownPlanned = _allPlanned ? planned : planned.take(plannedCap).toList();
        Widget row((Arrival, List<Arrival>) g) => DecoratedBox(
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.rule))),
              child: ArrivalRow(
                first: g.$1,
                then: g.$2,
                estimate: estimate,
                minutesOnly: true, // one number per row; delay, stops away and the next buses are on the bus card
                onTap: () => mapSel.value = BusSel(g.$1.line, g.$1.vehicleId, stop: s),
                trailing: d.store.city.alerts ? _bell(context, s, g.$1) : null, // stop alerts: every city with live buses
              ),
            );
        Widget head(String x) => Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 2),
              child: Text(x, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: t.muted)),
            );
        return ListView(controller: widget.scroll, padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
            const SheetHandle(),
            // As the bus card: back, star and close on one row; the name gets the whole width under them.
            Row(children: [
              const BackSel(),
              const Spacer(),
              IconButton.filledTonal(
                tooltip: fav == null ? tx.stopSave : tx.stopSaved,
                isSelected: fav != null,
                icon: const Icon(Icons.star_outline),
                selectedIcon: const Icon(Icons.star),
                onPressed: () => fav == null ? _save(context) : d.store.removeFav(fav),
              ),
              const CloseSel(),
            ]),
            Text(titleCase(s.name), style: Theme.of(context).textTheme.headlineSmall),
            // Home/work and which way the buses leave here (as the web); no line count (UX v2, 3A).
            if ([if (fav?.place == Place.home) tx.commonHome, if (fav?.place == Place.work) tx.commonWork] case final words
                when words.isNotEmpty || toward != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(children: [
                  if (words.isNotEmpty) Text(words.join(' · ') + (toward != null ? ' · ' : ''), style: TextStyle(fontSize: 13, color: t.muted)),
                  if (toward != null) Flexible(child: TowardRow(toward, maxLines: 2)),
                ]),
              ),
            // The stop across the road: a quiet link of its own row, so it never squeezes the name or «προς …»
            // (UX v2, 3A).
            if (_across case final a?)
              Align(
                alignment: Alignment.centerLeft,
                child: InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => mapSel.value =
                      StopSel(StopRef(name: a.name, lat: a.lat, lon: a.lon, lines: linesAt(_ix!, a.name, a.lat, a.lon, stopId: a.stopId), stopId: a.stopId)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.swap_horiz, size: 16, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(tx.stopAcross(a.m),
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.primary)),
                      ),
                    ]),
                  ),
                ),
              ),
            // A citybus.gr city whose buses send few or no positions (app#61): said before the times, so a
            // timetable row is never read as a live bus.
            if (serviceNote(d.store.city, tx) case final note?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.info_outline, size: 16, color: t.muted),
                  const SizedBox(width: 6),
                  Expanded(child: Text(note, style: TextStyle(fontSize: 12.5, color: t.muted))),
                ]),
              ),
            const SizedBox(height: 4),
            // After a backend restart a line has no poll yet: its buses may still come.
            if (groups.isEmpty && _server?.warming == true && d.api.net.value && !d.live.isOffline)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Row(children: [
                  SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: t.muted)),
                  const SizedBox(width: 10),
                  Text(tx.stopArrivalsLoading, style: TextStyle(color: t.muted)),
                ]),
              )
            // A city whose buses send no position (app#61): no «no GPS bus» lines, the service note says it.
            else if (groups.isEmpty && d.store.city.service != Service.timetable)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(tx.stopNoBus, style: TextStyle(color: t.muted)),
              ),
            if (rows.mine.isNotEmpty) ...[
              head(tx.stopYourLines),
              for (final g in rows.mine) row(g),
              if (rows.others.isNotEmpty) head(tx.stopAlsoHere),
            ],
            for (final g in rows.others) row(g),
            if (rows.hidden > 0)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(onPressed: () => setState(() => all = true), child: Text(tx.stopAllLines(rows.hidden))),
              ),
            if (missed.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 4),
                child: Text(tx.stopMissed, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: t.late)),
              ),
              for (final m in missed)
                Row(children: [
                  LineBadge(m.line),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(tx.stopMissedRun(titleCase(headsignTo(m.headsign).to), m.t), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: t.muted)),
                  ),
                  if (d.store.city.plan)
                    TextButton(
                      onPressed: () => showPlanner(from: (label: s.name, pts: [(s.lat, s.lon)]), to: m.end),
                      child: Text(tx.stopOtherOption),
                    ),
                ]),
            ],
            if (planned.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 4),
                child: Text(timetable ? tx.stopPlannedTimetable : tx.stopPlanned, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: t.muted)),
              ),
              // One row per line and place: the next run's minutes and clock, the ones after it muted under it.
              for (final p in shownPlanned)
                InkWell(
                  onTap: () => mapSel.value = LineSel(p.line, stop: s),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(children: [
                      LineBadge(p.line),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text('→ ${titleCase(p.head)}', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: t.muted)),
                      ),
                      const SizedBox(width: 8),
                      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Text('~${mins(p.etas.first)} · ${clockIn(p.etas.first)}', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.muted)),
                        if (p.etas.length > 1)
                          Text(tx.widgetsThen(p.etas.skip(1).take(2).map((e) => '~${mins(e)}').join(', ')), style: TextStyle(fontSize: 12, color: t.muted)),
                      ]),
                      if (timetable)
                        IconButton(
                          tooltip: tx.stopPlannedBell(p.line),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                          icon: Icon(Icons.notifications_outlined, size: 22, color: t.muted),
                          onPressed: () => _remindPlanned(p),
                        ),
                    ]),
                  ),
                ),
              if (planned.length > shownPlanned.length)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => setState(() => _allPlanned = true),
                    child: Text(tx.stopPlannedMore(planned.length - shownPlanned.length)),
                  ),
                ),
              Text(tx.stopPlannedNote, style: TextStyle(fontSize: 12, color: t.muted)),
            ],
            if (quiet.isNotEmpty && d.store.city.service != Service.timetable) ...[
              const SizedBox(height: 12),
              Text(tx.stopQuiet(quiet.join(', ')), style: TextStyle(fontSize: 13, color: t.muted)),
            ],
            // «Λάθος θέση;» (as the web): the map takes a tap where the pole stands. One report per phone per stop.
            if (fix != null)
              Align(
                alignment: Alignment.centerLeft,
                child: reported(d.store.prefs, fix.id)
                    ? Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(tx.stopFixSent,
                            style: TextStyle(fontSize: 12.5, color: t.muted)),
                      )
                    : Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.place_outlined, size: 18),
                          label: Text(tx.stopWrongPlace),
                          onPressed: () => stopFix.value = fix,
                        ),
                      ),
              ),
            const SizedBox(height: 16),
            const LiveNote(),
            // Give the sign code its own footer line, even when the label wraps.
            if (_code case final code? when code.trim().isNotEmpty)
              Align(
                alignment: Alignment.centerRight,
                child: DefaultTextStyle.merge(textAlign: TextAlign.right, child: StopCode(code)),
              ),
          ]);
      },
    );
  }

  Future<void> _save(BuildContext context) async {
    final d = Deps.of(context);
    final picked = await pickLines(context, s.lines, s.lines.where(d.store.myLines.contains).toSet());
    if (picked == null) return;
    d.store.addFav(FavStop(name: s.name, lat: s.lat, lon: s.lon, lines: picked.toList(), stopId: _stopId));
  }
}

typedef _Missed = ({String line, String headsign, String t, PlanEnd end}); // t: the run's time at this stop
typedef _Planned = PlannedStop;
