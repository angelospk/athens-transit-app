// The home sheet's smart card (docs/DESIGN-home.md), one at a time (core/home_sheet.dart pickSmart):
// «Πάμε δουλειά» on a weekday morning at home, «Γυρνάς σπίτι» away from home, else the next bus of a
// favourite stop; without «Σπίτι» and favourites it asks where home is. The trip cards show the next
// bus there is time to walk to; «Γυρνάς σπίτι» also the last runs home today, the first to go on top.
// A tap plans the trip.

import 'dart:async';

import 'package:flutter/material.dart';

import '../background/widget.dart'
    show clearHomeWidget, pushHomeWidget, widgetGeneration;
import '../core/athens_time.dart';
import '../core/city.dart';
import '../core/eta.dart';
import '../core/geo.dart';
import '../core/go_home.dart';
import '../core/home_sheet.dart';
import '../core/leave.dart';
import '../core/models.dart';
import '../core/nearby.dart' show greekCaps, stopIdAt;
import '../data/live.dart' show stopIdsNear;
import '../data/stop_board.dart';
import '../l10n/l10n.dart';
import 'active_poll.dart';
import 'evening_home.dart';
import 'alert_sheet.dart' show dayClock;
import 'map_sel.dart';
import 'motion_fx.dart';
import 'planner_screen.dart' show askHome;
import 'stop_screen.dart';
import 'theme.dart';
import 'widgets.dart';

const _lastSoonS =
    30 * 60; // the first last run within this: the warning colour

class SmartCard extends StatefulWidget {
  const SmartCard({
    super.key,
    required this.me,
    required this.ix,
    this.visible = true,
  });
  final Pt? me;
  final bool visible;
  final TripIndex? ix;

  @override
  State<SmartCard> createState() => _SmartCardState();
}

class _SmartCardState extends State<SmartCard>
    with WidgetsBindingObserver, ActivePollMixin {
  Timer? _clock; // the card changes at 06:00 and 10:00 even when nothing else redraws the sheet

  void _startClock() {
    if (!pollActive) return;
    _clock ??= Timer.periodic(const Duration(minutes: 1), (_) {
      if (pollActive && mounted) setState(() {});
    });
  }

  @override
  void onPollPause() {
    _clock?.cancel();
    _clock = null;
  }

  @override
  void onPollResume() {
    _startClock();
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _startClock();
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final me = widget.me, ix = widget.ix;
    final d = Deps.of(context);
    final store = d.store;
    final home = store.homePt, work = store.workPt;
    final hasFav = store.favs.any((f) => f.lines.isNotEmpty);
    // The trip cards plan the trip: in a city without the planner, only the next bus of a saved stop.
    final kind = !store.city.plan
        ? (hasFav ? Smart.nextFav : Smart.none)
        : pickSmart(
            utc: DateTime.fromMillisecondsSinceEpoch(
              d.live.nowS * 1000,
              isUtc: true,
            ),
            me: me,
            home: home,
            work: work,
            hasFav: hasFav,
          );
    final card = switch (kind) {
      Smart.toWork => TripCard(
        key: const ValueKey('work'),
        me: me!,
        ix: ix,
        to: work!,
        home: false,
      ),
      Smart.eveningHome => EveningHome(
        me: me!,
        home: home!,
        ix: ix,
        visible: widget.visible,
      ),
      Smart.goHome => TripCard(
        key: const ValueKey('home'),
        me: me!,
        ix: ix,
        to: home!,
        home: true,
      ),
      Smart.askHome => SmartShell(
        onTap: () => askHome(context),
        kicker: context.l10n.goHomeKickerHome,
        title: context.l10n.favsWhereHome,
        lines: [context.l10n.goHomeAskHomeSub],
      ),
      Smart.nextFav => me == null ? null : _NextFav(me: me, ix: ix),
      Smart.none => null,
    };
    // Another card (morning to evening, home set): it appears, the old one goes at once.
    return card == null
        ? const SizedBox.shrink()
        : Enter(key: ValueKey(kind), child: card);
  }
}

