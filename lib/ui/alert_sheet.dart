// Screen 7 · Ειδοποίησέ με: minutes or stops before the bus reaches the user's stop, with what that
// means right now; or (screen 16) "Πες μου πότε να φύγω": the walk from where the user is, and a few
// minutes at the stop before the bus. Creates a one-off rule (or a weekly one) that the background
// service watches.

import 'package:flutter/material.dart';

import '../background/ios_push.dart' show PushStatus;
import '../background/service.dart';
import '../core/athens_time.dart';
import '../core/eta.dart';
import '../core/geo.dart';
import '../core/last_bus.dart';
import '../core/leave.dart';
import '../core/models.dart';
import '../core/rules.dart';
import '../data/live.dart';
import '../data/locate.dart';
import '../l10n/l10n.dart';
import 'stop_screen.dart';
import 'theme.dart';
import 'widgets.dart';

const oneOffS = 2 * 60 * 60; // a one-off alert watches for 2 hours
const oneOffNextRunS =
    12 * 60 * 60; // no live bus yet: watch for the next one, up to 12 hours
const lateAlertMin = 5; // "Πες μου και αν αργεί": a delay of this many minutes

/// When a one-off alert ends: two hours for a live arrival, twelve hours when it watches for the
/// next run at a stop with no live bus right now.
int oneOffUntilS(int nowS, {required bool liveArrival}) =>
    nowS + (liveArrival ? oneOffS : oneOffNextRunS);

/// The snackbar after a new alert. [push] is iOS's: where the push server stands on the rule after the sync
/// (null: Android, or nothing to say).
String alertMessage(
  AppLocalizations s, {
  required bool ok,
  PushStatus? push,
  required int days,
  required bool exact,
  required bool leave,
  required String line,
}) => !ok
    ? s.commonNoNotificationPermission
    : push == PushStatus.pending
    ? s.alertPushPending
    : push == PushStatus.refused
    ? s.alertPushRefused
    : days != 0
    ? '${s.alertWeeklySet(alertDaysLabel(s, days))}${exact ? '' : ' ${s.alertWeeklyInexact}'}'
    : leave
    ? s.alertLeaveSet(line)
    : s.alertSet(line);

/// The days of a repeating alert, named in the copy: the three presets the quick alert flow offers, and
/// the two-letter days for any other mask.
String alertDaysLabel(AppLocalizations s, int days) {
  if (days == 0x1F) return s.alertRepeatWeekdays;
  if (days == 0x7F) return s.alertRepeatEveryDay;
  if (days == 0x60) return s.alertRepeatWeekend;
  final names = [
    s.rulesDayMon,
    s.rulesDayTue,
    s.rulesDayWed,
    s.rulesDayThu,
    s.rulesDayFri,
    s.rulesDaySat,
    s.rulesDaySun,
  ];
  return [
    for (var i = 0; i < 7; i++)
      if (days & (1 << i) != 0) names[i],
  ].join(', ');
}

String _alertRepeatAction(AppLocalizations s, int days) => switch (days) {
  0x7F => s.alertRepeatEveryDayAction,
  0x60 => s.alertRepeatWeekendAction,
  _ => s.alertRepeatWeekdaysAction,
};

/// Opens the alert sheet for [stop] and [line]. With an [arrival], it follows that bus (and its
/// stop index); without one, it schedules an alert for the line's next run at this stop (up to 12 h).
Future<void> showAlertSheet(
  BuildContext context, {
  required StopRef stop,
  Arrival? arrival,
  String? line,
  bool leave = false,
}) async {
  final lineId = arrival?.line ?? line;
  if (lineId == null || lineId.isEmpty) return;
  final d = Deps.of(context);
  LineStatic? st = d.live.statics[lineId];
  if (st == null) {
    try {
      st = await d.api.lineStatic(lineId);
    } catch (_) {
      return;
    }
  }
  final lineStatic = st;
  if (!context.mounted) return;
  final ids = stopIdsNear(
    lineStatic,
    stop.name,
    stop.lat,
    stop.lon,
    stopId: stop.stopId,
  ).toSet();
  String? variantId;
  var i = -1;
  if (arrival != null) {
    final variant = lineStatic.variants[arrival.variant];
    if (variant == null) return;
    variantId = arrival.variant;
    // The arrival knows its own pass (a loop lists its first stop twice): the first match of the id would bind the other.
    final own = arrival.stopIndex;
    i =
        own != null &&
            own >= 0 &&
            own < variant.stops.length &&
            ids.contains(variant.stops[own])
        ? own
        : variant.stops.indexWhere(ids.contains);
  } else {
    for (final e in lineStatic.variants.entries) {
      final k = e.value.stops.indexWhere(ids.contains);
      if (k >= 0) {
        variantId = e.key;
        i = k;
        break;
      }
    }
  }
  if (variantId == null || i < 0) return;
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => AlertSheet(
      stop: stop,
      line: lineId,
      variantId: variantId!,
      st: lineStatic,
      stopIndex: i,
      etaS: arrival?.etaS,
      leave: leave,
    ),
  );
}

