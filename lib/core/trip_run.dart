// #60, trip mode: one card follows a whole planned trip (an Itinerary) stage by stage: walk, wait, ride,
// the walk of a transfer, and the end. Pure: the caller (the app, the background service) feeds it a
// tick now and then, with what it knows (the phone's fix, whether GPS puts the phone on a bus of the
// stage's line, the next bus, the stops left), and shows the card and the moments it returns.
//
// The stage moves on by GPS; where GPS cannot help it moves on by the timetable: the metro and the tram
// (no live position, no fix underground), and any stage without a fix. The user can move it on by hand.
// Moments (the phone vibrates): leave now, the bus is coming, get off at the next stop, a transfer, the
// end; and a missed bus, which keeps the wait open for the next one.

import 'dart:math';

import 'geo.dart';
import 'leave.dart';
import 'plan.dart';
import 'rider_progress.dart';

enum TripPhase { walk, wait, ride, arrived }

enum TripMoment {
  leaveNow,
  busComing,
  getOffNext,
  transfer,
  arrived,
  missed,
  approachingOff,
  getOffNow,
}

/// Audible/pop-up alighting warnings; their fired keys are still recorded while muted.
bool tripAlightMoment(TripMoment m) =>
    m == TripMoment.getOffNext ||
    m == TripMoment.approachingOff ||
    m == TripMoment.getOffNow;

/// A consumed warning must not sound after a later warning for the same ride.
/// Both foreground and background retain all fired keys even while silenced.
bool tripMomentAudible(
  TripMoment m,
  String key,
  TripRun run, {
  required bool alightMuted,
}) {
  if (!tripAlightMoment(m)) return true;
  if (alightMuted) return false;
  final leg = key.substring(0, key.indexOf(':'));
  if (m != TripMoment.getOffNow &&
      run.fired.contains('$leg:${TripMoment.getOffNow.name}'))
    return false;
  if (m == TripMoment.approachingOff &&
      run.fired.contains('$leg:${TripMoment.getOffNext.name}'))
    return false;
  return true;
}

const _atStopM = 50.0; // at the end of a walk
const _offM = 60.0; // at the stop to get off at
const _railModes = {'metro', 'tram', 'suburban', 'rail'};

/// A small, stateful hysteresis filter for the phone's distance from the
/// corridor expected for the current stage. It has no platform dependencies,
/// so replay tests can feed it the same fixes as the app.
class OffRouteTracker {
  OffRouteTracker({this.graceS = 20, this.cooldownS = 60});

  final int graceS;
  final int cooldownS;
  int? _stageAt;
  int _farFixes = 0;
  int _nearFixes = 0;
  int? _lastTrigger;
  bool offRoute = false;

  void stageChanged(int now) {
    _stageAt = now;
    _farFixes = _nearFixes = 0;
    offRoute = false;
  }

  /// Returns true only for the edge that should start an automatic reroute.
  bool update({
    required int now,
    required Pt? position,
    required double accuracyM,
    required List<Pt> corridor,
    bool online = true,
    bool rerouteInFlight = false,
    bool gpsStale = false,
  }) {
    if (_stageAt == null) stageChanged(now);
    if (position == null ||
        accuracyM > 80 ||
        gpsStale ||
        !online ||
        rerouteInFlight ||
        now - _stageAt! < graceS ||
        corridor.length < 2) {
      return false;
    }
    final p = project(corridor, position, maxOffM: 10000);
    final distance = p?.offM ?? double.infinity;
    if (!offRoute) {
      _nearFixes = 0;
      _farFixes = distance > 250
          ? 2
          : distance > 150
          ? _farFixes + 1
          : 0;
      if (_farFixes < 2) return false;
      offRoute = true;
      _farFixes = 0;
      if (_lastTrigger != null && now - _lastTrigger! < cooldownS) return false;
      _lastTrigger = now;
      return true;
    }
    _farFixes = 0;
    _nearFixes = distance < 80 ? _nearFixes + 1 : 0;
    if (_nearFixes >= 2) {
      offRoute = false;
      _nearFixes = 0;
    }
    return false;
  }
}

class TunnelProgress {
  const TunnelProgress({
    required this.position,
    required this.progress,
    required this.stopsRemaining,
  });
  final Pt position;
  final double progress;
  final int stopsRemaining;
  bool get isTunnelEstimate => true;
}

