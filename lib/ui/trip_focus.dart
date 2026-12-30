// Trip focus mode (UX v2 7A frame 3): «Ακολούθησε τη διαδρομή» on the route screen puts the trip on the map and
// follows it step by step. A dark card at the top says the step now («Βήμα 3 από 6», «Κατέβα: Ομόνοια», ~12′)
// and the one after it; a bar at the foot has «Όλα τα βήματα» and «Σταμάτα».
// The preview buttons (or a swipe across the card) look at the other steps while the trip runs on: the
// card shows that step and the map pans to it; a pill «Προεπισκόπηση · Επιστροφή στο τρέχον» goes back to the step now.
//
// The engine is core/trip_run.dart. It runs on one leg per route step (the station's own steps too), so
// «Βήμα X από N» counts what the route screen showed. The stage moves on by the phone's GPS where it has a fix
// and the step a place, else by the timetable (offline, underground); the card also lets the rider confirm progress.
// On the train before a station's way out, and on the way out, the card names the exit to head for
// («Έξοδος: Πλατεία Συντάγματος», route_screen.dart StepExitLine); so do the station rows of «Όλα τα βήματα».

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../background/trip_location.dart' show tripLocationSample;
import '../background/watch_sync.dart' show syncWatchTrip;
import '../core/board.dart' show Fix;
import '../core/geo.dart';
import '../core/home_sheet.dart' show walkUri, walkWebUri;
import '../core/models.dart' show LineLive, TripIndex, Vehicle;
import '../core/plan.dart';
import '../core/rail_live.dart' show missedLink, railTrainOf, readTrain;
import '../core/route_steps.dart';
import '../core/trip_run.dart';
import '../core/rider_progress.dart';
import '../core/trip_bus.dart';
import '../data/api.dart' show Api;
import '../data/locate.dart' show quietPositionSample;
import '../data/store.dart' show approxPoint;
import '../l10n/l10n.dart';
import 'map_sel.dart'
    show PlanEnd, showPlanner, startTripFocus, activeTrip, tripPreviewLeg;
import 'plan_rows.dart' show planClock;
import 'evening_home.dart' show showEveningBackup;
import 'route_screen.dart'
    show
        StepExitLine,
        TripRouteActions,
        routeStepTitle,
        tripLine,
        walkToStation;
import 'theme.dart';
import 'widgets.dart';

/// A walk in the street (not the station's own minutes: stairs, a change, the way out).
bool outdoorWalk(RouteStep s) =>
    s.kind == StepKind.walk && !s.entry && !s.exit && !s.change;

/// Where a walk starts and ends; the trip's own ends ('' names) are [from] and [to].
Pt? walkStart(RouteStep s, PlanEnd from) =>
    s.fromAt ?? (s.from.isEmpty ? from.pts.firstOrNull : null);
Pt? walkTarget(RouteStep s, PlanEnd to) =>
    s.toAt ?? (s.to.isEmpty ? to.pts.firstOrNull : null);

/// Google Maps walking directions to [p] (the app), else the web page.
Future<void> openWalk(Pt p) async {
  try {
    if (await launchUrl(
      walkUri(p.$1, p.$2),
      mode: LaunchMode.externalApplication,
    ))
      return;
  } catch (_) {
    /* no Google Maps app */
  }
  try {
    await launchUrl(
      walkWebUri(p.$1, p.$2),
      mode: LaunchMode.externalApplication,
    );
  } catch (_) {
    /* no browser */
  }
}

const _railColors = {
  'M1': Color(0xFF00A651),
  'M2': Color(0xFFE2231A),
  'M3': Color(0xFF0075BF),
};

Color? _hex(String? s) =>
    s == null || !RegExp(r'^#?[0-9a-fA-F]{6}$').hasMatch(s)
    ? null
    : Color(0xFF000000 | int.parse(s.replaceFirst('#', ''), radix: 16));

/// A ride's colour: the planner's line colour, else the bus badge's, else the metro line's; the accent when none.
Color rideColor(BuildContext context, RouteStep s, {PlanResponse? plan}) {
  final t = context.tones;
  final line = s.line ?? '';
  if (plan != null) {
    for (final id in plan.lines.keys) {
      if (plan.lineLabel(id) == line) {
        if (_hex(plan.lineColor(id)) case final c?) return c;
      }
    }
  }
  if (s.kind == StepKind.bus) {
    final c = badgeColor(context, line).bg;
    return c == t.surface ? t.accent : c;
  }
  return operatorColors.value[line]?.bg ?? _railColors[line] ?? t.accent;
}

/// A ride's badge: a bus as the app's badge; a metro, tram or train with its icon, in the line's colour. A
/// Προαστιακός corridor shows its train alone: its name is in the words beside it, its code is no word for a rider.
Widget rideChip(BuildContext context, RouteStep s, {PlanResponse? plan}) {
  if (s.kind == StepKind.bus) return LineBadge(s.line ?? '');
  final t = context.tones;
  final bg = rideColor(context, s, plan: plan);
  final fg = bg == t.accent ? t.onAccent : contrastForeground(bg);
  if (stepSuburban(s)) {
    return Container(
      constraints: const BoxConstraints(minHeight: 30, minWidth: 30),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Ds.rSm),
      ),
      child: Icon(
        Icons.train_outlined,
        size: 18,
        color: fg,
        semanticLabel: stepLineName(s),
      ),
    );
  }
  return Container(
    constraints: const BoxConstraints(minHeight: 30),
    padding: const EdgeInsets.symmetric(horizontal: 8),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(Ds.rSm),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(railIcon(s), size: 16, color: fg),
        const SizedBox(width: 4),
        Text(s.line ?? '', style: Ds.badge.copyWith(color: fg)),
      ],
    ),
  );
}

IconData railIcon(RouteStep s) => s.suburban
    ? Icons.train_outlined
    : (s.line ?? '').startsWith('T')
    ? Icons.tram_outlined
    : Icons.subway_outlined;

