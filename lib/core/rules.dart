import 'dart:math';

import 'athens_time.dart';
import 'eta.dart';
import 'geo.dart';
import 'leave.dart';
import '../l10n/l10n.dart';
import 'models.dart';
import 'rider_progress.dart';

enum AlertMode { minutes, stops }

/// What the alert is for: the bus reaching the stop, time to leave for it (screen 16), getting off
/// there (screen 17), or a followed trip («Πες μου πότε να κατέβω»): the service looks for the bus the phone
/// rides, then alerts as [ride] for that bus. It changes only the words; when it fires is set by mode
/// and n.
enum RuleKind { arrive, leave, ride, board }

/// The key of a line in cross-city maps: unprefixed in Athens, `<city>:<line>` elsewhere.
String ruleLineKey(String city, String line) =>
    city == 'athens' || line.contains(':') ? line : '$city:$line';

/// The bell of a line at a stop is filled while an alert for it is set: a weekly rule that is on, or a
/// one-off that has not run out. A ride («Πού κατεβαίνω;») or a followed trip is not a bell.
bool hasAlert(Iterable<Rule> rules, String line, String stopName, int nowS, {String city = 'athens'}) => rules.any((r) =>
    r.city == city &&
    r.line == line &&
    r.stopName == stopName &&
    r.enabled &&
    (r.kind == RuleKind.arrive || r.kind == RuleKind.leave) &&
    (r.untilS == null || nowS <= r.untilS!));

class Rule {
  final String id, line, variant, stopId, stopName;
  final int stopIndex, n;
  final AlertMode mode;

  /// bit0 = Monday .. bit6 = Sunday.
  final int days, startMin, endMin;

  /// Unix s. A one-off rule (ignores days and minutes) is active until then.
  final int? untilS;
  final bool live, enabled;
  final int? pausedUntilS;
  final RuleKind kind;
  final String? vehicle; // only this bus ("Είμαι μέσα"); null: any bus of the line

  /// "Πες μου και αν αργεί": also alert once per bus whose delay reaches these minutes. null: no.
  final int? lateMin;

  /// «Για κάθε λεωφορείο»: alert for each bus that comes while the rule is active. false: the first bus
  /// only, then the rule stops as «Σταμάτα» does (a one-off for good, a weekly one until tomorrow).
  final bool everyBus;

  /// The city of the line and stop (a City id): its backend serves the line. Rules from before the other cities are Athens's.
  final String city;

  /// Extra minutes before the bus arrives that a leave alert targets (default 3).
  final int marginMin;

  /// Recompute walk time from live phone location for leave rules (default true for [RuleKind.leave]).
  final bool dynamicWalk;

  /// Fallback walk minutes when live phone location is unavailable or [dynamicWalk] is false.
  final int? fallbackWalkMin;

  const Rule({
    required this.id,
    required this.line,
    required this.variant,
    required this.stopIndex,
    required this.stopId,
    required this.stopName,
    required this.mode,
    required this.n,
    required this.days,
    required this.startMin,
    required this.endMin,
    this.untilS,
    this.live = true,
    this.enabled = true,
    this.pausedUntilS,
    this.kind = RuleKind.arrive,
    this.vehicle,
    this.lateMin,
    this.everyBus = false,
    this.city = 'athens',
    this.marginMin = 3,
    bool? dynamicWalk,
    this.fallbackWalkMin,
  }) : dynamicWalk = dynamicWalk ?? (kind == RuleKind.leave);