/// The general "notify me when it's about to pass" bell: any line at a stop, even with no live
/// bus passing now (the alert watches for the next run instead of only the next two hours).
Future<void> showLineAlertSheet(
  BuildContext context, {
  required StopRef stop,
  required String line,
  Arrival? arrival,
  bool leave = false,
}) => showAlertSheet(
  context,
  stop: stop,
  arrival: arrival,
  line: line,
  leave: leave,
);

/// "HH:MM" of [s] seconds after an Athens midnight (past 24:00 too).
String dayClock(int s) =>
    '${(s ~/ 3600 % 24).toString().padLeft(2, '0')}:${(s % 3600 ~/ 60).toString().padLeft(2, '0')}';

/// «Ειδοποίησέ με για το τελευταίο» (screen 24): a notification [beforeMin] minutes before the last run
/// of today's timetable passes stop [i] of [variantId]. Returns whether it is set and what to tell the user.
Future<({bool ok, String msg})> remindLast(
  BuildContext context, {
  required String line,
  required LineStatic st,
  required String variantId,
  required int i,
  required String stopName,
  int beforeMin = 15,
}) async {
  final d = Deps.of(context);
  final s = context.l10n;
  final now = DateTime.now().toUtc();
  ({bool ok, String msg}) no(String msg) => (ok: false, msg: msg);
  try {
    final sched = await d.api.lineSchedule(line);
    final r = sched == null ? null : lastRun(sched, st, variantId, i);
    if (r == null) return no(s.alertNoSchedule(line));
    final at = scheduleMomentUtc(sched!, r.atStopS, now);
    if (at.isBefore(now)) return no(s.alertLastGone(line, dayClock(r.atStopS)));
    if (!context.mounted || !await AlertService.ensurePermissions(context)) {
      return no(s.commonNoNotificationPermission);
    }
    var fire = at.subtract(Duration(minutes: beforeMin));
    if (fire.isBefore(now)) fire = now.add(const Duration(seconds: 5));
    await AlertService.noteAt(
      fire,
      s.alertLastNoteTitle(line),
      s.alertLastNoteBody(
        titleCase(stopName),
        dayClock(r.atStopS),
        gtfsClock(r.t),
      ),
    );
    // A weekday only when the last run is more than a day away (see lastRunDayLabel).
    final clock = dayClock(r.atStopS);
    final msg = lastRunDayLabel(now, at) == null
        ? s.alertLastSet(beforeMin, line, clock)
        : s.alertLastSetDay(
            beforeMin,
            line,
            _onWeekday(s, athensWall(at).weekday),
            clock,
          );
    return (ok: true, msg: msg);
  } catch (_) {
    return no(s.alertScheduleOffline);
  }
}

String _onWeekday(AppLocalizations s, int weekday) => switch (weekday) {
  DateTime.monday => s.alertOnMonday,
  DateTime.tuesday => s.alertOnTuesday,
  DateTime.wednesday => s.alertOnWednesday,
  DateTime.thursday => s.alertOnThursday,
  DateTime.friday => s.alertOnFriday,
  DateTime.saturday => s.alertOnSaturday,
  _ => s.alertOnSunday,
};

class AlertSheet extends StatefulWidget {
  const AlertSheet({
    super.key,
    required this.stop,
    required this.line,
    required this.variantId,
    required this.st,
    required this.stopIndex,
    this.etaS,
    this.leave = false,
  });
  final StopRef stop;
  final String line, variantId;
  final LineStatic st;
  final int stopIndex;
  final int? etaS; // the bus it was opened from: for "when to leave" now
  final bool leave; // opened as «Φύγε εγκαίρως» (from a trip)

  @override
  State<AlertSheet> createState() => _AlertSheetState();
}