/// Timetable/stop based progress for rail stages when GPS cannot be trusted.
/// The estimate is deliberately descriptive. It never advances [TripRun] on
/// its own, so it cannot produce a premature alighting event.
TunnelProgress? tunnelProgress(
  PlanLeg leg,
  int now, {
  double? accuracyM,
  int? gpsAgeS,
}) {
  if (!_railModes.contains(leg.mode) || leg.shape.length < 2) return null;
  if (accuracyM != null && accuracyM <= 65 && (gpsAgeS ?? 0) <= 30) return null;
  final total = leg.arriveAt - leg.departAt;
  if (total <= 0)
    return const TunnelProgress(
      position: (0.0, 0.0),
      progress: 1,
      stopsRemaining: 0,
    );
  final elapsed = (now - leg.departAt).clamp(0, total);
  final hops = max(1, leg.hops ?? 1);
  final dwell = 20.0;
  final travel = max(0.0, total - max(0, hops - 1) * dwell);
  final segment = travel / hops;
  var at = elapsed.toDouble();
  var index = 0;
  var fraction = 0.0;
  for (var i = 0; i < hops; i++) {
    if (at <= segment || i == hops - 1) {
      fraction = segment <= 0 ? 1 : (at / segment).clamp(0.0, 1.0);
      index = i;
      break;
    }
    at -= segment;
    if (i < hops - 1) {
      if (at <= dwell) {
        fraction = 1;
        index = i;
        break;
      }
      at -= dwell;
    }
    index = i + 1;
  }
  final progress = ((index + fraction) / hops).clamp(0.0, 1.0);
  final remaining = max(0, hops - (progress * hops).ceil());
  return TunnelProgress(
    position: pointAt(leg.shape, shapeLength(leg.shape) * progress),
    progress: progress,
    stopsRemaining: remaining,
  );
}

/// Where the trip is. JSON for the background service.
class TripRun {
  const TripRun({
    required this.leg,
    required this.phase,
    this.fired = const {},
    this.missed = false,
    this.reachedAlight = false,
    this.walkStartedAt,
    this.boarding,
    this.estimatedPos,
    this.isTunnelEstimate = false,
  });

  /// The first stage: the first leg's walk, or its wait when the trip starts at a stop.
  factory TripRun.start(Itinerary it) => TripRun(
    leg: 0,
    phase: it.legs.isEmpty
        ? TripPhase.arrived
        : (it.legs.first.kind == 'ride' ? TripPhase.wait : TripPhase.walk),
  );

  factory TripRun.fromJson(Map<String, dynamic> j) {
    final leg = (j['leg'] as num).toInt();
    final phase = TripPhase.values.byName(j['phase'] as String);
    final fired = {...(j['fired'] as List? ?? const []).cast<String>()};
    return TripRun(
      leg: leg,
      phase: phase,
      fired: fired,
      missed: j['missed'] == true,
      // The GPS-confirmed warning is the evidence available in older saves.
      reachedAlight:
          phase == TripPhase.ride &&
          (j['reachedAlight'] as bool? ??
              fired.contains('$leg:${TripMoment.getOffNow.name}')),
      walkStartedAt: (j['walkStartedAt'] as num?)?.toInt(),
      boarding: switch (j['boardedFrom']) {
        'walk' => (
          phase: TripPhase.walk,
          missed: false,
          walkStartedAt: (j['boardedWalkStartedAt'] as num?)?.toInt(),
        ),
        'wait' => (
          phase: TripPhase.wait,
          missed: j['boardedAfterMiss'] == true,
          walkStartedAt: null,
        ),
        _ => null,
      },
    );
  }

  final int leg;
  final TripPhase phase;
  final Set<String> fired; // '<leg>:<moment>': each moment once per leg
  final bool missed; // waiting, and the planned bus has gone
  final bool reachedAlight; // a fix reached this ride's alighting stop
  final int?
  walkStartedAt; // actual start, when progress differs from the itinerary

  // The stage a manual boarding can return to. A new stage clears the correction.
  final ({TripPhase phase, bool missed, int? walkStartedAt})? boarding;
  final Pt? estimatedPos;
  final bool isTunnelEstimate;

  TripRun? undoBoarding() {
    final prior = boarding;
    if (phase != TripPhase.ride || prior == null) return null;
    final previousLeg = prior.phase == TripPhase.walk ? leg - 1 : leg;
    if (previousLeg < 0) return null;
    return TripRun(
      leg: previousLeg,
      phase: prior.phase,
      missed: prior.missed,
      fired: fired,
      walkStartedAt: prior.walkStartedAt,
    );
  }

