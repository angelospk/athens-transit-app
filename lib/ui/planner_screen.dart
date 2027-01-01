// The middle tab · Διαδρομή: from here (or a picked place) to a stop, area, shop or address. The
// planner (core/tp.dart, the web's planner) finds the bus lines with no change or one; each result
// shows walking, riding and, when leaving now, the next bus live at the stop to board, so "leave in N′"
// is real. With «Μετρό, τραμ, προαστιακός» a metro, tram or Προαστιακός line between the two ends comes first
// (also offline: the estimates need no network). Above them all,
// «Επόμενες διαδρομές»: the backend's planner (core/plan.dart, /v2/plan, as the web) with up to three
// timed trips of any mode and up to three changes; a result opens as the others do. When they come, the
// metro estimates go and the bus lines follow as «Γραμμές κοντά, χωρίς ώρες» (as the web). A result opens the
// trip step by step (route_screen.dart), with «Φύγε εγκαίρως», «Πού κατεβαίνω;» and «Πες μου πότε να κατέβω».

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/eta.dart';
import '../core/city.dart';
import '../core/map_geo.dart' show isTram;
import '../core/geo.dart';
import '../core/leave.dart';
import '../core/line_stop.dart' show walkUrl;
import '../core/models.dart';
import '../core/nearby.dart';
import '../core/places_index.dart';
import '../core/plan.dart';
import '../core/plan_live.dart';
import '../core/plan_retry.dart';
import '../core/rail.dart' show Suburban;
import '../core/route_steps.dart';
import '../core/trip.dart' as tp;
import '../core/athens_time.dart';
import '../data/api.dart' as api show Api, Place, mergePlaces;
import '../data/live.dart' show nextArrivalsAt;
import '../data/locate.dart';
import '../data/store.dart';
import '../l10n/l10n.dart';
import 'active_poll.dart';
import 'alert_sheet.dart';
import 'map_sel.dart';
import 'plan_rows.dart';
import 'ride.dart';
import 'route_screen.dart';
import 'search.dart'
    show PlaceTitle, matchSavedPlaces, savedPlaceTitle, savedPlacesInCity;
import 'stop_screen.dart';
import 'theme.dart';
import 'widgets.dart';

// An end of the trip: its name and the points to walk from or to.
typedef _End = ({String label, List<Pt> pts});

/// Walking directions to [p] in the phone's map app (Apple Maps on iOS, Google Maps elsewhere).
Future<void> _openWalkTo(Pt p) async {
  final uri = walkUrl(
    p.$1,
    p.$2,
    ios: defaultTargetPlatform == TargetPlatform.iOS,
  );
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    /* no map app or browser */
  }
}

/// The next occurrence of a clock time in Athens, or explicitly tomorrow.
DateTime laterDeparture(
  TimeOfDay at,
  DateTime nowUtc, {
  bool tomorrow = false,
}) {
  final w = athensWall(nowUtc);
  if (!tomorrow && at.hour == w.hour && at.minute == w.minute)
    return nowUtc.toUtc();
  var wall = DateTime.utc(w.year, w.month, w.day, at.hour, at.minute);
  if (tomorrow ||
      wall.isBefore(DateTime.utc(w.year, w.month, w.day, w.hour, w.minute))) {
    wall = DateTime.utc(w.year, w.month, w.day + 1, at.hour, at.minute);
  }
  return athensInstant(wall);
}

/// Confirming the current minute means Now, so endpoint selection cannot expire it.
DateTime? departureChoice(
  TimeOfDay at,
  DateTime nowUtc, {
  bool tomorrow = false,
}) {
  final w = athensWall(nowUtc);
  if (!tomorrow && at.hour == w.hour && at.minute == w.minute) return null;
  return laterDeparture(at, nowUtc, tomorrow: tomorrow);
}

int laterAfterS(TimeOfDay at, DateTime nowUtc, {bool tomorrow = false}) =>
    laterDeparture(at, nowUtc, tomorrow: tomorrow).millisecondsSinceEpoch ~/
    1000;

String _departureLabel(BuildContext context, DateTime departure) {
  final w = athensWall(departure);
  final clock =
      '${w.hour.toString().padLeft(2, '0')}:${w.minute.toString().padLeft(2, '0')}';
  final now = athensWall(DateTime.now().toUtc());
  final day = DateTime.utc(w.year, w.month, w.day);
  final today = DateTime.utc(now.year, now.month, now.day);
  final label = day == today
      ? context.l10n.departureToday
      : day == today.add(const Duration(days: 1))
      ? context.l10n.departureTomorrow
      : '${w.day}/${w.month}';
  return '$label $clock';
}

// A non-null result distinguishes confirming Now from cancelling the dialog.
typedef _DepartureChoice = ({DateTime? at});

class _DeparturePicker extends StatefulWidget {
  const _DeparturePicker({this.initial});
  final DateTime? initial;
  @override
  State<_DeparturePicker> createState() => _DeparturePickerState();
}

class _DeparturePickerState extends State<_DeparturePicker> {
  late TimeOfDay _time;
  bool _tomorrow = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now().toUtc();
    final w = athensWall(widget.initial ?? now);
    _time = TimeOfDay(hour: w.hour, minute: w.minute);
    _tomorrow =
        widget.initial != null && athensDay(widget.initial!) != athensDay(now);
  }

  @override
  Widget build(BuildContext context) {
    final w = athensWall(DateTime.now().toUtc());
    final passed = _time.hour * 60 + _time.minute < w.hour * 60 + w.minute;
    final tomorrow = _tomorrow || passed;
    return AlertDialog(
      title: Text(context.l10n.plannerLater),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: Text(context.l10n.departureToday),
                selected: !tomorrow,
                onSelected: passed
                    ? null
                    : (_) => setState(() => _tomorrow = false),
              ),
              ChoiceChip(
                label: Text(context.l10n.departureTomorrow),
                selected: tomorrow,
                onSelected: (_) => setState(() => _tomorrow = true),
              ),
            ],
          ),
          TextButton.icon(
            key: const ValueKey('departureTime'),
            icon: const Icon(Icons.schedule),
            label: Text(
              '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}',
              style: const TextStyle(fontSize: 28),
            ),
            onPressed: () async {
              final got = await showTimePicker(
                context: context,
                initialTime: _time,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(alwaysUse24HourFormat: true),
                  child: child!,
                ),
              );
              if (got != null && mounted) setState(() => _time = got);
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.l10n.commonCancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, (
            at: departureChoice(
              _time,
              DateTime.now().toUtc(),
              tomorrow: tomorrow,
            ),
          )),
          child: Text(MaterialLocalizations.of(context).okButtonLabel),
        ),
      ],
    );
  }
}

class PlannerScreen extends StatefulWidget {
  const PlannerScreen({super.key, this.stopLines = const {}});
  final Map<PlanEnd, List<String>> stopLines;

  @override
  State<PlannerScreen> createState() => _PlannerScreenState();
}

// What the planner shows, kept for the page back reopens after a jump to the map (map_sel.dart).
typedef _Shown = ({_End? from, _End? to, DateTime? at, bool last, bool metro});
typedef _PlaceSources = ({
  TripIndex? stops,
  List<tp.MetroStation> metro,
  Suburban? suburban,
});

class _PlannerScreenState extends State<PlannerScreen> {
  _End? _from, _to;
  bool _locating = false, _metro = true, _failed = false;
  bool _autoLocate = true;
  bool _initialized = false;
  DateTime? _at; // UTC instant; null: now
  bool _last = false; // the last trip of the day (last=true)
  String? _transitFor; // the pair whose transit was asked for on close ends
  bool get _inAthens => Deps.of(context).api.city == City.athens;
  Set<PlanMode> get _modes =>
      _inAthens ? Deps.of(context).store.planModes : PlanMode.all;
  bool get _restricted => _modes.length != PlanMode.values.length;
  final _placeSources = ValueNotifier<_PlaceSources>((
    stops: null,
    metro: const [],
    suburban: null,
  ));
  TripIndex? get _ix => _placeSources.value.stops;
  List<tp.MetroStation> get _stations => _placeSources.value.metro;
  Suburban? get _sub => _placeSources.value.suburban;
  Set<String>? _known;
  List<tp.MetroStation> _railSt =
      []; // the same as the offline planner takes them

