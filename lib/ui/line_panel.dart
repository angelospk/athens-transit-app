// A whole line in the map's sheet: its directions with the buses on the road now, and a star that
// makes it one of "my lines". The map draws every direction with its arrows; a direction chip keeps
// one direction on the map, with its buses and its stops (a stop opens in the sheet), as on the web.
// «Δρομολόγια»: today's timetable by direction, the runs already gone marked as seen or missed.
// A line with two directions (by terminus, core/directions.dart, as the web): «→ X | → Y» side by side, one
// always picked; under it the rider's own stop (core/line_stop.dart) with this line's next buses.
// The header and «Τώρα / Δρομολόγια» stay pinned while the rest scrolls; yesterday's quality pill
// (core/quality.dart) sits first; the stops fold around the stop that matters (core/stop_window.dart).

import 'dart:async';

import 'package:flutter/material.dart';

import 'package:url_launcher/url_launcher.dart';

import '../core/athens_time.dart';
import '../core/directions.dart';
import '../core/eta.dart';
import '../core/geo.dart';
import '../core/leave.dart' show walkMinutes;
import '../core/held.dart';
import '../core/line_stop.dart';
import '../core/live_quality.dart';
import '../core/models.dart';
import '../core/nearby.dart';
import '../core/quality.dart';
import '../core/rules.dart' show hasAlert;
import '../core/stop_window.dart';
import '../data/live.dart';
import '../data/locate.dart';
import '../l10n/l10n.dart';
import 'alert_sheet.dart';
import 'levels.dart';
import 'line_speed.dart' show showLineSpeed;
import 'map_sel.dart';
import 'stop_screen.dart';
import 'theme.dart';
import 'widgets.dart';

class LinePanel extends StatefulWidget {
  const LinePanel({super.key, required this.line, this.variants, this.from, required this.scroll});
  final String line;
  final Set<String>? variants; // the direction on the map; null: all
  final StopRef? from; // the stop the card was opened from
  final ScrollController scroll;

  @override
  State<LinePanel> createState() => _LinePanelState();
}