  bool sameStage(TripRun other) => leg == other.leg && phase == other.phase;

  Map<String, dynamic> toJson() => {
    'leg': leg,
    'phase': phase.name,
    'fired': [...fired],
    'missed': missed,
    if (phase == TripPhase.ride) 'reachedAlight': reachedAlight,
    'walkStartedAt': ?walkStartedAt,
    if (boarding case final prior?) 'boardedFrom': prior.phase.name,
    'boardedWalkStartedAt': ?boarding?.walkStartedAt,
    if (boarding?.missed == true) 'boardedAfterMiss': true,
  };

  TripRun copyWith({
    int? leg,
    TripPhase? phase,
    Set<String>? fired,
    bool? missed,
    bool? reachedAlight,
    int? walkStartedAt,
    Pt? estimatedPos,
    bool clearEstimatedPos = false,
    bool? isTunnelEstimate,
  }) {
    final nextLeg = leg ?? this.leg, nextPhase = phase ?? this.phase;
    final same = nextLeg == this.leg && nextPhase == this.phase;
    return TripRun(
      leg: nextLeg,
      phase: nextPhase,
      fired: fired ?? this.fired,
      missed: missed ?? this.missed,
      reachedAlight: reachedAlight ?? (same && this.reachedAlight),
      walkStartedAt: walkStartedAt ?? (same ? this.walkStartedAt : null),
      boarding: same ? boarding : null,
      estimatedPos: !same
          ? null
          : clearEstimatedPos
          ? null
          : estimatedPos ?? this.estimatedPos,
      isTunnelEstimate: same && (isTunnelEstimate ?? this.isTunnelEstimate),
    );
  }
}

/// What the caller knows now. [onLine]: GPS puts the phone on a bus of this stage's line (board.dart).
/// [busEtaS]: the next bus of this stage at its boarding stop (live, or the timetable offline).
/// [stopsLeft]: on the ride, the stops to the one to get off at.
class TripTick {
  const TripTick({
    required this.now,
    this.me,
    this.onLine = false,
    this.busEtaS,
    this.stopsLeft,
    this.deviceStopsLeft,
    this.riderProgress,
    this.fixAccuracyM,
    this.gpsAgeS,
    this.busPassed = false,
    this.holdBusWait = false,
    this.cancelled = const {},
  });
  final int now;
  final Set<int> cancelled; // the legs whose train the live board cancelled: their wait holds, the card says so
  final Pt? me;
  final bool onLine;
  final bool busPassed; // a fresh observation confirms passage while the rider was still there
  final bool holdBusWait; // live or recent rider evidence takes precedence over the clock fallback
  final int? busEtaS, stopsLeft;

  /// Device route progress is used only when the backend stop count is absent.
  final int? deviceStopsLeft;
  final RiderProgress? riderProgress;
  final double? fixAccuracyM;
  final int? gpsAgeS;
}

bool _rail(PlanLeg l) => _railModes.contains(l.mode);

// Older saved trips may already be walking a later leg ahead of schedule.
int? _walkStart(PlanLeg leg, TripRun run, int now) =>
    run.walkStartedAt ?? (run.leg > 0 && now < leg.departAt ? now : null);

int _walkEnd(PlanLeg leg, int? start) =>
    start == null ? leg.arriveAt : start + max(0, leg.arriveAt - leg.departAt);

/// Estimate from the current walking stage once all transit is behind the rider.
/// A future ride keeps its planned or live schedule.
int tripArrivalAt(Itinerary it, TripRun run, int now) {
  if (run.phase != TripPhase.walk ||
      it.legs.skip(run.leg + 1).any((l) => l.kind == 'ride')) {
    return it.arriveAt;
  }
  final leg = it.legs[run.leg];
  return it.arriveAt + _walkEnd(leg, _walkStart(leg, run, now)) - leg.arriveAt;
}

