// Screen 2 · Στάση: arrivals at one stop, the user's starred lines first, one number (the minutes) a row. It is the
// content of the map's sheet: a bus opens in the same sheet.

import 'dart:async';

import 'package:flutter/material.dart';

import '../core/city.dart';
import '../core/athens_time.dart';
import '../core/eta.dart';
import '../core/models.dart';
import '../core/nearby.dart';
import '../core/rules.dart';
import '../data/live.dart';
import '../data/stopfix_store.dart';
import '../data/store.dart';
import '../l10n/l10n.dart';
import 'alert_sheet.dart';
import 'lines_picker.dart';
import 'theme.dart';
import 'map_sel.dart';
import 'stopfix_bar.dart';
import 'widgets.dart';

class StopRef {
  const StopRef({required this.name, required this.lat, required this.lon, required this.lines});
  final String name;
  final double lat, lon;
  final List<String> lines; // every line that stops here
}

class StopPanel extends StatefulWidget {
  const StopPanel({super.key, required this.stop, required this.scroll});
  final StopRef stop;
  final ScrollController scroll;

  @override
  State<StopPanel> createState() => _StopPanelState();
}

class _StopPanelState extends State<StopPanel> {
  bool all = false;
  Map<String, LineLive> others = {};
  Map<String, Map<String, dynamic>> _schedules = {}; // line -> today's timetable, when the backend has it
  Timer? _timer;
  TripIndex? _ix;
  ({String name, double lat, double lon, int m})? _across; // the stop across the road, another name
  bool _askedAcross = false;