  Rule copyWith({
    String? id,
    String? line,
    String? variant,
    int? stopIndex,
    String? stopId,
    String? stopName,
    AlertMode? mode,
    int? n,
    int? days,
    int? startMin,
    int? endMin,
    int? untilS,
    bool? live,
    bool? enabled,
    int? pausedUntilS,
    RuleKind? kind,
    String? vehicle,
    int? lateMin,
    bool? everyBus,
    String? city,
    int? marginMin,
    bool? dynamicWalk,
    int? fallbackWalkMin,
  }) {
    final nextKind = kind ?? this.kind;
    return Rule(
      id: id ?? this.id,
      line: line ?? this.line,
      variant: variant ?? this.variant,
      stopIndex: stopIndex ?? this.stopIndex,
      stopId: stopId ?? this.stopId,
      stopName: stopName ?? this.stopName,
      mode: mode ?? this.mode,
      n: n ?? this.n,
      days: days ?? this.days,
      startMin: startMin ?? this.startMin,
      endMin: endMin ?? this.endMin,
      untilS: untilS ?? this.untilS,
      live: live ?? this.live,
      enabled: enabled ?? this.enabled,
      pausedUntilS: pausedUntilS ?? this.pausedUntilS,
      kind: nextKind,
      vehicle: vehicle ?? this.vehicle,
      lateMin: lateMin ?? this.lateMin,
      everyBus: everyBus ?? this.everyBus,
      city: city ?? this.city,
      marginMin: marginMin ?? this.marginMin,
      dynamicWalk: dynamicWalk ?? (kind != null && kind != this.kind ? nextKind == RuleKind.leave : this.dynamicWalk),
      fallbackWalkMin: fallbackWalkMin ?? this.fallbackWalkMin,
    );
  }

  /// The key of this rule's line in the maps of statics and live data: two cities may share a line id.
  String get lineKey => ruleLineKey(city, line);

  bool activeAt(DateTime utc) {
    final nowS = utc.millisecondsSinceEpoch ~/ 1000;
    if (!enabled) return false;
    if (pausedUntilS != null && pausedUntilS! > nowS) return false;
    if (untilS != null) return nowS <= untilS!;
    final w = athensWall(utc);
    if (days & (1 << (w.weekday - 1)) == 0) return false;
    final m = w.hour * 60 + w.minute;
    return startMin <= m && m < endMin;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'line': line,
        'variant': variant,
        'stopIndex': stopIndex,
        'stopId': stopId,
        'stopName': stopName,
        'mode': mode.name,
        'n': n,
        'days': days,
        'startMin': startMin,
        'endMin': endMin,
        'untilS': untilS,
        'live': live,
        'enabled': enabled,
        'pausedUntilS': pausedUntilS,
        if (kind != RuleKind.arrive) 'kind': kind.name,
        'vehicle': ?vehicle,
        'lateMin': ?lateMin,
        if (everyBus) 'everyBus': true,
        if (city != 'athens') 'city': city,
        if (marginMin != 3) 'marginMin': marginMin,
        if (dynamicWalk != (kind == RuleKind.leave)) 'dynamicWalk': dynamicWalk,
        'fallbackWalkMin': ?fallbackWalkMin,
      };

