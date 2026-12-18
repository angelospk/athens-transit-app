// Estimates serverNow - clientNow without a server clock in the contract (web schedule.ts).
// For a 200 received at client time recv: updated_at <= serverNow always (lower bound).
// The first time a snapshot is seen it is assumed current (the cache serves it only until
// next_update_at), so serverNow <= next + slack (upper bound). A snapshot seen again may
// be stale, so it only gives a lower bound; seen again after its own next_update_at (by
// our estimate), it proves the feed is stuck, and the assumed upper bounds are dropped.
// The HTTP Date header, when exposed, is another lower bound (cached copies keep it).

import 'dart:math' show max, min;

const maxIntervalS = 300; // matches the max Cache-Control max-age
const _slackMs = 2000; // network and cache latency

int? validInterval(int nextUpdateAt, int updatedAt) {
  final i = nextUpdateAt - updatedAt;
  return i > 0 && i <= maxIntervalS ? i : null;
}

class ClockOffset {
  double _lo = double.negativeInfinity;
  double _hi = double.infinity;
  double _preferred = 0; // the client clock, corrected for jumps we measured
  double? _skew; // wall - mono at the last observation
  final _seen = <String>{};

  void observe(int nextUpdateAt, int updatedAt, int recvWallMs, int recvMonoMs, {int? dateMs}) {
    if (validInterval(nextUpdateAt, updatedAt) == null) return;
    final skew = recvWallMs - recvMonoMs;
    final previous = _skew;
    if (previous != null) {
      // The client clock may have jumped: shift everything with it.
      final jump = skew - previous;
      _lo -= jump;
      _hi -= jump;
      _preferred -= jump;
    }
    _skew = skew.toDouble();
    _lo = max(updatedAt * 1000.0 - recvWallMs, _lo);
    // A cached response keeps its old Date, so Date is only a lower bound, like updated_at.
    // It still shows a stuck feed at once: a fresh Date far past next_update_at.
    if (dateMs != null) _lo = max(dateMs - recvWallMs.toDouble(), _lo);
    final snap = '$updatedAt/$nextUpdateAt';
    if (!_seen.contains(snap)) {
      if (_seen.length > 200) _seen.clear();
      _seen.add(snap);
      _hi = min(nextUpdateAt * 1000.0 + _slackMs - recvWallMs, _hi);
    } else if (recvWallMs + ms > nextUpdateAt * 1000 + _slackMs) {
      _hi = double.infinity; // stuck feed: the assumed upper bounds were wrong
    }
    if (_hi < _lo) _hi = double.infinity;
  }

  /// Trust the client clock (usually NTP-synced) unless the bounds rule it out. Otherwise
  /// take the lower bound: it can only make polls late, never early, and ages too small.
  int get ms {
    if (_lo == double.negativeInfinity) return _preferred.round();
    return (_lo <= _preferred && _preferred <= _hi ? _preferred : _lo).round();
  }
}
