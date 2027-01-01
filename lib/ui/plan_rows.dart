// The planner's timed trips (UX v2): as rows (7A, the default) or on one time axis (7C, a button and a setting).
// A row: «08:02 – 08:52» and the minutes; the chain of the trip (the walk at each end in minutes, each ride's
// badge); how its first ride leaves (a plate when a live bus fits it, else its timetable clock) and from where,
// and whether its change is comfortable («άνετα») or tight («οριακά», under 3′ to spare).

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/athens_time.dart';
import '../core/models.dart';
import '../core/plan.dart';
import '../core/plan_live.dart';
import '../core/rail.dart' show RailDeparture;
import '../core/rail_live.dart';
import '../core/route_steps.dart';
import '../l10n/l10n.dart';
import 'route_screen.dart' show StepExitLine;
import 'theme.dart';
import 'train_board.dart';
import 'widgets.dart';

String planClock(int s) {
  final w = athensWall(
    DateTime.fromMillisecondsSinceEpoch(s * 1000, isUtc: true),
  );
  return '${w.hour.toString().padLeft(2, '0')}:${w.minute.toString().padLeft(2, '0')}';
}

Color? _hex(String? s) =>
    s == null || !RegExp(r'^#?[0-9a-fA-F]{6}$').hasMatch(s)
    ? null
    : Color(0xFF000000 | int.parse(s.replaceFirst('#', ''), radix: 16));

Widget _singleRideChip(
  BuildContext context,
  PlanResponse r,
  String lineId,
  String? legMode, {
  bool quiet = false,
}) {
  final t = context.tones;
  final mode = legMode ?? r.lineMode(lineId) ?? 'bus';
  if (mode == 'bus' || mode == 'trolley')
    return LineBadge(r.lineLabel(lineId), quiet: quiet);
  final bg = _hex(r.lineColor(lineId)) ?? t.card,
      fg = badgeTextColor(bg, _hex(r.lineTextColor(lineId)));
  return Container(
    // A narrower row takes its own width (the parent's limit wins): the name ends in an ellipsis.
    constraints: const BoxConstraints(minHeight: 30, maxWidth: 260),
    padding: const EdgeInsets.symmetric(horizontal: 8),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(Ds.rSm),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          mode == 'tram'
              ? Icons.tram_outlined
              : mode == 'metro'
              ? Icons.subway_outlined
              : Icons.train_outlined,
          size: 16,
          color: fg,
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            r.lineDisplay(lineId),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Ds.badge.copyWith(color: fg),
          ),
        ),
      ],
    ),
  );
}

/// A ride as its badge: a bus as the app's badge; a metro, tram or train with its icon, in the line's colour.
/// A train's line reads as the rider knows it: a Προαστιακός corridor by its name («Πειραιάς – Αεροδρόμιο»), cut
/// short with an ellipsis where the row is narrow, never its code.
/// When [PlanLeg.altLines] is non-empty, shows up to 3 compact badges side-by-side (primary + up to 2 alternatives).
Widget planRideChip(
  BuildContext context,
  PlanResponse r,
  PlanLeg l, {
  bool quiet = false,
}) {
  final primary = l.line ?? '';
  final alts = [
    for (final a in l.altLines)
      if (a.isNotEmpty && a != primary) a,
  ].toSet().toList();
  if (alts.isEmpty)
    return _singleRideChip(context, r, primary, l.mode, quiet: quiet);
  final t = context.tones;
  return Wrap(
    spacing: 4,
    runSpacing: 4,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      _singleRideChip(context, r, primary, l.mode, quiet: quiet),
      for (final alt in alts.take(2))
        _singleRideChip(
          context,
          r,
          alt,
          r.lineMode(alt) ?? l.mode,
          quiet: quiet,
        ),
      if (alts.length > 2)
        Text(
          '+${alts.length - 2}',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: t.muted,
            fontFeatures: Ds.tabular,
          ),
        ),
    ],
  );
}

