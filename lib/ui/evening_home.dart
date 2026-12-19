import 'dart:async';

import 'package:flutter/material.dart';

import '../background/service.dart';
import '../core/evening_plan.dart';
import '../core/geo.dart';
import '../core/models.dart';
import '../core/plan.dart';
import '../data/api.dart';
import '../data/store.dart';
import '../l10n/l10n.dart';
import 'go_home_card.dart';
import 'map_sel.dart';
import 'plan_rows.dart';
import 'route_screen.dart';
import 'theme.dart';
import 'trip_focus.dart' show openWalk;
import 'widgets.dart';

void showEveningBackup(BuildContext context, Pt me, Pt home, {TripIndex? ix}) {
  openPage(
    context.l10n.eveningHomeTitle,
    EveningHome._details(me: me, home: home, ix: ix, freshStart: true),
  );
}

/// The smart card and its expanded list share the same query and presentation.
class EveningHome extends StatefulWidget {
  const EveningHome({
    super.key,
    required this.me,
    required this.home,
    this.ix,
    this.visible = true,
  }) : details = false,
       seed = null,
       freshStart = false;

  const EveningHome._details({
    required this.me,
    required this.home,
    this.ix,
    this.seed,
    this.freshStart = false,
  }) : details = true,
       visible = true;

  final Pt me, home;
  final TripIndex? ix;
  final bool details, visible, freshStart;
  final ({
    PlanResponse? last,
    PlanResponse? fresh,
    List<EveningOption> options,
    int? at,
    Object? recommended,
  })?
  seed;

  @override
  State<EveningHome> createState() => _EveningHomeState();
}

class _EveningHomeState extends State<EveningHome> {
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;
  Api? _api;
  (Pt, Pt)? _ends;
  PlanResponse? _last, _fresh;
  List<EveningOption> _options = [];
  Object? _recommended;
  int? _plannedAt;
  late bool _needFresh = widget.freshStart;
  bool _visible = false, _failed = false, _polling = false, _alertBusy = false;
  int _revision = 0, _alertChoice = 0;
  HomeLeave? _alert;
  String? _alertFrom; // the grid cell the armed reminder was set from; null: armed before it was recorded

  int get _now => Deps.of(context).live.nowS;
  List<EveningOption> get _catchable =>
      _options.where((o) => o.canCatch(_now)).toList();

  /// The grid cell of both ends: a reminder armed here stays here. A move within the cell (a few
  /// hundred metres) still updates it; a different origin keeps it until the rider changes it.
  String get _contextKey {
    final (from, to) = _ends!;
    return '${from.$1},${from.$2}|${to.$1},${to.$2}';
  }

  @override
  void initState() {
    super.initState();
    if (widget.seed case final seed?) {
      _last = seed.last;
      _fresh = seed.fresh;
      _options = seed.options;
      _plannedAt = seed.at;
      _recommended = seed.recommended;
    }
    _lifecycle = AppLifecycleListener(onStateChange: (_) => _watch());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final api = Deps.of(context).api;
    if (_api != api) {
      _api = api;
      if (_ends != null) _reset();
    }
    _ends ??= (approxPoint(widget.me), approxPoint(widget.home));
    _visible = ModalRoute.isCurrentOf(context) ?? true;
    _watch();
  }

