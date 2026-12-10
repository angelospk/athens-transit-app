// A planned trip step by step (screen 28): walk to the stop, which bus and where to get off, the
// change, the metro, the walk to the end. Leaving now, each bus step shows the next bus live that
// there is time to reach, the first one also «φύγε σε N′»; «Φύγε εγκαίρως», «Πού κατεβαίνω;» and
// «Πες μου πότε να κατέβω» follow the trip from there. A step opens its stop or station on the map.

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../core/athens_time.dart';
import '../core/eta.dart' show Arrival;
import '../core/leave.dart';
import '../core/models.dart';
import '../core/nearby.dart';
import '../core/plan.dart' show TripDraw;
import '../core/route_steps.dart';
import '../core/trip.dart' show MetroStation;
import '../data/live.dart' show nextArrivalsAt;
import '../l10n/l10n.dart';
import 'alert_sheet.dart';
import 'follow.dart';
import 'map_sel.dart';
import 'ride.dart';
import 'stop_screen.dart';
import 'theme.dart';
import 'widgets.dart';

void openRoute(BuildContext context,
        {required TripIndex ix,
        required List<RouteStep> steps,
        required PlanEnd from,
        required PlanEnd to,
        required bool live,
        List<MetroStation> stations = const [],
        TripDraw? draw,
        ({DateTime depart, DateTime arrive})? timed}) {
  tripDraw.value = draw; // on the map under the page: a step that opens its stop there shows the trip too
  Navigator.of(context).push(MaterialPageRoute<void>(
    settings: RouteSettings(name: context.l10n.plannerTitle),
    builder: (_) => RouteScreen(ix: ix, steps: steps, from: from, to: to, live: live, stations: stations, timed: timed, draw: draw),
  ));
}

class RouteScreen extends StatelessWidget {
  const RouteScreen({
    super.key,
    required this.ix,
    required this.steps,
    required this.from,
    required this.to,
    required this.live,
    this.stations = const [],
    this.timed,
    this.draw,
  });
  final TripDraw? draw; // the trip's legs for the map; null: not drawn
  final TripIndex ix;
  final List<RouteStep> steps;
  final PlanEnd from, to;
  final bool live; // leaving now: the buses are live
  final List<MetroStation> stations;
  // A timed trip (the backend's planner): its own times from the timetable, not now plus the estimates.
  final ({DateTime depart, DateTime arrive})? timed;

  // The map with the step's stop or station open; back from there reopens the planner and this trip.
  void _show(BuildContext context, RouteStep s) {
    final at = s.fromAt ?? s.toAt;
    final name = s.fromAt != null ? s.from : s.to;
    if (at == null) return;
    if (s.kind == StepKind.metro) {
      final st = stations.where((x) => x.name == name).firstOrNull;
      showOnMap(StationSel(name, at, lines: st?.lines ?? const []));
    } else {
      showOnMap(StopSel(StopRef(name: name, lat: at.$1, lon: at.$2, lines: linesAt(ix, name, at.$1, at.$2))));
    }
  }

  static String hm(DateTime d) {
    final w = athensWall(d.toUtc());
    return '${w.hour.toString().padLeft(2, '0')}:${w.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final tm = timed;
    final total = tm == null ? totalMinutes(steps) : (tm.arrive.difference(tm.depart).inSeconds / 60).round();
    final firstBus = steps.indexWhere((s) => s.kind == StepKind.bus);
    final firstRide = steps.indexWhere((s) => s.kind != StepKind.walk);
    var before = 0; // minutes from now to the start of each step
    final tiles = <Widget>[];
    for (var k = 0; k < steps.length; k++) {
      final s = steps[k];
      tiles.add(_StepTile(
        ix: ix,
        step: s,
        last: k == steps.length - 1,
        live: live,
        timed: tm != null,
        change: k > firstRide,
        reachMin: before, // at the stop: the wait for this bus starts there
        first: k == firstBus,
        toStation: k + 1 < steps.length && steps[k + 1].kind == StepKind.metro,
        onMap: () => _show(context, s),
        clock: tm == null ? null : hm(s.departAt != null ? DateTime.fromMillisecondsSinceEpoch(s.departAt! * 1000) : tm.depart.add(Duration(minutes: before + s.wait))),
      ));
      before += s.min + s.wait;
    }
    final arrive = athensWall((tm?.arrive ?? DateTime.now().add(Duration(minutes: total))).toUtc()); // as the planner's cards
    final bus = firstBus < 0 ? null : steps[firstBus];
    // Back from the page takes the trip off the map; a jump to the map (a step) keeps it.
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) leftTripPage();
      },
      child: Scaffold(
      appBar: AppBar(title: Text('${titleCase(from.label)} → ${titleCase(to.label)}', maxLines: 2, style: const TextStyle(fontSize: 17))),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 4, 16, 32 + MediaQuery.paddingOf(context).bottom), // above the navigation bar
        children: [
          Row(children: [
            Text('~$total′', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700)),
            const SizedBox(width: 12),
            if (live || tm != null)
              Text(context.l10n.routeArrive('${arrive.hour}:${arrive.minute.toString().padLeft(2, '0')}'), style: TextStyle(fontSize: 15, color: t.muted)),
          ]),
          Text(
            tm != null
                ? context.l10n.routeTimedNote
                : bus == null
                ? context.l10n.routeEstimateMetro(metroWaitMin)
                : live
                    ? context.l10n.routeEstimateLive
                    : context.l10n.routeEstimateLater,
            style: TextStyle(fontSize: 12, color: t.muted),
          ),
          if (draw != null && to.pts.isNotEmpty) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => showTripOnMap(draw!, PlaceSel(titleCase(to.label), to.pts.first)),
              icon: const Icon(Icons.map_outlined, size: 18),
              label: Text(context.l10n.routeShowOnMap),
            ),
          ],
          const SizedBox(height: 12),
          ...tiles,
          // A bus the planner found but the stop index does not know (no variant): no live follow.
          if (live && bus != null && bus.variant != null) ...[
            const SizedBox(height: 16),
            FollowButton(steps: steps, bus: bus),
          ],
        ],
      ),
    ));
  }
}