/// «αλλαγή άνετα» / «αλλαγή οριακά» (the tightest change counts) in its colour; null without a change.
(String, Color)? planChangeWords(
  BuildContext context,
  Itinerary it,
  PlanResponse r, {
  bool at = false,
}) {
  final slacks = planChangeSlacks(it);
  if (slacks.isEmpty) return null;
  final t = context.tones, l = context.l10n;
  final k = [for (var i = 0; i < slacks.length; i++) i]
      .reduce((a, b) => slacks[b] < slacks[a] ? b : a);
  final tight = changeTight(slacks[k]);
  if (!tight) return null;
  final rides = it.rides;
  final stop = k + 1 < rides.length && rides[k + 1].fromStop != null
      ? titleCase(r.stopName(rides[k + 1].fromStop!))
      : '';
  return (
    at && stop.isNotEmpty
        ? (tight ? l.plannerChangeTightAt(stop) : l.plannerChangeEasyAt(stop))
        : (tight ? l.plannerChangeTight : l.plannerChangeEasy),
    tight ? t.late : t.onTime,
  );
}

class PlanRow extends StatelessWidget {
  const PlanRow({
    super.key,
    required this.it,
    required this.r,
    required this.ix,
    required this.now,
    required this.onTap,
    this.best = false,
  });
  final Itinerary it;
  final PlanResponse r;
  final TripIndex? ix;
  final bool now; // leaving now: a live bus may stand for the first ride
  final VoidCallback onTap;
  final bool best; // #1 ranked option when multiple plans exist

  @override
  Widget build(BuildContext context) {
    final first = it.rides.firstOrNull;
    final mode = first?.mode ?? r.lineMode(first?.line ?? '');
    if (now &&
        (mode == 'suburban' || mode == 'rail') &&
        Deps.of(context).api.city.rail) {
      final step = planSteps(
        it,
        r,
        ix,
      ).firstWhere((s) => s.kind != StepKind.walk);
      return TrainBoard(
        key: ObjectKey(it),
        step: step,
        reachMin: 0,
        itinerary: it,
        builder: (reading) => _row(context, reading),
      );
    }
    return _row(context, null);
  }