  StopRef get s => widget.stop;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The timetable too, now and then: a run that did not start is known only some minutes after it.
    _timer ??= Timer.periodic(const Duration(seconds: 30), (t) {
      _loadOthers();
      if (t.tick % 10 == 0) _loadSchedules();
    });
    if (others.isEmpty) _loadOthers();
    if (_schedules.isEmpty) _loadSchedules();
    if (!_askedAcross) {
      _askedAcross = true;
      _loadAcross();
    }
  }

  // The stop across the road, from the planner's index: one fetch, and only this stop's few neighbours.
  Future<void> _loadAcross() async {
    final stop = s;
    try {
      final ix = await Deps.of(context).api.trips();
      if (!mounted || stop != s) return;
      setState(() {
        _ix = ix;
        _across = acrossStop(ix, stop.name, stop.lat, stop.lon);
      });
    } catch (_) {
      // No index: the card keeps its line count alone.
    }
  }

  Future<void> _loadSchedules() async {
    final api = Deps.of(context).api;
    final stop = s;
    final lines = stop.lines.toList();
    final all = <Map<String, dynamic>?>[];
    for (var k = 0; k < lines.length; k += 6) {
      // A few at a time: the server queues at most 16 OASA calls, and a refused one falls back to the old GTFS.
      all.addAll(await Future.wait(lines.skip(k).take(6).map(api.cachedSchedule)));
      if (!mounted || stop != s) return;
    }
    final got = <String, Map<String, dynamic>>{
      for (var k = 0; k < lines.length; k++)
        if (all[k] case final j? when j['expired'] != true) lines[k]: j, // an expired timetable is not today's
    };
    if (!mounted || stop != s) return;
    await Deps.of(context).live.loadStatics(got.keys); // no bus near: the route still places the stop
    if (mounted && stop == s) setState(() => _schedules = got);
  }

  // Runs not started yet, from today's timetable: one direction per headsign, after the last live bus
  // of that direction. (line, headsign, eta s), soonest first. Into [missed]: the runs that did not
  // start and would be here about now (line, headsign, departure, the line's end).
  List<(String, String, int)> _planned(List<String> lines, List<Arrival> live, [List<_Missed>? missed]) {
    final d = Deps.of(context);
    final w = athensWall(DateTime.now().toUtc());
    final nowWall = w.hour * 3600 + w.minute * 60 + w.second;
    final out = <(String, String, int)>[];
    final offline = d.live.isOffline || !d.api.net.value;
    for (final l in lines) {
      final j = _schedules[l], st = d.live.statics[l];
      if (j == null || st == null) continue;
      final ids = stopIdsNear(st, s.name, s.lat, s.lon).toSet();
      final best = <String, (String, int)>{}; // headsign -> (variant, stop index), the longest variant
      for (final e in st.variants.entries) {
        final i = e.value.stops.indexWhere(ids.contains);
        if (i < 0 || i == e.value.stops.length - 1) continue; // the terminus: nobody boards there
        final b = best[e.value.headsign];
        if (b == null || st.variants[b.$1]!.stops.length < e.value.stops.length) best[e.value.headsign] = (e.key, i);
      }
      final used = <Map<String, dynamic>>{}; // two variants on one timetable direction (a Saturday detour) are one run
      final byLength = best.entries.toList()..sort((a, b) => st.variants[b.value.$1]!.stops.length.compareTo(st.variants[a.value.$1]!.stops.length));
      for (final MapEntry(key: h, value: (vid, i)) in byLength) {
        final dir = directionFor(j, st.variants[vid]!);
        if (dir == null || !used.add(dir)) continue;
        final deps = departuresFor(j, st.variants[vid]!)!;
        if (missed != null) {
          final end = st.stops[st.variants[vid]!.stops.last];
          for (final m in missedRuns(j, st, vid, i, nowWall)) {
            if (end != null) missed.add((line: l, headsign: h, t: m.t, end: (label: end.name, pts: [(end.lat, end.lon)])));
          }
        }
        final after = live.where((a) => a.line == l && a.headsign == h).fold<int?>(null, (m, a) => m == null || a.etaS > m ? a.etaS : m);
        // After the turn of a loop, the run shown goes back: name the place it heads back to.
        final back = st.returnsTo(vid, i);
        final shown = back == null ? headsignTo(h).to : context.l10n.stopReturn(titleCase(back));
        // Offline: as late as the line's buses were last. The clock is set back by the delay, so a run due
        // a minute ago that runs late still shows, and its time includes the delay.
        final late = offline ? _lastDelay(l, h) : 0;
        for (final eta in plannedEtas(deps, st, vid, i, nowWall - late, afterS: after, byStop: d.store.city.service == Service.timetable).take(2)) {
          out.add((l, shown, eta));
        }
      }
    }
    return out..sort((a, b) => a.$3.compareTo(b.$3));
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
      others = {};
      _schedules = {};
      _ix = null;
      _across = null;
      _loadOthers();
      _loadSchedules();
      _loadAcross();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  List<Arrival> _arrivals(bool everything) {
    final d = Deps.of(context);
    final mine = s.lines.where(d.store.myLines.contains).toList();
    final out = d.live.arrivalsNear(s.name, s.lat, s.lon, only: mine);
    if (everything) {
      final now = d.live.nowS;
      for (final e in others.entries) {
        final st = d.live.statics[e.key];
        if (st == null) continue;
        for (final id in stopIdsNear(st, s.name, s.lat, s.lon)) {
          out.addAll(arrivalsAt(id, {e.key: st}, {e.key: e.value}, now));
        }
      }
      out.sort((a, b) => a.etaS.compareTo(b.etaS));
    }
    return out;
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
        final fav = d.store.favNear(s.name, s.lat, s.lon);
        final toward = _ix == null ? null : towardAt(_ix!, s.name, s.lat, s.lon);
        // The stop as trips.json has it (GTFS id, position): what «Λάθος θέση στάσης;» reports.
        final k = _ix == null ? null : stopIndexAt(_ix!, s.name, s.lat, s.lon);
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
        final planned = _planned(s.lines, arrivals, missed).take(6).toList();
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
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const BackSel(),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(titleCase(s.name), style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 2),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      // Which way the buses leave here (as the web) in place of the line count; the count without it.
                      if ([if (fav?.place == Place.home) tx.commonHome, if (fav?.place == Place.work) tx.commonWork, if (toward == null) tx.stopLinesCount(s.lines.length)]
                          case final words when words.isNotEmpty)
                        Text(words.join(' · '), style: TextStyle(fontSize: 13, color: t.muted)),
                      if (toward != null) ...[
                        if (fav?.place != null) Text(' · ', style: TextStyle(fontSize: 13, color: t.muted)),
                        TowardRow(toward),
                      ],
                      if (_across case final a?) ...[
                        Text(' · ', style: TextStyle(fontSize: 13, color: t.muted)),
                        GestureDetector(
                          onTap: () => mapSel.value =
                              StopSel(StopRef(name: a.name, lat: a.lat, lon: a.lon, lines: linesAt(_ix!, a.name, a.lat, a.lon))),
                          child: Text(tx.stopAcross(a.m),
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.primary)),
                        ),
                      ],
                    ],
                  ),
                ]),
              ),
              IconButton.filledTonal(
                tooltip: fav == null ? tx.stopSave : tx.stopSaved,
                isSelected: fav != null,
                icon: const Icon(Icons.star_outline),
                selectedIcon: const Icon(Icons.star),
                onPressed: () => fav == null ? _save(context) : d.store.removeFav(fav),
              ),
              const CloseSel(),
            ]),
            // «Πώς πάω εκεί» / «Ταξίδι από εδώ» (as the web): the planner with this stop as its end or start.
            if (d.store.city.plan)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.directions, size: 18),
                      label: Text(tx.stopHowToGet),
                      onPressed: () => showPlanner(to: (label: titleCase(s.name), pts: [(s.lat, s.lon)])),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.trip_origin, size: 18),
                      label: Text(tx.stopTripFrom),
                      onPressed: () => showPlanner(from: (label: titleCase(s.name), pts: [(s.lat, s.lon)])),
                    ),
                  ),
                ]),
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
            // A city whose buses send no position (app#61): no «no GPS bus» lines, the service note says it.
            if (groups.isEmpty && d.store.city.service != Service.timetable)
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
                child: Text(d.store.city.service == Service.timetable ? tx.stopPlannedTimetable : tx.stopPlanned, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: t.muted)),
              ),
              for (final (line, h, eta) in planned)
                InkWell(
                  onTap: () => mapSel.value = LineSel(line, stop: s),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(children: [
                      LineBadge(line),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text('→ ${titleCase(h)}', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: t.muted)),
                      ),
                      const SizedBox(width: 8),
                      Text('~${mins(eta)} · ${clockIn(eta)}', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.muted)),
                    ]),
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
          ]);
      },
    );
  }

  Future<void> _save(BuildContext context) async {
    final d = Deps.of(context);
    final picked = await pickLines(context, s.lines, s.lines.where(d.store.myLines.contains).toSet());
    if (picked == null) return;
    d.store.addFav(FavStop(name: s.name, lat: s.lat, lon: s.lon, lines: picked.toList()));
  }
}

typedef _Missed = ({String line, String headsign, String t, PlanEnd end});
