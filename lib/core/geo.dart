import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;

/// (lat, lon) in degrees.
typedef Pt = (double, double);

const _earthR = 6371008.8;
const _rad = pi / 180;
const _mPerDeg = _earthR * _rad;

@visibleForTesting
int debugDistMCallCount = 0;

/// Great-circle distance in metres (haversine).
double distM(Pt a, Pt b) {
  assert(() {
    debugDistMCallCount++;
    return true;
  }());
  final dLat = (b.$1 - a.$1) * _rad;
  final dLon = (b.$2 - a.$2) * _rad;
  final sLat = sin(dLat / 2);
  final sLon = sin(dLon / 2);
  final h = sLat * sLat + cos(a.$1 * _rad) * cos(b.$1 * _rad) * sLon * sLon;
  return 2 * _earthR * asin(min(1.0, sqrt(h)));
}

/// Degrees clockwise from north, 0..360, from [a] to [b] (flat earth: fine for a few km).
double bearingDeg(Pt a, Pt b) {
  final dx = (b.$2 - a.$2) * cos(a.$1 * _rad), dy = b.$1 - a.$1;
  return (atan2(dx, dy) / _rad + 360) % 360;
}

final _cumCache = Expando<Float64List>('shapeCum');
Float64List _shapeCum(List<Pt> shape) {
  final cached = _cumCache[shape];
  if (cached != null && cached.length == shape.length) return cached;
  final c = Float64List(shape.length);
  var walked = 0.0;
  for (var i = 1; i < shape.length; i++) {
    walked += distM(shape[i - 1], shape[i]);
    c[i] = walked;
  }
  _cumCache[shape] = c;
  return c;
}

double shapeLength(List<Pt> shape) {
  if (shape.length < 2) return 0.0;
  final c = _shapeCum(shape);
  return c[shape.length - 1];
}

/// Point `s` metres along the shape (clamped to its ends).
Pt pointAt(List<Pt> shape, double s) {
  final n = shape.length;
  if (s <= 0 || n < 2) return shape.first;
  final c = _shapeCum(shape);
  if (s >= c[n - 1]) return shape.last;
  var lo = 1, hi = n - 1;
  while (lo < hi) {
    final mid = (lo + hi) >> 1;
    if (c[mid] < s) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }
  while (lo < n && c[lo] == c[lo - 1]) {
    lo++;
  }
  if (lo >= n) return shape.last;
  final len = c[lo] - c[lo - 1];
  final k = len > 0 ? (s - c[lo - 1]) / len : 0.0;
  final a = shape[lo - 1], b = shape[lo];
  return (a.$1 + (b.$1 - a.$1) * k, a.$2 + (b.$2 - a.$2) * k);
}

typedef Proj = ({double s, double offM});

const _tieM = 20.0; // other legs this close to the nearest are candidates too
const _mergeM = 50.0; // candidates closer than this along the shape are one
const _backM = 30.0; // GPS noise backwards along the route
const _leftOutCost =
    150.0 + _tieM + 1; // a stop left out costs more than the worst leg's offset

/// Every leg of the shape that passes within 20 m of the nearest one (and within
/// [maxOffM]), by s, one per leg of a loop or out-and-back.
List<Proj> projectCandidates(List<Pt> shape, Pt p, {double maxOffM = 150}) {
  final n = shape.length;
  if (n < 2) return const [];
  final c = _shapeCum(shape);
  final kx = cos(p.$1 * _rad);
  final pLat = p.$1, pLon = p.$2;
  final cap = maxOffM + _tieM;
  final hits = <Proj>[];
  var minOff = double.infinity;
  for (var i = 1; i < n; i++) {
    final a = shape[i - 1], b = shape[i];
    final ax = (a.$2 - pLon) * kx, ay = a.$1 - pLat;
    final dx = (b.$2 - a.$2) * kx, dy = b.$1 - a.$1;
    final len2 = dx * dx + dy * dy;
    var t = len2 > 0 ? -(ax * dx + ay * dy) / len2 : 0.0;
    if (t < 0.0) {
      t = 0.0;
    } else if (t > 1.0) {
      t = 1.0;
    }
    final ex = ax + t * dx, ey = ay + t * dy;
    final off = sqrt(ex * ex + ey * ey) * _mPerDeg;
    if (off < minOff) minOff = off;
    if (off <= cap) {
      hits.add((s: c[i - 1] + t * (c[i] - c[i - 1]), offM: off));
    }
  }
  if (!(minOff <= maxOffM)) return const [];
  final limit = minOff + _tieM;
  final near = [
    for (final h in hits)
      if (h.offM <= limit) h,
  ]..sort((x, y) => x.s.compareTo(y.s));
  final out = <Proj>[];
  for (final h in near) {
    if (out.isNotEmpty && h.s - out.last.s < _mergeM) {
      if (h.offM < out.last.offM) out[out.length - 1] = h;
    } else {
      out.add(h);
    }
  }
  return out;
}

