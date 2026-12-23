import 'dart:math';

import 'geo.dart';
import 'models.dart';

/// A device-GPS estimate of a rider's progress on one variant.
///
/// The result is deliberately independent of the network. A caller can keep
/// [alongM] and pass it back as [previousAlongM] on the next fix.
class RiderProgress {
  const RiderProgress({
    required this.alongM,
    required this.nextStopIdx,
    required this.stopsLeft,
    required this.distanceToTargetM,
    required this.etaS,
    required this.offRouteM,
    required this.targetStopIdx,
  });

  final double alongM;
  final int nextStopIdx;
  final int stopsLeft;
  final double distanceToTargetM;
  final int etaS;
  final double offRouteM;
  final int? targetStopIdx;

  /// Projects [position] onto [variantId] of [staticLine].
  ///
  /// A fix must be accurate enough to use for alighting and within 120 m of
  /// the route. When the route crosses itself, [previousAlongM] selects only
  /// a forward candidate. An unexplained backward jump is rejected.
  static RiderProgress? estimate({
    required LineStatic staticLine,
    required String variantId,
    required Pt position,
    required double accuracyM,
    String? targetStopId,
    int? targetStopIdx,
    double? speedMps,
    double? previousAlongM,
    double maxAccuracyM = 65,
    double maxOffRouteM = 120,
    int atStopM = 25,
  }) {
    if (!accuracyM.isFinite || accuracyM > maxAccuracyM) return null;
    final variant = staticLine.variants[variantId];
    if (variant == null || variant.stops.isEmpty) return null;
    final offsets = staticLine.offsetsFor(variantId);
    if (offsets.length != variant.stops.length) return null;

    // A missing shape still has a useful straight polyline through stop
    // coordinates. This is also the route used by offsetsFor in that case.
    final shape = variant.shape.length >= 2
        ? variant.shape
        : [
            for (final id in variant.stops)
              if (staticLine.stops[id] case final s?) (s.lat, s.lon),
          ];
    if (shape.length < 2) return null;
    final candidates = projectCandidates(
      shape,
      position,
      maxOffM: maxOffRouteM,
    );
    if (candidates.isEmpty) return null;

    final selected = _selectCandidate(candidates, previousAlongM);
    if (selected == null) return null;
    var along = selected.s;
    if (previousAlongM case final before?) {
      final backwards = before - along;
      if (backwards > _backwardRejectM) return null;
      if (backwards > 0) along = before;
    }

    var target = targetStopIdx;
    if (target == null && targetStopId != null) {
      target = variant.stops.indexOf(targetStopId);
      if (target < 0) target = null;
    }
    if (target != null && (target < 0 || target >= offsets.length)) {
      target = null;
    }

    var next = 0;
    while (next < offsets.length && offsets[next] < along - atStopM) {
      next++;
    }
    if (next >= offsets.length) next = offsets.length - 1;
    final left = target == null
        ? max(1, offsets.length - next)
        : max(0, target - next + 1);
    final distance = target == null ? 0.0 : max(0.0, offsets[target] - along);
    final speed = speedMps != null && speedMps.isFinite && speedMps > 0.8
        ? speedMps.clamp(0.8, 20.0).toDouble()
        : _urbanSpeedMps;
    return RiderProgress(
      alongM: along,
      nextStopIdx: next,
      stopsLeft: left,
      distanceToTargetM: distance,
      etaS: (distance / speed).ceil(),
      offRouteM: selected.offM,
      targetStopIdx: target,
    );
  }

  /// Alias with a name that reads naturally at call sites.
  static RiderProgress? fromFix({
    required LineStatic staticLine,
    required String variantId,
    required Pt position,
    required double accuracyM,
    String? targetStopId,
    int? targetStopIdx,
    double? speedMps,
    double? previousAlongM,
    double maxAccuracyM = 65,
    double maxOffRouteM = 120,
  }) => estimate(
    staticLine: staticLine,
    variantId: variantId,
    position: position,
    accuracyM: accuracyM,
    targetStopId: targetStopId,
    targetStopIdx: targetStopIdx,
    speedMps: speedMps,
    previousAlongM: previousAlongM,
    maxAccuracyM: maxAccuracyM,
    maxOffRouteM: maxOffRouteM,
  );
}

const _backwardRejectM = 45.0;
const _urbanSpeedMps = 4.5;

Proj? _selectCandidate(List<Proj> candidates, double? previousAlongM) {
  if (candidates.length == 1) return candidates.single;
  if (previousAlongM == null) return null;
  final forward = candidates
      .where((c) => c.s >= previousAlongM - _backwardRejectM)
      .toList();
  if (forward.isEmpty) return null;
  forward.sort((a, b) {
    final da = max(0, a.s - previousAlongM).toDouble();
    final db = max(0, b.s - previousAlongM).toDouble();
    final d = da.compareTo(db);
    return d == 0 ? a.offM.compareTo(b.offM) : d;
  });
  // Two forward branches with no meaningful history remain ambiguous. A
  // candidate within the GPS tolerance of the previous point is safe.
  final first = forward.first;
  if (forward.length > 1 &&
      (forward[1].s - first.s).abs() > 80 &&
      first.s - previousAlongM > 80) {
    return null;
  }
  return first;
}