/// The route's steps as an itinerary for trip_run.dart: one leg per step, timed from [startS] by the steps'
/// minutes (a ride with a planned departure keeps it). A step without a place takes the one before it.
Itinerary stepItinerary(
  List<RouteStep> steps, {
  required PlanEnd from,
  required PlanEnd to,
  required int startS,
  List<Pt> Function(RouteStep)? shapeFor,
}) {
  final legs = <PlanLeg>[];
  var at = startS;
  Pt? last = from.pts.firstOrNull;
  var carry = 0; // the last ride's live delay: a walk after it with a fixed end (a direct train's exit) moves too
  for (final s in steps) {
    final ride = s.kind != StepKind.walk;
    if (ride) carry = s.late;
    // A followed train's live delay ([RouteStep.late]) moves its ride; the walks after it follow.
    final dep = ride
        ? (s.departAt == null ? at + s.wait * 60 : s.departAt! + s.late)
        : at + s.wait * 60;
    final arr = s.arriveAt == null ? dep + s.min * 60 : s.arriveAt! + carry;
    final a =
        (ride ? s.fromAt : walkStart(s, from)) ??
        last ??
        s.toAt ??
        to.pts.firstOrNull ??
        (0.0, 0.0);
    final b = (ride ? s.toAt : walkTarget(s, to)) ?? a;
    legs.add(
      PlanLeg(
        kind: ride ? 'ride' : 'walk',
        line: s.line,
        run: s.run,
        mode: switch (s.kind) {
          StepKind.walk => null,
          StepKind.bus => 'bus',
          StepKind.metro =>
            s.suburban
                ? 'suburban'
                : (s.line ?? '').startsWith('T')
                ? 'tram'
                : 'metro',
        },
        headsign: s.toward,
        departAt: dep,
        arriveAt: arr,
        hops: s.stops,
        fromStop: s.from.isEmpty ? null : s.from,
        toStop: s.to.isEmpty ? null : s.to,
        fromAt: a,
        toAt: b,
        shape: shapeFor?.call(s) ?? s.shape,
      ),
    );
    at = arr;
    last = b;
  }
  return Itinerary(
    departAt: startS,
    arriveAt: at,
    durationS: at - startS,
    legs: legs,
  );
}

int _nowS() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

/// «Δεν προλαβαίνεις το 040 · το τρένο αργεί 8′»: a ride the train's delay makes the rider miss (missedLink).
String tripLinkText(
  AppLocalizations l,
  List<RouteStep> steps,
  ({int leg, String line, int lateMin}) link,
) =>
    '${l.tripLinkMissed(tripLine(l, link.line, steps[link.leg]))} · ${l.tripLinkWhy(link.lateMin)}';

/// The background store commits a proposed tick only against its source
/// revision. Manual stage choices and lock-screen nudges use the same store.
Future<Set<String>> Function(
  ActiveTrip trip, {
  bool nudge,
  int? revision,
  TripRun? run,
  List<RouteStep>? steps,
  int? liveAt,
  String? bus,
  bool manual,
  TripRun? expectedStage,
})?
tripSync;

/// The trip being followed (map_sel `activeTrip`).
class ActiveTrip {
  ActiveTrip({
    required this.from,
    required this.to,
    required this.steps,
    this.draw,
    this.planResponse,
    this.city,
    this.live = false,
    this.background = true,
    this.restored = false,
    this.evening = false,
    int? nowS,
    String? id,
  }) : plan = stepItinerary(
         steps,
         from: from,
         to: to,
         startS: nowS ?? _nowS(),
       ) {
    this.id = id ?? '${plan.departAt}-${DateTime.now().microsecondsSinceEpoch}';
    _run = TripRun.start(plan);
  }

  late final String id;
  final String? city;
  final PlanEnd from, to;
  List<RouteStep>
  steps; // its train's live delay moves it after «Ακολούθησε» ([retime])
  final TripDraw? draw;
  Itinerary plan; // one leg per step, also after restoring the trip
  int revision = 0;
  String? bus; // matched vehicle as "<leg>|<id>"
  int liveAt = 0; // unix s of the last live train reading in [steps]: the newer of app and service wins

  /// The steps as the followed train runs now, read at [at].
  void retime(List<RouteStep> s, int at) {
    steps = s;
    plan = stepItinerary(s, from: from, to: to, startS: plan.departAt);
    liveAt = at;
  }

  final PlanResponse? planResponse;
  final bool live; // use live arrivals
  bool alightMuted = false;
  int alertsChangedAt =
      0; // latest explicit mute choice, shared with the service
  final cameraFollowing = ValueNotifier<bool>(true);
  final bool restored, evening;
  final bool background; // keep following on the lock screen

  /// The step now (an index into [steps]); on arrival it stays on the last one.
  final currentLegIndex = ValueNotifier<int>(0);

  late TripRun _run;
  late final _stage = ValueNotifier((_run.leg, _run.phase));
  Listenable get stageChanges => _stage;

  TripRun get run => _run;
  set run(TripRun r) {
    _run = r;
    currentLegIndex.value = r.leg;
    _stage.value = (r.leg, r.phase);
  }

  Set<String> applyLocal(
    TripRun? next,
    List<RouteStep>? steps,
    int? liveAt, {
    int? revision,
  }) {
    if (revision != null && revision != this.revision) return {};
    if (steps != null) retime(steps, liveAt!);
    if (next == null) return {};
    final fired = next.fired.difference(run.fired);
    run = next;
    this.revision++;
    return fired;
  }

  /// Applies an explicit stage choice, including a correction to an earlier
  /// stage, and asks the service to update the lock-screen card.
  Future<void> setRunManually(TripRun next, {TripRun? expectedStage}) async {
    final sync = tripSync;
    if (sync == null || !background) {
      if (expectedStage == null || run.sameStage(expectedStage)) {
        bus = null;
        applyLocal(
          next.copyWith(fired: {...run.fired, ...next.fired}),
          null,
          null,
        );
      }
    } else {
      await sync(
        this,
        run: next,
        manual: true,
        nudge: true,
        expectedStage: expectedStage,
      );
    }
  }

  bool get arrived => _run.phase == TripPhase.arrived;

  /// The step now; null on arrival.
  RouteStep? get activeStep => arrived ? null : steps[_run.leg];

  /// The bus line the map should show alone: the bus being ridden or the next one to take; null when the
  /// next ride is a train (no live buses) or none is left.
  String? get activeBusLine {
    if (arrived) return null;
    final ride = steps
        .skip(_run.leg)
        .where((s) => s.kind != StepKind.walk)
        .firstOrNull;
    return ride?.kind == StepKind.bus ? ride!.line : null;
  }
}