class _StepTile extends StatelessWidget {
  const _StepTile({
    required this.ix,
    required this.step,
    required this.last,
    required this.live,
    this.timed = false,
    this.change = true,
    required this.reachMin,
    required this.first,
    required this.toStation,
    required this.onMap,
    this.clock,
  });
  final String? clock; // a timed trip: when this step starts («08:07»)
  final TripIndex ix;
  final RouteStep step;
  final bool last, live, first;
  final bool change; // a ride after another: its wait is a change; the first ride's is a wait at the stop
  final bool timed; // the backend's times: a change waits a known time, not «a train every few minutes»
  final bool toStation; // the walk ends at a metro or tram station
  final int reachMin;
  final VoidCallback onMap;

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final s = step;
    final station = s.entry || s.exit || s.change; // the station's own minutes: stairs, not a walk
    final Widget mark = switch (s.kind) {
      StepKind.walk => Icon(station ? Icons.stairs_outlined : Icons.directions_walk, color: t.muted),
      StepKind.bus => LineBadge(s.line!),
      StepKind.metro => Icon(s.suburban ? Icons.train_outlined : s.line!.startsWith('T') ? Icons.tram_outlined : Icons.subway_outlined),
    };
    final String title;
    final List<String> lines;
    switch (s.kind) {
      case StepKind.walk:
        title = s.entry
            ? context.l10n.routeStationEntry(titleCase(s.from))
            : s.change
                ? context.l10n.routeStationChange(s.line ?? '', titleCase(s.from))
                : s.exit ? context.l10n.routeStationExit(titleCase(s.from)) : s.to.isEmpty ? context.l10n.routeWalkToDest : (s.from.isEmpty ? (toStation ? context.l10n.routeWalkToStation(titleCase(s.to)) : context.l10n.routeWalkToStop(titleCase(s.to))) : context.l10n.routeWalkTo(titleCase(s.to)));
        lines = [];
      case StepKind.bus:
        title = s.toward == null ? context.l10n.routeBoard('${s.line}') : context.l10n.routeBoardToward('${s.line}', titleCase(s.toward!));
        lines = [
          context.l10n.routeStop(titleCase(s.from)),
          '${context.l10n.routeGetOff(titleCase(s.to))} · ${context.l10n.stopsCount(s.stops)}',
          if (s.wait > 0) change ? context.l10n.routeChangeWait(s.wait) : context.l10n.routeStopWait(s.wait),
        ];
      case StepKind.metro:
        title = '${s.suburban ? context.l10n.commonSuburban : s.line!.startsWith('T') ? context.l10n.commonTram : context.l10n.commonMetro} ${s.line}: ${titleCase(s.from)} → ${titleCase(s.to)}';
        lines = [
          if (!timed) context.l10n.routeTrainEvery(s.wait),
          if (timed && s.stops > 0) context.l10n.stopsCount(s.stops),
          if (timed && s.wait > 0) change ? context.l10n.routeChangeWait(s.wait) : context.l10n.routeStopWait(s.wait),
        ];
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 44,
            child: Column(children: [
              const SizedBox(height: 10),
              if (clock case final c?) Text(c, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: t.muted, fontFeatures: Ds.tabular)),
              mark,
              if (!last) Expanded(child: Center(child: Container(width: 2, color: t.rule))),
            ]),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: s.fromAt == null && s.toAt == null ? null : onMap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 10, 4, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
                      Text('${s.min}′', style: TextStyle(fontSize: 15, color: t.muted)),
                    ]),
                    for (final l in lines) Text(l, style: TextStyle(fontSize: 14, color: t.muted)),
                    // A later bus waits on the first one's live wait: no claim which one you catch.
                    if (s.kind == StepKind.bus && live && first && s.variant != null) _NextBus(ix: ix, step: s, reachMin: reachMin, first: first),
                    if (s.kind == StepKind.bus && live && !first && s.variant != null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          icon: const Icon(Icons.flag_outlined, size: 18),
                          label: Text(context.l10n.routeWhereGetOff),
                          onPressed: () => rideFromHere(context, line: s.line!, variant: s.variant!, alight: s.to),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// The next bus of the step's direction that there is time to reach the stop for, live, every 30 s.
class _NextBus extends StatefulWidget {
  const _NextBus({required this.ix, required this.step, required this.reachMin, required this.first});
  final TripIndex ix;
  final RouteStep step;
  final int reachMin; // minutes until the user is at the stop
  final bool first; // the first bus: «φύγε σε N′» and «Φύγε εγκαίρως»

  @override
  State<_NextBus> createState() => _NextBusState();
}

class _NextBusState extends State<_NextBus> {
  List<Arrival> _arrivals = [];
  int _at = 0;
  bool _asked = false;
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_timer == null) {
      _load();
      _timer = Timer.periodic(const Duration(seconds: 30), (_) => _load());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  (String, double, double) get _stop => (widget.step.from, widget.step.fromAt!.$1, widget.step.fromAt!.$2);

  Future<void> _load() async {
    final live = Deps.of(context).live;
    try {
      final got = await nextArrivalsAt(live, widget.step.line!, widget.step.variant!, _stop);
      if (mounted) {
        setState(() {
          _arrivals = got;
          _at = live.nowS;
          _asked = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _asked = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final s = widget.step;
    final now = Deps.of(context).live.nowS;
    final age = _arrivals.isEmpty ? 0 : max(0, now - _at);
    // A timed trip follows its planned run (#38); else the first bus there is time to reach.
    final planned = s.departAt == null ? null : s.departAt! - now;
    final next = pickRun([for (final a in _arrivals) (a: a, eta: a.etaS - age)], reachS: widget.reachMin * 60, plannedInS: planned);
    final leaveAt = next?.eta ?? planned;
    final leave = leaveAt == null || !widget.first ? null : leaveInMinutes(leaveAt, widget.reachMin, 1);
    final (name, lat, lon) = _stop;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 6),
        if (next == null && planned != null && planned > -60 && _asked) // the planned run, not live (yet)
          Text(
            '${context.l10n.routePlannedNotLive(clockIn(planned))}${leave == null ? '' : leave <= 0 ? ' · ${context.l10n.routeLeaveNow}' : ' · ${context.l10n.routeLeaveIn(leave)}'}',
            style: TextStyle(fontSize: 13, color: t.muted),
          )
        else if (next == null)
          Text(
            _asked ? (_arrivals.isEmpty ? context.l10n.routeNoBusNear : context.l10n.routeCantCatch) : context.l10n.routeSearchingNext,
            style: TextStyle(fontSize: 13, color: t.muted),
          )
        else
          Row(children: [
            Dot(delayNote(context, next.a.delayS)?.$2 ?? t.onTime),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '${planned != null ? context.l10n.routePlannedBus(mins(next.eta), clockIn(next.eta)) : context.l10n.routeNextCatch(mins(next.eta), clockIn(next.eta))}${leave == null ? '' : leave <= 0 ? ' · ${context.l10n.routeLeaveNow}' : ' · ${context.l10n.routeLeaveIn(leave)}'}',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: leave != null && leave <= 0 ? t.late : null),
              ),
            ),
          ]),
        Wrap(spacing: 4, children: [
          if (widget.first && next != null)
            TextButton.icon(
              icon: const Icon(Icons.notifications_active_outlined, size: 18),
              label: Text(context.l10n.routeLeaveInTime),
              onPressed: () => showAlertSheet(
                context,
                stop: StopRef(name: name, lat: lat, lon: lon, lines: linesAt(widget.ix, name, lat, lon)),
                arrival: next.a,
                leave: true,
              ),
            ),
          TextButton.icon(
            icon: const Icon(Icons.flag_outlined, size: 18),
            label: Text(context.l10n.routeWhereGetOff),
            onPressed: () => rideFromHere(context, line: s.line!, variant: s.variant!, alight: s.to),
          ),
        ]),
      ],
    );
  }
}