  Widget _row(BuildContext context, TrainReading? reading) {
    final t = context.tones;
    final l = context.l10n;
    final rides = it.rides;
    final shift = it.directShift(reading?.expectedAt);
    final ends = planWalkEnds(it);
    final first = rides.firstOrNull;
    final tight = planTightness(it, nowS: Deps.of(context).live.nowS);
    final change = tight == null ? planChangeWords(context, it, r) : null;
    Widget walk(int m) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.directions_walk, size: 17, color: t.muted),
        Text(
          '$m',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: t.muted,
            fontFeatures: Ds.tabular,
          ),
        ),
      ],
    );
    bool isBus(PlanLeg ride) =>
        PlanMode.forRide(ride.mode ?? r.lineMode(ride.line ?? '')) ==
        PlanMode.bus;
    bool quietRide(PlanLeg ride) => now && isBus(ride) && !ride.live;
    final firstBus = rides.where(isBus).firstOrNull;
    final quiet = firstBus != null && quietRide(firstBus);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: quiet ? t.surface : t.card,
        borderRadius: BorderRadius.circular(Ds.rMd),
        child: AccessibleTap(
          onTap: onTap,
          borderRadius: BorderRadius.circular(Ds.rMd),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${planClock(it.departAt)} – ${planClock(it.arriveAt + shift)}',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: quiet ? t.muted : t.ink,
                        fontFeatures: Ds.tabular,
                      ),
                    ),
                    Text(
                      '${((it.durationS + shift) / 60).round()}′',
                      style: TextStyle(
                        fontSize: 13,
                        color: t.muted,
                        fontFeatures: Ds.tabular,
                      ),
                    ),
                    if (best && tight == null) _bestBadge(context),
                    if (tight != null) _tightBadge(context, tight),
                    if (rides.any(
                      (ride) => ride.serviceStatus == 'unconfirmed',
                    ))
                      _unconfirmedBadge(context),
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (ends.first > 0) walk(ends.first),
                    for (var k = 0; k < rides.length; k++) ...[
                      if (k > 0 || ends.first > 0)
                        Icon(Icons.chevron_right, size: 16, color: t.muted),
                      planRideChip(
                        context,
                        r,
                        rides[k],
                        quiet: quietRide(rides[k]),
                      ),
                    ],
                    if (ends.last > 0) ...[
                      Icon(Icons.chevron_right, size: 16, color: t.muted),
                      walk(ends.last),
                    ],
                    if (first != null)
                      if (reading?.tooEarly == true)
                        Text(
                          l.routeTrainTooEarly,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        )
                      else ...[
                        _FirstRide(
                          it: it,
                          r: r,
                          now: now,
                          train: reading?.train,
                        ),
                        if (first.fromStop != null)
                          Text(
                            l.plannerFromStop(
                              titleCase(r.stopName(first.fromStop!)),
                            ),
                            style: TextStyle(fontSize: 13, color: t.muted),
                          ),
                        if (change case (final words, final color))
                          Text(
                            words,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: color,
                            ),
                          ),
                      ],
                  ],
                ),
                if (rides.any(
                  (ride) =>
                      ride.altLines.any((a) => a.isNotEmpty && a != ride.line),
                ))
                  Text(
                    l.plannerFirstToArrive,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: t.muted,
                    ),
                  ),
                if (rides
                        .where(
                          (ride) =>
                              ride.serviceStatus == 'unconfirmed' &&
                              officialNoticeUri(ride.serviceNoticeUrl) != null,
                        )
                        .firstOrNull
                    case final uncertain?)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () {
                        final uri = officialNoticeUri(
                          uncertain.serviceNoticeUrl,
                        );
                        if (uri != null) {
                          launchUrl(uri, mode: LaunchMode.externalApplication);
                        }
                      },
                      child: Text(context.l10n.plannerServiceNotice),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bestBadge(BuildContext context) {
    final t = context.tones;
    return Container(
      key: const ValueKey('planBestBadge'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: t.onTime.withValues(alpha: .12),
        border: Border.all(color: t.onTime),
        borderRadius: BorderRadius.circular(Ds.rSm),
      ),
      child: Text(
        context.l10n.plannerBestChoice,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: t.onTime,
        ),
      ),
    );
  }

  Widget _tightBadge(BuildContext context, PlanTightness tight) {
    final t = context.tones;
    return Container(
      key: const ValueKey('planTightBadge'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Ds.warningWash(t),
        border: Border.all(color: t.late),
        borderRadius: BorderRadius.circular(Ds.rSm),
      ),
      child: Text(
        tight.reason == PlanTightReason.missed
            ? context.l10n.plannerLikelyMissed
            : context.l10n.plannerTight,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: t.late,
        ),
      ),
    );
  }

  Widget _unconfirmedBadge(BuildContext context) {
    final t = context.tones;
    return Container(
      key: const ValueKey('planUnconfirmedBadge'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Ds.warningWash(t),
        border: Border.all(color: t.late),
        borderRadius: BorderRadius.circular(Ds.rSm),
      ),
      child: Text(
        context.l10n.plannerServiceUnconfirmed,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: t.late,
        ),
      ),
    );
  }
}

// Bus departures come from the ranked plan. Rail keeps its existing station predictions.
class _FirstRide extends StatefulWidget {
  const _FirstRide({
    required this.train,
    required this.it,
    required this.r,
    required this.now,
  });
  final Itinerary it;
  final PlanResponse r;
  final bool now;
  final RailDeparture? train;