  @override
  void didUpdateWidget(EveningHome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_ends != (approxPoint(widget.me), approxPoint(widget.home))) {
      _reset();
      _watch();
    } else if (oldWidget.visible != widget.visible) {
      _watch();
    }
  }

  void _reset() {
    _revision++;
    _polling = false;
    _ends = (approxPoint(widget.me), approxPoint(widget.home));
    _last = _fresh = null;
    _options = [];
    _plannedAt = null;
    _recommended = null;
    _failed = false;
  }

  bool get _inFront =>
      widget.visible &&
      _visible &&
      (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) ==
          AppLifecycleState.resumed;

  void _watch() {
    _timer?.cancel();
    if (!_inFront) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _inFront) unawaited(_poll());
    });
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _poll());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    if (_polling || !_inFront) return;
    final api = _api!;
    final (from, to) = _ends!;
    final revision = _revision;
    bool current() => mounted && revision == _revision;
    final now = _now;
    final choice = _alertChoice;
    bool currentAlert() => current() && _inFront && choice == _alertChoice;
    _polling = true;
    try {
      final saved = await AlertService.homeLeave();
      final savedFrom = await AlertService.homeLeaveFrom();
      if (!current() || !_inFront) return;
      // A reminder armed from another place is the rider's: these endpoints' plans cannot drop it.
      // A reminder from before the origin was recorded keeps the old behaviour.
      final savedPlace = saved == null ? null : savedFrom;
      final sameContext = savedPlace == null || savedPlace == _contextKey;
      // The stop boards are live. The last itineraries are scheduled and cache for a minute.
      final replan = _plannedAt == null || now - _plannedAt! >= 60;
      final last = replan
          ? (await api.planTry(from, to, afterS: now, last: true)).plan
          : _last;
      if (!current() || !_inFront) return;
      if (last == null) {
        _useTimetable();
        return;
      }
      final boards = <String, List<Boarding>?>{};
      Future<List<EveningOption>> options(PlanResponse? fresh) async {
        final plans = [last, ?fresh];
        final stops = {
          for (final p in plans)
            for (final it in p.itineraries) ?it.rides.firstOrNull?.fromStop,
        };
        await Future.wait(
          stops.difference(boards.keys.toSet()).map((stop) async {
            boards[stop] = await api.boardings(stop);
          }),
        );
        return eveningOptions(plans, boards, previous: _options);
      }

      var fresh = _fresh;
      var next = await options(fresh);
      if (!current() || !_inFront) return;
      final recommended = _recommended;
      final catchable = next.where((o) => o.canCatch(_now));
      final lostRecommendation =
          recommended != null && !catchable.any((o) => o.key == recommended);
      final lostReminder =
          currentAlert() &&
          sameContext &&
          saved != null &&
          saved.at > _now &&
          !catchable.any((o) => o.key.toString() == saved.trip);
      PlanResponse? freshLookup;
      var freshFailed = false;
      if (_needFresh || lostRecommendation || lostReminder) {
        // Check the next rides as well as the final rides of the night.
        freshLookup = (await api.planTry(from, to, afterS: _now)).plan;
        if (!current() || !_inFront) return;
        freshFailed = freshLookup == null;
        if (freshLookup != null) {
          fresh = freshLookup;
          next = await options(fresh);
        }
      }
      if (!current() || !_inFront) return;
      setState(() {
        _last = last;
        if (replan) _plannedAt = now;
        _needFresh = freshFailed;
        _fresh = fresh;
        _options = next;
        _failed = false;
        _recommended = _catchable.firstOrNull?.key;
        if (currentAlert() && !_alertBusy) {
          _alert = saved;
          _alertFrom = savedPlace;
        }
      });
      if (!freshFailed && sameContext && saved != null && saved.at > _now && currentAlert()) {
        await _updateAlert(saved, boards, freshLookup, currentAlert);
      }
    } catch (_) {
      if (current() && _inFront) _useTimetable();
    } finally {
      if (current()) _polling = false;
    }
  }

  void _useTimetable() {
    setState(() {
      _plannedAt = null;
      _options = eveningOptions([?_last, ?_fresh], {}, previous: _options);
      _failed = true;
    });
  }

  EveningOption? get _lastTrip {
    EveningOption? latest;
    for (final option in _catchable) {
      if (!identical(option.plan, _last)) continue;
      if (latest == null || option.trip.departAt > latest.trip.departAt) {
        latest = option;
      }
    }
    return latest;
  }

  Future<void> _updateAlert(
    HomeLeave saved,
    Map<String, List<Boarding>?> boards,
    PlanResponse? freshLookup,
    bool Function() current,
  ) async {
    bool ifCurrent(HomeLeave? stored) => current() && stored == saved;
    final trip = _options
        .where((o) => o.key.toString() == saved.trip)
        .firstOrNull;
    if (trip == null) {
      // A missing run can still be in the next-rides plan. Only clear it
      // after that lookup succeeds for these endpoints.
      if (freshLookup != null) await _changeAlert(null, ifCurrent: ifCurrent);
      return;
    }
    if (boards[trip.first.fromStop] == null) return;
    if (!trip.canCatch(_now)) {
      if (freshLookup != null) await _changeAlert(null, ifCurrent: ifCurrent);
    } else if (trip.live && trip.leaveAt != saved.at) {
      await _changeAlert(trip, ifCurrent: ifCurrent);
    }
  }

  Future<void> _changeAlert(
    EveningOption? option, {
    bool Function(HomeLeave?)? ifCurrent,
  }) async {
    if (_alertBusy) return;
    final explicit = ifCurrent == null;
    if (explicit) _alertChoice++;
    final revision = _revision;
    final l = context.l10n;
    setState(() => _alertBusy = true);
    try {
      if (option == null) {
        await AlertService.cancelHomeLeave(ifCurrent: ifCurrent);
      } else {
        if (explicit &&
            !await AlertService.ensurePermissions(context, weekly: true)) {
          return;
        }
        if (!mounted || revision != _revision) return;
        final latest = _options.where((o) => o.key == option.key).firstOrNull;
        if (latest == null || !latest.canCatch(_now)) return;
        final key = latest.key.toString();
        await AlertService.setHomeLeave(
          key,
          latest.leaveAt,
          l.plannerLeaveNow,
          l.eveningHomeTitle,
          // A live delay moves the saved time, but the reminder keeps the ends it was armed for.
          from: explicit ? _contextKey : _alertFrom,
          ifCurrent: ifCurrent ?? (_) => mounted && revision == _revision,
        );
      }
      final saved = await AlertService.homeLeave();
      final savedFrom = await AlertService.homeLeaveFrom();
      if (mounted && revision == _revision) {
        setState(() {
          _alert = saved;
          _alertFrom = saved == null ? null : savedFrom;
        });
      }
    } catch (_) {
      if (mounted && revision == _revision && _inFront) {
        final saved = await AlertService.homeLeave();
        final savedFrom = await AlertService.homeLeaveFrom();
        if (!mounted || revision != _revision || !_inFront) return;
        setState(() {
          _alert = saved;
          _alertFrom = saved == null ? null : savedFrom;
        });
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.eveningAlertFailed)));
      }
    } finally {
      if (mounted) setState(() => _alertBusy = false);
    }
  }

  String _lines(EveningOption o) =>
      o.trip.rides.map((r) => o.plan.lineDisplay(r.line ?? '')).join(' → ');

  String _leave(EveningOption o) {
    final l = context.l10n;
    final min = (o.leaveAt - _now) ~/ 60;
    return min > 0 ? l.plannerLeaveIn(min) : l.plannerLeaveNow;
  }

  void _expand() {
    final l = context.l10n;
    openPage(
      l.eveningHomeTitle,
      EveningHome._details(
        me: widget.me,
        home: widget.home,
        ix: widget.ix,
        seed: (
          last: _last,
          fresh: _fresh,
          options: _options,
          at: _plannedAt,
          recommended: _recommended,
        ),
      ),
    );
  }

  Future<void> _open(EveningOption selected) async {
    var ix = widget.ix;
    if (ix == null) {
      final revision = _revision;
      try {
        ix = await _api!.trips();
      } catch (_) {
        // The itinerary remains usable with the planner's stops and times.
      }
      if (!mounted ||
          !_inFront ||
          ModalRoute.of(context)?.isCurrent == false ||
          revision != _revision) {
        return;
      }
    }
    final o = _options.where((o) => o.key == selected.key).firstOrNull;
    if (o == null || !o.canCatch(_now)) {
      unawaited(_poll());
      return;
    }
    final l = context.l10n;
    ix ??= const TripIndex(v: '', s: [], l: {});
    final it = o.adjusted, r = o.plan;
    final steps = planSteps(it, r, ix);
    final draw = planDraw(
      it,
      r,
      firstVehicle: o.live ? o.boarding?.vehicle : null,
      trackFirst: true,
    );
    openRoute(
      context,
      ix: ix,
      steps: steps,
      from: (label: l.goHomeMyLocation, pts: [widget.me]),
      to: (label: l.commonHome, pts: [widget.home]),
      live: true,
      itinerary: it,
      planResponse: r,
      draw: draw,
      evening: true,
      timed: (depart: _date(o.leaveAt), arrive: _date(it.arriveAt)),
    );
  }

  DateTime _date(int seconds) =>
      DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final options = _catchable, best = options.firstOrNull;
    final walk = _last?.walkOnlyS ?? _fresh?.walkOnlyS;
    final status = _failed
        ? l.eveningUnavailable
        : _last == null
        ? l.plannerTimedLoading
        : l.eveningNoTrips;
    if (!widget.details) {
      if (_failed && best == null && walk == null) {
        return TripCard(
          me: widget.me,
          ix: widget.ix,
          to: widget.home,
          home: true,
        );
      }
      final min = best == null ? 0 : (best.leaveAt - _now) ~/ 60;
      return SmartShell(
        key: const ValueKey('eveningHomeCard'),
        onTap: best == null && walk != null
            ? () => openWalk(widget.home)
            : _expand,
        title: l.eveningHomeTitle,
        lines: [
          if (best != null && min <= 0) l.plannerLeaveNow,
          if (best != null)
            _lines(best)
          else if (walk != null)
            l.eveningWalk((walk + 59) ~/ 60)
          else
            status,
          if (best != null && !best.live) l.eveningTimetable,
        ],
        minutesLabel: min > 0 ? l.goHomeLeaveIn : null,
        minutes: min > 0 ? l.minutesShort(min) : null,
      );
    }
    final last = _lastTrip;
    // A reminder armed here: for this place's ends. One armed elsewhere is the rider's too, but this
    // place's rows cannot claim it, even when they run the same trip.
    bool armed(EveningOption o) =>
        _alert != null &&
        _alert!.at >= _now &&
        (_alertFrom == null || _alertFrom == _contextKey) &&
        o.key.toString() == _alert!.trip;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (walk != null)
          OutlinedButton.icon(
            onPressed: () => openWalk(widget.home),
            icon: const Icon(Icons.directions_walk),
            label: Text(l.eveningWalk((walk + 59) ~/ 60)),
          ),
        if (options.isEmpty && walk == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(status),
          ),
        for (final o in options) ...[
          Text(
            '${_leave(o)}${o.live ? '' : ' · ${l.eveningTimetable}'}',
            style: Ds.badge,
          ),
          PlanRow(
            it: o.adjusted,
            r: o.plan,
            ix: widget.ix,
            now: false,
            onTap: () => _open(o),
          ),
          if (eveningBackup(o, options) case final backup?)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => _open(backup),
                child: Text(
                  l.eveningPlanB(_lines(backup), planClock(backup.leaveAt)),
                ),
              ),
            ),
          if ((last != null && o.key == last.key) || armed(o))
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: _alertBusy
                    ? null
                    : () => _changeAlert(armed(o) ? null : o),
                icon: Icon(
                  armed(o)
                      ? Icons.notifications_off_outlined
                      : Icons.notifications_active_outlined,
                ),
                label: Text(armed(o) ? l.eveningCancelAlert : l.eveningAlert),
              ),
            ),
          const SizedBox(height: 12),
        ],
        // A reminder armed from another place is kept, never silently dropped; the rider can cancel it here.
        if (_alert case final alert?
            when alert.at >= _now &&
                _alertFrom != null &&
                _alertFrom != _contextKey &&
                !options.any(armed))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l.eveningAlertElsewhere(planClock(alert.at)),
                    style: Ds.meta.copyWith(color: context.tones.muted),
                  ),
                ),
                TextButton(
                  onPressed: _alertBusy ? null : () => _changeAlert(null),
                  child: Text(l.eveningCancelAlert),
                ),
              ],
            ),
          ),
        if (_failed)
          TextButton(
            onPressed: () => showPlanner(
              from: (label: l.goHomeMyLocation, pts: [widget.me]),
              to: (label: l.commonHome, pts: [widget.home]),
            ),
            child: Text(l.plannerTitle),
          ),
      ],
    );
  }
}