// The first saved stop in time-of-day order with a departure the user can catch on foot.
class _NextFav extends StatelessWidget {
  const _NextFav({required this.me, required this.ix});
  final Pt me;
  final TripIndex? ix;

  @override
  Widget build(BuildContext context) {
    final d = Deps.of(context);
    final lines = <String>{
      for (final fav in d.store.favs)
        if (distM(me, (fav.lat, fav.lon)) <= favouriteWalkRadiusM) ...fav.lines,
    };
    return ListenableBuilder(
      listenable: Listenable.merge([
        d.live.listenableForLines(lines),
        d.api.net,
      ]),
      builder: (context, _) => _card(context, d),
    );
  }

  Widget _card(BuildContext context, Deps d) {
    if (!d.api.net.value) return const SizedBox.shrink();
    final tx = context.l10n;
    final now = d.live.nowS;
    final at = DateTime.fromMillisecondsSinceEpoch(now * 1000, isUtc: true);
    for (final fav in d.store.favsByTime(at)) {
      final distance = distM(me, (fav.lat, fav.lon));
      if (distance > favouriteWalkRadiusM) continue;
      final walkS =
          (walkMinutes(distance) + 1) * 60; // time to reach the boarding point
      final id =
          fav.stopId ??
          (ix == null ? null : stopIdAt(ix!, fav.name, fav.lat, fav.lon));
      final board = StopBoard(
        d.live,
        name: fav.name,
        lat: fav.lat,
        lon: fav.lon,
        selected: fav.lines,
        stopId: id,
      );
      final a = board.arrivals.where((a) => a.etaS >= walkS).firstOrNull;
      if (a == null) continue;
      return SmartShell(
        onTap: () => mapSel.value = StopSel(
          StopRef(
            name: fav.name,
            lat: fav.lat,
            lon: fav.lon,
            lines: fav.lines,
            stopId: id,
          ),
        ),
        kicker: tx.goHomeKickerFrom(greekCaps(fav.name)),
        title: tx.goHomeNext(a.line, towards(a)),
        minutes: mins(a.etaS),
      );
    }
    return const SizedBox.shrink();
  }
}

