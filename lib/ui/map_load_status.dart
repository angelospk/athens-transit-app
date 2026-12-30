// The map's first vehicle load, shown as plain text in the existing bottom bar: no spinner or other
// decoration. The loading text waits 400 ms so a fast load never flashes; a success ends it for the
// session, and a failure stays with a retry action until a load succeeds.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

class MapLoadStatus extends ChangeNotifier {
  MapLoadStatus({this.delay = const Duration(milliseconds: 400)});

  final Duration delay;
  Timer? _reveal;
  bool _pending = false;
  bool _loading = false;
  bool _failed = false;
  bool _done = false;
  bool _eligible = true;
  VoidCallback? onRetry;

  bool get busy => _pending;
  bool get done => _done;
  bool get showLoading => _loading;
  bool get showFailed => _failed;

  /// A load attempt started (first load or retry). Loading text appears only after [delay].
  void start() {
    if (!_eligible || _done || _pending) return;
    _failed = false;
    _loading = false;
    _pending = true;
    _reveal?.cancel();
    _reveal = Timer(delay, () {
      if (!_pending || _done) return;
      _loading = true;
      notifyListeners();
    });
    notifyListeners();
  }

  /// Data arrived: hide the bar and never show it for later refreshes in this session.
  void succeed() {
    if (_done) return;
    _done = true;
    _pending = false;
    _loading = false;
    _failed = false;
    _reveal?.cancel();
    _reveal = null;
    notifyListeners();
  }

  /// The initial load failed: show the error with its retry action.
  void fail() {
    if (!_eligible || _done) return;
    _pending = false;
    _loading = false;
    _failed = true;
    _reveal?.cancel();
    _reveal = null;
    notifyListeners();
  }

  /// False while the map has no live city vehicles to load (layer off, timetable-only city): the bar
  /// hides and stays hidden. A success already had stays.
  set eligible(bool value) {
    if (_eligible == value) return;
    _eligible = value;
    if (value) return;
    _reveal?.cancel();
    _reveal = null;
    _pending = _loading = _failed = false;
    _notify();
  }

  void retry() => onRetry?.call();

  /// Clears the state for a new map (city switch, app start, or a test).
  void reset() {
    final changed = _pending || _loading || _failed || _done || onRetry != null;
    _reveal?.cancel();
    _reveal = null;
    _pending = _loading = _failed = _done = false;
    onRetry = null;
    _eligible = true;
    if (changed) _notify();
  }

  void _notify() {
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => notifyListeners());
    } else {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _reveal?.cancel();
    super.dispose();
  }
}

final mapLoadStatus = MapLoadStatus();