class _LinePanelState extends State<LinePanel> {
  LineStatic? st;
  LineLive? live;
  String name = '';
  Timer? _timer;
  bool _timetable = false;
  bool _allStops = false; // the folded stops opened
  Future<Map<String, dynamic>?>? _sched;
  Pt? _me; // the user, when location is already allowed: the nearest stop and the walk

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer ??= Timer.periodic(const Duration(seconds: 30), (_) => _loadLive());
    if (st == null) _load();
    if (_me == null) {
      knownPosition().then((p) {
        if (mounted && p != null) setState(() => _me = p);
      });
    }
  }

  @override
  void didUpdateWidget(LinePanel old) {
    super.didUpdateWidget(old);
    if (old.line != widget.line || old.variants != widget.variants) _allStops = false;
    if (old.line != widget.line) {
      st = null;
      live = null;
      name = '';
      _sched = _timetable ? Deps.of(context).api.lineSchedule(widget.line) : null;
      _load();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final api = Deps.of(context).api;
    final line = widget.line;
    try {
      final s = await api.lineStatic(line);
      if (!mounted || line != widget.line) return;
      setState(() => st = s);
      final info = (await api.lines()).where((l) => l.id == line).firstOrNull;
      if (mounted && line == widget.line) setState(() => name = info?.name ?? '');
    } catch (_) {/* the header still shows the line */}
    if (mounted) await _loadLive();
  }

  Future<void> _loadLive() async {
    final d = Deps.of(context);
    final line = widget.line;
    d.live.loadQuality([line]); // the levels of its buses (the hub asks a line at most every 10 s)
    if (d.store.myLines.contains(line)) return; // one of my lines: the hub polls it
    try {
      final l = await d.api.live(line);
      d.live.markOk();
      if (mounted && line == widget.line) setState(() => live = l);
    } catch (_) {/* kept until the next poll */}
  }

  @override
  Widget build(BuildContext context) {
    final d = Deps.of(context);
    final t = context.tones;
    return ListenableBuilder(
      listenable: Listenable.merge([d.store, d.live]),
      builder: (context, _) {
        final mine = d.store.myLines.contains(widget.line);
        final vs = (mine ? d.live.lives[widget.line] ?? live : live)?.vehicles ?? const <Vehicle>[];
        final s = st;
        final head = ColoredBox(
          color: t.ground,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SheetHandle(),
          Row(children: [
            const BackSel(),
            LineBadge(widget.line, big: true),
            const SizedBox(width: 12),
            Expanded(
              child: Text(titleCase(name), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            ),
            IconButton.filledTonal(
              tooltip: mine ? context.l10n.lineRemoveMine : context.l10n.lineAddMine,
              isSelected: mine,
              icon: const Icon(Icons.star_outline),
              selectedIcon: const Icon(Icons.star),
              onPressed: () {
                if (mine) live = d.live.lives[widget.line]; // no longer polled by the hub: the panel polls it
                if (!d.store.toggleMyLine(widget.line)) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.lineMaxMine)));
                }
              },
            ),
            const CloseSel(),
          ]),
          const SizedBox(height: 8),
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: false, label: Text(context.l10n.lineNow), icon: const Icon(Icons.directions_bus_outlined)),
              ButtonSegment(value: true, label: Text(context.l10n.lineTimetable), icon: const Icon(Icons.schedule)),
            ],
            selected: {_timetable},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() {
              _timetable = v.first;
              if (_timetable) _sched ??= d.api.lineSchedule(widget.line);
            }),
          ),
            ]),
          ),
        );
        // The header stays while the stops scroll under it: the way back, the star and the timetable are
        // always one tap away, however far down the list goes.
        return CustomScrollView(controller: widget.scroll, slivers: [
          PinnedHeaderSliver(child: head),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            sliver: SliverList.list(children: [
          if (_timetable) _schedule(t),
          if (!_timetable && s == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (!_timetable && s != null) ..._directions(t, s, vs, mine ? d.live.lives[widget.line] ?? live : live),
          const SizedBox(height: 16),
          const LiveNote(),
            ]),
          ),
        ]);
      },
    );
  }

  // Directions by terminus, as the web (core/directions.dart): a line may run several variants, and
  // OASA's alternative routes their own headsigns, to one end. All of them: each with its buses. One
  // picked: its buses and every stop on its way.
  List<Widget> _directions(Tones t, LineStatic s, List<Vehicle> vs, LineLive? lineLive) {
    final groups = directionGroups(s);
    final picked = widget.variants;
    var on = picked == null ? null : groups.where((g) => g.variants.any(picked.contains)).firstOrNull;
    void pick(Set<String>? v) => mapSel.value = LineSel(widget.line, variants: v, stop: widget.from);
    final two = groups.length == 2;
    if (two && on == null) {
      // Two directions: one is always picked. The one through the stop the card came from, else the first;
      // the map follows after this frame (another direction of one line replaces the step back).
      final from = widget.from;
      final at = from == null ? const <String>{} : stopIdsNear(s, from.name, from.lat, from.lon).toSet();
      on = groups.where((g) => g.variants.any((v) => s.variants[v]!.stops.any(at.contains))).firstOrNull ?? groups.first;
      final v = on.variants;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.variants == null && mapSel.value is LineSel) pick(v);
      });
    }
    final shown = on;
    final Widget chips;
    if (two) {
      // As the web's card: the two termini side by side, the picked one filled.
      chips = SizedBox(
        width: double.infinity,
        child: SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [
            for (var k = 0; k < 2; k++)
              ButtonSegment(
                value: k,
                tooltip: '→ ${titleCase(groups[k].to)}',
                label: Text('→ ${titleCase(groups[k].to)}', maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
          ],
          selected: {groups.indexOf(shown!)},
          onSelectionChanged: (k) => pick(groups[k.first].variants),
        ),
      );
    } else {
      chips = Wrap(spacing: 8, runSpacing: 4, children: [
        ChoiceChip(label: Text(context.l10n.lineAll), selected: shown == null, onSelected: (_) => pick(null)),
        for (final g in groups)
          ChoiceChip(label: Text('→ ${titleCase(g.to)}'), selected: shown == g, onSelected: (_) => pick(g.variants)),
      ]);
    }
    final pill = _QualityPill(line: widget.line, headsign: shown?.headsign);
    if (shown == null) {
      return [
        pill,
        chips,
        for (final g in groups) ...[
          InkWell(
            onTap: () => pick(g.variants),
            child: Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 4),
              child: Row(children: [
                Expanded(child: Text('→ ${titleCase(g.to)}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
                Text(context.l10n.lineStopsLink, style: TextStyle(fontSize: 13, color: t.muted)),
                Icon(Icons.chevron_right, size: 18, color: t.muted),
              ]),
            ),
          ),
          ..._buses(t, s, vs.where((v) => g.variants.contains(v.variant)).toList()),
        ],
      ];
    }
    final dir = shown.variants;
    // The longest variant of the direction lists its stops; a bus shows at the stop it goes to next.
    final main = dir.reduce((a, b) => s.variants[a]!.stops.length >= s.variants[b]!.stops.length ? a : b);
    final mine = vs.where((v) => dir.contains(v.variant)).toList();
    final busAt = {for (final v in mine) ?v.nextStopId};
    final order = s.variants[main]!.stops;
    int at(Vehicle v) => v.nextStopId == null ? -1 : order.indexOf(v.nextStopId!);
    mine.sort((a, b) => at(b).compareTo(at(a))); // the front bus first, as the gaps count
    final gaps = busGaps([for (final v in mine) if (v.nextStopId case final id? when order.contains(id)) order.indexOf(id)]);
    final big = bigGap(gaps);
    // The stop the folded list opens around: the rider's nearest (within 2 km), else the one the card
    // came from, else the front bus.
    int? focus;
    if (_me case final me?) {
      var best = 2000.0;
      for (var k = 0; k < order.length; k++) {
        if (s.stops[order[k]] case final x?) {
          final m = distM(me, (x.lat, x.lon));
          if (m < best) (best, focus) = (m, k);
        }
      }
    }
    final f = widget.from;
    if (focus == null && f != null) {
      final near = stopIdsNear(s, f.name, f.lat, f.lon).toSet();
      final k = order.indexWhere(near.contains);
      if (k >= 0) focus = k;
    }
    final mark = focus; // the rider's stop or the card's: marked; the front bus only opens the fold there
    if (focus == null && mine.isNotEmpty && at(mine.first) >= 0) focus = at(mine.first);
    final rows = _allStops ? stopWindow(order.length, all: order.length) : stopWindow(order.length, focus: focus);
    final folded = rows.any((r) => r.stop == null);
    return [
      pill,
      chips,
      _LineStopBox(line: widget.line, st: s, variants: dir, live: lineLive, from: widget.from, me: _me),
      const SizedBox(height: 8),
      ..._buses(t, s, mine),
      if (gaps.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            '${context.l10n.lineGaps(gaps.join(' · '))}${big == null ? '' : ' · ${context.l10n.lineBigGap(big + 1)}'}',
            style: TextStyle(fontSize: 13, color: big == null ? t.muted : t.late),
          ),
        ),
      Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 2),
        child: Row(children: [
          Expanded(child: Text(context.l10n.lineStopsCount(order.length), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: t.muted))),
          if (_allStops || folded)
            TextButton(
              onPressed: () => setState(() => _allStops = !_allStops),
              child: Text(_allStops ? context.l10n.lineStopsFewer : context.l10n.lineStopsAll),
            ),
        ]),
      ),
      for (final r in rows)
        if (r.stop case final k?)
          if (s.stops[order[k]] case final st?)
            _stopRow(t, st, busAt.contains(order[k]), first: k == 0, last: k == order.length - 1, here: k == mark)
          else
            const SizedBox.shrink()
        else
          _foldRow(t, r.to - r.from + 1, mine.where((v) => at(v) >= r.from && at(v) <= r.to).length),
    ];
  }

  // A stop on the line's rail: a dot (a bus icon when a bus goes to it next), the name, the way in.
  Widget _stopRow(Tones t, StopInfo st, bool bus, {bool first = false, bool last = false, bool here = false}) => InkWell(
        onTap: () async {
          final d = Deps.of(context);
          final ix = await d.api.trips();
          final all = linesAt(ix, st.name, st.lat, st.lon);
          mapSel.value = StopSel(StopRef(name: st.name, lat: st.lat, lon: st.lon, lines: all.isEmpty ? [widget.line] : all));
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(children: [
            SizedBox(
              width: 20,
              child: Icon(bus ? Icons.directions_bus : first || last ? Icons.radio_button_checked : Icons.circle_outlined,
                  size: bus ? 18 : 12, color: bus ? t.ink : t.muted),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(titleCase(st.name),
                  style: TextStyle(fontSize: 15, fontWeight: here || first || last ? FontWeight.w600 : FontWeight.w400)),
            ),
            if (here) Icon(Icons.near_me, size: 16, color: t.accent),
            Icon(Icons.chevron_right, size: 18, color: t.muted),
          ]),
        ),
      );

  // «⋯ 14 στάσεις · 2 λεωφορεία»: the stops folded away; a tap opens the whole list.
  Widget _foldRow(Tones t, int n, int buses) => InkWell(
        onTap: () => setState(() => _allStops = true),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            SizedBox(width: 20, child: Icon(Icons.more_vert, size: 18, color: t.muted)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                [context.l10n.lineStopsFolded(n), if (buses > 0) context.l10n.lineBusesOn(buses)].join(' · '),
                style: TextStyle(fontSize: 13, color: buses > 0 ? t.ink : t.muted),
              ),
            ),
            Icon(Icons.unfold_more, size: 18, color: t.muted),
          ]),
        ),
      );

  // Today's runs by direction: the next ones bold, those gone muted, a missed one (no bus seen) struck.
  Widget _schedule(Tones t) => FutureBuilder<Map<String, dynamic>?>(
        future: _sched,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
          final j = snap.data;
          if (snap.hasError || j == null) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(snap.hasError ? context.l10n.lineScheduleError : context.l10n.lineScheduleMissing, style: TextStyle(color: t.muted)),
            );
          }
          final wall = athensWall(DateTime.now().toUtc());
          final nowMin = wall.hour * 60 + wall.minute;
          int minOf(String hm) {
            final p = hm.split(':');
            return p.length < 2 ? 0 : (int.tryParse(p[0]) ?? 0) * 60 + (int.tryParse(p[1]) ?? 0);
          }

          final dirs = [for (final x in j['directions'] as List? ?? const []) x as Map<String, dynamic>];
          if (dirs.isEmpty) return Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(context.l10n.lineNoRunsToday, style: TextStyle(color: t.muted)));
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (j['expired'] == true)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(context.l10n.lineExpired, style: TextStyle(fontSize: 13, color: t.late)),
              ),
            for (final dir in dirs) ...() {
              final deps = [for (final x in dir['departures'] as List? ?? const []) x as Map<String, dynamic>];
              final gone = deps.where((x) => minOf(x['t'] as String? ?? '') < nowMin).toList();
              final seen = gone.where((x) => x['seen'] == true).length, known = gone.where((x) => x['seen'] != null).length;
              return [
                Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 2),
                  child: Text('→ ${titleCase(dir['headsign'] as String? ?? '')}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                ),
                Text(
                  [
                    context.l10n.lineRunsToday(deps.length),
                    if (known > 0) context.l10n.lineRanSoFar(seen, known),
                  ].join(' · '),
                  style: TextStyle(fontSize: 13, color: known > 0 && seen < known ? t.late : t.muted),
                ),
                const SizedBox(height: 6),
                Wrap(spacing: 10, runSpacing: 4, children: [
                  for (final x in deps)
                    () {
                      final hm = x['t'] as String? ?? '';
                      final past = minOf(hm) < nowMin;
                      final missed = past && x['seen'] == false;
                      final shown = gtfsClock(hm);
                      return Text(shown,
                          style: TextStyle(
                            fontSize: 15,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            fontWeight: past ? FontWeight.w400 : FontWeight.w600,
                            color: missed ? t.late : (past ? t.muted : null),
                            decoration: missed ? TextDecoration.lineThrough : null,
                          ));
                    }(),
                ]),
              ];
            }(),
            const SizedBox(height: 10),
            Text(
                j['source'] == 'oasa-daily'
                    ? context.l10n.lineSourceDaily // no seen flags: OASA runs are not matched
                    : context.l10n.lineSource,
                style: TextStyle(fontSize: 12, color: t.muted)),
          ]);
        },
      );

  List<Widget> _buses(Tones t, LineStatic s, List<Vehicle> vs) {
    if (vs.isEmpty) return [Text(context.l10n.lineNoGps, style: TextStyle(fontSize: 13, color: t.muted))];
    final held = Deps.of(context).live.qualityOf(widget.line);
    final note = heldNote(held, DateTime.now().millisecondsSinceEpoch, context.l10n);
    return [
      // The live levels are the last good answer; while a refresh fails or warms up, a note says how old (web v0.2.38).
      if (note != null) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(note, style: TextStyle(fontSize: 12, color: t.muted))),
      for (final v in vs)
        InkWell(
          onTap: () => mapSel.value = BusSel(widget.line, v.id, at: (v.lat, v.lon), variant: v.variant),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              Icon(Icons.directions_bus, size: 18, color: t.muted),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  v.nextStopId == null ? context.l10n.lineEnRoute : context.l10n.lineNextStop(titleCase(s.stops[v.nextStopId]?.name ?? '')),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              // The words of the live level in its colour («12′ μετά», «κολλητά», «+7′», «νωρίτερα 2′», «—»); without a
              // level object (an older backend) the delay as before.
              if (vehiclePhrase(held?.value.vehicles[v.id], v.delayS, context.l10n) case final ph?)
                Text(ph.text, style: TextStyle(fontSize: 13, fontWeight: ph.level.live ? FontWeight.w600 : FontWeight.w400, color: levelText(context, ph.level), fontFeatures: const [FontFeature.tabularFigures()]))
              else if (delayNote(context, v.delayS) case final n?)
                Text(n.$1, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: n.$2)),
              Icon(Icons.chevron_right, color: t.muted),
            ]),
          ),
        ),
    ];
  }
}