  Timer? _tick;

  @override
  void initState() {
    super.initState();
    planRequest.addListener(_request);
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted || ModalRoute.of(context)?.isCurrent == false) return;
      setState(
        () {},
      ); // drop departed trips and advance the timetable request window
      unawaited(_refreshBoards());
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    planRequest.removeListener(_request);
    _placeSources.dispose();
    super.dispose();
  }

  // Another screen asks for a trip (a run that did not start: «Άλλη επιλογή»; a stop's «Πώς πάω εκεί» /
  // «Ταξίδι από εδώ»). A start alone clears the old end: it belonged to another trip.
  void _request() {
    final r = planRequest.value;
    // A planner still closing (back from the map during the pop animation) leaves it to the new one.
    if (r == null || ModalRoute.of(context)?.isActive == false) return;
    planRequest.value = null;
    setState(() {
      if (r.from != null) _from = r.from;
      _to = r.to;
      _at = null;
      _last = false;
      _transitFor = null;
      _dropPlan();
    });
    if (_from == null && !_locating) _here();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      if (reopenedState(context) case final _Shown s) {
        _from = s.from;
        _to = s.to;
        _at = s.at;
        _last = s.last;
        _metro = s.metro;
        _autoLocate = false;
      }
      _init();
    }
    _request(); // asked before this tab was first built
  }

  // Each part on its own: without the line list or the metro the buses still plan.
  Future<void> _init() async {
    final api = Deps.of(context).api;
    _failed = false;
    try {
      final ix = await api.trips();
      if (mounted) {
        setState(() {
          _placeSources.value = (stops: ix, metro: _stations, suburban: _sub);
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
    try {
      final lines = await api.lines();
      if (mounted) setState(() => _known = {for (final l in lines) l.id});
    } catch (_) {
      /* every line of the index counts */
    }
    // metro.json holds Athens' metro, ISAP and tram only: another city plans with its buses.
    if (api.city.rail) {
      try {
        final m = await api.metro();
        if (mounted) {
          setState(() {
            final stations = [
              for (final s in m['stations'] as List)
                (
                  name: s['name'] as String,
                  lat: (s['lat'] as num).toDouble(),
                  lon: (s['lon'] as num).toDouble(),
                  lines: [for (final l in s['lines'] as List) l as String],
                ),
            ];
            _placeSources.value = (stops: _ix, metro: stations, suburban: _sub);
          });
        }
      } catch (_) {
        /* no metro suggestion */
      }
      try {
        final sub = await api.suburban();
        if (mounted) {
          setState(() {
            _placeSources.value = (stops: _ix, metro: _stations, suburban: sub);
            _railSt = tp.railStations(sub);
          });
        }
      } catch (_) {
        /* no suburban suggestion */
      }
    }
    if (mounted && _from == null && _autoLocate && !_locating)
      unawaited(_here());
  }

  // At start: the position only if location is already allowed; the map asks for it, with a reason.
  Future<void> _here() async {
    if (!_autoLocate) return;
    setState(() => _locating = true);
    final p = await knownPosition();
    if (!mounted || !_autoLocate) return;
    setState(() {
      _locating = false;
      if (_from == null &&
          p != null &&
          Deps.of(context).api.city.containsPlace(p)) {
        _from = (label: context.l10n.plannerMyLocation, pts: [p]);
      }
    });
  }

  String _pairKey(_End from, _End to) {
    String pts(List<Pt> ps) => ps.map((p) => '${p.$1},${p.$2}').join(';');
    return '${from.label}|${pts(from.pts)}|${to.label}|${pts(to.pts)}';
  }

  bool _noTransit(_End from, _End to) {
    final r = tp.endsRelation(from.label, from.pts, to.label, to.pts);
    return r == tp.EndsRelation.same ||
        (r == tp.EndsRelation.close && _transitFor != _pairKey(from, to));
  }

  void _dropPlan() {
    _timedKey = _planKey = null;
    _timed = null;
    _scheduledPlan = _livePlan = null;
    _boardsInFlight = null;
    _planBusy = false;
    _requeryAfter = null;
    _planSeq++;
  }

  void _clear() {
    setState(() {
      _from = _to = null;
      _at = null;
      _last = false;
      _autoLocate = _locating = false;
      _transitFor = null;
      _dropPlan();
    });
    clearTripPreview();
  }

  void _changeTo() {
    setState(() {
      _to = null;
      _transitFor = null;
      _dropPlan();
    });
  }

  Future<void> _pick(bool from) async {
    final got = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true, // with the keyboard up the sheet reached under the status bar and the island
      showDragHandle: true,
      builder: (_) => ValueListenableBuilder<_PlaceSources>(
        valueListenable: _placeSources,
        builder: (_, sources, _) => _PlacePicker(
          ix: sources.stops,
          stations: sources.metro,
          sub: sources.suburban,
          from: from,
        ),
      ),
    );
    if (got == null || !mounted) return;
    if (got == _PickOnMap.option) {
      _pickOnMap(from);
    } else if (got case final _End end) {
      setState(() {
        if (from) {
          _from = end;
        } else {
          _to = end;
        }
        _transitFor = null;
        _dropPlan();
      });
    }
  }

  void _pickOnMap(bool from) {
    final a = _from, b = _to, at = _at, last = _last, metro = _metro;
    final tx = context.l10n;
    final label = from ? tx.plannerMapOrigin : tx.plannerMapDestination;
    startPlannerMapPick((
      from: from,
      other: (from ? b : a)?.pts.firstOrNull,
      stopLines: widget.stopLines,
      restore: (pt) {
        final end = pt == null ? null : (label: label, pts: [pt]);
        return (
          from: from ? end ?? a : a,
          to: from ? b : end ?? b,
          at: at,
          last: last,
          metro: metro,
        );
      },
    ));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final from = _from, to = _to, ix = _ix;
    final relation = from != null && to != null
        ? tp.endsRelation(from.label, from.pts, to.label, to.pts)
        : null;
    final samePoint = relation == tp.EndsRelation.same;
    final close = relation == tp.EndsRelation.close;
    final pairKey = from != null && to != null ? _pairKey(from, to) : null;
    final walkFirst = close && _transitFor != pairKey;
    final rail = Deps.of(context)
        .api
        .city
        .rail; // a city with metro data (Athens)
    keepPageState(context, (
      from: from,
      to: to,
      at: _at,
      last: _last,
      metro: _metro,
    ));
    final body = SafeArea(
      top: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
        children: [
          Container(
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    children: [
                      _endTile(
                        t,
                        Icons.trip_origin,
                        context.l10n.plannerFrom,
                        from?.label ??
                            (_locating
                                ? context.l10n.commonLocating
                                : context.l10n.plannerWhereAreYou),
                        () => _pick(true),
                        lines: widget.stopLines[from],
                      ),
                      Divider(height: 1, indent: 52, color: t.rule),
                      _endTile(
                        t,
                        Icons.place,
                        context.l10n.plannerTo,
                        to?.label ?? context.l10n.plannerWhereTo,
                        () => _pick(false),
                        lines: widget.stopLines[to],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: context.l10n.plannerSwap,
                  icon: const Icon(Icons.swap_vert),
                  onPressed: () => setState(() {
                    final f = _from;
                    _from = _to;
                    _to = f;
                    _transitFor = null;
                    _dropPlan();
                  }),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (samePoint) _samePointCard(t),
          if (!samePoint && !walkFirst)
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (from == null || to == null)
                  ActionChip(
                    avatar: const Icon(Icons.map_outlined, size: 18),
                    label: Text(context.l10n.plannerPickOnMap),
                    onPressed: () => _pickOnMap(from == null),
                  ),
                ChoiceChip(
                  label: Text(context.l10n.plannerNow),
                  selected: _at == null && !_last,
                  onSelected: (_) => setState(() {
                    _at = null;
                    _last = false;
                  }),
                ),
                ChoiceChip(
                  avatar: const Icon(Icons.schedule, size: 18),
                  label: Text(
                    _at == null
                        ? context.l10n.plannerLater
                        : _departureLabel(context, _at!),
                  ),
                  selected: _at != null,
                  onSelected: (_) async {
                    final got = await showDialog<_DepartureChoice>(
                      context: context,
                      builder: (_) => _DeparturePicker(initial: _at),
                    );
                    if (got != null && mounted) {
                      setState(() {
                        _at = got.at;
                        _last = false;
                      });
                    }
                  },
                ),
                ChoiceChip(
                  key: const ValueKey('plannerLast'),
                  avatar: const Icon(Icons.nightlight_outlined, size: 18),
                  label: Text(_lastLabel(context)),
                  selected: _last,
                  onSelected: (_) => setState(() {
                    _at = null;
                    _last = true;
                  }),
                ),
                if (rail && !_restricted) _metroChip(ix, from, to),
              ],
            ),
          if (!samePoint && !walkFirst && _inAthens) _modeChips(),
          if (close && from != null && to != null) ...[
            _walkCard(t, tp.endsGapM(from.pts, to.pts), tp.centre(to.pts)),
            if (walkFirst)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: const ValueKey('plannerShowTransit'),
                  onPressed: () => setState(() => _transitFor = pairKey),
                  child: Text(context.l10n.plannerShowTransit),
                ),
              ),
          ],
          const SizedBox(height: 8),
          if (ix == null && !_failed)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: LiveStatus(
                  label: context.l10n.plannerTimedLoading,
                  child: const CircularProgressIndicator(),
                ),
              ),
            ),
          if (ix == null && _failed)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  LiveStatus(
                    child: Text(
                      context.l10n.plannerLinesFailed,
                      style: TextStyle(color: t.muted),
                    ),
                  ),
                  TextButton(
                    onPressed: _init,
                    child: Text(context.l10n.commonRetry),
                  ),
                ],
              ),
            ),
          if (ix != null &&
              from != null &&
              to != null &&
              !samePoint &&
              !walkFirst)
            ..._results(t, ix, from, to),
          if (ix != null && (from == null || to == null))
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                from == null
                    ? context.l10n.plannerPickFrom
                    : rail
                    ? context.l10n.plannerPickTo
                    : context.l10n.plannerPickToBus,
                style: TextStyle(color: t.muted),
              ),
            ),
        ],
      ),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.plannerTitle),
        actions: [
          if (from != null || to != null)
            TextButton(
              onPressed: _clear,
              child: Text(context.l10n.plannerClear),
            ),
        ],
      ),
      body: body,
    );
  }

  Widget _modeChips() {
    final selected = _modes;
    final l = context.l10n;
    return Wrap(
      spacing: 8,
      children: [
        for (final (mode, label) in [
          (PlanMode.bus, l.plannerModeBus),
          (PlanMode.metro, l.commonMetro),
          (PlanMode.tram, l.commonTram),
          (PlanMode.suburban, l.commonSuburban),
        ])
          FilterChip(
            key: ValueKey('plannerMode-${mode.name}'),
            label: Text(label),
            selected: selected.contains(mode),
            onSelected: selected.length == 1 && selected.contains(mode)
                ? null
                : (_) => setState(
                    () => Deps.of(context).store.togglePlanMode(mode),
                  ),
          ),
      ],
    );
  }

  Widget _samePointCard(Tones t) => Card(
    key: const ValueKey('plannerSamePoint'),
    elevation: 0,
    color: t.surface,
    margin: const EdgeInsets.only(top: 8),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.plannerSamePoint),
          TextButton(
            key: const ValueKey('plannerChangeTo'),
            onPressed: _changeTo,
            child: Text(context.l10n.plannerChangeTo),
          ),
        ],
      ),
    ),
  );

  Widget _walkCard(Tones t, double gapM, Pt dest) {
    final l = context.l10n;
    final w = tp.walkEstimate(gapM);
    return Card(
      key: const ValueKey('planWalkCard'),
      elevation: 0,
      color: t.surface,
      margin: const EdgeInsets.only(top: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ListTile(
        onTap: () => _openWalkTo(dest),
        leading: Icon(Icons.directions_walk, color: t.muted),
        title: Text(l.plannerWalkTitle),
        subtitle: Text(l.plannerWalkEstimate(w.m.round(), w.min)),
      ),
    );
  }

  // While the backend's timed trips show, «Με μετρό» changes nothing (they hold the metro already): no chip.
  // It stays with no timed trips (offline, another city, a failed request).
  Widget _metroChip(TripIndex? ix, _End? from, _End? to) {
    final chip = FilterChip(
      avatar: const Icon(Icons.train_outlined, size: 18),
      label: Text(context.l10n.plannerWithMetro),
      selected: _metro,
      showCheckmark: false,
      onSelected: (v) => setState(() => _metro = v),
    );
    final f = ix != null && from != null && to != null && !_noTransit(from, to)
        ? _timedFor(from, to)
        : null;
    if (f == null) return chip;
    return FutureBuilder<PlanResponse?>(
      future: f,
      builder: (context, snap) =>
          snap.connectionState == ConnectionState.done &&
              _upcoming(snap.data).isNotEmpty
          ? const SizedBox.shrink()
          : chip,
    );
  }

  // The timed trips still to leave (one gone a minute ago still shows), ranked by Rider Score.
  List<Itinerary> _upcoming(PlanResponse? r) {
    final nowS = Deps.of(context).live.nowS;
    final list = [
      for (final it in r?.itineraries ?? const <Itinerary>[])
        if (it.departAt > nowS - 60) it,
    ];
    return rankPlans(
      list,
      response: r,
      extraMinutes: _at == null && !_last
          ? (it) => livePlanPenalty(it, r)
          : null,
    );
  }

  String _lastLabel(BuildContext context) =>
      context.l10n.localeName == 'en' ? 'Last' : 'Τελευταίο';

  Widget _endTile(
    Tones t,
    IconData icon,
    String label,
    String value,
    VoidCallback onTap, {
    List<String>? lines,
  }) => AccessibleTap(
    onTap: onTap,
    borderRadius: BorderRadius.circular(20),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
      child: Row(
        children: [
          Icon(icon, size: 20, color: t.muted),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: 12, color: t.muted)),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (lines != null && lines.isNotEmpty)
                  Text(
                    lines.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: t.muted),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  // The backend's timed trips: asked once per pair of ends and time, not on every rebuild.
  Object? _timedKey;
  Future<PlanResponse?>? _timed;
  int _planSeq = 0; // the request being waited for: an older one (same ends asked again) stops
  bool _planBusy = false; // the planner did not answer: asking again in 30 s (core/plan_retry.dart)
  int? _requeryAfter;
  PlanResponse? _scheduledPlan, _livePlan;
  int? _boardsInFlight;

  Future<PlanResponse> _withLiveBoards(
    api.Api api,
    PlanResponse plan, {
    bool refresh = false,
  }) async {
    final boards = Map.fromEntries(
      await Future.wait([
        for (final stop in planBoardStops(plan, refresh: refresh).take(16))
          api
              .plannerArrivals(stop)
              .then((arrivals) => MapEntry(stop, arrivals)),
      ]),
    );
    return boards.isEmpty
        ? plan
        : adjustPlanToLive(plan, boards, api.nowS, refresh: refresh);
  }

  Future<void> _refreshBoards() async {
    final plan = _scheduledPlan;
    final seq = _planSeq;
    if (_at != null ||
        _last ||
        plan == null ||
        _boardsInFlight == seq ||
        _from == null ||
        _to == null ||
        _timedFor(_from!, _to!) == null ||
        seq != _planSeq)
      return;
    _boardsInFlight = seq;
    final updated = await _withLiveBoards(
      Deps.of(context).api,
      plan,
      refresh: true,
    );
    if (_boardsInFlight == seq) _boardsInFlight = null;
    if (mounted && seq == _planSeq) setState(() => _livePlan = updated);
  }

  static Pt _centre(List<Pt> pts) => (
    pts.map((p) => p.$1).reduce((a, b) => a + b) / pts.length,
    pts.map((p) => p.$2).reduce((a, b) => a + b) / pts.length,
  );

  Future<PlanResponse?>? _timedFor(_End from, _End to) {
    if (_noTransit(from, to)) return null;
    // «Now» asks again every 5 minutes (the trips leave, a failed request gets another go); a set time once.
    final nowS = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final modes = _modes;
    final now = _at == null && !_last;
    final last = _last;
    final at = _at;
    final key = (
      from,
      to,
      modes,
      at,
      last,
      now
          ? nowS ~/ 300
          : at != null && nowS > at.millisecondsSinceEpoch ~/ 1000,
    );
    if (key == _timedKey) return _timed;
    _timedKey = key;
    final seq = ++_planSeq; // a request still waiting for another key stops (also when this one asks nothing)
    _scheduledPlan = _livePlan = null;
    int? after;
    if (at != null) {
      after = at.millisecondsSinceEpoch ~/ 1000;
      if (after < nowS) return _timed = null;
    }
    // Privacy (staseis.gr/privacy: the exact position never leaves the phone): both ends go as the middle of
    // their ~250 m grid cell (approxPoint, as a saved place), so «my location» is never sent exactly.
    final api = Deps.of(context).api,
        a = approxPoint(_centre(from.pts)),
        b = approxPoint(_centre(to.pts));
    _planBusy = false;
    // A busy planner or no network: asked again (the web does), the screen says so meanwhile. A newer key
    // (other ends, the 5-minute refresh) or a closed screen drops the old request.
    return _timed =
        planRetrying(
          () => api.planTry(a, b, afterS: after, last: last, modes: modes),
          onBusy: (busy) {
            if (mounted && seq == _planSeq && busy != _planBusy)
              setState(() => _planBusy = busy);
          },
          cancelled: () => !mounted || seq != _planSeq,
        ).then((raw) async {
          final plan = raw?.withModes(modes);
          if (!mounted ||
              seq != _planSeq ||
              plan == null ||
              after != null ||
              last)
            return plan;
          final updated = await _withLiveBoards(api, plan);
          if (mounted && seq == _planSeq) _scheduledPlan = plan;
          return updated;
        });
  }

  // «Επόμενες διαδρομές»: each trip as «14:05 → 14:42 · 37′», its lines in order, the changes and the walk.
  // Under them the estimates (`rest`), given the timed trips shown (none: no timed trips came). With trips, as
  // the web, the metro estimate goes (the trips hold the metro already) and the rest follow as «Άλλες διαδρομές».
  Widget _timedTrips(
    Tones t,
    TripIndex ix,
    _End from,
    _End to,
    List<Widget> Function(PlanResponse? r, List<Itinerary> its) rest,
  ) {
    if (_noTransit(from, to)) return const SizedBox.shrink();
    final f = _timedFor(from, to);
    if (f == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_at != null)
            Padding(
              key: const ValueKey('plannerLaterPassed'),
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 4),
              child: LiveStatus(
                child: Text(
                  context.l10n.plannerLaterPassed,
                  style: TextStyle(fontSize: 13, color: t.muted),
                ),
              ),
            ),
        ],
      );
    }
    return FutureBuilder<PlanResponse?>(
      future: f,
      builder: (context, snap) {
        final r = _livePlan ?? snap.data;
        final its = _upcoming(r);
        if (snap.connectionState != ConnectionState.done) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 10),
                    LiveStatus(
                      child: Text(
                        _planBusy
                            ? context.l10n.plannerTimedBusy
                            : context.l10n.plannerTimedLoading,
                        style: TextStyle(fontSize: 13, color: t.muted),
                      ),
                    ),
                  ],
                ),
              ),
              ...rest(null, const []),
            ],
          );
        }
        final timed = r != null && its.isNotEmpty;
        final nowS = Deps.of(context).live.nowS;
        if (snap.connectionState == ConnectionState.done &&
            _at == null &&
            !_last &&
            r != null &&
            r.itineraries.isNotEmpty &&
            its.isEmpty &&
            r.after != null &&
            r.after! < nowS - 60 &&
            _requeryAfter != r.after) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || _at != null || _last) return;
            if (_timedKey == null) return;
            _requeryAfter = r.after;
            _timedKey = null;
            setState(() {});
          });
        }
        final store = Deps.of(context).store;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (r != null && r.walkOnlyS != null)
              _walkOnlyRow(t, r.walkOnlyS!, tp.centre(to.pts)),
            if (timed) ...[
              // UX v2 7A rows by default; a quiet button beside the heading switches to the 7C timeline (and back),
              // remembered as the setting «Διαδρομές».
              Row(
                children: [
                  Expanded(child: _head(t, context.l10n.plannerTimed)),
                  IconButton(
                    key: const ValueKey('planView'),
                    visualDensity: VisualDensity.compact,
                    isSelected: store.planTimeline,
                    tooltip: store.planTimeline
                        ? context.l10n.plannerAsList
                        : context.l10n.plannerAsTimeline,
                    icon: Icon(
                      store.planTimeline
                          ? Icons.view_agenda_outlined
                          : Icons.view_timeline_outlined,
                      size: 20,
                      color: t.muted,
                    ),
                    onPressed: () => setState(
                      () => store.setPlanTimeline(!store.planTimeline),
                    ),
                  ),
                ],
              ),
              if (store.planTimeline)
                PlanTimeline(
                  its: its,
                  r: r,
                  onOpen: (it) => _openTimed(ix, r, it),
                )
              else
                for (var i = 0; i < its.length; i++)
                  PlanRow(
                    key: ObjectKey(its[i].original),
                    it: its[i],
                    r: r,
                    ix: ix,
                    now: _at == null && !_last,
                    best: its.length > 1 && i == 0,
                    onTap: () => _openTimed(ix, r, its[i]),
                  ),
            ],
            ...rest(r, its),
          ],
        );
      },
    );
  }

  Widget _walkOnlyRow(Tones t, int seconds, Pt dest) {
    final l = context.l10n;
    final min = max(1, (seconds / 60).round());
    return Card(
      key: const ValueKey('planWalkOnly'),
      elevation: 0,
      color: t.surface,
      margin: const EdgeInsets.only(top: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ListTile(
        onTap: () => _openWalkTo(dest),
        leading: Icon(Icons.directions_walk, color: t.muted),
        title: Text(l.routeWalkToDest),
        trailing: Text(
          '$min′',
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            fontFeatures: Ds.tabular,
          ),
        ),
      ),
    );
  }

  void _openTimed(
    TripIndex ix,
    PlanResponse r,
    Itinerary it, {
    bool replace = false,
  }) {
    final from = _from, to = _to;
    if (from == null || to == null) return;
    final steps = planSteps(it, r, ix);
    if (steps.isEmpty) return;
    final nowS = Deps.of(context).live.nowS;
    String tripKey(Itinerary row) =>
        '${row.departAt}|${row.rides.map((ride) => ride.line ?? '').join('|')}';
    final alternative = planTightness(it, nowS: nowS) == null
        ? null
        : planAlternative(
            _upcoming(r),
            currentAt: tripKey(it),
            currentMins: (it.durationS / 60).round(),
            at: tripKey,
            mins: (row) => (row.durationS / 60).round(),
            tight: (row) => planTightness(row, nowS: nowS) != null,
          );
    openRoute(
      context,
      ix: ix,
      steps: steps,
      from: from,
      to: to,
      live: _at == null && !_last,
      stations: _stations,
      draw: planDraw(it, r),
      itinerary: it,
      planResponse: r,
      alternative: alternative,
      replace: replace,
      onAlternative: alternative == null
          ? null
          : () => _openTimed(ix, r, alternative, replace: true),
      timed: (
        depart: DateTime.fromMillisecondsSinceEpoch(it.departAt * 1000),
        arrive: DateTime.fromMillisecondsSinceEpoch(it.arriveAt * 1000),
      ),
    );
  }

  // The planning runs once per question, not on every rebuild (the live cards rebuild often).
  Object? _planKey;
  late _Plan _plan;

  _Plan _planFor(TripIndex ix, _End from, _End to) {
    final modes = _modes;
    final key = (ix, from, to, modes, _metro, _known, _stations, _railSt);
    if (key == _planKey) return _plan;
    final bus = modes.contains(PlanMode.bus);
    final showRail = _restricted || _metro;
    final stations = <tp.MetroStation>[];
    if (showRail) {
      for (final s in _stations) {
        final lines = s.lines
            .where(
              (line) =>
                  modes.contains(isTram(line) ? PlanMode.tram : PlanMode.metro),
            )
            .toList();
        if (lines.isNotEmpty)
          stations.add((name: s.name, lat: s.lat, lon: s.lon, lines: lines));
      }
    }
    final direct = bus
        ? tp.findTrips(ix, from.pts, to.pts, tp.walkM, _known).take(5).toList()
        : const <tp.TripLine>[];
    final changes = !bus || direct.length >= 3
        ? const <tp.TripTransfer>[]
        : tp.findTransfers(ix, from.pts, to.pts, tp.walkM, _known);
    final metro = stations.isNotEmpty
        ? tp.metroDirect(stations, from.pts, to.pts, 900)
        : null;
    final combo = bus && metro == null && stations.isNotEmpty
        ? tp.busMetro(ix, stations, from.pts, to.pts, known: _known)
        : null;
    final sub = _sub;
    final showSuburban =
        showRail && modes.contains(PlanMode.suburban) && sub != null;
    final rail = showSuburban
        ? tp.suburbanDirect(sub, from.pts, to.pts, 900)
        : null;
    // A bus and the train only where neither the metro nor a train alone goes.
    final railCombo =
        bus && showSuburban && rail == null && metro == null && combo == null
        ? tp.busSuburban(ix, sub, from.pts, to.pts, known: _known)
        : null;
    _planKey = key;
    return _plan = (
      direct: direct,
      changes: changes,
      metro: metro,
      combo: combo,
      rail: rail,
      railCombo: railCombo,
    );
  }

  static Iterable<String> _rideLabelCombos(
    List<PlanLeg> rides,
    PlanResponse plan,
  ) {
    if (rides.isEmpty) return const [];
    var combos = <String>[''];
    for (final l in rides) {
      final primary = l.line ?? '';
      final labels = <String>{
        plan.lineLabel(primary),
        for (final alt in l.altLines)
          if (alt.isNotEmpty) plan.lineLabel(alt),
      };
      combos = [
        for (final prefix in combos)
          for (final label in labels) prefix.isEmpty ? label : '$prefix|$label',
      ];
    }
    return combos;
  }

  List<Widget> _results(Tones t, TripIndex ix, _End from, _End to) {
    if (_noTransit(from, to)) return const [];
    final (:direct, :changes, :metro, :combo, :rail, :railCombo) = _planFor(
      ix,
      from,
      to,
    );
    final now = _at == null && !_last;
    return [
      _timedTrips(t, ix, from, to, (plan, its) {
        final timed = its.isNotEmpty;
        // A bus line (or two, with a change) that a timed trip rides is shown there already, with its time
        // (including co-serving corridor alternatives grouped into altLines).
        final timedRides = <String>{
          if (plan != null)
            for (final it in its) ..._rideLabelCombos(it.rides, plan),
        };
        final lines = [
          for (final d in direct)
            if (!timedRides.contains(d.line)) d,
        ];
        final changed = [
          for (final c in changes)
            if (!timedRides.contains(c.legs.map((l) => l.line).join('|'))) c,
        ];
        if (lines.isEmpty &&
            changed.isEmpty &&
            (timed ||
                (metro == null &&
                    combo == null &&
                    rail == null &&
                    railCombo == null))) {
          return [
            if (!timed && plan?.walkOnlyS == null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: LiveStatus(
                  child: Text(
                    _restricted
                        ? context.l10n.plannerNoSelectedModes
                        : Deps.of(context).api.city.rail
                        ? context.l10n.plannerNoBus
                        : context.l10n.plannerNoBusOnly,
                    style: TextStyle(color: t.muted),
                  ),
                ),
              ),
          ];
        }
        return [
          if (!timed && metro != null) _metroCard(t, metro),
          if (!timed && rail != null) _metroCard(t, rail, suburban: true),
          if (!timed && combo != null) _comboCard(t, ix, combo),
          if (!timed && railCombo != null)
            _comboCard(t, ix, railCombo, suburban: true),
          if (timed)
            _head(t, context.l10n.plannerOtherRoutes)
          else if (lines.isNotEmpty)
            _head(t, context.l10n.plannerDirect),
          for (final r in lines)
            _DirectCard(
              key: ValueKey('${r.line}|${from.label}|${to.label}'),
              ix: ix,
              trip: r,
              from: from.pts,
              live: now,
              onOpen: () =>
                  _open(directSteps(ix, r, from: from.pts, to: to.pts)),
            ),
          if (!timed && changed.isNotEmpty)
            _head(t, context.l10n.plannerOneChange),
          for (final c in changed) _changeCard(t, ix, c),
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              now
                  ? context.l10n.plannerTimesLive
                  : context.l10n.plannerTimesLater,
              style: TextStyle(fontSize: 12, color: t.muted),
            ),
          ),
        ];
      }),
    ];
  }

  Widget _head(Tones t, String s) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
    child: SectionHeading(
      s,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: t.muted,
      ),
    ),
  );

  // A metro, tram or (with [suburban]) Προαστιακός line between the two ends, as the timetable estimates it.
  Widget _metroCard(
    Tones t,
    ({String line, String from, String to, double walk}) m, {
    bool suburban = false,
  }) => Card(
    key: suburban ? const ValueKey('plannerRailCard') : null,
    elevation: 0,
    color: t.surface,
    margin: const EdgeInsets.only(top: 8),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    child: ListTile(
      leading: Icon(
        suburban
            ? Icons.train_outlined
            : m.line.startsWith('T')
            ? Icons.tram_outlined
            : Icons.subway_outlined,
      ),
      title: Text(
        '${_railName(m.line, suburban)}: ${titleCase(m.from)} → ${titleCase(m.to)}',
      ),
      subtitle: Text(
        suburban
            ? context.l10n.plannerRailWalk(walkMinutes(m.walk))
            : context.l10n.plannerMetroWalk(walkMinutes(m.walk)),
      ),
      onTap: () => _open(
        metroSteps(
          suburban ? _railSt : _stations,
          m,
          from: _from!.pts,
          to: _to!.pts,
          suburban: suburban,
        ),
      ),
    ),
  );

  // «Μετρό M2», «Τραμ T6», «Προαστιακός Πειραιάς – Αεροδρόμιο» (a corridor by its name).
  String _railName(String line, bool suburban) => suburban
      ? '${context.l10n.commonSuburban} ${_sub?.corridors[line]?.name ?? line}'
      : '${line.startsWith('T') ? context.l10n.commonTram : context.l10n.commonMetro} $line';

  void _open(List<RouteStep> steps) {
    final ix = _ix, from = _from, to = _to;
    if (steps.isEmpty || ix == null || from == null || to == null) return;
    openRoute(
      context,
      ix: ix,
      steps: steps,
      from: from,
      to: to,
      live: _at == null && !_last,
      stations: _stations,
    );
  }

  // A bus and the metro (or with [suburban] the Προαστιακός): the bus leg as on the other cards, then (or before
  // it) the train.
  Widget _comboCard(Tones t, TripIndex ix, _Combo c, {bool suburban = false}) {
    final v = c.bus.variants.first;
    final board = ix.s[v.from];
    final metro =
        '${_railName(c.metroLine, suburban)}: ${titleCase(c.station)} → ${titleCase(c.metroTo)}';
    final train = suburban ? Icons.train_outlined : Icons.subway_outlined;
    final bus =
        '${c.bus.line}: ${titleCase(board.$1)} → ${titleCase(ix.s[v.to].$1)}';
    return Card(
      elevation: 0,
      color: t.surface,
      margin: const EdgeInsets.only(top: 8, bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: AccessibleTap(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _open(
          comboSteps(
            ix,
            suburban ? _railSt : _stations,
            c,
            from: _from!.pts,
            to: _to!.pts,
            suburban: suburban,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    c.busFirst ? Icons.directions_bus_outlined : train,
                    size: 20,
                    color: t.muted,
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Icon(Icons.arrow_forward, size: 16, color: t.muted),
                  ),
                  Icon(
                    c.busFirst ? train : Icons.directions_bus_outlined,
                    size: 20,
                    color: t.muted,
                  ),
                  const Spacer(),
                  Text(
                    '~${c.min.round()}′',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                c.busFirst ? bus : metro,
                style: const TextStyle(fontSize: 15),
              ),
              Text(
                c.busFirst ? metro : bus,
                style: const TextStyle(fontSize: 15),
              ),
              Text(
                suburban
                    ? context.l10n.plannerRailWait(suburbanWaitMin)
                    : context.l10n.plannerMetroWait,
                style: TextStyle(fontSize: 12, color: t.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _changeCard(Tones t, TripIndex ix, tp.TripTransfer c) {
    final a = c.legs.first, b = c.legs.last;
    final board = ix.s[a.from], change = ix.s[b.from];
    return Card(
      elevation: 0,
      color: t.surface,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: AccessibleTap(
        borderRadius: BorderRadius.circular(18),
        onTap: () =>
            _open(transferSteps(ix, c, from: _from!.pts, to: _to!.pts)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  LineBadge(a.line),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Icon(Icons.arrow_forward, size: 16, color: t.muted),
                  ),
                  LineBadge(b.line),
                  const Spacer(),
                  Text(
                    '~${c.min.round()}′',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${context.l10n.plannerBoardChange(titleCase(board.$1), titleCase(change.$1))}${c.xfer > 30 ? context.l10n.plannerTransferWalk(c.xfer.round()) : ''}',
                style: TextStyle(fontSize: 13, color: t.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// One line with no change: walk, ride and, leaving now, the next bus at the stop to board (live).
class _DirectCard extends StatefulWidget {
  const _DirectCard({
    super.key,
    required this.ix,
    required this.trip,
    required this.from,
    required this.live,
    required this.onOpen,
  });
  final TripIndex ix;
  final tp.TripLine trip;
  final List<Pt> from;
  final bool live;
  final VoidCallback onOpen;

  @override
  State<_DirectCard> createState() => _DirectCardState();
}

class _DirectCardState extends State<_DirectCard>
    with WidgetsBindingObserver, ActivePollMixin {
  List<Arrival> _arrivals = [];
  int _at = 0; // when _arrivals were read (s): their ETAs count down from then
  bool _asked = false;
  Timer? _timer;
  int _gen = 0; // a reply for an earlier trip or start is dropped

  (String, double, double) get _board =>
      widget.ix.s[widget.trip.variants.first.from];
  String? get _boardStopId {
    final k = widget.trip.variants.first.from;
    return k >= 0 && k < widget.ix.ids.length && widget.ix.ids[k].isNotEmpty
        ? widget.ix.ids[k]
        : null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.live && pollActive && _timer == null) _start();
  }

  @override
  void didUpdateWidget(_DirectCard old) {
    super.didUpdateWidget(old);
    final same =
        old.live == widget.live &&
        identical(old.from, widget.from) &&
        old.trip.variants.first.id == widget.trip.variants.first.id;
    if (same) return;
    _timer?.cancel();
    _timer = null;
    _gen++;
    _arrivals = [];
    _asked = false;
    if (widget.live && pollActive) _start();
  }

  @override
  void onPollPause() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void onPollResume() {
    if (widget.live) _start();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _start() {
    if (!widget.live || !pollActive || _timer != null) return;
    _load();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (widget.live && pollActive) _load();
    });
  }

  // The buses of the shown variant coming to the boarding stop, from the citywide tiles around it.
  Future<void> _load() async {
    final live = Deps.of(context).live;
    final gen = _gen;
    try {
      final got = await nextArrivalsAt(
        live,
        widget.trip.line,
        widget.trip.variants.first.id,
        _board,
        stopId: _boardStopId,
      );
      if (mounted && gen == _gen) {
        setState(() {
          _arrivals = got;
          _at = live.nowS;
          _asked = true;
        });
      }
    } catch (_) {
      if (mounted && gen == _gen)
        setState(() => _asked = true); // no live: the estimate stays
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final r = widget.trip, v = r.variants.first;
    final (name, lat, lon) = _board;
    final off = widget.ix.s[v.to];
    final walk = walkMinutes(v.walk);
    final toStop = walkMinutes(
      widget.from.map((p) => distM(p, (lat, lon))).reduce(min),
    );
    // The first bus there is still time to walk to, its ETA aged since it was read.
    final age = _arrivals.isEmpty
        ? 0
        : max(0, Deps.of(context).live.nowS - _at);
    final readings = _arrivals.map((a) => (a: a, eta: a.etaS - age)).toList();
    final next = readings.where((x) => x.eta >= toStop * 60).firstOrNull;
    final missed = justMissedRun(readings, reachS: toStop * 60);
    final leave = next == null ? null : leaveInMinutes(next.eta, toStop, 1);
    // Leaving now: the wait at the stop is what is left of the bus's ETA after walking there.
    final total = r.min + (next == null ? 0 : max(0, next.eta / 60 - toStop));
    return Card(
      elevation: 0,
      color: t.surface,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: AccessibleTap(
        borderRadius: BorderRadius.circular(18),
        onTap: widget.onOpen,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  LineBadge(r.line, big: true),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      context.l10n.plannerStopsWalk(v.stops, walk),
                      style: TextStyle(fontSize: 13, color: t.muted),
                    ),
                  ),
                  Text(
                    '~${total.round()}′',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                context.l10n.plannerBoard(titleCase(name)),
                style: const TextStyle(fontSize: 15),
              ),
              Text(
                context.l10n.routeGetOff(titleCase(off.$1)),
                style: TextStyle(fontSize: 13, color: t.muted),
              ),
              if (widget.live) ...[
                const SizedBox(height: 6),
                if (missed != null)
                  Text(
                    context.l10n.routeJustMissed(mins(missed.eta), toStop),
                    style: TextStyle(
                      fontSize: 13,
                      color: t.late,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                if (next == null)
                  Text(
                    _asked
                        ? (_arrivals.isEmpty
                              ? context.l10n.routeNoBusNear
                              : context.l10n.routeCantCatch)
                        : '',
                    style: TextStyle(fontSize: 13, color: t.muted),
                  )
                else
                  Row(
                    children: [
                      EtaChip(mins(next.eta), live: true),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${context.l10n.routeNextCatch(mins(next.eta), clockIn(next.eta))}${leave == null
                              ? ''
                              : leave <= 0
                              ? ' · ${context.l10n.routeLeaveNow}'
                              : ' · ${context.l10n.routeLeaveIn(leave)}'}',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: leave != null && leave <= 0 ? t.late : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                // Following the trip: an alert when to leave for the stop, then on the bus one before
                // the stop to get off at.
                Wrap(
                  spacing: 4,
                  children: [
                    if (next != null)
                      TextButton.icon(
                        icon: const Icon(
                          Icons.notifications_active_outlined,
                          size: 18,
                        ),
                        label: Text(context.l10n.routeLeaveInTime),
                        onPressed: () => showAlertSheet(
                          context,
                          stop: StopRef(
                            name: name,
                            lat: lat,
                            lon: lon,
                            lines: linesAt(
                              widget.ix,
                              name,
                              lat,
                              lon,
                              stopId: _boardStopId,
                            ),
                            stopId: _boardStopId,
                          ),
                          arrival: next.a,
                          leave: true,
                        ),
                      ),
                    TextButton.icon(
                      icon: const Icon(Icons.flag_outlined, size: 18),
                      label: Text(context.l10n.routeWhereGetOff),
                      onPressed: () => rideFromHere(
                        context,
                        line: r.line,
                        variant: v.id,
                        alight: off.$1,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// Where to: the user's place, stops and areas of the network, metro stations, and places from OSM.
/// «Πού είναι το σπίτι σου;»: an address or an area, or a point near the user's position snapped to a
/// grid (approxPoint). Saves it in the store as the place [name] of «Μέρη» and returns it; null when
/// the user backs out.
Future<SavedPlace?> askHome(BuildContext context) =>
    askPlace(context, homeName);

Future<SavedPlace?> askPlace(
  BuildContext context,
  String name, {
  String? emoji,
}) async {
  final d = Deps.of(context);
  TripIndex? ix;
  try {
    ix = await d.api.trips();
  } catch (_) {
    /* offline: the address search still has the cached places */
  }
  if (!context.mounted) return null;
  final got = await showModalBottomSheet<_End>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true, // with the keyboard up the sheet reached under the status bar and the island
    showDragHandle: true,
    builder: (_) => _PlacePicker(
      ix: ix,
      stations: const [],
      from: false,
      home: true,
      name: name,
    ),
  );
  if (got == null || got.pts.isEmpty) return null;
  final approx = got.label == _nearMe;
  final lat = got.pts.map((p) => p.$1).reduce((a, b) => a + b) / got.pts.length;
  final lon = got.pts.map((p) => p.$2).reduce((a, b) => a + b) / got.pts.length;
  // A point near home is named after the nearest stop, so «Σπίτι · κοντά σε Υμηττό» still reads later.
  final near = approx && ix != null
      ? nearbyStops(ix, (lat, lon), radiusM: 600, max: 1).firstOrNull
      : null;
  final label = !approx
      ? got.label
      : near == null
      ? l10n.plannerNearMyLocation
      : l10n.plannerNearStop(titleCase(near.name));
  final h = SavedPlace(
    name: name,
    label: label,
    lat: lat,
    lon: lon,
    approx: approx,
    emoji: emoji ?? d.store.placeNamed(name)?.emoji,
  );
  d.store.putPlace(h);
  return h;
}

String get _nearMe => l10n.plannerNearMeApprox;

enum _PickOnMap { option }

class _PlacePicker extends StatefulWidget {
  const _PlacePicker({
    required this.ix,
    required this.stations,
    this.sub,
    required this.from,
    this.home = false,
    this.name = homeName,
  });
  final TripIndex? ix;
  final List<tp.MetroStation> stations;
  final Suburban? sub; // the Προαστιακός stations, Athens only
  final bool from;
  final bool home; // a place of «Μέρη»: an area is enough; the position is snapped, not exact
  final String name; // which place

  @override
  State<_PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends State<_PlacePicker> {
  final _c = TextEditingController();
  List<tp.Place> _all = [], _hits = [];
  List<api.Place> _osm =
      []; // the gazetteer's and Tachyon's places, in one list (mergePlaces)
  List<api.Place> _remote = []; // Tachyon's places for the query as typed: cached, or still matching from an earlier one
  Timer? _wait;
  int _asked = 0;
  api.Api? _api;
  Pt? _position;
  bool _offline = false;
  bool _searching =
      false; // Tachyon's answer for the query as typed still on the way
  String? _error; // refusal for an unconfirmed or ambiguous address: choose a point on the map

  @override
  void initState() {
    super.initState();
    if (placesIndex == null) {
      loadPlacesIndex().then((_) {
        if (mounted && _c.text.trim().length >= 2)
          setState(() => _osm = _merged(_c.text.trim()));
      }).ignore();
    }
  }

  @override
  void didUpdateWidget(covariant _PlacePicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.ix != oldWidget.ix ||
        widget.stations != oldWidget.stations ||
        widget.sub != oldWidget.sub) {
      _updateLocalPlaces();
    }
  }

  void _updateLocalPlaces() {
    final city = Deps.of(context).api.city;
    final places = [
      if (widget.ix case final ix?) ...tp.places(ix),
      ...tp.metroPlaces(widget.stations),
      if (widget.sub case final sub?) ...tp.suburbanPlaces(sub),
    ];
    _all = places.where((p) => p.pts.any(city.containsPlace)).toList();
    final query = _c.text.trim();
    _hits = query.length < 2 ? [] : tp.searchPlaces(_all, query, 6);
    _osm = query.length < 2 ? [] : _merged(query);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final net = Deps.of(context).api;
    if (identical(_api, net)) return;
    _api = net;
    _asked++;
    _wait?.cancel();
    _position = null;
    _offline = false;
    _searching = false;
    _error = null;
    _remote = [];
    _c.clear();
    _updateLocalPlaces();
    knownPosition().then((p) {
      if (mounted &&
          identical(_api, net) &&
          p != null &&
          net.city.containsPlace(p)) {
        setState(() => _position = p);
        if (_c.text.trim().length >= 2) _search(_c.text);
      }
    });
  }

  tp.MetroStation? get _nearestMetro {
    final p = _position;
    if (p == null || _c.text.trim().isNotEmpty) return null;
    final city = Deps.of(context).api.city;
    final stations =
        widget.stations
            .where(
              (s) =>
                  s.lines.any((l) => !isTram(l)) &&
                  city.containsPlace((s.lat, s.lon)),
            )
            .toList()
          ..sort(
            (a, b) =>
                distM(p, (a.lat, a.lon)).compareTo(distM(p, (b.lat, b.lon))),
          );
    return stations.firstOrNull;
  }

  // The gazetteer's places and Tachyon's, without a place the network's own rows already have nearby by name
  // (< 400 m: the suburban station Κορωπί and the town 2.5 km away stay two distinct destinations).
  List<api.Place> _merged(String q) {
    final addresses = _api?.numberedPlaces(q, near: _position);
    if (addresses != null) return addresses.take(5).toList();
    bool fresh(api.Place p) {
      if (!Deps.of(context).api.city.containsPlace((p.lat, p.lon)))
        return false;
      final name = fold(p.name);
      for (final h in _hits) {
        if (fold(h.label) == name &&
            h.pts.any((pt) => distM(pt, (p.lat, p.lon)) < 400))
          return false;
      }
      return true;
    }

    return api.mergePlaces(
      searchLocalPlaces(
        Deps.of(context).api.city.id,
        q,
        max: 20,
      ).where(fresh).toList(),
      _remote.where(fresh).toList(),
      max: 5,
    );
  }

  @override
  void dispose() {
    _wait?.cancel();
    _c.dispose();
    super.dispose();
  }

  // In 0 ms the network's places, the gazetteer and Tachyon's cached places; Tachyon's answer 150 ms after typing
  // pauses joins them without blanking the rows.
  void _search(String q) {
    final n = ++_asked, query = q.trim();
    _wait?.cancel();
    final net = Deps.of(context).api;
    setState(() {
      _error = null;
      _hits = query.length < 2 ? [] : tp.searchPlaces(_all, q, 6);
      _remote = query.isEmpty
          ? []
          : net.cachedPlaces(query, near: _position) ??
                [
                  for (final p in _remote)
                    if (nameMatches(p.name, query) ||
                        nameMatches(p.detail, query))
                      p,
                ];
      _osm = query.length < 2 ? [] : _merged(query);
      _searching = query.length >= 2;
      _offline = false;
    });
    if (query.length >= 2) {
      _wait = Timer(const Duration(milliseconds: 150), () async {
        try {
          final got = await net.places(query, near: _position);
          if (mounted && n == _asked && identical(_api, net)) {
            setState(() {
              _remote = got;
              _osm = _merged(query);
              _searching = false;
              _offline = false;
            });
          }
        } catch (_) {
          // Offline: the network's own places and the gazetteer still work; nothing more is coming.
          if (mounted && n == _asked && identical(_api, net)) {
            setState(() {
              _searching = false;
              _offline = true;
            });
          }
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    final store = Deps.of(context).store;
    final net = _api!;
    final q = _c.text.trim();
    final saved = [
      for (final p
          in (q.isEmpty
              ? savedPlacesInCity(store)
              : matchSavedPlaces(store, q, l)))
        if (!widget.home || p.name != widget.name) p,
    ];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .75,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _c,
                autofocus: true,
                onChanged: _search,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText:
                      "${widget.home
                          ? context.l10n.plannerPlaceHint(widget.name == homeName
                                ? context.l10n.commonHome
                                : widget.name == workName
                                ? context.l10n.commonWork
                                : widget.name)
                          : widget.from
                          ? context.l10n.plannerFromHint
                          : context.l10n.plannerToHint} · ${Deps.of(context).api.city.localName}",
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28),
                  ),
                ),
              ),
            ),
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  error,
                  key: const ValueKey('plannerPickerError'),
                  style: TextStyle(fontSize: 13, color: t.late),
                ),
              ),
            Expanded(
              child: ListView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior
                    .onDrag, // a scroll shows the rest of the list
                children: [
                  if (widget.home)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                      child: Text(
                        context.l10n.plannerPlacePrivacy,
                        style: TextStyle(fontSize: 13, color: t.muted),
                      ),
                    ),
                  if (!widget.home)
                    ListTile(
                      leading: const Icon(Icons.map_outlined),
                      title: Text(context.l10n.plannerPickOnMap),
                      onTap: () => Navigator.pop(context, _PickOnMap.option),
                    ),
                  ListTile(
                    leading: const Icon(Icons.my_location),
                    title: Text(
                      widget.home ? _nearMe : context.l10n.plannerMyLocation,
                    ),
                    onTap: () async {
                      final p = await myPosition();
                      if (!context.mounted) return;
                      if (p == null ||
                          !Deps.of(context).api.city.containsPlace(p)) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(context.l10n.plannerNoLocation),
                          ),
                        );
                        return;
                      }
                      Navigator.pop(
                        context,
                        widget.home
                            ? (label: _nearMe, pts: [approxPoint(p)])
                            : (label: context.l10n.plannerMyLocation, pts: [p]),
                      );
                    },
                  ),
                  for (final p in saved)
                    ListTile(
                      key: ValueKey('plannerSaved-${p.name}'),
                      leading: SizedBox(
                        width: 32,
                        height: 32,
                        child: Center(
                          child: Text(
                            p.displayEmoji,
                            style: const TextStyle(fontSize: 20),
                          ),
                        ),
                      ),
                      title: q.isEmpty
                          ? Text(savedPlaceTitle(p, l))
                          : PlaceTitle(savedPlaceTitle(p, l), query: _c.text),
                      subtitle: p.label.isEmpty
                          ? null
                          : Text(
                              p.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                      onTap: () => Navigator.pop(context, (
                        label: savedPlaceTitle(p, l),
                        pts: [(p.lat, p.lon)],
                      )),
                    ),
                  if (_nearestMetro case final station?)
                    ListTile(
                      key: const ValueKey('nearestMetro'),
                      leading: const Icon(Icons.subway_outlined),
                      title: Text(titleCase(station.name)),
                      subtitle: Text(
                        context.l10n.nearestMetroSuggestion(
                          distM(_position!, (station.lat, station.lon)).round(),
                        ),
                      ),
                      onTap: () => Navigator.pop(context, (
                        label: titleCase(station.name),
                        pts: [(station.lat, station.lon)],
                      )),
                    ),
                  for (final p in _hits)
                    ListTile(
                      leading: Icon(switch (p.kind) {
                        tp.PlaceKind.metro => Icons.subway_outlined,
                        tp.PlaceKind.suburban => Icons.train_outlined,
                        tp.PlaceKind.stop => Icons.directions_bus_outlined,
                        _ => Icons.location_city_outlined,
                      }),
                      title: Text(titleCase(p.label)),
                      subtitle: p.hint == null && p.lines.isEmpty
                          ? null
                          : Text(
                              p.hint ?? p.lines.take(8).join(', '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                      onTap: () => Navigator.pop(context, (
                        label: titleCase(p.label),
                        pts: p.pts,
                      )),
                    ),
                  for (final p in _osm)
                    ListTile(
                      leading: const Icon(Icons.place_outlined),
                      title: PlaceTitle(p.name, query: _c.text),
                      subtitle: () {
                        final warning = addressWarning(
                          context,
                          net,
                          _c.text,
                          p,
                          near: _position,
                        );
                        if (warning != null)
                          return Text(
                            [
                              warning,
                              if (p.detail.isNotEmpty) p.detail,
                            ].join('\n'),
                          );
                        return p.detail.isEmpty
                            ? null
                            : Text(
                                p.detail,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              );
                      }(),
                      // The name into the field, to go on typing from it (a street, then its number).
                      trailing: IconButton(
                        tooltip: context.l10n.searchComplete,
                        icon: Icon(Icons.north_west, size: 20, color: t.muted),
                        onPressed: () {
                          _c.value = TextEditingValue(
                            text: p.name,
                            selection: TextSelection.collapsed(
                              offset: p.name.length,
                            ),
                          );
                          _search(p.name);
                        },
                      ),
                      onTap: () {
                        final warning = addressWarning(
                          context,
                          net,
                          _c.text,
                          p,
                          near: _position,
                        );
                        if (warning != null) {
                          setState(
                            () => _error = context.l10n.addressPlannerChoose(
                              warning,
                            ),
                          );
                          return;
                        }
                        Navigator.pop(context, (
                          label: p.name,
                          pts: [(p.lat, p.lon)],
                        ));
                      },
                    ),
                  if (_offline)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        context.l10n.searchLocalOffline,
                        style: TextStyle(color: t.muted),
                      ),
                    ),
                  if (_c.text.trim().length >= 2 &&
                      saved.isEmpty &&
                      _hits.isEmpty &&
                      _osm.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        _searching
                            ? context.l10n.commonSearching
                            : '${Deps.of(context).api.city.localName} · ${context.l10n.plannerPlaceNotFound}',
                        key: const ValueKey('plannerPickerEmpty'),
                        style: TextStyle(color: t.muted),
                      ),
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

typedef _Combo = ({
  tp.TripLine bus,
  String station,
  String metroLine,
  String metroTo,
  bool busFirst,
  double min,
});
typedef _Plan = ({
  List<tp.TripLine> direct,
  List<tp.TripTransfer> changes,
  ({String line, String from, String to, double walk})? metro,
  _Combo? combo,
  ({String line, String from, String to, double walk})?
  rail, // the Προαστιακός alone (offline estimate)
  _Combo? railCombo, // a bus and the Προαστιακός
});
