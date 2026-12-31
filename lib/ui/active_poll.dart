// Owns a screen's periodic poll: starts it, and pauses it when a widget is hidden (Offstage / TickerMode disabled)
// or when the app moves to the background (paused / hidden / detached).

import 'dart:async' show Timer;

import 'package:flutter/widgets.dart';

mixin ActivePollMixin<T extends StatefulWidget>
    on State<T>, WidgetsBindingObserver {
  bool _tickerEnabled = true;
  bool _appActive = true;
  bool _wasPollActive = true;
  Timer? _poll;

  Duration get pollEvery => const Duration(seconds: 30);

  /// Every [pollEvery] while [pollActive]; [tick] counts from 1 and starts again after a pause.
  void onPoll(int tick);

  /// True when the widget is both visible (TickerMode enabled) and the app is not backgrounded.
  bool get pollActive => _tickerEnabled && _appActive;

  /// Called when [pollActive] becomes true after being false (pause/resume).
  void onPollResume();

  /// Called when [pollActive] becomes false.
  void onPollPause() {}

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final life = WidgetsBinding.instance.lifecycleState;
    _appActive =
        life != AppLifecycleState.paused &&
        life != AppLifecycleState.hidden &&
        life != AppLifecycleState.detached;
    _wasPollActive = pollActive;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final enabled = TickerMode.valuesOf(context).enabled;
    if (enabled != _tickerEnabled) {
      _tickerEnabled = enabled;
      _notifyPollState();
    }
    _startPoll();
  }

  void _startPoll() {
    if (!pollActive) return;
    _poll ??= Timer.periodic(pollEvery, (t) => onPoll(t.tick));
  }

  void _stopPoll() {
    _poll?.cancel();
    _poll = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active =
        state != AppLifecycleState.paused &&
        state != AppLifecycleState.hidden &&
        state != AppLifecycleState.detached;
    if (active != _appActive) {
      _appActive = active;
      _notifyPollState();
    }
  }

  void _notifyPollState() {
    final now = pollActive;
    if (now == _wasPollActive) return;
    _wasPollActive = now;
    if (now) {
      _startPoll();
      onPollResume();
    } else {
      _stopPoll();
      onPollPause();
    }
  }

  @override
  void dispose() {
    _stopPoll();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