// The rider's stop in the picked direction: its name (it opens the stop), the walk there, this line's next
// buses there (from the line's live data, refreshed with it; a delay in orange), a bell for this line at
// this stop, and walking directions in the phone's map. No stop near and none the card came from: nothing.
class _LineStopBox extends StatelessWidget {
  const _LineStopBox({required this.line, required this.st, required this.variants, required this.live, required this.from, required this.me});
  final String line;
  final LineStatic st;
  final Set<String> variants;
  final LineLive? live;
  final StopRef? from;
  final Pt? me;

  @override
  Widget build(BuildContext context) {
    final d = Deps.of(context);
    final t = context.tones;
    final f = from;
    final fromIds = f == null ? const <String>{} : stopIdsNear(st, f.name, f.lat, f.lon).toSet();
    final at = lineStopFor(st, variants, fromIds: fromIds, pos: me);
    final stop = at == null ? null : st.stops[at.id];
    if (at == null || stop == null) return const SizedBox.shrink();
    final walkM = at.m?.toDouble() ?? (me == null ? null : distM(me!, (stop.lat, stop.lon)));
    // Every pole of this stop on the direction (two variants may list two ids for one place).
    final ids = stopIdsNear(st, stop.name, stop.lat, stop.lon).toSet();
    final l = live;
    final arrivals = l == null
        ? <Arrival>[]
        : ([
            for (final id in ids) ...arrivalsAt(id, {line: st}, {line: l}, d.live.nowS),
          ].where((a) => variants.contains(a.variant)).toList()..sort((a, b) => a.etaS.compareTo(b.etaS)));
    // Two ids of one place on one variant would list a bus twice: its soonest only.
    final seen = <String>{};
    arrivals.retainWhere((a) => seen.add(a.vehicleId));
    final first = arrivals.firstOrNull;
    final late = first?.delayS != null && first!.delayS! >= 120 ? (first.delayS! / 60).round() : 0;
    final ref = f != null && fromIds.contains(at.id) ? f : StopRef(name: stop.name, lat: stop.lat, lon: stop.lon, lines: [line]);
    final ios = Theme.of(context).platform == TargetPlatform.iOS;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 8),
      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () async {
              // Every line through the stop, as the card's stop list opens it (the one it came from has them).
              if (ref != f) {
                try {
                  final ix = await d.api.trips();
                  final all = linesAt(ix, ref.name, ref.lat, ref.lon);
                  if (all.isNotEmpty) {
                    mapSel.value = StopSel(StopRef(name: ref.name, lat: ref.lat, lon: ref.lon, lines: all));
                    return;
                  }
                } catch (_) {/* no index: the stop opens with this line */}
              }
              mapSel.value = StopSel(ref);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Icon(Icons.place_outlined, size: 18, color: t.muted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      titleCase(stop.name),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (walkM != null) ...[
                    Icon(Icons.directions_walk, size: 16, color: t.muted),
                    Text(
                      '${walkMinutes(walkM)}′',
                      style: TextStyle(fontSize: 13, color: t.muted, fontFeatures: const [FontFeature.tabularFigures()]),
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: first == null
                    ? Text(l == null ? context.l10n.lineLoading : context.l10n.lineNoneOnWay, style: TextStyle(fontSize: 13, color: t.muted))
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            mins(first.etaS),
                            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]),
                          ),
                          if (late > 0) ...[
                            const SizedBox(width: 6),
                            Text(
                              '+$late′',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: t.late),
                            ),
                          ],
                          if (arrivals.length > 1) ...[
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                arrivals.skip(1).take(3).map((a) => mins(a.etaS)).join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12.5, color: t.muted),
                              ),
                            ),
                          ],
                        ],
                      ),
              ),
              if (d.store.city.alerts && first != null)
                IconButton(
                  tooltip: context.l10n.lineAlertTooltip(line, titleCase(stop.name)),
                  icon: Icon(hasAlert(d.store.rules, line, ref.name, d.live.nowS) ? Icons.notifications_active : Icons.notifications_outlined),
                  onPressed: () => showAlertSheet(context, stop: ref, arrival: first),
                ),
              IconButton(
                tooltip: context.l10n.lineWalkDirections,
                icon: const Icon(Icons.directions),
                onPressed: () => launchUrl(walkUrl(stop.lat, stop.lon, ios: ios), mode: LaunchMode.externalApplication),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// Yesterday's quality of the line (staseis-rt docs/QUALITY.md): «Χθες · αναμονή ~4′» on a 3-bar meter,
// green / yellow / red against the usual; nothing when the day file has nothing for it. Beside it, the
// line's statistics (speeds day by day, its place among all lines) one tap away.
class _QualityPill extends StatefulWidget {
  const _QualityPill({required this.line, required this.headsign});
  final String line;
  final String? headsign; // the shown direction's; null: all directions (the on-time share only)

  @override
  State<_QualityPill> createState() => _QualityPillState();
}

class _QualityPillState extends State<_QualityPill> {
  ({Map<String, dynamic> day, bool yesterday})? _day;
  List<Map<String, dynamic>> _dirs = const [];
  bool _asked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_asked) _load();
  }

  @override
  void didUpdateWidget(_QualityPill old) {
    super.didUpdateWidget(old);
    if (old.line != widget.line) {
      _day = null;
      _dirs = const [];
      _load();
    }
  }

  Future<void> _load() async {
    _asked = true;
    final api = Deps.of(context).api, line = widget.line;
    try {
      final d = await api.qualityDay();
      if (!mounted || line != widget.line) return;
      setState(() => _day = d);
      // A frequent line's wait is per direction of the stats, which only the timetable names.
      final hw = d?.day['headways'];
      final has = hw is Map && hw['by_line'] is List && (hw['by_line'] as List).any((h) => h is Map && h['line'] == line);
      if (!has) return;
      final j = await api.cachedSchedule(line);
      if (!mounted || line != widget.line) return;
      setState(() => _dirs = [for (final x in j?['directions'] as List? ?? const []) if (x is Map<String, dynamic>) x]);
    } catch (_) {/* no pill */}
  }

  static const _levels = {3: Color(0xFF1A7F37), 2: Color(0xFFA87C00), 1: Color(0xFFC92A2A)};

  @override
  Widget build(BuildContext context) {
    final t = context.tones, d = _day, api = Deps.of(context).api;
    final h = widget.headsign;
    final dir = h == null || _dirs.isEmpty ? null : matchDirection(_dirs, h);
    final q = lineQuality(d?.day, widget.line, dir);
    final stats = api.city.stats;
    if (q == null && !stats) return const SizedBox.shrink();
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        if (q != null && d != null)
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(Ds.rPill)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                // The meter: lit bars in the level's colour, the rest muted.
                for (var b = 1; b <= 3; b++)
                  Container(
                    width: 4,
                    height: 6.0 + b * 3,
                    margin: const EdgeInsets.only(right: 2),
                    decoration: BoxDecoration(
                      color: b <= q.level ? _levels[q.level] : t.muted.withValues(alpha: .3),
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text.rich(
                    TextSpan(style: TextStyle(fontSize: 13, color: t.muted), children: [
                      TextSpan(text: '${d.yesterday ? l.qualityYesterday : l.qualityDayBefore} · '),
                      if (q.kind == QualityKind.wait) ...[
                        TextSpan(text: l.qualityWait),
                        TextSpan(text: ' ${q.value}', style: TextStyle(fontWeight: FontWeight.w700, color: t.ink)),
                        if (q.usual case final u?) TextSpan(text: ' ${l.qualityUsual(u)}'),
                      ] else
                        TextSpan(text: l.qualityOnTime(q.value)),
                    ]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ]),
            ),
          ),
        const Spacer(),
        if (stats)
          TextButton.icon(
            onPressed: () => showLineSpeed(context, line: widget.line),
            icon: const Icon(Icons.insights, size: 18),
            label: Text(l.lineStats),
          ),
      ]),
    );
  }
}