/// Pushes [trip]'s current state (legs, stops, polyline, vehicle, progress, offline/estimated)
/// to paired Wear OS / Apple Watch apps via [syncWatchTrip].
void syncActiveTripToWatch(
  ActiveTrip trip, {
  String? city,
  int? now,
  bool estimated = false,
  bool offline = false,
}) {
  final planLegs = trip.plan.legs;
  final legs = <Map<String, Object?>>[
    for (var i = 0; i < planLegs.length; i++)
      <String, Object?>{
        'mode': planLegs[i].mode ?? planLegs[i].kind,
        if (planLegs[i].line != null) 'line': planLegs[i].line,
        if (planLegs[i].fromStop != null) 'from': planLegs[i].fromStop,
        if (planLegs[i].toStop != null) 'to': planLegs[i].toStop,
        'departAt': planLegs[i].departAt,
        'arriveAt': planLegs[i].arriveAt,
      },
  ];
  final stops = <Map<String, Object?>>[];
  for (var i = 0; i < trip.steps.length; i++) {
    final s = trip.steps[i];
    final leg = i < planLegs.length ? planLegs[i] : null;
    if (s.from.isNotEmpty) {
      stops.add({
        'id': s.fromStop ?? s.from,
        'name': s.from,
        if (leg != null) 'at': leg.departAt,
      });
    }
    if (i == trip.steps.length - 1 && s.to.isNotEmpty) {
      stops.add({
        'id': s.toStop ?? s.to,
        'name': s.to,
        if (leg != null) 'at': leg.arriveAt,
      });
    }
  }
  final poly =
      trip.draw?.points ??
      <Pt>[
        for (final leg in planLegs) ...[leg.fromAt, leg.toAt],
      ];
  final progress = trip.arrived
      ? 1.0
      : trip.steps.isEmpty
      ? 0.0
      : (trip.run.leg / trip.steps.length).clamp(0.0, 1.0);
  unawaited(
    syncWatchTrip(
      city: city ?? trip.city ?? 'athens',
      legs: legs,
      polyline: poly,
      stops: stops,
      vehicle: trip.bus,
      progress: progress,
      now: now ?? _nowS(),
      estimated: estimated,
      offline: offline,
    ),
  );
}

/// The card and the bar over the map. Put it in the map's Stack as a full-size layer: its empty middle lets
/// the taps through to the map. [onFocusPoint] pans the map to a step, [onFitTrip] frames the whole trip.
class TripFocusOverlay extends StatefulWidget {
  const TripFocusOverlay({
    super.key,
    required this.trip,
    required this.onFocusPoint,
    required this.onFitTrip,
    required this.onStop,
    this.ix,
    this.locate,
    this.mapVehicles,
    this.nowS = _nowS,
    this.every = const Duration(seconds: 10),
  });
  final ActiveTrip trip;
  final TripIndex? ix;
  final ValueChanged<Pt> onFocusPoint;
  final VoidCallback onFitTrip, onStop;
  final Iterable<Vehicle> Function(String line)? mapVehicles;
  final Future<Pt?> Function()? locate; // current point supplied by a replay
  final int Function() nowS;
  final Duration every;

  @override
  State<TripFocusOverlay> createState() => _TripFocusOverlayState();
}

class _TripFocusOverlayState extends State<TripFocusOverlay> {
  Timer? _timer;
  late int _now = widget.nowS();
  bool _busy = false;
  bool _changingStage = false;
  Pt? _cameraAt;
  late int _cameraLeg = widget.trip.run.leg;
  Pt? _lastFix;
  final _offRoute = OffRouteTracker();
  bool _rerouteBusy = false;
  String? _rerouteStatus;
  (ActiveTrip, TripRun)? _rerouteUndo;
  Timer? _rerouteUndoTimer;
  TripBusWatch? _busWatch;
  (ActiveTrip, int)? _wait;
  (String, LineLive?)? _liveReading;
  (Api, String)? _scheduleFor;
  Map<String, dynamic>? _schedule;
  int?
  _browseLeg; // the step looked at while the trip runs on; null: the step now

  @override
  void initState() {
    super.initState();
    widget.trip.stageChanges.addListener(_onStageChanged);
    _tick();
    _timer = Timer.periodic(widget.every, (_) => _tick());
  }

  @override
  void didUpdateWidget(TripFocusOverlay old) {
    super.didUpdateWidget(old);
    if (!identical(old.trip, widget.trip)) {
      old.trip.stageChanges.removeListener(_onStageChanged);
      widget.trip.stageChanges.addListener(_onStageChanged);
      _browseLeg = null;
      _cameraLeg = widget.trip.run.leg;
      _cameraAt = null;
      _offRoute.stageChanged(widget.nowS());
      _tick();
    }
  }

  @override
  void dispose() {
    widget.trip.stageChanges.removeListener(_onStageChanged);
    _timer?.cancel();
    _rerouteUndoTimer?.cancel();
    super.dispose();
  }

  void _onStageChanged() {
    _offRoute.stageChanged(widget.nowS());
    setState(() {
      _now = widget.nowS();
      if (widget.trip.arrived && _browseLeg != null) {
        _browseLeg = null;
        tripPreviewLeg.value = null;
      }
    });
    final deps = Deps.maybeOf(context);
    final offline = deps != null && !deps.api.net.value;
    syncActiveTripToWatch(
      widget.trip,
      city: deps?.api.city.id ?? widget.trip.city,
      now: _now,
      estimated: offline,
      offline: offline,
    );
  }

