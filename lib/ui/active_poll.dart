// Shared mixin for pausing periodic polling timers when a widget is hidden (Offstage / TickerMode disabled)
// or when the app moves to the background (paused / hidden / detached).

import 'package:flutter/widgets.dart';

mixin ActivePollMixin<T extends StatefulWidget>
    on State<T>, WidgetsBindingObserver {
  bool _tickerEnabled = true;
  bool _appActive = true;
  bool _wasPollActive = true;

  /// True when the widget is both visible (TickerMode enabled) and the app is not backgrounded.
  bool get pollActive => _tickerEnabled && _appActive;

  /// Called when [pollActive] becomes true after being false (pause/resume).
  void onPollResume();

  /// Called when [pollActive] becomes false.
  void onPollPause();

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
      onPollResume();
    } else {
      onPollPause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
