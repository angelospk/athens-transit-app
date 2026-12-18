// #60, background trip mode: «Ακολούθησε τη διαδρομή» (trip focus mode, ui/trip_focus.dart) also follows the trip
// with the app closed. The trip is saved in the preferences (its steps, its ends, where it is: TripRun); the
// background service (service.dart, RuleTask) reads it every tick, moves it on by GPS (BoardWatch, core/board.dart),
// the live bus or the stored timetable (the offline pack), shows the stage now on the live card (Android) or the
// Live Activity (iOS), and posts a notification that vibrates at each moment. The app and the service both move
// the same saved run on. Each tick commits only against the revision it observed.
//
// Here: the saved trip, the card's and the moments' text (minutes first, only where the bus goes, long names in
// the text under the title so it never clips), the next bus at a step's stop (live, else the timetable), and the
// app's side of the start and the stop (TripBg). The platform calls are TripBgOps, so tests can watch them.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/athens_time.dart';
import '../core/board.dart';
import '../core/eta.dart';
import '../core/geo.dart';
import '../core/metro_exits.dart';
import '../core/models.dart';
import '../core/names.dart';
import '../core/plan.dart';
import '../core/rail_live.dart' show missedLink, railTrainOf;
import '../core/route_steps.dart';
import '../core/trip_run.dart';
import '../l10n/l10n.dart';
import '../ui/map_sel.dart';
import '../ui/route_screen.dart' show stepExit, tripLine;
import '../ui/trip_focus.dart';
import '../ui/plan_rows.dart' show planClock;
import 'trip_lock.dart';

const tripKey = 'trip_bg_v1';
const tripPayloadPrefix = 'trip:'; // a tap on the trip's card opens the app with 'trip:<id>'
const _titleMax = 30; // past this an Android card title clips: the long part goes to the text
const arrivedHoldS = 90; // «Έφτασες» stays this long, then the trip ends by itself
const _staleAfterS = 1800; // a saved trip this long past its arrival is left over (the app was killed): dropped

/// The trip the background follows: what the app showed (its steps and ends), where it is, and what the
/// service learned on the way (the bus it rides).
class SavedTrip {
  SavedTrip({
    required this.id,
    required this.city,
    required this.from,
    required this.to,
    required this.steps,
    required this.startS,
    required this.run,
    this.exits = const [],
    this.draw,
    this.live = false,
    this.evening = false,
    this.bus,
    this.arrivedAt,
    this.liveAt = 0,
    this.alightMuted = false,
    this.alertsChangedAt = 0,
    this.revision = 0,
  });

  factory SavedTrip.of(ActiveTrip t, {required String city, MetroExits? exits}) => SavedTrip(
        id: t.id,
        city: city,
        from: t.from,
        to: t.to,
        steps: t.steps,
        startS: t.plan.departAt,
        run: t.run,
        draw: t.draw,
        live: t.live,
        evening: t.evening,
        alightMuted: t.alightMuted,
        alertsChangedAt: t.alertsChangedAt,
    liveAt: t.liveAt,
        exits: [for (var k = 0; k < t.steps.length; k++) stepExit(exits, t.steps, k, from: t.from, to: t.to)?.exit.name],
      );

  final String id, city;
  final PlanEnd from, to;
  final List<RouteStep> steps;
  final int startS; // the plan's start: the same plan again (stepItinerary)
  final TripRun run;
  final List<String?> exits; // per step: the station entrance or exit it names (route_screen stepExit)
  final TripDraw? draw;
  final bool live, evening;
  final bool alightMuted;
  final int revision; // incremented by the store on every committed change
  final int alertsChangedAt; // microseconds: latest explicit UI choice wins across restores
  final String? bus; // the vehicle the phone rides on this leg (`<leg>|<id>`), once BoardWatch found it
  final int? arrivedAt; // Unix s: when the service first saw the arrival
  final int liveAt; // Unix s: the last live train reading in [steps] (ActiveTrip.liveAt)

  late final Itinerary plan = stepItinerary(steps, from: from, to: to, startS: startS);

  String get ruleId => '$tripPayloadPrefix$id'; // the card's: «Σταμάτα» on it names this trip only
  String get payload => '$tripPayloadPrefix$id';