/// One tick: the new place in the trip and the moments that happened (each once).
({TripRun run, List<TripMoment> moments}) tripStep(
  Itinerary it,
  TripRun r,
  TripTick t,
) {
  final out = <TripMoment>[];
  var run = r;
  void fire(TripMoment m) {
    final k = '${run.leg}:${m.name}';
    if (run.fired.contains(k)) return;
    run = run.copyWith(fired: {...run.fired, k});
    out.add(m);
  }

  // Up to a few stages in one tick (a late tick after a long gap); never loops.
  for (
    var guard = 0;
    guard < it.legs.length * 3 && run.phase != TripPhase.arrived;
    guard++
  ) {
    final leg = it.legs[run.leg];
    final before = (run.leg, run.phase);
    switch (run.phase) {
      case TripPhase.walk:
        if (run.leg == 0 && t.now >= leg.departAt - 30)
          fire(TripMoment.leaveNow);
        final start = _walkStart(leg, run, t.now);
        if (start != run.walkStartedAt)
          run = run.copyWith(walkStartedAt: start);
        final end = _walkEnd(leg, start);
        final there = t.me != null
            ? distM(t.me!, leg.toAt) <= _atStopM
            : t.now >= end;
        if (there) {
          // A clock-only tick may arrive late. Carry the walking schedule forward from its deadline.
          final nextStart = t.me != null
              ? t.now
              : start == null
              ? null
              : end;
          final next = _next(it, run, fire, walkStart: nextStart);
          run = next.copyWith(fired: run.fired);
        }
      case TripPhase.wait:
        final sameWait = r.phase == TripPhase.wait && r.leg == run.leg;
        final soon = (sameWait ? t.busEtaS : null) ?? leg.departAt - t.now;
        final gone = t.cancelled.contains(
          run.leg,
        ); // checked per leg: a tick may walk into this wait
        if (!gone && soon >= 0 && soon <= 120) fire(TripMoment.busComing);
        // Give the caller a tick at this bus wait to read its boarding evidence.
        final boarded =
            (sameWait && t.onLine) ||
            (!gone &&
                ((_rail(leg) && t.now >= leg.departAt) ||
                    (sameWait &&
                        !run.missed &&
                        t.me == null &&
                        !t.holdBusWait &&
                        t.now >= leg.departAt + 60)));
        if (boarded) {
          run = run.copyWith(phase: TripPhase.ride, missed: false);
        } else if (sameWait && !_rail(leg) && t.me != null && t.busPassed) {
          if (!run.missed) run = run.copyWith(missed: true);
          fire(TripMoment.missed);
        }
      case TripPhase.ride:
        final tunnel = tunnelProgress(
          leg,
          t.now,
          accuracyM: t.fixAccuracyM,
          gpsAgeS: t.gpsAgeS,
        );
        if (tunnel != null) {
          run = run.copyWith(
            estimatedPos: tunnel.position,
            isTunnelEstimate: true,
          );
        } else if (run.isTunnelEstimate) {
          run = run.copyWith(clearEstimatedPos: true, isTunnelEstimate: false);
        }
        final atStop =
            t.now >= leg.departAt &&
            t.me != null &&
            distM(t.me!, leg.toAt) <= _offM;
        final stopsLeft =
            t.stopsLeft ?? t.deviceStopsLeft ?? t.riderProgress?.stopsLeft;
        // stopsLeft includes the target (1 = next stop); only the phone fix confirms arrival.
        if (atStop) {
          // A delayed tick may first see the vehicle at the stop. Consume the earlier warning too.
          if (!run.reachedAlight) {
            run = run.copyWith(
              reachedAlight: true,
              fired: {...run.fired, '${run.leg}:${TripMoment.getOffNext.name}'},
            );
          }
          fire(TripMoment.getOffNow);
        } else if (stopsLeft == 1) {
          fire(TripMoment.getOffNext);
        } else if (stopsLeft == null &&
            leg.arriveAt > t.now &&
            leg.arriveAt - t.now <= 90) {
          fire(TripMoment.approachingOff);
        }
        final offByFix = run.reachedAlight && t.me != null && !t.onLine;
        final off =
            offByFix ||
            ((_rail(leg) || t.me == null) &&
                t.now >= leg.arriveAt + (_rail(leg) ? 0 : 60));
        if (off) {
          final next = _next(
            it,
            run,
            fire,
            walkStart: atStop || offByFix ? t.now : null,
          );
          run = next.copyWith(fired: run.fired);
        }
      case TripPhase.arrived:
        break;
    }
    if ((run.leg, run.phase) == before) break;
  }
  return (run: run, moments: out);
}

/// The user confirms that the current stage is complete.
TripRun tripAdvance(Itinerary it, TripRun r, {required int now}) =>
    switch (r.phase) {
      TripPhase.wait => r.copyWith(phase: TripPhase.ride, missed: false),
      TripPhase.arrived => r,
      _ => _next(it, r, (_) {}, walkStart: now),
    };