/// The card's frame: a small kicker, a title, lines under it, and the minutes large on the right.
class SmartShell extends StatelessWidget {
  const SmartShell({
    super.key,
    required this.onTap,
    this.kicker,
    required this.title,
    this.lines = const [],
    this.minutesLabel,
    this.minutes,
    this.foot,
  });
  final VoidCallback onTap;
  final String? kicker;
  final String title;
  final List<String> lines;
  final String? minutesLabel, minutes;
  final Widget? foot;

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Material(
        color: t.ground,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: t.outline),
        ),
        child: AccessibleTap(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (kicker != null)
                        Text(
                          kicker!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            letterSpacing: .3,
                            fontWeight: FontWeight.w600,
                            color: t.accent,
                          ),
                        ),
                      if (kicker != null) const SizedBox(height: 2),
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      for (final l in lines)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            l,
                            style: TextStyle(fontSize: 12.5, color: t.muted),
                          ),
                        ),
                      ?foot,
                    ],
                  ),
                ),
                if (minutes != null) ...[
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (minutesLabel != null)
                        Text(
                          minutesLabel!,
                          style: TextStyle(fontSize: 11, color: t.muted),
                        ),
                      Tick(
                        value: minutes!,
                        child: Text(
                          minutes!,
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            color: t.accent,
                            height: 1.1,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// «Γυρνάς σπίτι» ([home]) or «Πάμε δουλειά»: the next bus to [to] there is time to walk to; home also
/// the last runs today, and the home widget gets them.
class TripCard extends StatefulWidget {
  const TripCard({
    super.key,
    required this.me,
    required this.ix,
    required this.to,
    required this.home,
  });
  final Pt me, to;
  final TripIndex? ix;
  final bool home;

  @override
  State<TripCard> createState() => _TripCardState();
}

/// The displayed next-bus estimate, adjusted for elapsed time; null once the bus has passed or the walk
/// window to reach its stop has closed.
@visibleForTesting
({HomeBoard b, Arrival a, int leaveS, int etaS})? goHomeNextForDisplay(
  ({HomeBoard b, Arrival a, int leaveS, int atS})? raw,
  int nowS,
) {
  if (raw == null) return null;
  final delta = nowS - raw.atS;
  final elapsedS = delta < 0 ? 0 : delta;
  if (raw.a.etaS <= elapsedS || elapsedS > raw.leaveS) return null;
  return (
    b: raw.b,
    a: raw.a,
    leaveS: raw.leaveS - elapsedS,
    etaS: raw.a.etaS - elapsedS,
  );
}

class _TripCardState extends State<TripCard>
    with WidgetsBindingObserver, ActivePollMixin {
  Object? _key; // what the ways home were found for: the position (to ~100 m), home and the index
  List<HomeBoard> _boards = [];
  List<HomeLast> _last = [];
  ({HomeBoard b, Arrival a, int leaveS, int atS})? _next;
  int _asked =
      0; // the newest next-bus poll: an older, slower one must not overwrite it
  Timer? _timer;

  void _startTimer() {
    if (!pollActive) return;
    // Every 5′ the timetables again (cached): one that failed offline comes back.
    _timer ??= Timer.periodic(const Duration(seconds: 30), (t) {
      if (!pollActive) return;
      if (_last.isEmpty || t.tick % 10 == 0) _loadLast();
      _loadNext();
    });
  }

  @override
  void onPollPause() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void onPollResume() {
    _startTimer();
    if (_boards.isNotEmpty) {
      if (_last.isEmpty) _loadLast();
      _loadNext();
    }
  }

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  bool get _athens => Deps.of(context).store.city == City.athens;

  void _refresh(Pt home) {
    final ix = widget.ix;
    if (ix == null) return;
    // A new timetable day (the backend turns it at Athens midnight) finds the ways and their last runs again.
    final w = athensWall(DateTime.now().toUtc());
    final key = (
      (widget.me.$1 * 1000).round(),
      (widget.me.$2 * 1000).round(),
      home,
      ix,
      (w.year, w.month, w.day),
    );
    if (key == _key) return;
    _key = key;
    _boards = homeBoards(ix, widget.me, home);
    _last = [];
    _next = null;
    // The home widget shows Athens (background/widget.dart): a card in another city leaves it alone.
    if (_boards.isEmpty && widget.home && _athens) clearHomeWidget();
    _loadLast();
    _loadNext();
  }

  Future<void> _loadLast() async {
    if (!widget.home) return; // to work: the next bus only
    final d = Deps.of(context);
    final boards = _boards;
    final lines = {for (final b in boards) b.line};
    final gen = widgetGeneration; // «Διαγραφή όλων» while this asks: its answer must not come back
    try {
      await d.live.loadStatics(lines);
      final got = await Future.wait(lines.map(d.api.cachedSchedule));
      final sched = <String, Map<String, dynamic>>{
        for (final (k, l) in lines.indexed) l: ?got[k],
      };
      if (!mounted || !identical(boards, _boards) || gen != widgetGeneration)
        return;
      setState(
        () => _last = lastHome(
          boards,
          sched,
          d.live.statics,
          now: DateTime.now().toUtc(),
        ),
      );
      if (_last.isNotEmpty && _athens)
        pushHomeWidget(d.store, _last, from: boards.first.stop, gen: gen);
    } catch (_) {
      /* offline: the card shows the next bus only */
    }
  }

  // The first bus of any way home that the user can still walk to its stop for.
  Future<void> _loadNext() async {
    if (!mounted || _boards.isEmpty) return;
    final d = Deps.of(context);
    final boards = _boards;
    final n = ++_asked;
    try {
      final (_, batch) = await (
        d.live.loadStatics({for (final b in boards) b.line}),
        d.live.nearbyLivesBatch([
          for (final b in boards) (lat: b.at.$1, lon: b.at.$2, lines: [b.line]),
        ]),
      ).wait;
      if (!batch.any((r) => r.anyFresh)) {
        if (mounted && n == _asked && identical(boards, _boards))
          setState(() {});
        return;
      }
      ({HomeBoard b, Arrival a, int leaveS, int atS})? best;
      final nowS = d.live.nowS;
      for (var i = 0; i < boards.length; i++) {
        final b = boards[i];
        final st = d.live.statics[b.line];
        final lineLive = batch[i].live[b.line];
        if (st == null || lineLive == null) continue;
        final walkS = walkMinutes(distM(widget.me, b.at)) * 60;
        final arrivals =
            [
                for (final id in stopIdsNear(
                  st,
                  b.stop,
                  b.at.$1,
                  b.at.$2,
                  stopId: b.stopId,
                ))
                  ...arrivalsAt(id, {b.line: st}, {b.line: lineLive}, nowS),
              ].where((a) => a.variant == b.variant).toList()
              ..sort((a, b) => a.etaS.compareTo(b.etaS));
        for (final a in arrivals) {
          if (a.etaS < walkS) continue;
          if (best == null || a.etaS - walkS < best.leaveS) {
            best = (b: b, a: a, leaveS: a.etaS - walkS, atS: nowS);
          }
          break;
        }
      }
      if (mounted && n == _asked && identical(boards, _boards)) {
        setState(() => _next = best);
      }
    } catch (_) {
      /* offline: keep the last estimate, but let its countdown expire */
      if (mounted && n == _asked && identical(boards, _boards)) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final tx = context.l10n;
    _refresh(widget.to);
    final now = DateTime.now().toUtc();
    final last = _last.where((x) => x.at.isAfter(now)).take(3).toList();
    final soon =
        last.isNotEmpty &&
        last.first.at.difference(now).inSeconds <= _lastSoonS;
    final n = goHomeNextForDisplay(_next, Deps.of(context).live.nowS);
    final title = n != null
        ? tx.goHomeWith(n.b.line, titleCase(n.b.stop))
        : _boards.isEmpty
        ? (widget.ix == null ? tx.commonSearching : tx.goHomeNoDirect)
        : tx.goHomeWith(_boards.first.line, titleCase(_boards.first.stop));
    return SmartShell(
      onTap: () => showPlanner(
        from: (label: tx.goHomeMyLocation, pts: [widget.me]),
        to: (
          label: widget.home ? tx.commonHome : tx.commonWork,
          pts: [widget.to],
        ),
      ),
      kicker: widget.home ? tx.goHomeKickerHome : tx.goHomeKickerWork,
      title: title,
      lines: [
        if (n != null) tx.goHomePassesIn(mins(n.etaS)),
        if (_boards.isEmpty && widget.ix != null) tx.goHomeTapForRoute,
        if (n == null && _boards.isNotEmpty) tx.stopNoBus,
      ],
      minutesLabel: n == null ? null : tx.goHomeLeaveIn,
      minutes: n == null
          ? null
          : (n.leaveS < 60
                ? tx.commonNow
                : tx.minutesShort((n.leaveS / 60).floor())),
      foot: last.isEmpty
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                tx.goHomeLast(
                  last.length,
                  last
                      .map((x) => tx.goHomeRunAt(x.line, dayClock(x.atS)))
                      .join(' · '),
                ),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: soon ? FontWeight.w700 : FontWeight.w400,
                  color: soon ? t.late : t.muted,
                ),
              ),
            ),
    );
  }
}
