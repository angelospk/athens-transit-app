import 'dart:async';

import 'package:flutter/material.dart';

import '../core/plan.dart';
import '../core/rail.dart';
import '../core/rail_live.dart';
import '../core/route_steps.dart';
import 'active_poll.dart';
import 'widgets.dart';

typedef TrainReading = ({
  RailDeparture? Function() currentTrain,
  bool asked,
  bool failed,
  bool noStation,
  bool tooEarly,
  bool Function() canStart,
});

extension TrainTime on TrainReading {
  RailDeparture? get train => currentTrain();
  bool get unavailable => tooEarly || (train?.cancelled ?? false);
  int? get expectedAt {
    final d = train;
    return d == null || unavailable
        ? null
        : d.expected.millisecondsSinceEpoch ~/ 1000;
  }
}

// A Προαστιακός step, leaving now: the planned train (by its number, else the nearest to its planned time) or,
// with no plan time, the first there is time to reach, live from railway.gov.gr every 30 s: when it leaves,
// its delay or that it runs on time, or that it is cancelled.
class TrainBoard extends StatefulWidget {
  const TrainBoard({
    super.key,
    required this.step,
    required this.reachMin,
    this.itinerary,
    required this.builder,
  });
  final RouteStep step;
  final Itinerary? itinerary;
  final int reachMin; // minutes until the user is at the platform
  final Widget Function(TrainReading reading) builder;

  @override
  State<TrainBoard> createState() => _TrainBoardState();
}

class _TrainBoardState extends State<TrainBoard>
    with WidgetsBindingObserver, ActivePollMixin {
  RailDeparture? _train;
  int? _trainAtS; // when [_train] was read from the board
  bool _asked = false, _failed = false, _noStation = false;
  Timer? _timer;

  void _startTimer() {
    if (!pollActive || _noStation) return;
    _timer ??= Timer.periodic(const Duration(seconds: 30), (_) {
      if (pollActive) _load();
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
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_asked) _load();
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  bool _loading = false;

  Future<void> _load() async {
    if (_loading) return;
    _loading = true;
    final api = Deps.of(context).api;
    final live = Deps.of(context).live;
    final s = widget.step;
    try {
      final sub = await api.suburban();
      final st = railStationFor(
        sub,
        stopId: s.fromStop,
        name: s.from,
        at: s.fromAt,
      );
      if (st == null) {
        if (mounted) {
          setState(() {
            _asked = true;
            _noStation = true;
          });
        }
        _timer?.cancel();
        return;
      }
      final to = railStationFor(sub, stopId: s.toStop, name: s.to, at: s.toAt);
      final deps = await api.railDepartures(st.id);
      final now = DateTime.fromMillisecondsSinceEpoch(
        live.nowS * 1000,
        isUtc: true,
      );
      final pick = pickTrain(
        deps,
        now: now,
        train: railTrainOf(s.run),
        plannedAtS: s.departAt,
        reachS: widget.reachMin * 60,
        way: railWay(sub, st.id, to?.id),
      );
      if (mounted) {
        setState(() {
          _train = pick;
          _trainAtS = live.nowS;
          _asked = true;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _asked = true;
          _failed = true; // the last good train stays while it is fresh (build)
        });
      }
    } finally {
      _loading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final live = Deps.of(context).live;
    // A train read over 3′ ago (the board fails to load) or one that left over 2′ ago is not live any more: the
    // plan's time (or the failure) instead of «σε 0′».
    final last = _train;
    final readAt = _trainAtS;
    bool expired() => readAt != null && live.nowS - readAt > _staleS;
    RailDeparture? currentTrain() {
      if (last == null || last.cancelled) return last;
      if (expired() ||
          last.expected.millisecondsSinceEpoch ~/ 1000 < live.nowS - _goneS)
        return null;
      return last;
    }

    // A stale delay cannot make the timetable catchable. A known early departure still rules it out.
    bool tooEarly() {
      final at = widget.itinerary?.platformAt(live.nowS);
      if (at == null || last?.cancelled == true) return false;
      final expected = last?.expected.millisecondsSinceEpoch;
      final planned = widget.step.departAt;
      return (expected != null && expected ~/ 1000 < at) ||
          (currentTrain() == null && planned != null && planned < at);
    }

    bool canStart() {
      if (!tooEarly()) return true;
      setState(
        () {},
      ); // The walk no longer fits since the last poll. Show the warning now.
      return false;
    }

    return widget.builder((
      currentTrain: currentTrain,
      asked: _asked,
      failed: _failed || expired(),
      noStation: _noStation,
      tooEarly: tooEarly(),
      canStart: canStart,
    ));
  }

  static const _staleS = 180, _goneS = 120;
}