  /// The trip focus mode of this trip (a tap on the card, the app started again), where it is.
  ActiveTrip toActive() =>
      ActiveTrip(
          id: id,
          from: from,
          to: to,
          steps: steps,
          draw: draw,
          live: live,
          evening: evening,
          nowS: startS,
          restored: true,
        )
        ..revision = revision
    ..run = run
    ..liveAt = liveAt
    ..alightMuted = alightMuted
    ..alertsChangedAt = alertsChangedAt;

  SavedTrip copyWith({TripRun? run, String? bus, int? arrivedAt, List<RouteStep>? steps, int? liveAt,
    bool? alightMuted,
    int? alertsChangedAt,
    int? revision,
    bool resetTracking = false,
  }) => SavedTrip(
      id: id, city: city, from: from, to: to, steps: steps ?? this.steps, startS: startS, run: run ?? this.run, exits: exits, draw: draw,
    live: live,
    evening: evening,
    bus: resetTracking ? null : bus ?? this.bus,
    arrivedAt: resetTracking ? null : arrivedAt ?? this.arrivedAt,
    liveAt: liveAt ?? this.liveAt,
    alightMuted: alightMuted ?? this.alightMuted,
    alertsChangedAt: alertsChangedAt ?? this.alertsChangedAt,
    revision: revision ?? this.revision,
  );

  Map<String, dynamic> toJson() => {
        'id': id,
        'city': city,
        'from': _end(from),
        'to': _end(to),
        'steps': [for (final s in steps) stepToJson(s)],
        'start': startS,
        'run': run.toJson(),
        'exits': exits,
        if (draw case final d?) 'draw': {'geo': d.geo, 'pts': [for (final p in d.points) _pt(p)]},
        'live': live,
        if (evening) 'evening': true,
        'alightMuted': alightMuted,
        'alertsChangedAt': alertsChangedAt,
    'revision': revision,
        'bus': ?bus,
        'arrived': ?arrivedAt,
        if (liveAt != 0) 'liveAt': liveAt,
      };