/// Nearest projection of p onto the shape, or null when farther than [maxOffM].
Proj? project(List<Pt> shape, Pt p, {double maxOffM = 150}) {
  Proj? best;
  for (final c in projectCandidates(shape, p, maxOffM: maxOffM)) {
    if (best == null || c.offM < best.offM) best = c;
  }
  return best;
}

/// One way to place the stops so far: the last stop's [s], the furthest s reached, its [cost] and the
/// step it came from.
class _Step {
  final double s, max, cost;
  final int from;
  const _Step(this.s, this.max, this.cost, this.from);
}

/// The steps no other one beats. A step is worth keeping while no other has both a lower cost and no
/// higher max (a higher max rules more later legs out): one best step per leg is not enough (web#20).
/// Of two equal ones, the earlier stays.
List<_Step> _frontier(List<_Step> xs) {
  if (xs.length <= 1) return xs;
  final idx = [for (var i = 0; i < xs.length; i++) i]
    ..sort((a, b) {
      final xa = xs[a], xb = xs[b];
      final cm = xa.max.compareTo(xb.max);
      if (cm != 0) return cm;
      final cc = xa.cost.compareTo(xb.cost);
      return cc != 0 ? cc : a.compareTo(b);
    });
  final kept = <int>[];
  var minCost = double.infinity;
  for (final i in idx) {
    if (xs[i].cost < minCost) {
      minCost = xs[i].cost;
      kept.add(i);
    }
  }
  kept.sort();
  return [for (final i in kept) xs[i]];
}

/// [stopOffsets] off the UI isolate. Top-level, so the closure captures only the two lists.
Future<List<double>> stopOffsetsOff(List<Pt> shape, List<Pt> stops) =>
    Isolate.run(() => stopOffsets(shape, stops));

/// s of each stop, chosen for the whole run: the placement of all the stops whose sum of offsets from
/// the shape is smallest, kept in order along the shape (a small step back is GPS noise). A stop may be
/// left out instead, at a cost above any leg's offset: the stop takes the place of the one before it,
/// so two stops in the wrong order cost one stop, not every stop after them. A loop starts and ends at
/// one stop, so its first stop sits at the start of the shape and not at its end: both are the same
/// place, and the end is often nearer.
List<double> stopOffsets(List<Pt> shape, List<Pt> stops) {
  final steps = <List<_Step>>[];
  for (final p in stops) {
    final before = steps.isEmpty ? const [_Step(0, 0, 0, -1)] : steps.last;
    final next = <_Step>[];
    for (final c in projectCandidates(shape, p)) {
      for (var k = 0; k < before.length; k++) {
        final b = before[k];
        if (c.s >= b.max - _backM)
          next.add(_Step(c.s, max(b.max, c.s), b.cost + c.offM, k));
      }
    }
    // After the legs: on equal cost, a stop in place wins over one left out.
    for (var k = 0; k < before.length; k++) {
      final b = before[k];
      next.add(_Step(b.s, b.max, b.cost + _leftOutCost, k));
    }
    steps.add(_frontier(next));
  }
  if (steps.isEmpty) return const [];
  final last = steps.last;
  // The least cost; on a tie (float noise only: 0.1 m less may be a leg km away), the earlier step.
  var k = 0;
  for (var i = 1; i < last.length; i++) {
    if (last[i].cost < last[k].cost - 1e-6) k = i;
  }
  final out = List<double>.filled(steps.length, 0);
  for (var i = steps.length - 1; i >= 0; i--) {
    out[i] = steps[i][k].s;
    k = steps[i][k].from;
  }
  return out;
}