  Future<void> _tick() async {
    if (_busy || widget.trip.arrived) return;
    // In the background the service follows the trip and gives the moments (a notification that vibrates).
    final life = WidgetsBinding.instance.lifecycleState;
    if (life == AppLifecycleState.paused || life == AppLifecycleState.hidden)
      return;
    _busy = true;
    try {
      final trip = widget.trip;
      await tripSync?.call(trip);
      if (!mounted || !identical(widget.trip, trip)) return;
      final base = trip.revision;
      final run = trip.run;
      final s = trip.activeStep;
      if (s == null) return;
      final deps = Deps.maybeOf(context);
      final api = deps?.api;
      final Fix? fix;
      double fixAccuracy = 65;
      double? fixSpeed;
      if (widget.locate case final locate?) {
        final p = await locate();
        fix = p == null ? null : (t: widget.nowS(), at: p);
      } else {
        final p = await quietPositionSample();
        fix = p == null ? null : tripLocationSample(p);
        if (p != null) {
          fixAccuracy = p.accuracy;
          fixSpeed = p.speed;
        }
      }
      if (!mounted || !identical(widget.trip, trip) || trip.revision != base)
        return;
      var now = widget.nowS();
      final steps = api == null
          ? null
          : await readTrain(
              trip.steps,
              run.leg,
              run.phase == TripPhase.ride,
              nowS: now,
              liveAt: trip.liveAt,
              suburban: api.suburban,
              board: (id) => api.railDepartures(id),
            );
      if (!mounted || !identical(widget.trip, trip) || trip.revision != base) {
        return;
      }
      final plan = steps == null
          ? trip.plan
          : stepItinerary(
              steps,
              from: trip.from,
              to: trip.to,
              startS: trip.plan.departAt,
            );
      final line = s.kind == StepKind.bus ? s.line : null;
      LineLive? live;
      if (line != null && deps != null) {
        if (s.variant != null && deps.live.statics[line] == null) {
          unawaited(deps.live.loadStatics([line]));
        }
        // Keep reading hub or cached positions offline so trip focus never blanks during connectivity drops.
        final hub = deps.live.lives[line];
        final saved = hub == null
            ? await deps.api.savedLive(line).catchError((_) => null)
            : null;
        if (!mounted || !identical(widget.trip, trip) || trip.revision != base)
          return;
        now = widget.nowS();
        live = deps.live.isLineLive(line)
            ? freshTripLive(hub ?? saved, now)
            : (hub ?? saved);
        if (widget.mapVehicles case final mapVehicles? when live == null) {
          final vehicles = mapVehicles(line)
              .where((v) => v.positionAt <= now && now - v.positionAt <= 60)
              .toList();
          if (vehicles.isNotEmpty) {
            live = LineLive(
              line: line,
              updatedAt: now,
              nextUpdateAt: now,
              vehicles: vehicles,
            );
          }
        }
      }
      now = widget.nowS();
      _liveReading = line == null ? null : (line, live);
      _lastFix = fix != null && freshTripSample(fix, now) ? fix.at : null;
      final hasTarget =
          (s.kind == StepKind.walk ? walkTarget(s, trip.to) : s.toAt) != null;
      final me = hasTarget ? _lastFix : null;
      final corridor = plan.legs[run.leg].shape.length >= 2
          ? plan.legs[run.leg].shape
          : [plan.legs[run.leg].fromAt, plan.legs[run.leg].toAt];
      final shouldReroute = _offRoute.update(
        now: now,
        position: me,
        accuracyM: fixAccuracy,
        corridor: corridor,
        online: api?.net.value ?? false,
        rerouteInFlight: _rerouteBusy,
        gpsStale: fix == null || now - fix.t > 30,
      );
      if (shouldReroute && !_rerouteBusy && me != null) {
        unawaited(_reroute(me, automatic: true));
      }
      final st = deps?.live.statics[line];
      final key = line != null && run.phase == TripPhase.wait
          ? (trip, run.leg)
          : null;
      if (key != _wait) {
        _wait = key;
        _busWatch = key == null ? null : TripBusWatch();
      }
      final observed = _busWatch?.observe(
        s,
        plan.legs[run.leg],
        now: now,
        fix: hasTarget ? fix : null,
        st: st,
        live: live,
      );
      if (key != null && api != null && line != null && st != null) {
        unawaited(_readSchedule(api, line));
      }
      final tracked = trip.bus;
      final vehicle =
          run.phase == TripPhase.ride &&
              tracked != null &&
              tracked.startsWith('${run.leg}|')
          ? tracked.substring(tracked.indexOf('|') + 1)
          : null;
      final riderProgress =
          run.phase != TripPhase.ride ||
              st == null ||
              s.variant == null ||
              me == null
          ? null
          : RiderProgress.estimate(
              staticLine: st,
              variantId: s.variant!,
              position: me,
              accuracyM: fixAccuracy,
              targetStopIdx: s.j,
              speedMps: fixSpeed,
            );
      final r = tripStep(
        plan,
        run,
        TripTick(
          now: now,
          me: me,
          onLine:
              observed?.boarded ??
              (vehicle != null &&
                  me != null &&
                  stillOnBus(vehicle, me, live, now)),
          busPassed: observed?.passed ?? false,
          holdBusWait: observed?.holdWait ?? false,
          busEtaS: key == null
              ? null
              : stepBusEta(
                  s,
                  nowS: now,
                  st: st,
                  live: live,
                  schedule: _scheduleFor == (api, line) ? _schedule : null,
                ),
          stopsLeft: vehicle == null
              ? null
              : stepStopsLeft(s, vehicle, nowS: now, st: st, live: live),
          riderProgress: riderProgress,
          fixAccuracyM: fix == null ? null : fixAccuracy,
          gpsAgeS: fix == null ? null : max(0, now - fix.t),
          cancelled: cancelledSteps(steps ?? trip.steps),
        ),
      );
      final bus = observed?.vehicle == null
          ? null
          : '${run.leg}|${observed!.vehicle}';
      final sync = tripSync;
      final Set<String> fired;
      if (sync == null || !trip.background) {
        fired = trip.applyLocal(r.run, steps, now, revision: base);
        if (bus != null) trip.bus = bus;
      } else {
        fired = await sync(
          trip,
          revision: base,
          run: r.run,
          steps: steps,
          liveAt: now,
          bus: bus,
        );
      }
      if (!mounted || !identical(widget.trip, trip)) return;
      if (_browseLeg == trip.run.leg && !trip.arrived) {
        _browseLeg = null;
        tripPreviewLeg.value = null;
        trip.cameraFollowing.value = true;
      }
      for (final key in fired) {
        final parts = key.split(':');
        final moment = TripMoment.values
            .where((m) => m.name == parts.last)
            .firstOrNull;
        if (moment == null ||
            !tripMomentAudible(
              moment,
              key,
              trip.run,
              alightMuted: trip.alightMuted,
            )) {
          continue;
        }
        unawaited(HapticFeedback.heavyImpact());
        if (tripAlightMoment(moment)) {
          final at = int.tryParse(parts.first);
          if (at == null || at >= trip.steps.length) continue;
          final l = context.l10n;
          final stop = titleCase(trip.steps[at].to);
          final text = switch (moment) {
            TripMoment.getOffNext => l.tripAlightNext(stop),
            TripMoment.getOffNow => l.tripAlightNow(stop),
            _ =>
              '${l.tripAlightScheduled} · ${l.tripAlightTimetable(planClock(trip.plan.legs[at].arriveAt))}',
          };
          ScaffoldMessenger.maybeOf(context)
              ?.showSnackBar(SnackBar(content: Text(text)));
        }
      }
      if (trip.cameraFollowing.value && _browseLeg == null && !trip.arrived) {
        final legChanged = _cameraLeg != trip.run.leg;
        final target =
            me ??
            (legChanged && trip.activeStep != null
                ? _at(trip.activeStep!)
                : null);
        if (target != null &&
            (_cameraAt == null ||
                legChanged ||
                distM(_cameraAt!, target) > 80)) {
          _cameraAt = target;
          _cameraLeg = trip.run.leg;
          widget.onFocusPoint(target);
        }
      }
      setState(() => _now = now);
      final isOffline = deps != null && !deps.api.net.value;
      final activeLine = trip.activeStep?.kind == StepKind.bus
          ? trip.activeStep?.line
          : null;
      final isEst =
          isOffline ||
          (activeLine != null &&
              deps != null &&
              (!deps.live.isLineLive(activeLine) || _liveReading?.$2 == null));
      syncActiveTripToWatch(
        trip,
        city: deps?.api.city.id ?? trip.city,
        now: now,
        estimated: isEst,
        offline: isOffline,
      );
    } finally {
      _busy = false;
    }
  }

