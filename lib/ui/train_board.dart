import 'dart:async';

import 'package:flutter/material.dart';

import '../core/rail.dart';
import '../core/rail_live.dart';
import '../core/route_steps.dart';
import 'widgets.dart';

typedef TrainReading = ({RailDeparture? train, bool asked, bool failed, bool noStation});

extension TrainTime on TrainReading {
  int? get expectedAt => train == null || train!.cancelled ? null : train!.expected.millisecondsSinceEpoch ~/ 1000;
}

// A Προαστιακός step, leaving now: the planned train (by its number, else the nearest to its planned time) or,
// with no plan time, the first there is time to reach, live from railway.gov.gr every 30 s: when it leaves,
// its delay or that it runs on time, or that it is cancelled.
class TrainBoard extends StatefulWidget {
  const TrainBoard({super.key, required this.step, required this.reachMin, required this.builder});
  final RouteStep step;
  final int reachMin; // minutes until the user is at the platform
  final Widget Function(TrainReading reading) builder;

  @override
  State<TrainBoard> createState() => _TrainBoardState();
}

class _TrainBoardState extends State<TrainBoard> {
  RailDeparture? _train;
  int? _trainAtS; // when [_train] was read from the board
  bool _asked = false, _failed = false, _noStation = false;
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_timer == null) {
      _load();
      _timer = Timer.periodic(const Duration(seconds: 30), (_) => _load());
    }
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
      final st = railStationFor(sub, stopId: s.fromStop, name: s.from, at: s.fromAt);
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
      final now = DateTime.fromMillisecondsSinceEpoch(live.nowS * 1000, isUtc: true);
      final pick = pickTrain(deps, now: now, train: railTrainOf(s.run), plannedAtS: s.departAt, reachS: widget.reachMin * 60, way: railWay(sub, st.id, to?.id));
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
    final nowS = Deps.of(context).live.nowS;
    // A train read over 3′ ago (the board fails to load) or one that left over 2′ ago is not live any more: the
    // plan's time (or the failure) instead of «σε 0′».
    final last = _train;
    final stale = last != null &&
        !last.cancelled &&
        (nowS - (_trainAtS ?? nowS) > _staleS || last.expected.millisecondsSinceEpoch ~/ 1000 < nowS - _goneS);
    final d = stale ? null : last;
    return widget.builder((train: d, asked: _asked, failed: _failed, noStation: _noStation));
  }

  static const _staleS = 180, _goneS = 120;
}