  @override
  State<_FirstRide> createState() => _FirstRideState();
}

class _FirstRideState extends State<_FirstRide> {
  int _at = 0;
  StasyPick?
  _stasy; // departure of the metro or tram from its station timetable
  Timer? _timer;

  String? get _mode {
    final l = widget.it.rides.firstOrNull;
    return l == null ? null : l.mode ?? widget.r.lineMode(l.line ?? '');
  }

  bool get _stasyMode => _mode == 'tram' || _mode == 'metro';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.now || _timer != null) return;
    if (_stasyMode && Deps.of(context).api.city.rail) {
      _loadStasy();
      _timer = Timer.periodic(
        const Duration(minutes: 5),
        (_) => _loadStasy(),
      ); // a timetable: no need to ask often
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  // The STASY timetable at the boarding station: the departure of the planned line and way.
  Future<void> _loadStasy() async {
    final api = Deps.of(context).api;
    final live = Deps.of(context).live;
    final ride = widget.it.rides.first;
    if (ride.fromStop == null) return;
    try {
      final body = await api.stasyDepartures(widget.r.stopName(ride.fromStop!));
      final now = live.nowS;
      final pick = pickStasy(
        body,
        line: widget.r.lineLabel(ride.line ?? ''),
        headsign: ride.headsign,
        plannedInS: ride.departAt - now,
      );
      if (mounted) {
        setState(() {
          _stasy = pick;
          _at = now;
        });
      }
    } catch (_) {
      /* the plan's own time stays */
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    final nowS = Deps.of(context).live.nowS;
    final ride = widget.it.rides.first;
    if (widget.now && ride.live && isPlanBus(ride, widget.r)) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          EtaChip(mins(max(0, ride.departAt - nowS)), live: true),
          const SizedBox(width: 4),
          Text(
            l.plannerLiveDeparture,
            style: TextStyle(fontSize: 12, color: t.muted),
          ),
        ],
      );
    }
    if (widget.train case final d?) {
      if (d.cancelled) {
        return Row(
          key: const ValueKey('planTrainCancelled'),
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              planClock(ride.departAt),
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: t.muted,
                decoration: TextDecoration.lineThrough,
                fontFeatures: Ds.tabular,
              ),
            ),
            const SizedBox(width: 6),
            const CancelledChip(),
          ],
        );
      }
      final inS = d.expected.millisecondsSinceEpoch ~/ 1000 - nowS;
      if (inS > -30) {
        final late = railDelayMin(d);
        return Row(
          key: const ValueKey('planTrainLive'),
          mainAxisSize: MainAxisSize.min,
          children: [
            EtaChip(mins(max(0, inS)), live: true),
            if (late > 0) ...[
              const SizedBox(width: 4),
              Text(
                '+$late′',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: t.late,
                  fontFeatures: Ds.tabular,
                ),
              ),
            ],
          ],
        );
      }
    }
    // A metro or tram leaving now: the minutes to it by the timetable, an estimate («~4′ εκτ.»), within the hour.
    if (widget.now && _stasyMode && Deps.of(context).api.city.rail) {
      final inS = _stasy == null
          ? ride.departAt - nowS
          : _stasy!.inS - (nowS - _at);
      if (inS > -30 && inS < 3600) {
        final text = '~${mins(max(0, inS))}';
        return Semantics(
          label: '$text ${l.mapMetroSchedule}',
          excludeSemantics: true,
          child: EstimateChip(
            text,
            key: const ValueKey('planStasyEstimate'),
            suffix: l.plannerEstShort,
          ),
        );
      }
    }
    return Semantics(
      label: '${planClock(ride.departAt)} ${l.plannerScheduled}',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.schedule, size: 14, color: t.muted),
          const SizedBox(width: 3),
          Text(
            planClock(ride.departAt),
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: t.ink,
              fontFeatures: Ds.tabular,
            ),
          ),
          if (isPlanBus(ride, widget.r)) ...[
            const SizedBox(width: 4),
            Text(
              l.plannerScheduled,
              style: TextStyle(fontSize: 12, color: t.muted),
            ),
          ],
        ],
      ),
    );
  }
}