  Future<void> _reroute(Pt from, {required bool automatic}) async {
    if (_rerouteBusy || widget.trip.arrived) return;
    final deps = Deps.maybeOf(context);
    final api = deps?.api;
    final store = deps?.store;
    if (api == null ||
        store == null ||
        !api.net.value ||
        widget.trip.to.pts.isEmpty) {
      if (mounted)
        setState(() => _rerouteStatus = context.l10n.tripRerouteOffline);
      return;
    }
    final old = widget.trip;
    final oldRun = old.run;
    setState(() {
      _rerouteBusy = true;
      _rerouteStatus = context.l10n.tripRerouteSearching;
    });
    try {
      final result = await api.planTry(
        approxPoint(from),
        widget.trip.to.pts.first,
        afterS: widget.nowS(),
        modes: api.city == store.city ? store.planModes : PlanMode.all,
      );
      final itinerary = result.plan == null
          ? null
          : rankPlans(
              result.plan!.itineraries,
              response: result.plan,
            ).firstOrNull;
      if (!mounted || itinerary == null) {
        if (mounted)
          setState(() {
            _rerouteBusy = false;
            _rerouteStatus = context.l10n.tripRerouteFailed;
          });
        return;
      }
      final steps = planSteps(itinerary, result.plan!, widget.ix);
      if (steps.isEmpty) throw StateError('empty reroute');
      final next = ActiveTrip(
        from: (label: context.l10n.tripRerouteFromHere, pts: [from]),
        to: old.to,
        steps: steps,
        planResponse: result.plan,
        city: old.city,
        live: old.live,
        background: old.background,
      );
      _rerouteUndo = (old, oldRun);
      startTripFocus(next, city: old.city);
      _rerouteUndoTimer?.cancel();
      _rerouteUndoTimer = Timer(const Duration(seconds: 10), () {
        if (mounted) setState(() => _rerouteUndo = null);
      });
      if (mounted)
        setState(() {
          _rerouteBusy = false;
          _rerouteStatus = context.l10n.tripRerouteReady;
        });
    } catch (_) {
      if (mounted)
        setState(() {
          _rerouteBusy = false;
          _rerouteStatus = context.l10n.tripRerouteFailed;
        });
    }
  }

  void _undoReroute() {
    final undo = _rerouteUndo;
    if (undo == null || _rerouteBusy || activeTrip.value == undo.$1) return;
    undo.$1.run = undo.$2;
    startTripFocus(undo.$1, city: undo.$1.city);
    setState(() {
      _rerouteUndo = null;
      _rerouteStatus = null;
    });
  }

  Future<void> _readSchedule(Api api, String line) async {
    final schedule = await api.cachedSchedule(line);
    if (!mounted ||
        widget.trip.activeStep?.line != line ||
        Deps.maybeOf(context)?.api != api)
      return;
    if (_scheduleFor == (api, line) && identical(_schedule, schedule)) return;
    setState(() {
      _scheduleFor = (api, line);
      _schedule = schedule;
    });
  }

  String _progressLabel(AppLocalizations l, TripRun run, RouteStep step) =>
      switch (run.phase) {
        TripPhase.wait => l.tripBoarded,
        TripPhase.ride => l.tripAlighted,
        TripPhase.walk when step.entry || step.change => l.tripReachedPlatform,
        TripPhase.walk when step.exit => l.tripExitedStation,
        _ => l.tripReached,
      };

  Future<void> _confirmStage(ActiveTrip trip, TripRun shown) async {
    final previous = trip.run;
    if (!previous.sameStage(shown)) return;
    if (previous.phase == TripPhase.wait) {
      await _board(trip, previous);
    } else {
      await _setStage(
        trip,
        tripAdvance(trip.plan, previous, now: widget.nowS()),
        expected: previous,
      );
    }
  }

  Future<void> _board(ActiveTrip trip, TripRun shown) async {
    final previous = trip.run;
    if (!previous.sameStage(shown)) return;
    final next = tripBoard(trip.plan, previous);
    if (next == null) return;
    await _setStage(trip, next, expected: previous);
  }

  Future<void> _setStage(
    ActiveTrip trip,
    TripRun next, {
    required TripRun expected,
  }) async {
    if (_changingStage || !identical(widget.trip, trip)) return;
    setState(() => _changingStage = true);
    unawaited(HapticFeedback.selectionClick());
    _wait = null;
    _busWatch = null;
    try {
      await trip.setRunManually(next, expectedStage: expected);
    } finally {
      if (mounted) setState(() => _changingStage = false);
    }
    if (!mounted || !identical(widget.trip, trip) || !trip.run.sameStage(next))
      return;
    trip.cameraFollowing.value = true;
    tripPreviewLeg.value = null;
    if (trip.activeStep case final step?) {
      if (_at(step) case final at?) {
        _cameraLeg = trip.run.leg;
        _cameraAt = at;
        widget.onFocusPoint(at);
      }
    }
    setState(() {
      _now = widget.nowS();
      _browseLeg =
          null; // Manual progress returns the card to the current step.
    });
  }

  // The step the card shows: the one looked at, else the step now (past the last one on arrival).
  int get _viewed =>
      _browseLeg ??
      (widget.trip.arrived ? widget.trip.steps.length : widget.trip.run.leg);