class _AlertSheetState extends State<AlertSheet> {
  AlertMode mode = AlertMode.minutes;
  int n = 5;
  late bool leave = widget.leave; // «Φύγε εγκαίρως»
  int margin = 3; // minutes at the stop before the bus
  int? walk; // minutes on foot from the user's position; null until asked
  bool locating = false;
  bool late = false; // "Πες μου και αν αργεί"
  bool everyBus = false; // «Για κάθε λεωφορείο»
  // The weekly repeat presets: weekdays, every day or weekend.
  int repeatDays = 0x1F;

  // The user's position, asked only when "when to leave" is picked; the sheet says why first.
  Future<void> _locate() async {
    setState(() => locating = true);
    final p = await myPosition();
    if (!mounted) return;
    setState(() {
      locating = false;
      walk = p == null
          ? null
          : walkMinutes(distM(p, (widget.stop.lat, widget.stop.lon)));
    });
    if (p == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.l10n.alertNoLocation)));
      setState(() => walk = Deps.of(context).store.walkMin.clamp(1, 60));
    }
  }

  late bool live = Deps.of(context).store.liveDefault;

  Variant get v => widget.st.variants[widget.variantId]!;

  // Where the bus is when the alert fires: n stops back, or the stop about n minutes back at the
  // typical speed when no live data says otherwise.
  (String, int)? get meaning {
    final i = widget.stopIndex;
    if (mode == AlertMode.stops) {
      final k = i - n;
      return k < 0 ? null : (widget.st.stops[v.stops[k]]?.name ?? '', n);
    }
    final offs = widget.st.offsetsFor(widget.variantId);
    final back = n * 60 * 4.2;
    for (var k = i - 1; k >= 0; k--) {
      if (offs[i] - offs[k] >= back)
        return (widget.st.stops[v.stops[k]]?.name ?? '', i - k);
    }
    return null;
  }

  Rule _rule({required int days}) {
    final now = DateTime.now().toUtc();
    final wall = athensWall(now);
    final m = wall.hour * 60 + wall.minute;
    final start = ((m - 10) ~/ 5 * 5).clamp(0, 1380);
    return Rule(
      id: '${now.microsecondsSinceEpoch}',
      line: widget.line,
      variant: widget.variantId,
      stopIndex: widget.stopIndex,
      stopId: v.stops[widget.stopIndex],
      stopName: widget.stop.name,
      mode: leave ? AlertMode.minutes : mode,
      n: leave ? (walk ?? 0) + margin : n,
      kind: leave ? RuleKind.leave : RuleKind.arrive,
      days: days,
      startMin: start,
      endMin: (start + 45).clamp(0, 1440),
      untilS: days != 0
          ? null
          : oneOffUntilS(
              now.millisecondsSinceEpoch ~/ 1000,
              liveArrival: widget.etaS != null,
            ),
      live: live,
      lateMin: late ? lateAlertMin : null,
      everyBus: everyBus,
      city: Deps.of(context).store.city.id,
    );
  }

  bool _saving = false; // one rule per tap: the wait for the push server must not let a second tap add another

  Future<void> _create({required int days}) async {
    if (_saving) return;
    _saving = true;
    try {
      await _save(days: days);
    } finally {
      _saving = false;
    }
  }

  Future<void> _save({required int days}) async {
    final d = Deps.of(context);
    final weekly = days != 0;
    final ok = await AlertService.ensurePermissions(context, weekly: weekly);
    final exact = !weekly || await AlertService.exactAllowed();
    if (!mounted) return;
    final rule = _rule(days: days);
    d.store.putRule(rule);
    await AlertService.sync(d.store);
    final push = ok
        ? await AlertService.pushStatus(rule.id)
        : null; // iOS: the server may not have the alert yet
    if (!mounted) return;
    final msg = alertMessage(
      context.l10n,
      ok: ok,
      push: push,
      days: days,
      exact: exact,
      leave: leave,
      line: widget.line,
    );
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _last() async {
    if (_saving)
      return; // an alert is being saved: this sheet closes when it is done
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final r = await remindLast(
      context,
      line: widget.line,
      st: widget.st,
      variantId: widget.variantId,
      i: widget.stopIndex,
      stopName: widget.stop.name,
    );
    if (mounted) nav.pop();
    messenger.showSnackBar(SnackBar(content: Text(r.msg)));
  }

  // Screen 16: "Φύγε σε N′", the bar now / walk / wait, and how early to be at the stop.
  List<Widget> _leave(Tones t) {
    final s = context.l10n;
    final w = walk;
    if (w == null) {
      return [
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.alertWalkQuestion,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                s.alertWalkExplain,
                style: TextStyle(fontSize: 13.5, height: 1.35, color: t.muted),
              ),
              const SizedBox(height: 10),
              FilledButton.tonalIcon(
                onPressed: locating ? null : _locate,
                icon: const Icon(Icons.my_location),
                label: Text(locating ? s.commonLocating : s.alertUseMyLocation),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
      ];
    }
    final eta = widget.etaS;
    final inMin = eta == null ? null : leaveInMinutes(eta, w, margin);
    final wait = eta == null
        ? null
        : (eta / 60).floor() - w - (inMin ?? 0).clamp(0, 999);
    return [
      const SizedBox(height: 16),
      if (inMin != null)
        Text(
          inMin <= 0 ? s.alertLeaveNow : s.alertLeaveIn(inMin),
          style: const TextStyle(
            fontSize: 40,
            fontWeight: FontWeight.w700,
            height: 1.05,
          ),
        ),
      Text(
        [
          if (inMin != null && inMin > 0) s.alertAtClock(clockIn(inMin * 60)),
          s.alertWalkTo(w, titleCase(widget.stop.name)),
          if (inMin != null && inMin < 0) s.alertTooLate,
        ].join(' · '),
        style: TextStyle(
          fontSize: 14,
          color: inMin != null && inMin < 0 ? t.late : t.muted,
        ),
      ),
      if (inMin != null) ...[
        const SizedBox(height: 10),
        Builder(
          builder: (context) {
            final segments = [
              if (inMin > 0) (inMin, t.surface, t.ink, s.alertBarNow(inMin)),
              (w, t.indicator, t.ink, s.alertBarWalk(w)),
              if ((wait ?? 0) > 0)
                (
                  wait!,
                  lineColor(Deps.of(context).store, widget.line).bg,
                  lineColor(Deps.of(context).store, widget.line).fg,
                  s.alertBarWait(wait),
                ),
            ];
            final scaled = MediaQuery.textScalerOf(context).scale(12.5) > 16;
            if (scaled) {
              return Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final seg in segments)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: _bar(seg.$2, seg.$3, seg.$4),
                    ),
                ],
              );
            }
            return ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 36),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final seg in segments)
                        Expanded(
                          flex: seg.$1,
                          child: _bar(seg.$2, seg.$3, seg.$4),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
      const SizedBox(height: 14),
      Text(
        s.alertBeAtStop,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: t.muted,
        ),
      ),
      const SizedBox(height: 6),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final m in const [1, 3, 5, 10])
            ChoiceChip(
              label: Text(s.alertMarginBefore(m)),
              selected: margin == m,
              onSelected: (_) => setState(() => margin = m),
            ),
        ],
      ),
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(s.alertWalk, style: TextStyle(fontSize: 13, color: t.muted)),
          IconButton(
            tooltip: s.commonLess,
            onPressed: w > 1 ? () => setState(() => walk = w - 1) : null,
            icon: const Icon(Icons.remove),
          ),
          Text(
            '$w′',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          IconButton(
            tooltip: s.commonMore,
            onPressed: w < 60 ? () => setState(() => walk = w + 1) : null,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      Text(
        s.alertLeaveLateHint,
        style: TextStyle(fontSize: 13, color: t.muted),
      ),
    ];
  }

  Widget _bar(Color bg, Color fg, String s) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 36),
    child: Container(
      color: bg,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Text(
        s,
        textAlign: TextAlign.center,
        softWrap: true,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final s = context.l10n;
    final mean = meaning;
    final unit = mode == AlertMode.minutes ? '′' : '';
    final under = mode == AlertMode.minutes
        ? s.alertBeforeArrives
        : s.alertStopsBefore(n);
    // The options unfold below the button: the sheet scrolls when they no longer fit.
    return SingleChildScrollView(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 +
              MediaQuery.of(context).viewInsets.bottom +
              MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                LineBadge(widget.line),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SectionHeading(
                        s.alertTitle(titleCase(widget.stop.name)),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        s.alertToward(titleCase(v.headsign)),
                        style: TextStyle(fontSize: 13, color: t.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (leave)
              ..._leave(t)
            else ...[
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton.filledTonal(
                    tooltip: s.commonLess,
                    onPressed: n > 1 ? () => setState(() => n--) : null,
                    icon: const Icon(Icons.remove),
                  ),
                  const SizedBox(width: 24),
                  SizedBox(
                    width: 140,
                    child: Column(
                      children: [
                        Text(
                          '$n$unit',
                          style: const TextStyle(
                            fontSize: 52,
                            fontWeight: FontWeight.w700,
                            height: 1,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        Text(
                          under,
                          style: TextStyle(fontSize: 14, color: t.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 24),
                  IconButton.filledTonal(
                    tooltip: s.commonMore,
                    onPressed: n < (mode == AlertMode.minutes ? 30 : 10)
                        ? () => setState(() => n++)
                        : null,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: t.surface,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: mean == null
                    ? Text(
                        s.alertNearStart,
                        style: TextStyle(fontSize: 14, height: 1.35),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.alertMeansNow,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: t.muted,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              StopsDots(
                                mean.$2,
                                color: lineColor(
                                  Deps.of(context).store,
                                  widget.line,
                                ).bg,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(text: s.alertWhenAt),
                                      TextSpan(
                                        text: titleCase(mean.$1),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      TextSpan(
                                        text: s.alertWhenAtTail(mean.$2),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            s.alertTimeUpdates,
                            style: TextStyle(fontSize: 13, color: t.muted),
                          ),
                        ],
                      ),
              ),
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                onPressed: leave && walk == null
                    ? null
                    : () => _create(days: 0),
                child: Text(
                  leave
                      ? s.alertLeaveButton
                      : mode == AlertMode.minutes
                      ? s.alertNotifyMinutes(n)
                      : s.alertNotifyStops(n),
                  style: const TextStyle(fontSize: 16),
                ),
              ),
            ),
            if (!leave) ...[
              const SizedBox(height: 6),
              Center(
                child: Text(
                  widget.etaS == null
                      ? (s.localeName == 'en'
                            ? 'A one-off alert is valid for 12 hours.'
                            : 'Η εφάπαξ ειδοποίηση ισχύει για 12 ώρες.')
                      : s.alertOneOffExpiryNote,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: t.muted),
                ),
              ),
            ],
            // The live card on the lock screen, in sight under the button: Android's card, iPhone's Live Activity
            // from the push server (#37).
            SwitchListTile(
              key: const ValueKey('alertLive'),
              contentPadding: EdgeInsets.zero,
              title: Text(s.alertLiveLockScreen),
              subtitle: Text(
                live ? s.alertLiveLockScreenSub : s.alertNotificationOnly,
              ),
              value: live,
              onChanged: (x) => setState(() => live = x),
            ),
            // One default above; the modes, «αν αργεί», weekly and the last run fold here.
            Theme(
              data: Theme.of(context)
                  .copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                initiallyExpanded: widget.leave,
                tilePadding: EdgeInsets.zero,
                title: Text(
                  s.alertMoreOptions,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                children: [
                  const SizedBox(height: 4),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<int>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(
                          value: 0,
                          label: Text(s.alertModeMinutes),
                        ),
                        ButtonSegment(value: 1, label: Text(s.alertModeStops)),
                        ButtonSegment(value: 2, label: Text(s.alertModeLeave)),
                      ],
                      selected: {leave ? 2 : mode.index},
                      onSelectionChanged: (s) => setState(() {
                        leave = s.first == 2;
                        if (leave) return;
                        mode = AlertMode.values[s.first];
                        n = mode == AlertMode.minutes ? 5 : 3;
                      }),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(s.alertEveryBus),
                    subtitle: Text(s.alertEveryBusSub),
                    value: everyBus,
                    onChanged: (x) => setState(() => everyBus = x),
                  ),
                  // citybus.gr buses send no delay (delay_s is null): a late alert would never fire.
                  if (!Deps.of(context).store.city.citybus)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(s.alertLateToo),
                      subtitle: Text(s.alertLateTooSub(lateAlertMin)),
                      value: late,
                      onChanged: (x) => setState(() => late = x),
                    ),
                  const SizedBox(height: 8),
                  SectionHeading(
                    s.alertRepeat,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final (mask, label) in [
                        (0x1F, s.alertRepeatWeekdays),
                        (0x7F, s.alertRepeatEveryDay),
                        (0x60, s.alertRepeatWeekend),
                      ])
                        ChoiceChip(
                          label: Text(label),
                          selected: repeatDays == mask,
                          onSelected: (_) => setState(() => repeatDays = mask),
                        ),
                    ],
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.repeat),
                    title: Text(
                      _alertRepeatAction(s, repeatDays),
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: leave && walk == null
                        ? null
                        : () => _create(days: repeatDays),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.nightlight_outlined),
                    title: Text(
                      s.alertLastOfDay,
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(s.alertLastOfDaySub),
                    onTap: _last,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