/// UX v2 7C: every trip on one time axis, to compare without reading: when it starts, when it ends, how long
/// each part is (a ride in its line's colour with its name, a walk thin and grey). A tap picks a bar; under them
/// the picked one in words, with its steps one tap away.
class PlanTimeline extends StatefulWidget {
  const PlanTimeline({
    super.key,
    required this.its,
    required this.r,
    required this.onOpen,
  });
  final List<Itinerary> its;
  final PlanResponse r;
  final void Function(Itinerary) onOpen;

  @override
  State<PlanTimeline> createState() => _PlanTimelineState();
}

class _PlanTimelineState extends State<PlanTimeline> {
  Itinerary? _picked; // the picked trip itself: an index would move to the next trip when one before it goes

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    final its = widget.its;
    if (its.isEmpty) return const SizedBox.shrink();
    final on =
        its.where((it) => identical(it.original, _picked)).firstOrNull ??
        its.first;
    const q = 15 * 60; // the axis in quarters of an hour
    final t0 = its.map((i) => i.departAt).reduce(min) ~/ q * q;
    final t1 = (its.map((i) => i.arriveAt).reduce(max) + q - 1) ~/ q * q;
    final ticks = [for (var s = t0; s <= t1; s += q) s];
    const labelW = 40.0; // «08:15» at 11 px, with air
    final tight = planTightness(on, nowS: Deps.of(context).live.nowS);
    final first = on.rides.firstOrNull;
    final steps = planSteps(on, widget.r, null);
    final from = (label: '', pts: [on.legs.first.fromAt]);
    final to = (label: '', pts: [on.legs.last.toAt]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final w = box.maxWidth;
            double x(int s) => (s - t0) / max(1, t1 - t0) * w;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 18,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      for (final (k, s) in ticks.indexed)
                        if (k %
                                max(
                                  1,
                                  (labelW / (w / max(1, ticks.length - 1)))
                                      .ceil(),
                                ) ==
                            0)
                          Positioned(
                            left: (x(s) - 18).clamp(0, w - 36),
                            width: 36,
                            child: Text(
                              planClock(s),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11,
                                color: t.muted,
                                fontFeatures: Ds.tabular,
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
                for (var i = 0; i < its.length; i++)
                  AccessibleTap(
                    key: ValueKey('bar-$i'),
                    selected: its[i] == on,
                    label:
                        '${planClock(its[i].departAt)} – ${planClock(its[i].arriveAt)}',
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => setState(() => _picked = its[i].original),
                    child: Container(
                      margin: const EdgeInsets.only(top: 6),
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      decoration: BoxDecoration(
                        color: its[i] == on ? t.indicator : null,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Builder(
                            builder: (context) {
                              final left = x(its[i].departAt)
                                  .clamp(0, max(0, w - 140))
                                  .toDouble();
                              final tight = planTightness(
                                its[i],
                                nowS: Deps.of(context).live.nowS,
                              );
                              return Padding(
                                padding: EdgeInsets.only(left: left),
                                child: SizedBox(
                                  width: max(0, w - left),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${planClock(its[i].departAt)} → ${planClock(its[i].arriveAt)} · ${(its[i].durationS / 60).round()}′',
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: its[i] == on
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            color: t.ink,
                                            fontFeatures: Ds.tabular,
                                          ),
                                        ),
                                      ),
                                      if (tight != null)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            left: 6,
                                          ),
                                          child: Text(
                                            tight.reason ==
                                                    PlanTightReason.missed
                                                ? l.plannerLikelyMissed
                                                : l.plannerTight,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: t.late,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 3),
                          SizedBox(
                            height: 22,
                            width: w,
                            child: CustomPaint(
                              painter: _BarPainter(
                                it: its[i],
                                r: widget.r,
                                t0: t0,
                                t1: t1,
                                ticks: ticks,
                                tones: t,
                                accent: t.accent,
                                suburban: l.commonSuburban,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 6),
        Text(l.plannerTapBar, style: TextStyle(fontSize: 12, color: t.muted)),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          l.plannerGoAt(planClock(on.departAt)),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            fontFeatures: Ds.tabular,
                          ),
                        ),
                        if (first != null) ...[
                          planRideChip(context, widget.r, first),
                          if (first.altLines.any(
                            (a) => a.isNotEmpty && a != first.line,
                          ))
                            Text(
                              l.plannerFirstToArrive,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: t.muted,
                              ),
                            ),
                          // The ride's own clock only when it is not the time to leave (a walk comes first).
                          if (planClock(first.departAt) !=
                              planClock(on.departAt))
                            Text(
                              planClock(first.departAt),
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                fontFeatures: Ds.tabular,
                              ),
                            ),
                        ],
                      ],
                    ),
                    if (tight != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          tight.reason == PlanTightReason.missed
                              ? l.plannerLikelyMissed
                              : l.plannerTight,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: t.late,
                          ),
                        ),
                      ),
                    for (final (k, step) in steps.indexed)
                      if (step.kind != StepKind.walk) ...[
                        if (step.to.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              l.routeGetOff(titleCase(step.to)),
                              style: TextStyle(fontSize: 13.5, color: t.ink),
                            ),
                          ),
                        StepExitLine(
                          steps: steps,
                          index: k + 1 < steps.length && steps[k + 1].exit
                              ? k + 1
                              : k,
                          from: from,
                          to: to,
                        ),
                      ],
                  ],
                ),
              ),
              FilledButton.tonal(
                onPressed: () => widget.onOpen(on),
                child: Text(l.plannerSteps),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Where the timeline draws each ride (7C): [want] holds each ride's true span on the axis (left, right, in px,
/// in order) and the width its label needs; a short ride (M2's 3′ in a 54′ trip) grows to that width, around its
/// middle, but never over the ride before or after it nor out of [0, w]. Squeezed between two, it takes what is left.
List<(double, double)> fitRideSpans(
  List<(double, double, double)> want,
  double w,
) {
  final out = <(double, double)>[];
  for (var i = 0; i < want.length; i++) {
    final (a, b, need) = want[i];
    final lo = out.isEmpty
        ? 0.0
        : out.last.$2 + 1; // after the ride before, as drawn
    final hi = i + 1 < want.length
        ? min(w, want[i + 1].$1 - 1)
        : w; // before the next one starts
    var l = a, r = max(b, a + 4);
    if (r - l < need) {
      final mid = (a + b) / 2;
      l = mid - need / 2;
      r = mid + need / 2;
      if (l < lo) (l, r) = (lo, lo + need);
      if (r > hi) (l, r) = (max(lo, hi - need), hi);
    }
    l = l.clamp(lo, max(lo, hi)).toDouble();
    r = r.clamp(l, max(l, hi)).toDouble();
    out.add((l, r));
  }
  return out;
}

/// The name on a ride's bar of the timeline (7C): its line as the rider reads it ([PlanResponse.lineDisplay]); a
/// Προαστιακός corridor's name that does not [fits] its bar gives way to [short] («Προαστιακός»), never the code.
String planBarLabel(
  PlanResponse r,
  PlanLeg l,
  String short,
  bool Function(String) fits,
) {
  final mode = l.mode ?? r.lineMode(l.line ?? '') ?? 'bus';
  if (mode == 'bus' || mode == 'trolley')
    return r.lineLabel(l.line ?? ''); // as its badge
  final name = r.lineDisplay(l.line ?? '');
  return (mode == 'suburban' || mode == 'rail') && !fits(name) ? short : name;
}

@visibleForTesting
(Color, Color) planBarColors(
  PlanResponse r,
  PlanLeg l,
  Tones tones,
  Color accent,
) {
  final mode = l.mode ?? r.lineMode(l.line ?? '') ?? 'bus';
  final bus = mode == 'bus' || mode == 'trolley';
  final bg = (bus ? null : _hex(r.lineColor(l.line ?? ''))) ?? accent;
  final fg = bus
      ? tones.onAccent
      : badgeTextColor(bg, _hex(r.lineTextColor(l.line ?? '')));
  return (bg, fg);
}

class _BarPainter extends CustomPainter {
  _BarPainter({
    required this.it,
    required this.r,
    required this.t0,
    required this.t1,
    required this.ticks,
    required this.tones,
    required this.accent,
    required this.suburban,
  });
  final Itinerary it;
  final PlanResponse r;
  final int t0, t1;
  final List<int> ticks;
  final Tones tones;
  final Color accent;
  final String suburban; // a Προαστιακός bar too short for its corridor's name says this («Προαστιακός»), never the code

  static const minRide = 28.0; // a ride's bar is never narrower than this (room permitting): «M2» stays readable

  @override
  void paint(Canvas c, Size size) {
    final w = size.width, h = size.height, mid = h / 2;
    double x(int s) => (s - t0) / max(1, t1 - t0) * w;
    final grid = Paint()
      ..color = tones.rule
      ..strokeWidth = 1;
    for (final s in ticks) {
      c.drawLine(Offset(x(s), 0), Offset(x(s), h), grid);
    }
    final walk = Paint()
      ..color = tones.muted
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    // The waits: a thin dotted line between the parts.
    final wait = Paint()
      ..color = tones.grabber
      ..strokeWidth = 1.5;
    // The walks and waits first: a short ride widened to show its name is drawn over them.
    final rides = <(PlanLeg, Color, TextPainter)>[];
    var end = it.departAt;
    for (final l in it.legs) {
      if (l.departAt > end) {
        for (var p = x(end); p < x(l.departAt); p += 5) {
          c.drawLine(
            Offset(p, mid),
            Offset(min(p + 2, x(l.departAt)), mid),
            wait,
          );
        }
      }
      if (l.kind == 'walk') {
        if (l.arriveAt > l.departAt)
          c.drawLine(
            Offset(x(l.departAt), mid),
            Offset(max(x(l.departAt) + 1, x(l.arriveAt)), mid),
            walk,
          );
      } else {
        final (bg, fg) = planBarColors(r, l, tones, accent);
        TextPainter label(String s) => TextPainter(
          text: TextSpan(
            text: s,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final room = max(minRide, x(l.arriveAt) - x(l.departAt));
        bool fits(String s) {
          final p = label(s);
          final ok = p.width + 8 <= room;
          p.dispose();
          return ok;
        }

        rides.add((l, bg, label(planBarLabel(r, l, suburban, fits))));
      }
      end = max(end, l.arriveAt);
    }
    final spans = fitRideSpans([
      for (final (l, _, tp) in rides)
        (x(l.departAt), x(l.arriveAt), max(minRide, tp.width + 8)),
    ], w);
    for (final (k, (_, bg, tp)) in rides.indexed) {
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTRB(spans[k].$1, 1, spans[k].$2, h - 1),
        const Radius.circular(6),
      );
      c.drawRRect(rect, Paint()..color = bg);
      if (tp.width + 6 <= rect.width)
        tp.paint(
          c,
          Offset(rect.left + (rect.width - tp.width) / 2, mid - tp.height / 2),
        );
      tp.dispose();
    }
  }

  @override
  bool shouldRepaint(_BarPainter o) =>
      o.it != it ||
      o.t0 != t0 ||
      o.t1 != t1 ||
      o.tones != tones ||
      o.suburban != suburban;
}