  Future<void> _more() async {
    final trip = widget.trip;
    final deps = Deps.maybeOf(context);
    final l = context.l10n;
    final action = await showModalBottomSheet<_TripOption>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 12),
          children: [
            if (!trip.arrived && _browseLeg == null && deps != null)
              ValueListenableBuilder<bool>(
                valueListenable: deps.api.net,
                builder: (context, online, _) => ListTile(
                  key: const ValueKey('tripRerouteFromHereBtn'),
                  leading: const Icon(Icons.alt_route),
                  title: Text(l.tripReroute),
                  enabled: online && _lastFix != null && !_rerouteBusy,
                  onTap: () => Navigator.pop(context, _TripOption.reroute),
                ),
              ),
            ListTile(
              key: const ValueKey('tripAllStepsBtn'),
              leading: const Icon(Icons.list_alt_outlined),
              title: Text(l.tripAllSteps),
              onTap: () => Navigator.pop(context, _TripOption.steps),
            ),
            TripRouteActions(
              steps: trip.steps,
              from: trip.from,
              to: trip.to,
              timed: (
                depart: DateTime.fromMillisecondsSinceEpoch(
                  trip.plan.departAt * 1000,
                ),
                arrive: DateTime.fromMillisecondsSinceEpoch(
                  trip.plan.arriveAt * 1000,
                ),
              ),
              itinerary: trip.plan,
              total: (trip.plan.durationS / 60).round(),
            ),
            if (!trip.arrived)
              StatefulBuilder(
                builder: (context, update) => CheckboxListTile(
                  key: const ValueKey('tripAlightAlerts'),
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(l.tripAlightAlerts),
                  value: !trip.alightMuted,
                  onChanged: (v) {
                    update(() {
                      trip.alightMuted = v != true;
                      trip.alertsChangedAt =
                          DateTime.now().microsecondsSinceEpoch;
                    });
                    unawaited(tripSync?.call(trip, nudge: true));
                  },
                ),
              ),
          ],
        ),
      ),
    );
    if (!mounted || !identical(widget.trip, trip)) return;
    switch (action) {
      case _TripOption.steps:
        _allSteps();
      case _TripOption.reroute:
        if (_lastFix case final at?) await _reroute(at, automatic: false);
      case null:
        break;
    }
  }

  /// Browse the trip's steps without moving the map.
  void _browse(int k) {
    final trip = widget.trip;
    if (k < 0 || k >= trip.steps.length) return;
    setState(() => _browseLeg = !trip.arrived && k == trip.run.leg ? null : k);
    unawaited(HapticFeedback.selectionClick());
    final lookingAhead = _browseLeg != null;
    trip.cameraFollowing.value = !lookingAhead && !trip.arrived;
    tripPreviewLeg.value = lookingAhead
        ? tripLegForStep(trip.draw, trip.steps[k])
        : null;
  }

  void _backToNow() {
    final trip = widget.trip;
    setState(() => _browseLeg = null);
    tripPreviewLeg.value = null;
    trip.cameraFollowing.value = true;
    _cameraAt = null;
    if (!trip.arrived) {
      if ((_lastFix ?? _at(trip.steps[trip.run.leg])) case final at?) {
        _cameraLeg = trip.run.leg;
        _cameraAt = at;
        widget.onFocusPoint(at);
      }
    }
  }

  Pt? _at(RouteStep s) => s.kind == StepKind.walk
      ? walkTarget(s, widget.trip.to) ?? walkStart(s, widget.trip.from)
      : s.fromAt ?? s.toAt;

  void _allSteps() {
    final trip = widget.trip;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        final t = ctx.tones;
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * .75,
          ),
          child: SafeArea(
            top: false,
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
              children: [
                ListTile(
                  key: const ValueKey('tripFitBtn'),
                  leading: const Icon(Icons.map_outlined),
                  title: Text(ctx.l10n.tripFitTrip),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    setState(() => _browseLeg = null);
                    tripPreviewLeg.value = null;
                    widget.onFitTrip();
                  },
                ),
                for (var k = 0; k < trip.steps.length; k++)
                  Builder(
                    builder: (ctx) {
                      final s = trip.steps[k];
                      final shownRun = trip.run;
                      final now = !trip.arrived && k == shownRun.leg;
                      final target = outdoorWalk(s)
                          ? walkTarget(s, trip.to)
                          : null;
                      final at = _at(s);
                      return Material(
                        key: ValueKey('tripStep$k'),
                        color: now ? t.indicator : Colors.transparent,
                        borderRadius: BorderRadius.circular(Ds.rMd),
                        child: AccessibleTap(
                          selected: now,
                          borderRadius: BorderRadius.circular(Ds.rMd),
                          onTap: at == null
                              ? null
                              : () {
                                  Navigator.of(ctx).pop();
                                  _browse(k); // the card shows that step, the map pans there
                                },
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                            child: Row(
                              children: [
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minWidth: 56,
                                  ),
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    widthFactor: 1,
                                    child: _mark(ctx, s, t.muted),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _title(ctx, k),
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: now
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                        ),
                                      ),
                                      if (s.entry || s.exit)
                                        StepExitLine(
                                          key: ValueKey('tripStepExit$k'),
                                          steps: trip.steps,
                                          index: k,
                                          from: trip.from,
                                          to: trip.to,
                                          top: 2,
                                        ),
                                      Text(
                                        '${s.min + s.wait}′',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: t.muted,
                                        ),
                                      ),
                                      if (now)
                                        TextButton(
                                          key: const ValueKey('tripAdvanceBtn'),
                                          onPressed: () {
                                            Navigator.of(ctx).pop();
                                            _confirmStage(trip, shownRun);
                                          },
                                          child: Text(
                                            _progressLabel(
                                              ctx.l10n,
                                              shownRun,
                                              s,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                if (target != null)
                                  IconButton(
                                    key: ValueKey('tripStepMaps$k'),
                                    tooltip: ctx.l10n.routeWalkMapsTip,
                                    icon: const Icon(Icons.directions_walk),
                                    onPressed: () => openWalk(target),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _title(BuildContext context, int k) {
    final steps = widget.trip.steps;
    return routeStepTitle(
      context,
      steps[k],
      toStation: walkToStation(steps, k),
    );
  }

  Widget _mark(BuildContext context, RouteStep s, Color fg) => switch (s.kind) {
    StepKind.walk => Icon(
      outdoorWalk(s) ? Icons.directions_walk : Icons.stairs_outlined,
      color: fg,
    ),
    _ => rideChip(context, s, plan: widget.trip.planResponse),
  };

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    final trip = widget.trip;
    final run = trip.run;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = dark ? t.card : t.ink,
        fg = dark ? t.ink : t.ground,
        sub = fg.withValues(alpha: .72);
    final n = trip.steps.length;
    final deps = Deps.maybeOf(context);
    final step = trip.activeStep;
    final line = step?.line;
    final busEta =
        run.phase == TripPhase.wait &&
            step?.kind == StepKind.bus &&
            line != null &&
            deps != null
        ? stepBusEta(
            step!,
            nowS: _now,
            st: deps.live.statics[line],
            live: deps.live.isLineLive(line) && _liveReading?.$1 == line
                ? _liveReading?.$2
                : null,
            schedule: _scheduleFor == (deps.api, line) ? _schedule : null,
          )
        : null;
    final card = tripCard(
      trip.plan,
      run,
      TripTick(
        now: _now,
        busEtaS: busEta,
        cancelled: cancelledSteps(trip.steps),
      ),
    );
    final isEst =
        step?.kind == StepKind.bus &&
        line != null &&
        deps != null &&
        (!deps.live.isLineLive(line) || _liveReading?.$2 == null);
    final link = trip.arrived
        ? null
        : missedLink(trip.steps, trip.plan, run.leg);
    // The trip reached the step looked at (GPS, the timetable): that is the step now, no preview.
    final browse = !trip.arrived && _browseLeg == run.leg ? null : _browseLeg;
    final preview = browse != null;
    final shown = browse ?? run.leg; // the step on the card
    final s = preview ? trip.steps[shown] : trip.activeStep;
    final leg = preview
        ? trip.plan.legs[shown]
        : trip.arrived
        ? null
        : trip.plan.legs[run.leg];

    String headline;
    int? secs;
    String? detail;
    if (s != null && preview) {
      // Another step than the one now: what it is, from where and when; no countdown.
      headline = _title(context, shown);
      if (s.kind != StepKind.walk) {
        detail = [
          if (s.from.isNotEmpty)
            l.tripFrom(titleCase(s.from), planClock(leg!.departAt)),
          if (s.stops > 0) l.stopsCount(s.stops),
        ].join(' · ');
      } else {
        final a = walkStart(s, trip.from), b = walkTarget(s, trip.to);
        final m = outdoorWalk(s)
            ? (s.distanceM != null && s.distanceM! > 0
                  ? roundWalkM(s.distanceM!.toDouble())
                  : (a != null && b != null ? roundWalkM(distM(a, b)) : 0))
            : 0;
        detail = ['${s.min}′', if (m >= 20) l.routeWalkDist(m)].join(' · ');
      }
      if (detail.isEmpty) detail = null;
    } else {
      switch (card) {
        case TripWalk(:final walkS):
          headline = _title(context, run.leg);
          secs = walkS;
          final ride = trip.plan.legs
              .skip(run.leg + 1)
              .where((x) => x.kind == 'ride')
              .firstOrNull;
          if (ride != null &&
              ride.line != null &&
              run.leg + 1 < n &&
              trip.steps[run.leg + 1].kind != StepKind.walk) {
            detail = l.tripThenLine(
              tripLine(l, ride.line!, trip.steps[run.leg + 1]),
              planClock(ride.departAt),
            );
          } else if (s != null && outdoorWalk(s)) {
            final a = walkStart(s, trip.from), b = walkTarget(s, trip.to);
            final m = s.distanceM != null && s.distanceM! > 0
                ? roundWalkM(s.distanceM!.toDouble())
                : (a != null && b != null ? roundWalkM(distM(a, b)) : 0);
            if (m >= 20) detail = l.routeWalkDist(m);
          }
        case TripWait(:final line, cancelled: true):
          headline = l.tripTrainCancelled(
            railTrainOf(s?.run) ?? tripLine(l, line, s),
          );
          if (s != null && s.from.isNotEmpty) detail = titleCase(s.from);
        case TripWait(:final line, :final etaS):
          headline = l.tripWaitFor(tripLine(l, line, s));
          secs = etaS;
          if (s != null && s.from.isNotEmpty) {
            final baseDetail = busEta == null && etaS != null
                ? l.tripFrom(titleCase(s.from), planClock(leg!.departAt))
                : titleCase(s.from);
            detail = isEst
                ? '$baseDetail · ${l.serviceOfflineEstimate}'
                : baseDetail;
          } else if (isEst) {
            detail = l.serviceOfflineEstimate;
          }
        case TripMissed(:final line, :final nextS):
          final name = tripLine(l, line, s);
          headline = nextS == null
              ? l.tripCardMissed(name)
              : l.tripCardMissedNext(name, l.countdown(nextS, estimated: true));
          if (s != null && s.from.isNotEmpty) detail = titleCase(s.from);
        case TripRide(:final line, :final alight, :final etaS):
          headline = alight == null || alight.isEmpty
              ? l.tripRideOn(tripLine(l, line, s))
              : l.routeGetOff(titleCase(alight));
          secs = etaS;
          detail = [
            l.tripOffAt(planClock(leg!.arriveAt)),
            if (s != null && s.stops > 0) l.stopsCount(s.stops),
          ].join(' · ');
        case TripArrived():
          headline = l.tripArrived;
          detail = titleCase(trip.to.label);
      }
    }

    // The train's delay makes a later ride leave before the rider reaches it: that, and why, first.
    if (!preview && link != null) detail = tripLinkText(l, trip.steps, link);

    // What comes after: the ride's get-off while waiting for it, else the next step.
    String? next;
    if (preview || !trip.arrived) {
      if (!preview &&
          run.phase == TripPhase.wait &&
          s != null &&
          s.to.isNotEmpty) {
        next = l.routeGetOff(titleCase(s.to));
      } else if (shown + 1 < n) {
        next = _title(context, shown + 1);
      }
    }

    final undoBoarding = preview ? null : run.undoBoarding();
    final canBoardEarly =
        !preview &&
        run.phase == TripPhase.walk &&
        tripBoard(trip.plan, run) != null;
    final canConfirm = !preview && s != null;
    final walkTo =
        (preview || run.phase == TripPhase.walk) && s != null && outdoorWalk(s)
        ? walkTarget(s, trip.to)
        : null;
    // The entrance or exit to head for: on the way out (or in, looking at it), or on the train before the way out.
    final exitAt = s == null
        ? null
        : s.exit || (preview && s.entry)
        ? shown
        : s.kind != StepKind.walk && shown + 1 < n && trip.steps[shown + 1].exit
        ? shown + 1
        : s.kind == StepKind.metro
        ? shown
        : null;
    final viewed = _viewed;
    final previewButtonStyle = IconButton.styleFrom(
      foregroundColor: fg,
      disabledForegroundColor: fg.withValues(alpha: .3),
    );
    final Widget mark = s == null
        ? Icon(Icons.check_circle, color: fg, size: 28)
        : s.kind == StepKind.walk
        ? Icon(
            outdoorWalk(s) ? Icons.directions_walk : Icons.stairs_outlined,
            color: fg,
            size: 28,
          )
        : rideChip(context, s, plan: trip.planResponse);

    final top = Container(
      key: const ValueKey('tripFocusCard'),
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Ds.rLg),
        border: dark ? Border.all(color: t.rule) : null,
        boxShadow: const [
          BoxShadow(
            color: Color(0x40000000),
            blurRadius: 12,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: fg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l.tripStepOf(
                      preview
                          ? shown + 1
                          : trip.arrived
                          ? n
                          : run.leg + 1,
                      n,
                    ),
                    key: const ValueKey('tripStepOf'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: sub),
                  ),
                ),
                if (!trip.arrived && !run.missed)
                  Flexible(
                    child: Text(
                      l.routeArrive(
                        planClock(tripArrivalAt(trip.plan, run, _now)),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: sub,
                        fontFeatures: Ds.tabular,
                      ),
                    ),
                  ),
                IconButton(
                  key: const ValueKey('tripPrevStep'),
                  tooltip: l.tripPrevStep,
                  style: previewButtonStyle,
                  onPressed: viewed > 0 ? () => _browse(_viewed - 1) : null,
                  icon: const Icon(Icons.chevron_left, size: 20),
                ),
                IconButton(
                  key: const ValueKey('tripNextStep'),
                  tooltip: l.tripNextStep,
                  style: previewButtonStyle,
                  onPressed: viewed + 1 < n ? () => _browse(_viewed + 1) : null,
                  icon: const Icon(Icons.chevron_right, size: 20),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 10, right: 8),
              child: Row(
                children: [
                  mark,
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      headline,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (exitAt != null)
              Padding(
                padding: const EdgeInsets.only(left: 2, right: 8),
                child: StepExitLine(
                  key: const ValueKey('tripFocusExit'),
                  steps: trip.steps,
                  index: exitAt,
                  from: trip.from,
                  to: trip.to,
                  color: fg,
                  top: 6,
                ),
              ),
            if (secs != null || detail != null)
              Padding(
                padding: const EdgeInsets.only(top: 6, right: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (secs != null) ...[
                      Text(
                        l.countdown(secs, estimated: true),
                        key: const ValueKey('tripCountdown'),
                        style: TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          height: 1,
                          color: fg,
                          fontFeatures: Ds.tabular,
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    if (detail != null)
                      Expanded(
                        child: Text(
                          detail,
                          style: TextStyle(fontSize: 13.5, color: sub),
                        ),
                      ),
                  ],
                ),
              ),
            if (!preview && _rerouteStatus != null)
              Padding(
                padding: const EdgeInsets.only(top: 4, right: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _rerouteStatus!,
                        style: TextStyle(color: sub, fontSize: 12.5),
                      ),
                    ),
                    if (_rerouteUndo != null)
                      TextButton(
                        onPressed: _undoReroute,
                        child: Text(l.tripRerouteUndo),
                      ),
                  ],
                ),
              ),
            if (!preview &&
                run.missed &&
                deps != null &&
                deps.api.city.plan &&
                s?.fromAt != null)
              ValueListenableBuilder<bool>(
                valueListenable: deps.api.net,
                builder: (context, online, _) => online
                    ? TextButton.icon(
                        key: const ValueKey('tripReplanBtn'),
                        style: TextButton.styleFrom(
                          foregroundColor: fg,
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: () {
                          if (!identical(widget.trip, trip) ||
                              !trip.run.sameStage(run) ||
                              !trip.run.missed ||
                              !deps.api.net.value) {
                            return;
                          }
                          showPlanner(
                            from: (label: titleCase(s!.from), pts: [s.fromAt!]),
                            to: trip.to,
                            keepTrip: true,
                          );
                        },
                        icon: const Icon(Icons.alt_route),
                        label: Text(l.tripReplan),
                      )
                    : const SizedBox.shrink(),
              ),
            if (trip.evening && (run.missed || link != null))
              if ((_lastFix ??
                      trip.activeStep?.fromAt ??
                      trip.from.pts.firstOrNull)
                  case final from?)
                if (trip.to.pts.firstOrNull case final home?)
                  TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: fg),
                    onPressed: () =>
                        showEveningBackup(context, from, home, ix: widget.ix),
                    icon: const Icon(Icons.alt_route),
                    label: Text(l.eveningOptions),
                  ),
            if (canConfirm)
              Padding(
                padding: const EdgeInsets.only(top: 6, right: 8),
                child: FilledButton(
                  key: ValueKey(
                    run.phase == TripPhase.wait
                        ? 'tripBoardBtn'
                        : 'tripProgressBtn',
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: fg,
                    foregroundColor: bg,
                    minimumSize: const Size.fromHeight(44),
                  ),
                  onPressed: _changingStage
                      ? null
                      : () => _confirmStage(trip, run),
                  child: Text(_progressLabel(l, run, s)),
                ),
              ),
            if (canBoardEarly)
              TextButton(
                key: const ValueKey('tripBoardBtn'),
                style: TextButton.styleFrom(foregroundColor: fg),
                onPressed: _changingStage ? null : () => _board(trip, run),
                child: Text(l.tripBoarded),
              ),
            if (undoBoarding != null)
              TextButton(
                key: const ValueKey('tripUndoBoardBtn'),
                style: TextButton.styleFrom(foregroundColor: fg),
                onPressed: _changingStage
                    ? null
                    : () => _setStage(trip, undoBoarding, expected: run),
                child: Text(l.tripUndoBoarding),
              ),
            if (walkTo != null)
              Padding(
                padding: EdgeInsets.only(top: canConfirm ? 4 : 10, right: 8),
                child: OutlinedButton.icon(
                  key: const ValueKey('tripWalkMapsBtn'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: canConfirm ? fg : bg,
                    backgroundColor: canConfirm ? null : fg,
                    side: BorderSide(color: canConfirm ? sub : fg),
                    minimumSize: const Size.fromHeight(44),
                  ),
                  onPressed: () => openWalk(walkTo),
                  icon: const Icon(Icons.directions_walk, size: 20),
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          l.tripWalkMaps,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(Icons.open_in_new, size: 16),
                    ],
                  ),
                ),
              ),
            if (next != null) ...[
              const SizedBox(height: 10),
              Container(height: 1, color: fg.withValues(alpha: .2)),
              Padding(
                padding: const EdgeInsets.only(top: 8, right: 8),
                child: Text(
                  l.tripNext(next),
                  style: const TextStyle(fontSize: 13.5),
                ),
              ),
            ],
          ],
        ),
      ),
    );

    // A swipe across the card looks at the step after (to the left) or before (to the right). Looking at
    // another step, a pill under the card goes back to the step now.
    final head = CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () {
          if (_viewed > 0) _browse(_viewed - 1);
        },
        const SingleActivator(LogicalKeyboardKey.arrowRight): () {
          if (_viewed + 1 < n) _browse(_viewed + 1);
        },
      },
      child: GestureDetector(
        onHorizontalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          final k = _viewed;
          if (v < -200 && k + 1 < n) _browse(k + 1);
          if (v > 200 && k > 0) _browse(k - 1);
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            top,
            ValueListenableBuilder<bool>(
              valueListenable: trip.cameraFollowing,
              builder: (context, following, _) =>
                  (preview || (!following && !trip.arrived))
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Material(
                          color: t.accent,
                          shape: const StadiumBorder(),
                          elevation: 3,
                          child: AccessibleTap(
                            key: const ValueKey('tripPreviewBack'),
                            customBorder: const StadiumBorder(),
                            onTap: _backToNow,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.my_location,
                                    size: 16,
                                    color: t.onAccent,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      l.tripPreviewBack,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: t.onAccent,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );

    final bar = Container(
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22000000),
            blurRadius: 12,
            offset: Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: Row(
            children: [
              Expanded(
                flex: 5,
                child: OutlinedButton(
                  key: const ValueKey('tripMoreBtn'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: _more,
                  child: Text(
                    l.tripMore,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 3,
                child: FilledButton.tonal(
                  key: const ValueKey('tripStopBtn'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: widget.onStop,
                  child: Text(
                    l.tripStopBtn,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Column(
      children: [
        SafeArea(bottom: false, child: head),
        const Spacer(),
        bar,
      ],
    );
  }
}

enum _TripOption { reroute, steps }

/// A straight-line distance as shown: to 10 m under 100 m, else to 50 m.
int roundWalkM(double m) =>
    m < 100 ? (m / 10).round() * 10 : (m / 50).round() * 50;