  factory Rule.fromJson(Map<String, dynamic> j) {
    final kind = RuleKind.values.firstWhere((k) => k.name == j['kind'], orElse: () => RuleKind.arrive);
    return Rule(
      id: j['id'] as String,
      line: j['line'] as String,
      variant: j['variant'] as String,
      stopIndex: (j['stopIndex'] as num).toInt(),
      stopId: j['stopId'] as String,
      stopName: (j['stopName'] as String?) ?? '',
      mode: AlertMode.values.firstWhere((m) => m.name == j['mode'], orElse: () => AlertMode.minutes),
      n: (j['n'] as num).toInt(),
      days: (j['days'] as num?)?.toInt() ?? 0,
      startMin: (j['startMin'] as num?)?.toInt() ?? 0,
      endMin: (j['endMin'] as num?)?.toInt() ?? 0,
      untilS: (j['untilS'] as num?)?.toInt(),
      live: j['live'] as bool? ?? true,
      enabled: j['enabled'] as bool? ?? true,
      pausedUntilS: (j['pausedUntilS'] as num?)?.toInt(),
      kind: kind,
      vehicle: j['vehicle'] as String?,
      lateMin: (j['lateMin'] as num?)?.toInt(),
      everyBus: j['everyBus'] as bool? ?? false,
      city: j['city'] as String? ?? 'athens',
      marginMin: (j['marginMin'] as num?)?.toInt() ?? 3,
      dynamicWalk: j['dynamicWalk'] as bool? ?? (kind == RuleKind.leave),
      fallbackWalkMin: (j['fallbackWalkMin'] as num?)?.toInt(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Rule &&
      other.id == id &&
      other.line == line &&
      other.variant == variant &&
      other.stopIndex == stopIndex &&
      other.stopId == stopId &&
      other.stopName == stopName &&
      other.mode == mode &&
      other.n == n &&
      other.days == days &&
      other.startMin == startMin &&
      other.endMin == endMin &&
      other.untilS == untilS &&
      other.live == live &&
      other.enabled == enabled &&
      other.pausedUntilS == pausedUntilS &&
      other.kind == kind &&
      other.vehicle == vehicle &&
      other.lateMin == lateMin &&
      other.everyBus == everyBus &&
      other.city == city &&
      other.marginMin == marginMin &&
      other.dynamicWalk == dynamicWalk &&
      other.fallbackWalkMin == fallbackWalkMin;

  @override
  int get hashCode => Object.hashAll([
        id, line, variant, stopIndex, stopId, stopName, mode, n, days, startMin, endMin, untilS, live, enabled, pausedUntilS, kind, vehicle, lateMin, everyBus, city, marginMin, dynamicWalk, fallbackWalkMin,
      ]);
}

/// The rules the watcher checks: a followed trip once its bus is known ([boarded]: rule id to
/// vehicle id) as the ride alert of that bus; before that it alerts nothing.
List<Rule> watchedRules(List<Rule> active, Map<String, String> boarded) => [
      for (final r in active)
        if (r.kind != RuleKind.board)
          r
        else if (boarded[r.id] case final v?)
          r.copyWith(kind: RuleKind.ride, vehicle: v),
    ];

/// The followed trips still looking for their bus.
List<Rule> lookingRules(List<Rule> active, Map<String, String> boarded) =>
    [for (final r in active) if (r.kind == RuleKind.board && !boarded.containsKey(r.id)) r];

class RuleHit {
  final String ruleId, line, vehicleId;
  final int? stopsLeft, etaS, delayS;
  final bool late; // the delay alert of [Rule.lateMin], not the arrival
  const RuleHit({
    required this.ruleId,
    required this.line,
    required this.vehicleId,
    required this.stopsLeft,
    required this.etaS,
    required this.delayS,
    this.late = false,
  });
}

/// The one alert of a rule without «Για κάθε λεωφορείο» that has a live card: the rule holds on the bus
/// that fired it ([vehicleId]) so the card follows that bus to the stop, never a later one. [hitAtS]: when
/// it fired; [seenAtS]: when that bus was last seen still coming (a fresh fix before the stop).
class HitLock {
  final String vehicleId;
  final int hitAtS, seenAtS;
  const HitLock({required this.vehicleId, required this.hitAtS, required this.seenAtS});

  HitLock seen(int nowS) => HitLock(vehicleId: vehicleId, hitAtS: hitAtS, seenAtS: nowS);

  Map<String, dynamic> toJson() => {'v': vehicleId, 'hit': hitAtS, 'seen': seenAtS};
  factory HitLock.fromJson(Map<String, dynamic> j) =>
      HitLock(vehicleId: j['v'] as String, hitAtS: (j['hit'] as num).toInt(), seenAtS: (j['seen'] as num).toInt());

  @override
  bool operator ==(Object other) =>
      other is HitLock && other.vehicleId == vehicleId && other.hitAtS == hitAtS && other.seenAtS == seenAtS;

  @override
  int get hashCode => Object.hash(vehicleId, hitAtS, seenAtS);
}

/// A locked rule ends this long after its bus was last seen coming (its GPS dropped at the stop)...
const lostAfterHitS = 180;

/// ...and at the latest this long after its alert (a bus stuck before the stop). The push server (iOS) keeps
/// the same times.
const maxPostHitS = 20 * 60;

enum LockStatus {
  /// A fresh fix of the bus, on the rule's variant, before the stop: the card shows that bus.
  approaching,

  /// The bus is missing or its fix is old, for less than [lostAfterHitS]: the card waits for it.
  grace,

  /// Past the stop, on another variant, lost for [lostAfterHitS], or [maxPostHitS] after the alert: the rule
  /// stops as «Σταμάτα» does.
  passed,
}

/// Where the locked bus of [r] stands at [nowS] (pure: the caller keeps [HitLock.seenAtS]).
LockStatus lockStatus(Rule r, HitLock lock, LineStatic? st, LineLive? live, int nowS) {
  if (nowS - lock.hitAtS >= maxPostHitS) return LockStatus.passed;
  final stops = st?.variants[r.variant]?.stops;
  final v = live?.vehicles.where((v) => v.id == lock.vehicleId).firstOrNull;
  // A fix of unknown variant says nothing about the run: as a missing bus.
  if (st != null && stops != null && v != null && v.variant != null && nowS - v.positionAt <= maxFixAgeS) {
    if (v.variant != r.variant || _pastStop(st, stops, r.stopIndex, v)) return LockStatus.passed;
    return LockStatus.approaching;
  }
  return nowS - lock.seenAtS >= lostAfterHitS ? LockStatus.passed : LockStatus.grace;
}

/// What a sent hit does to its rule: nothing ([AfterHit.keep]: every bus, a delay alert, a ride), stop it now
/// ([AfterHit.stop]: no live card), or lock it on its bus ([AfterHit.lock]: the card follows that bus until
/// [RuleWatcher.follow] says it passed).
enum AfterHit { keep, stop, lock }

AfterHit afterHit(Rule r, RuleHit h) => !endsRule(r, h) ? AfterHit.keep : (r.live ? AfterHit.lock : AfterHit.stop);

/// Fires once per rule for each run of a bus to the stop. The bus (vehicle id) is the identity, so a
/// trip id that shows up mid-trip changes nothing; seeing the bus past the stop or on another variant
/// ends the run, so its next one alerts again. A bus missing from a poll keeps its run.
/// It also keeps the locks of rules that alerted once and follow their bus ([lock], [follow]).
class RuleWatcher {
  static const _keepS = 2 * 3600;
  final Map<String, int> _fired; // key -> when fired (s)
  final Map<String, HitLock> _locks; // rule id -> its bus after its one alert

  RuleWatcher([Map<String, int>? fired, Map<String, HitLock>? locks])
      : _fired = fired ?? {},
        _locks = locks ?? {};

  factory RuleWatcher.fromJson(Map<String, dynamic> j) => RuleWatcher({
        for (final e in (j['fired'] as Map? ?? const {}).entries) e.key as String: (e.value as num).toInt(),
      }, {
        for (final e in (j['locks'] as Map? ?? const {}).entries)
          e.key as String: HitLock.fromJson((e.value as Map).cast<String, dynamic>()),
      });

  // No 'locks' key without locks: the snapshot of a watcher without them is as before.
  Map<String, dynamic> toJson() => {
        'fired': Map<String, int>.of(_fired),
        if (_locks.isNotEmpty) 'locks': {for (final e in _locks.entries) e.key: e.value.toJson()},
      };

  /// Rule id → the bus it follows after its one alert.
  Map<String, HitLock> get locks => Map.unmodifiable(_locks);

  /// A hit that was not sent (firstHits left it out): its bus may still alert later.
  void unfire(RuleHit h) => _fired.remove('${h.late ? 'late|' : ''}${h.ruleId}|${h.vehicleId}');

  /// [h] was sent and locks its rule ([afterHit]): no more alerts for the rule, the card follows this bus.
  void lock(RuleHit h, int nowS) => _locks[h.ruleId] = HitLock(vehicleId: h.vehicleId, hitAtS: nowS, seenAtS: nowS);

  /// Moves each lock on to [nowS] and returns the rules whose bus [LockStatus.passed], each with the lock it
  /// had: the caller stops them ([lockStopUntilS]). Their locks go, and so do the locks of rules not in [rules]
  /// (deleted, stopped, off, out of their window).
  Map<String, HitLock> follow(List<Rule> rules, Map<String, LineStatic> statics, Map<String, LineLive> lives, int nowS) {
    final byId = {for (final r in rules) r.id: r};
    _locks.removeWhere((id, _) => !byId.containsKey(id));
    final passed = <String, HitLock>{};
    for (final id in _locks.keys.toList()) {
      final r = byId[id]!, lock = _locks[id]!;
      switch (lockStatus(r, lock, statics[r.lineKey], lives[r.lineKey], nowS)) {
        case LockStatus.approaching:
          _locks[id] = lock.seen(nowS);
        case LockStatus.grace:
          break;
        case LockStatus.passed:
          _locks.remove(id);
          passed[id] = lock;
      }
    }
    return passed;
  }

  /// [rules] are the ones active now (the caller filters). A locked rule gives no hit at all: it alerted
  /// once, its card follows that bus.
  List<RuleHit> check(List<Rule> rules, Map<String, LineStatic> statics, Map<String, LineLive> lives, int nowS,
      {Map<String, RiderProgress> deviceProgress = const {}}) {
    _fired.removeWhere((_, at) => nowS - at > _keepS);
    final hits = <RuleHit>[];
    for (final r in rules) {
      if (_locks.containsKey(r.id)) continue;
      final st = statics[r.lineKey];
      final stops = st?.variants[r.variant]?.stops;
      if (st == null || stops == null) continue;
      // A ride is watched by the phone after boarding. Its device fix remains
      // useful when the OASA fix is old, missing, or has no next_stop_id.
      final rider = deviceProgress[r.id];
      if (r.kind == RuleKind.ride && rider != null && r.vehicle != null) {
        final key = '${r.id}|${r.vehicle}';
        final eta = rider.etaS;
        final fire = switch (r.mode) {
          AlertMode.minutes => eta <= r.n * 60,
          AlertMode.stops => rider.stopsLeft >= 0 && rider.stopsLeft <= r.n,
        };
        if (fire && !_fired.containsKey(key)) {
          _fired[key] = nowS;
          hits.add(RuleHit(ruleId: r.id, line: r.line, vehicleId: r.vehicle!,
              stopsLeft: rider.stopsLeft, etaS: eta, delayS: null));
        }
      }
      for (final v in lives[r.lineKey]?.vehicles ?? const <Vehicle>[]) {
        if (nowS - v.positionAt > maxFixAgeS) continue;
        if (r.vehicle != null && v.id != r.vehicle) continue;
        final key = '${r.id}|${v.id}';
        if (v.variant == null) continue; // unknown: neither a hit nor the end of the run
        if (v.variant != r.variant || _pastStop(st, stops, r.stopIndex, v)) {
          _fired.remove(key);
          _fired.remove('late|$key');
          continue;
        }
        final left = stopsLeft(stops, r.stopIndex, v, nowS);
        final eta = etaSeconds(st, v, r.stopIndex, nowS);
        final lateMin = r.lateMin;
        // Within the hour only: a bus waiting at its start grows a delay long before it matters.
        if (lateMin != null && eta != null && eta <= 3600 && (v.delayS ?? 0) >= lateMin * 60 && !_fired.containsKey('late|$key')) {
          _fired['late|$key'] = nowS;
          hits.add(RuleHit(ruleId: r.id, line: r.line, vehicleId: v.id, stopsLeft: left, etaS: eta, delayS: v.delayS, late: true));
        }
        final fire = switch (r.mode) {
          AlertMode.minutes => eta != null && eta <= r.n * 60,
          AlertMode.stops => left != null && left >= 1 && left <= r.n,
        };
        if (!fire) continue;
        if (_fired.containsKey(key)) continue;
        _fired[key] = nowS;
        hits.add(RuleHit(ruleId: r.id, line: r.line, vehicleId: v.id, stopsLeft: left, etaS: eta, delayS: v.delayS));
      }
    }
    return hits;
  }
}

// Past stops[i] by both the next stop and the position, so one noisy next_stop_id does not end a run.
// A next stop the variant passes twice (loops) says nothing about which pass it is: never past.
bool _pastStop(LineStatic st, List<String> stops, int i, Vehicle v) {
  final next = v.nextStopId;
  if (next == null) return false;
  final k = stops.indexOf(next);
  return k > i && stops.indexOf(next, k + 1) < 0 && pastByPosition(st, v, i);
}

/// "Το 622 είναι 2 στάσεις πριν από ΑΓΟΡΑ (καθυστέρηση 3′), σε ~5′."
String hitText(RuleHit h, String stop) {
  final d = h.delayS;
  final late = d != null && d >= lateDelayThresholdS ? ' (${l10n.ruleHitDelay((d / 60).round())})' : '';
  final e = _etaShown(h);
  final left = h.stopsLeft;
  if (left == 1) return l10n.ruleHitNextStop(h.line, stop, late);
  if (left == null) return l10n.ruleHitArrives(h.line, stop, late, e == null ? '' : ' ${l10n.ruleHitIn((e / 60).round())}');
  return l10n.ruleHitStopsAway(h.line, l10n.stopsCount(left), stop, late, e == null ? '' : ', ${l10n.ruleHitIn((e / 60).round())}');
}

/// Confidence tier of a [DynamicLeaveEstimate].
enum LeaveConfidence {
  /// Fresh live vehicle GPS (`<= 90s`).
  live,

  /// Stale or projected GPS (`90–300s`), widened into an honest range.
  estimated,

  /// Timetable departure (+ optional observed delay) when no usable GPS fix exists yet.
  scheduled,
}

/// Distance threshold (m) at which the rider is considered already at the stop.
const leaveAtStopM = 50.0;

/// Maximum GPS fix age (s) usable as a projected leave estimate before falling back to timetable.
const maxProjectedGpsAgeS = 300;

/// Delay shift (s) after `leaveNow` that triggers a single quiet follow-up update.
const leaveDelayUpdateThresholdS = 180;

/// Result of [evaluateDynamicLeave] for a [RuleKind.leave] rule.
class DynamicLeaveEstimate {
  const DynamicLeaveEstimate({
    required this.lowS,
    required this.midS,
    required this.highS,
    required this.confidence,
    required this.walkMin,
    required this.marginMin,
    this.distanceM,
    this.atStop = false,
  });

  /// Earliest / expected / latest seconds from now until the rider should leave (<= 0 means leave now).
  final int lowS, midS, highS;
  final LeaveConfidence confidence;
  final int walkMin, marginMin;
  final double? distanceM;

  /// True when the rider is within [leaveAtStopM] (50 m) of the stop.
  final bool atStop;

  bool get leaveNow => midS <= 0;
  int get lowMin => (lowS / 60).floor();
  int get midMin => (midS / 60).floor();
  int get highMin => (highS / 60).ceil();
}

/// Pure dynamic leave-time computation from:
/// 1. Live fresh GPS (`age <= 90s`) → exact estimate ([LeaveConfidence.live]).
/// 2. Stale/projected GPS (`90s < age <= 300s`) → widened honest range ([LeaveConfidence.estimated]).
/// 3. Timetable + observed delay when no usable GPS fix exists yet → wider range ([LeaveConfidence.scheduled]).
///
/// Walk duration is recomputed as `walkMinutes(distM(me, stopPt))` when [rule.dynamicWalk] is true and
/// [me] and [stopPt] are available; otherwise falls back to [rule.fallbackWalkMin] (or `max(0, rule.n - rule.marginMin)`).
DynamicLeaveEstimate? evaluateDynamicLeave({
  required Rule rule,
  required int nowS,
  Pt? me,
  Pt? stopPt,
  int? vehicleEtaS,
  int? vehiclePositionAt,
  int? timetableEtaS,
  int? observedDelayS,
}) {
  final distanceM = me != null && stopPt != null ? distM(me, stopPt) : null;
  final atStop = distanceM != null && distanceM <= leaveAtStopM;
  final walkMin = atStop
      ? 0
      : (rule.dynamicWalk && distanceM != null)
          ? walkMinutes(distanceM)
          : (rule.fallbackWalkMin ?? max(0, rule.n - rule.marginMin));
  final marginMin = rule.marginMin;
  final leadS = (walkMin + marginMin) * 60;

  if (vehicleEtaS != null && vehiclePositionAt != null) {
    final ageS = max(0, nowS - vehiclePositionAt);
    if (ageS <= freshGpsAgeS) {
      final mid = vehicleEtaS - leadS;
      return DynamicLeaveEstimate(
        lowS: mid,
        midS: mid,
        highS: mid,
        confidence: LeaveConfidence.live,
        walkMin: walkMin,
        marginMin: marginMin,
        distanceM: distanceM,
        atStop: atStop,
      );
    }
    if (ageS <= maxProjectedGpsAgeS) {
      // Widen linearly from ±60s right past 90s up to ±180s at 300s.
      final spreadS = (60 + ((ageS - freshGpsAgeS) / (maxProjectedGpsAgeS - freshGpsAgeS) * 120).round()).clamp(60, 180);
      final mid = vehicleEtaS - leadS;
      return DynamicLeaveEstimate(
        lowS: mid - spreadS,
        midS: mid,
        highS: mid + spreadS,
        confidence: LeaveConfidence.estimated,
        walkMin: walkMin,
        marginMin: marginMin,
        distanceM: distanceM,
        atStop: atStop,
      );
    }
  }

  if (timetableEtaS != null) {
    final mid = timetableEtaS + (observedDelayS ?? 0) - leadS;
    const schedSpreadS = 120; // ±2 min honest timetable uncertainty
    return DynamicLeaveEstimate(
      lowS: mid - schedSpreadS,
      midS: mid,
      highS: mid + schedSpreadS,
      confidence: LeaveConfidence.scheduled,
      walkMin: walkMin,
      marginMin: marginMin,
      distanceM: distanceM,
      atStop: atStop,
    );
  }

  return null;
}

/// Formats the lock-screen leave text: exact (`Φύγε σε 4′`) for fresh live GPS, or honest range
/// (`Φύγε σε 3–6′`) when estimated/scheduled.
String leaveCountdownText(DynamicLeaveEstimate est, [AppLocalizations? tx]) {
  final l = tx ?? l10n;
  String cap(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';
  if (est.leaveNow) return cap(l.routeLeaveNow);
  if (est.confidence == LeaveConfidence.live) {
    return cap(l.routeLeaveIn(max(1, (est.midS / 60).round())));
  }
  final lo = max(0, est.lowMin);
  final hi = max(lo, est.highMin);
  return lo >= hi ? cap(l.routeLeaveIn(max(1, lo))) : l.ruleLeaveInRange(lo, hi);
}

/// Returns how many seconds later the bus is now predicted to arrive compared to when `leaveNow` fired,
/// if it slipped by at least [leaveDelayUpdateThresholdS] (3′); otherwise null.
int? leaveDelaySlipS({
  required int initialEtaS,
  required int initialAtS,
  required int currentEtaS,
  required int nowS,
  required bool alreadyNotified,
}) {
  if (alreadyNotified) return null;
  final elapsedS = nowS > initialAtS ? nowS - initialAtS : 0;
  final expectedRemainingS = initialEtaS - elapsedS;
  final slipS = currentEtaS - expectedRemainingS;
  return slipS >= leaveDelayUpdateThresholdS ? slipS : null;
}

/// The notification's title and text for a hit of [r]: the arrival wording, or "leave now", or "get
/// off at the next stop".
(String, String) ruleHitText(Rule r, RuleHit h, String stop) {
  final e = _etaShown(h);
  return h.late
    ? (
        l10n.ruleHitLateTitle(h.line, ((h.delayS ?? 0) / 60).round()),
        l10n.ruleHitLateBody(stop, e == null ? '' : ': ${l10n.ruleHitLateEta((e / 60).round())}',
            h.stopsLeft == null ? '' : ' (${l10n.stopsCount(h.stopsLeft!)})')
      )
    : switch (r.kind) {
      RuleKind.arrive => ('${h.line} → $stop', hitText(h, stop)),
      RuleKind.leave => (
          l10n.ruleHitLeaveTitle(h.line),
          l10n.ruleHitLeaveBody(stop, e == null ? '' : ' (${l10n.ruleHitIn((e / 60).round())})')
        ),
      RuleKind.ride || RuleKind.board => (l10n.ruleHitRideTitle, l10n.ruleHitRideBody(stop)),
    };
}

// The minutes a notification may show: none under half a minute ("~0 min" next to "2 stops away" reads
// as a contradiction; the stops are the surer number).
int? _etaShown(RuleHit h) => h.etaS != null && (h.etaS! / 60).round() > 0 ? h.etaS : null;

/// True when [h] is its rule's one alert: the first arrival (or "leave now") of a rule without «Για κάθε
/// λεωφορείο». A delay alert is a warning on the way, and a ride follows one bus anyway. No more alerts
/// come for the rule; [afterHit] says whether it stops now or its card follows the bus first.
bool endsRule(Rule r, RuleHit h) => !h.late && !r.everyBus && (r.kind == RuleKind.arrive || r.kind == RuleKind.leave);

/// The hits to send: a rule that alerts once keeps only its nearest arrival of this poll (two buses may
/// be in range at once); delay alerts and every-bus rules keep all theirs. Order kept.
List<RuleHit> firstHits(List<RuleHit> hits, List<Rule> rules) {
  final byId = {for (final r in rules) r.id: r};
  final best = <String, RuleHit>{};
  // By the rule's own measure first (stops, or minutes), then the other; a missing number counts as far.
  bool nearer(Rule r, RuleHit a, RuleHit b) {
    final s = (a.stopsLeft ?? 1 << 20).compareTo(b.stopsLeft ?? 1 << 20);
    final e = (a.etaS ?? 1 << 30).compareTo(b.etaS ?? 1 << 30);
    final first = r.mode == AlertMode.stops ? s : e, then = r.mode == AlertMode.stops ? e : s;
    return first != 0 ? first < 0 : then < 0;
  }
  for (final h in hits) {
    final r = byId[h.ruleId];
    if (r == null || !endsRule(r, h)) continue;
    final b = best[h.ruleId];
    if (b == null || nearer(r, h, b)) best[h.ruleId] = h;
  }
  return [
    for (final h in hits)
      if (byId[h.ruleId] case final r? when endsRule(r, h)) ...[if (identical(best[h.ruleId], h)) h] else h,
  ];
}

/// When a weekly rule next starts (strictly after [nowUtc]), or null for one-off and disabled rules.
DateTime? nextStartUtc(Rule r, DateTime nowUtc) {
  if (!r.enabled || r.untilS != null || r.days == 0) return null;
  final wall = athensWall(nowUtc);
  for (var k = 0; k <= 7; k++) {
    final day = DateTime.utc(wall.year, wall.month, wall.day + k);
    if (r.days & (1 << (day.weekday - 1)) == 0) continue;
    final wallStart = day.add(Duration(minutes: r.startMin));
    // The offset at that moment: try EET first, then EEST.
    var utc = wallStart.subtract(const Duration(hours: 2));
    if (athensOffsetHours(utc) == 3) utc = wallStart.subtract(const Duration(hours: 3));
    final paused = r.pausedUntilS;
    if (utc.isAfter(nowUtc) && (paused == null || utc.millisecondsSinceEpoch ~/ 1000 >= paused)) return utc;
  }
  return null;
}

/// Until when "Σταμάτα" on the live card stops a rule: a one-off rule for good (its own end), a weekly
/// rule for the rest of the Athens day, so tomorrow's run alerts again.
int stopUntilS(Rule r, DateTime utc) {
  if (r.untilS != null) return r.untilS!;
  final w = athensWall(utc);
  // Midnight on the Athens wall clock, at the offset of that moment (a DST change may lie between).
  final wall = DateTime.utc(w.year, w.month, w.day + 1);
  var at = wall.subtract(const Duration(hours: 2));
  if (athensOffsetHours(at) == 3) at = wall.subtract(const Duration(hours: 3));
  return at.millisecondsSinceEpoch ~/ 1000;
}

/// Until when a locked rule stops once its bus passed: as «Σταμάτα» at the moment of the alert. A weekly rule
/// stops for the rest of that day, so a lock left over from yesterday (the service stopped at the end of the
/// window) does not stop today's run.
int lockStopUntilS(Rule r, HitLock lock) => stopUntilS(r, DateTime.fromMillisecondsSinceEpoch(lock.hitAtS * 1000, isUtc: true));

/// The rule ids of stop entries ("id|untilS") still in force at [nowS].
Set<String> stoppedIds(Iterable<String> entries, int nowS) => {
      for (final e in entries)
        if (e.split('|') case [final id, final until] when (int.tryParse(until) ?? 0) > nowS) id,
    };

/// iOS runs no code at an alarm: the weekly starts of the next [days] days, each moment once, sorted,
/// at most [max]. The app sets a notification for each and renews them each time it opens.
List<DateTime> startsWithin(List<Rule> rules, DateTime nowUtc, {int days = 14, int max = 40}) {
  final end = nowUtc.add(Duration(days: days));
  final out = <DateTime>{};
  for (final r in rules) {
    for (var t = nextStartUtc(r, nowUtc); t != null && t.isBefore(end); t = nextStartUtc(r, t)) {
      out.add(t);
    }
  }
  return (out.toList()..sort()).take(max).toList();
}