  static SavedTrip? fromJson(Object? j) {
    if (j is! Map) return null;
    try {
      final d = j['draw'];
      return SavedTrip(
        id: j['id'] as String,
        city: j['city'] as String? ?? 'athens',
        from: _endOf(j['from']),
        to: _endOf(j['to']),
        steps: [for (final s in j['steps'] as List) stepFromJson(s as Map)],
        startS: (j['start'] as num).toInt(),
        run: TripRun.fromJson((j['run'] as Map).cast<String, dynamic>()),
        exits: [for (final e in j['exits'] as List? ?? const []) e as String?],
        draw: d is Map ? TripDraw(Map<String, Object>.from(d['geo'] as Map), [for (final p in d['pts'] as List) _ptOf(p)!]) : null,
        live: j['live'] == true,
        evening: j['evening'] == true,
        alightMuted: j['alightMuted'] == true,
        alertsChangedAt: (j['alertsChangedAt'] as num?)?.toInt() ?? 0,
        revision: (j['revision'] as num?)?.toInt() ?? 0,
        bus: j['bus'] as String?,
        arrivedAt: (j['arrived'] as num?)?.toInt(),
        liveAt: (j['liveAt'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return null; // an older or broken save: no trip
    }
  }
}

List<double> _pt(Pt p) => [p.$1, p.$2];
Pt? _ptOf(Object? j) => j is List && j.length == 2 ? ((j[0] as num).toDouble(), (j[1] as num).toDouble()) : null;
Map<String, dynamic> _end(PlanEnd e) => {'label': e.label, 'pts': [for (final p in e.pts) _pt(p)]};
PlanEnd _endOf(Object? j) => (label: (j as Map)['label'] as String? ?? '', pts: [for (final p in j['pts'] as List? ?? const []) _ptOf(p)!]);

Map<String, dynamic> stepToJson(RouteStep s) => {
      'k': s.kind.name,
      'line': ?s.line,
      'ln': ?s.lineName,
      'var': ?s.variant,
      'from': s.from,
      'to': s.to,
      'fromStop': ?s.fromStop,
      'toStop': ?s.toStop,
      'toward': ?s.toward,
      if (s.fromAt case final p?) 'a': _pt(p),
      if (s.toAt case final p?) 'b': _pt(p),
      'i': ?s.i,
      'j': ?s.j,
      'stops': s.stops,
      'min': s.min,
      'wait': s.wait,
      if (s.suburban) 'sub': true,
      'dep': ?s.departAt,
      'arr': ?s.arriveAt,
      'run': ?s.run,
      if (s.exit) 'exit': true,
      if (s.entry) 'entry': true,
      if (s.change) 'change': true,
      if (s.late != 0) 'late': s.late,
      if (s.cancelled) 'x': true,
    };

RouteStep stepFromJson(Map j) => RouteStep(
      kind: StepKind.values.byName(j['k'] as String),
      line: j['line'] as String?,
      lineName: j['ln'] as String?,
      variant: j['var'] as String?,
      from: j['from'] as String? ?? '',
      to: j['to'] as String? ?? '',
      fromStop: j['fromStop'] as String?,
      toStop: j['toStop'] as String?,
      toward: j['toward'] as String?,
      fromAt: _ptOf(j['a']),
      toAt: _ptOf(j['b']),
      i: (j['i'] as num?)?.toInt(),
      j: (j['j'] as num?)?.toInt(),
      stops: (j['stops'] as num?)?.toInt() ?? 0,
      min: (j['min'] as num?)?.toInt() ?? 0,
      wait: (j['wait'] as num?)?.toInt() ?? 0,
      suburban: j['sub'] == true,
      departAt: (j['dep'] as num?)?.toInt(),
      arriveAt: (j['arr'] as num?)?.toInt(),
      run: j['run'] as String?,
      exit: j['exit'] == true,
      entry: j['entry'] == true,
      change: j['change'] == true,
      late: (j['late'] as num?)?.toInt() ?? 0,
      cancelled: j['x'] == true,
    );

SavedTrip? loadTrip(SharedPreferences p) {
  final raw = p.getString(tripKey);
  if (raw == null) return null;
  try {
    return SavedTrip.fromJson(jsonDecode(raw));
  } catch (_) {
    return null;
  }
}

TripLock? _tripLock;

@visibleForTesting
void setTripLockForTest(String? path) =>
    _tripLock = path == null ? null : TripLock(path);

/// Edits one freshly read snapshot under the same lock in both engines. An
/// unchanged object is a read, and returning null clears only that snapshot.
Future<SavedTrip?> editSavedTrip(SavedTrip? Function(SavedTrip?) edit) =>
    (_tripLock ??= TripLock.app()).run(() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final before = loadTrip(prefs);
      final after = edit(before);
      if (identical(before, after)) return before;
      if (after == null) {
        if (!await prefs.remove(tripKey)) {
          throw StateError('Cannot clear saved trip');
        }
        return null;
      }
      final saved = after.copyWith(
        revision: (before?.id == after.id ? before!.revision : 0) + 1,
      );
      if (!await prefs.setString(tripKey, jsonEncode(saved.toJson()))) {
        throw StateError('Cannot save trip');
      }
      return saved;
    });

Future<SavedTrip?> readSavedTrip() => editSavedTrip((saved) => saved);

/// A result computed outside the lock only applies to the trip and revision it observed.
Future<bool> commitTripTick(SavedTrip base, SavedTrip? next) async {
  var accepted = false;
  await editSavedTrip((saved) {
    if (saved?.id != base.id || saved?.revision != base.revision) return saved;
    accepted = true;
    return next;
  });
  return accepted;
}

Future<bool> endSavedTrip(String id) async {
  var ended = false;
  await editSavedTrip((saved) {
    if (saved?.id != id) return saved;
    ended = true;
    return null;
  });
  return ended;
}

/// A saved trip left over from an app that was killed: long past its arrival.
bool tripLeftOver(SavedTrip t, int nowS) => nowS > tripArrivalAt(t.plan, t.run, nowS) + _staleAfterS && t.run.phase != TripPhase.arrived;

bool _sameRun(TripRun a, TripRun b) =>
    a.leg == b.leg &&
    a.phase == b.phase &&
    a.missed == b.missed &&
    a.walkStartedAt == b.walkStartedAt &&
    a.boarding == b.boarding &&
    a.fired.length == b.fired.length &&
    a.fired.containsAll(b.fired);

/// What the live card and the Live Activity show: the title (minutes first, never clipped), the text under it,
/// and the short minutes for the status bar chip.
typedef TripCardText = ({String title, String text, String? chip});

String _fit(String head, String body) => '$head · $body';

/// The card for [run] at [tick]: the current stage only.
TripCardText tripCardText(AppLocalizations l, SavedTrip trip, TripRun run, TripTick tick) {
  final c = _tripCardText(l, trip, run, tick);
  final link = run.phase == TripPhase.arrived ? null : missedLink(trip.steps, trip.plan, run.leg);
  if (link == null) return c;
  // The train's delay makes a later ride leave before the rider reaches it: that, and why, under the title.
  return (title: c.title, text: tripLinkText(l, trip.steps, link), chip: c.chip);
}

TripCardText _tripCardText(AppLocalizations l, SavedTrip trip, TripRun run, TripTick tick) {
  final card = tripCard(trip.plan, run, tick);
  if (card is TripArrived) return (title: l.tripArrived, text: titleCase(trip.to.label), chip: null);
  final s = trip.steps[run.leg];
  final exit = run.leg < trip.exits.length ? trip.exits[run.leg] : null;
  String join(Iterable<String?> xs) => xs.whereType<String>().where((x) => x.isNotEmpty).join(' · ');
  // A Προαστιακός corridor by its name, never its code.
  final next = trip.steps.skip(run.leg + 1).where((x) => x.kind != StepKind.walk).firstOrNull;
  switch (card) {
    case TripWalk(:final walkS, line: final code, :final busS, :final transfer):
      final line = code == null ? null : tripLine(l, code, next);
      final m = l.countdown(walkS);
      final busIn = line == null || busS == null ? null : l.tripCardBusIn(line, l.countdown(busS));
      if (s.entry) return (title: _fit(m, l.tripCardEntry), text: join([exit == null ? titleCase(s.from) : l.routeEntryVia(exit), busIn]), chip: m);
      if (s.exit) return (title: _fit(m, l.tripCardExit), text: exit == null ? titleCase(s.from) : l.routeExitVia(exit), chip: m);
      if (s.change) return (title: _fit(m, l.tripCardChange(s.line == null ? line ?? '' : tripLine(l, s.line!, s))), text: join([titleCase(s.from), busIn]), chip: m);
      final to = s.to.isEmpty ? null : titleCase(s.to);
      if (transfer && line != null) return (title: _fit(m, l.tripCardChange(line)), text: join([to == null ? null : l.routeWalkTo(to), busIn]), chip: m);
      final full = _fit(m, to == null ? l.routeWalkToDest : l.routeWalkTo(to));
      if (full.length <= _titleMax) return (title: full, text: busIn ?? '', chip: m);
      return (title: _fit(m, to == null ? l.routeWalkToDest : l.tripCardWalkStop), text: join([to, busIn]), chip: m);
    case TripWait(line: final code, cancelled: true):
      return (title: l.tripTrainCancelled(railTrainOf(s.run) ?? tripLine(l, code, s)), text: s.from.isEmpty ? '' : titleCase(s.from), chip: null);
    case TripWait(line: final code, :final etaS):
      final line = tripLine(l, code, s);
      final m = l.countdown(etaS);
      final toward = s.toward == null ? null : l.tripCardToward(titleCase(headsignTo(s.toward!).to));
      return (title: _fit(m, l.tripWaitFor(line)), text: join([toward, s.from.isEmpty ? null : titleCase(s.from)]), chip: m);
    case TripMissed(line: final code, :final nextS):
      final line = tripLine(l, code, s);
      return (
        title: nextS == null ? l.tripCardMissed(line) : l.tripCardMissedNext(line, l.countdown(nextS)),
        text: s.from.isEmpty ? '' : titleCase(s.from),
        chip: nextS == null ? null : l.countdown(nextS),
      );
    case TripRide(line: final code, :final alight, :final etaS):
      final line = tripLine(l, code, s);
      final m = l.countdown(etaS);
      final off = alight == null || alight.isEmpty ? null : l.tripCardGetOff(titleCase(alight));
      final to = s.toward == null ? null : titleCase(headsignTo(s.toward!).to);
      final full = to == null ? null : _fit(m, l.tripCardRide(line, to));
      if (full != null && full.length <= _titleMax) return (title: full, text: off ?? '', chip: m);
      return (title: _fit(m, l.tripRideOn(line)), text: join([to == null ? null : l.tripCardToward(to), off]), chip: m);
    case TripArrived():
      return (title: l.tripArrived, text: titleCase(trip.to.label), chip: null);
  }
}

/// A moment's notification: what happened, and the stage now (the card's title) under it.
({String title, String body}) tripMomentText(AppLocalizations l, SavedTrip trip, TripMoment m, TripRun run, TripTick tick, {int? sourceLeg}) {
  final now = tripCardText(l, trip, run, tick);
  final at = sourceLeg ?? run.leg;
  final stop = at < trip.steps.length ? trip.steps[at].to : '';
  if (tripAlightMoment(m)) {
    return switch (m) {
      TripMoment.getOffNext => (
        title: l.tripAlightNext(titleCase(stop)),
        body: l.tripAlightPrepare,
      ),
      TripMoment.getOffNow => (
        title: l.tripAlightNow(titleCase(stop)),
        body: '',
      ),
      _ => (
        title: l.tripAlightScheduled,
        body: l.tripAlightTimetable(planClock(trip.plan.legs[at].arriveAt)),
      ),
    };
  }
  final legLine = run.phase == TripPhase.arrived ? null : trip.steps[run.leg].line;
  final title = switch (m) {
    TripMoment.leaveNow => l.tripMomentLeave,
    TripMoment.busComing => l.tripMomentBus(legLine == null ? '' : tripLine(l, legLine, trip.steps[run.leg])),
    TripMoment.getOffNext || TripMoment.getOffNow || TripMoment.approachingOff => l.tripMomentOff,
    TripMoment.transfer => l.tripMomentTransfer,
    TripMoment.missed => l.tripMomentMissed,
    TripMoment.arrived => l.tripArrived,
  };
  return (title: title, body: now.title == title ? now.text : now.title);
}

/// The step's boarding and alighting stop ids on its variant; null without them (a planner step not matched to
/// a variant, a train).
({String board, String? alight})? stepStops(RouteStep s, LineStatic? st) {
  final v = s.variant == null ? null : st?.variants[s.variant];
  final i = s.i, j = s.j;
  if (v == null || i == null || i < 0 || i >= v.stops.length) return null;
  return (board: v.stops[i], alight: j != null && j >= 0 && j < v.stops.length ? v.stops[j] : null);
}

/// Seconds since the Athens midnight of [nowS].
int athensWallS(int nowS) {
  final w = athensWall(DateTime.fromMillisecondsSinceEpoch(nowS * 1000, isUtc: true));
  return w.hour * 3600 + w.minute * 60 + w.second;
}

/// The next bus of the ride step [s] at its stop, in seconds: the live one first ([live]), else the stored
/// timetable ([schedule], offline); null when neither knows. A missed bus asks for the one after it: the live
/// buses still before the stop, the timetable's runs not yet there.
int? stepBusEta(RouteStep s, {required int nowS, LineStatic? st, LineLive? live, Map<String, dynamic>? schedule}) {
  final at = stepStops(s, st);
  if (at == null) return null;
  if (live != null) {
    final a = arrivalsAt(at.board, {s.line!: st!}, {s.line!: live}, nowS).where((a) => a.variant == s.variant && a.etaS >= 0).firstOrNull;
    if (a != null) return a.etaS;
  }
  if (schedule == null || schedule['expired'] == true) return null;
  final deps = departuresFor(schedule, st!.variants[s.variant]!);
  if (deps == null) return null;
  final etas = plannedEtas(deps, st, s.variant!, s.i!, athensWallS(nowS), horizonS: 3 * 3600)..sort();
  return etas.where((e) => e >= 0).firstOrNull;
}

/// The stops left to the get-off stop on the bus [vehicleId] rides; null when it is not known.
int? stepStopsLeft(RouteStep s, String vehicleId, {required int nowS, LineStatic? st, LineLive? live}) {
  final at = stepStops(s, st);
  if (at?.alight == null || live == null) return null;
  return arrivalsAt(at!.alight!, {s.line!: st!}, {s.line!: live}, nowS).where((a) => a.vehicleId == vehicleId).firstOrNull?.stopsLeft;
}

/// The bus [id] is still with the phone: its moved-on place within reach of [me].
bool stillOnBus(String id, Pt me, LineLive? live, int nowS) {
  final v = live?.vehicles.where((v) => v.id == id).firstOrNull;
  return v != null && distM(predictAt(v, nowS), me) <= 150;
}

/// The platform side of the background trip, swapped in tests.
abstract class TripBgOps {
  /// Notifications and location, asked once when not allowed yet; never throws.
  Future<void> askPermissions();

  /// The service runs (started, or told to tick now).
  Future<void> ensureRunning();

  /// A tick now, for the card to follow a hand correction.
  Future<void> nudge();

  /// The trip ended: the card goes and the service stops unless an alert still runs.
  Future<void> ended();

  /// The trip's lines kept for offline use (core offline pack).
  Future<void> prefetch(Set<String> lines, String city);
}

/// The app's side: starts and stops the background trip with trip focus mode, keeps the two runs in step, and
/// opens trip focus mode from the card.
class TripBg {
  TripBg._();

  static TripBgOps? _ops;
  static String Function() _city = () => 'athens';
  static ActiveTrip? _current;
  static Future<void>? pending; // the start or stop under way (tests wait on it)
  static Future<void>? _saving; // the start's save: a sync waits for it, or it would find no trip

  /// Follows trip focus mode from now on ([activeTrip]); [city] names the open city.
  static void attach(TripBgOps ops, {required String Function() city}) {
    _ops = ops;
    _city = city;
    _current = _backgroundTrip;
    activeTrip.removeListener(_onActive);
    activeTrip.addListener(_onActive);
    tripSync = sync;
  }

  @visibleForTesting
  static void detach() {
    activeTrip.removeListener(_onActive);
    _ops = null;
    _current = null;
    pending = null;
    _saving = null;
    if (tripSync == sync) tripSync = null;
  }

  static ActiveTrip? get _backgroundTrip {
    final trip = activeTrip.value;
    return trip != null && trip.background ? trip : null;
  }

  static void _onActive() {
    final t = _backgroundTrip;
    if (identical(t, _current)) return;
    final was = _current;
    _current = t;
    final previous = _saving;
    if (t != null) {
      final city = _city();
      final save = _after(previous, () => _save(t, city));
      _saving = save.then<void>((_) {}, onError: (Object _, StackTrace _) {});
      pending = _begin(t, save);
    } else if (was != null) {
      final clear = _after(previous, () => endSavedTrip(was.id));
      _saving = clear.then<void>((_) {}, onError: (Object _, StackTrace _) {});
      pending = clear.then((_) async {
        if (_current == null) await _ops?.ended();
      });
    }
  }

  static Future<T> _after<T>(
    Future<void>? previous,
    Future<T> Function() action,
  ) async {
    try {
      await previous;
    } catch (_) {
      // A failed start must still allow cleanup or a new trip.
    }
    return action();
  }

  static Future<void> _begin(ActiveTrip t, Future<bool?> save) async {
    final ops = _ops;
    final fresh = await save;
    if (ops == null || _current != t) return;
    if (fresh == null) {
      stopTripFocus();
      return;
    }
    if (fresh) {
      await ops.askPermissions();
      if (_current != t) return;
      final lines = {for (final s in t.steps) if (s.kind == StepKind.bus && s.line != null) s.line!};
      unawaited(ops.prefetch(lines, _city()).catchError((_) {}));
    }
    await ops.ensureRunning();
  }

  static Future<bool?> _save(ActiveTrip t, String city) async {
    final exits = t.restored
        ? null
        : cachedMetroExits ?? await loadMetroExits();
    final saved = await editSavedTrip((current) {
      if (current?.id == t.id || t.restored) return current;
      return SavedTrip.of(t, city: city, exits: exits);
    });
    if (saved?.id != t.id) return null;
    _apply(t, saved!);
    return !t.restored;
  }

  static void _apply(ActiveTrip trip, SavedTrip saved) {
    // Older async completions cannot move the foreground back either.
    if (saved.revision < trip.revision) return;
    trip.revision = saved.revision;
    trip.run = saved.run;
    if (trip.liveAt != saved.liveAt) trip.retime(saved.steps, saved.liveAt);
    if (saved.alertsChangedAt >= trip.alertsChangedAt) {
      trip.alightMuted = saved.alightMuted;
      trip.alertsChangedAt = saved.alertsChangedAt;
    }
  }

  /// Pulls the current snapshot, or commits a proposal against the revision the
  /// caller used to compute it. Manual stage choices can also correct backwards.
  /// Only the writer that records a moment gets to deliver it.
  static Future<Set<String>> sync(
    ActiveTrip trip, {
    bool nudge = false,
    int? revision,
    TripRun? run,
    List<RouteStep>? steps,
    int? liveAt,
    bool manual = false,
    TripRun? expectedStage,
  }) async {
    if (!trip.background) {
      if (expectedStage != null && !trip.run.sameStage(expectedStage)) return {};
      return trip.applyLocal(run, steps, liveAt, revision: revision);
    }
    final mute = trip.alightMuted;
    final muteAt = trip.alertsChangedAt;
    await _saving;
    if (_current != trip) return {};
    var fired = <String>{};
    final saved = await editSavedTrip((current) {
      if (current == null || current.id != trip.id || _current != trip) {
        return current;
      }
      final currentObservation = revision == current.revision;
      final manualStageMatches = expectedStage == null ||
          (current.run.sameStage(expectedStage) && current.run.boarding == expectedStage.boarding);
      final nextRun = run == null || (manual ? !manualStageMatches : !currentObservation)
          ? current.run
          : manual
          ? run.copyWith(fired: {...current.run.fired, ...run.fired})
          : run;
      final runChanged = !_sameRun(nextRun, current.run);
      final timingChanged =
          currentObservation && steps != null && liveAt! > current.liveAt;
      final muteChanged = muteAt > current.alertsChangedAt;
      if (!runChanged && !timingChanged && !muteChanged) return current;
      if (!manual) fired = nextRun.fired.difference(current.run.fired);
      return current.copyWith(
        run: nextRun,
        steps: timingChanged ? steps : null,
        liveAt: timingChanged ? liveAt : null,
        alightMuted: muteChanged ? mute : null,
        alertsChangedAt: muteChanged ? muteAt : null,
        resetTracking: manual && runChanged,
      );
    });
    if (_current != trip) return {};
    if (saved == null || saved.id != trip.id) {
      if (identical(activeTrip.value, trip)) stopTripFocus();
      return {};
    }
    _apply(trip, saved);
    if (nudge) await _ops?.nudge();
    return fired;
  }

  /// The app is in front again: the trip the service ended (its card's «Σταμάτα», the arrival) leaves trip focus
  /// mode; a saved trip with none open (the app was started again) opens.
  static Future<void> resumed() async {
    if (_ops == null) return;
    final t = activeTrip.value;
    if (t != null) {
      await sync(t);
      return;
    }
    await open();
  }

  /// The card was tapped ([payload] `trip:<id>`), or the app came back: trip focus mode on the saved trip.
  /// false when there is none (or it is not that one).
  static Future<bool> open([String? payload]) async {
    if (payload != null && !payload.startsWith(tripPayloadPrefix)) return false;
    final saved = await readSavedTrip();
    if (saved == null || (payload != null && payload != saved.payload)) return false;
    if (tripLeftOver(saved, DateTime.now().millisecondsSinceEpoch ~/ 1000)) {
      if (await commitTripTick(saved, null)) await _ops?.ended();
      return false;
    }
    // An alert tap may have opened a bus or a stop while the app was resuming.
    if (payload == null && mapSel.value != null) return false;
    final now = activeTrip.value;
    if (now != null && now.id == saved.id) {
      _apply(now, saved);
      startTripFocus(now); // the map, in front of any page
      return true;
    }
    if (navKey.currentState == null) {
      // main awaits notification handling before runApp. Queue the tap without waiting for that frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (navKey.currentState != null && activeTrip.value == null) unawaited(open(payload));
      });
      return true;
    }
    startTripFocus(saved.toActive()); // the same id: the service is only made sure of, not started anew
    return true;
  }
}