/// The rider confirms boarding while waiting or walking directly to that ride.
TripRun? tripBoard(Itinerary it, TripRun run) {
  final leg = switch (run.phase) {
    TripPhase.wait => run.leg,
    TripPhase.walk => run.leg + 1,
    _ => it.legs.length,
  };
  if (leg >= it.legs.length || it.legs[leg].kind != 'ride') return null;
  return TripRun(
    leg: leg,
    phase: TripPhase.ride,
    fired: run.fired,
    boarding: (
      phase: run.phase,
      missed: run.missed,
      walkStartedAt: run.walkStartedAt,
    ),
  );
}

// The stage after this leg. Leaving a ride with another ride still ahead is a transfer.
TripRun _next(
  Itinerary it,
  TripRun r,
  void Function(TripMoment) fire, {
  int? walkStart,
}) {
  final wasRide = it.legs[r.leg].kind == 'ride';
  final k = r.leg + 1;
  if (k >= it.legs.length) {
    final end = r.copyWith(phase: TripPhase.arrived, missed: false);
    fire(TripMoment.arrived);
    return end;
  }
  if (wasRide && it.legs.skip(k).any((l) => l.kind == 'ride'))
    fire(TripMoment.transfer);
  final walk = it.legs[k].kind == 'walk';
  return r.copyWith(
    leg: k,
    phase: walk ? TripPhase.walk : TripPhase.wait,
    missed: false,
    walkStartedAt: walk ? walkStart : null,
  );
}

/// What the card shows: the current stage only.
sealed class TripCard {
  const TripCard();
}

/// «Περπάτα στη Σύνταγμα · 4′ · το 040 σε 7′»; on a transfer «Αλλαγή: περπάτα 2′ στο Μ2».
class TripWalk extends TripCard {
  const TripWalk({
    required this.to,
    required this.walkS,
    this.line,
    this.busS,
    this.transfer = false,
  });
  final String? to, line; // the stop walked to, the line taken there
  final int walkS;
  final int? busS;
  final bool transfer;
}

/// «Περιμένεις το 040 · 3′»
class TripWait extends TripCard {
  const TripWait({
    required this.line,
    required this.etaS,
    this.cancelled = false,
  });
  final String line;
  final int? etaS;
  final bool cancelled; // «Το τρένο 1520 ακυρώθηκε»
}

/// «Στο 040 · κατεβαίνεις Ομόνοια σε 6′»
class TripRide extends TripCard {
  const TripRide({
    required this.line,
    required this.alight,
    required this.etaS,
  });
  final String line;
  final String? alight;
  final int etaS;
}

/// «Το έχασες · επόμενο 040 σε 12′»
class TripMissed extends TripCard {
  const TripMissed({required this.line, this.nextS});
  final String line;
  final int? nextS;
}

/// «Έφτασες»
class TripArrived extends TripCard {
  const TripArrived();
}

TripCard tripCard(Itinerary it, TripRun r, TripTick t) {
  if (r.phase == TripPhase.arrived) return const TripArrived();
  final leg = it.legs[r.leg];
  final line = leg.line ?? '';
  int left(int at) => at - t.now < 0 ? 0 : at - t.now;
  switch (r.phase) {
    case TripPhase.walk:
      final ride = it.legs
          .skip(r.leg + 1)
          .where((l) => l.kind == 'ride')
          .firstOrNull;
      final transfer =
          it.legs.take(r.leg).any((l) => l.kind == 'ride') && ride != null;
      final start = _walkStart(leg, r, t.now);
      final now = max(t.now, start ?? t.now);
      final gpsWalkS = t.me != null
          ? (distM(t.me!, leg.toAt) * streetDetour / walkMetresPerMin * 60).round()
          : null;
      return TripWalk(
        to: leg.toStop,
        walkS: max(0, gpsWalkS ?? (_walkEnd(leg, start) - now)),
        line: ride?.line,
        busS: ride == null ? null : (t.busEtaS ?? left(ride.departAt)),
        transfer: transfer,
      );
    case TripPhase.wait:
      if (r.missed) return TripMissed(line: line, nextS: t.busEtaS);
      final plannedEta = _rail(leg) || t.now <= leg.departAt
          ? left(leg.departAt)
          : null;
      return TripWait(
        line: line,
        etaS: t.busEtaS ?? plannedEta,
        cancelled: t.cancelled.contains(r.leg),
      );
    case TripPhase.ride:
      return TripRide(line: line, alight: leg.toStop, etaS: left(leg.arriveAt));
    case TripPhase.arrived:
      return const TripArrived();
  }
}
