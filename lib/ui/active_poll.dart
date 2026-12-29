// Shared mixin for pausing periodic polling timers when a widget is hidden (Offstage / TickerMode disabled),
// when the app moves to the background (paused / hidden / detached), or when the user pauses live updates
// (WCAG 2.2 SC 2.2.2).

import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import 'theme.dart';

/// Shared controller allowing commuters to pause and resume live map motion and periodic polling
/// timers across all screens (WCAG 2.2 SC 2.2.2, techniques G4 and G186).
class LiveUpdatePauseController extends ChangeNotifier {
  bool _paused = false;

  bool get paused => _paused;

  void pause() => setPaused(true);

  void resume() => setPaused(false);

  void toggle() => setPaused(!_paused);

  void setPaused(bool value) {
    if (_paused == value) return;
    _paused = value;
    notifyListeners();
  }
}

/// App-wide live-update pause state shared by the map and every [ActivePollMixin] board.
final liveUpdatePause = LiveUpdatePauseController();

/// Compact accessible toggle button for pausing/resuming live vehicle updates and board polling.
class LiveUpdatePauseButton extends StatelessWidget {
  const LiveUpdatePauseButton({
    super.key,
    this.controller,
    this.compact = true,
  });

  final LiveUpdatePauseController? controller;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final ctrl = controller ?? liveUpdatePause;
    final l = context.l10n;
    final t = context.tones;
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final paused = ctrl.paused;
        final label = paused ? l.liveUpdatesResume : l.liveUpdatesPause;
        return Semantics(
          toggled: paused,
          child: IconButton(
            key: const ValueKey('liveUpdatesPauseBtn'),
            tooltip: label,
            visualDensity: compact ? VisualDensity.compact : null,
            onPressed: ctrl.toggle,
            icon: Icon(
              paused ? Icons.play_circle_outline : Icons.pause_circle_outline,
              color: paused ? t.accent : t.ink,
            ),
          ),
        );
      },
    );
  }
}

mixin ActivePollMixin<T extends StatefulWidget>
    on State<T>, WidgetsBindingObserver {
  bool _tickerEnabled = true;
  bool _appActive = true;
  bool _wasPollActive = true;

  /// Controller that can pause polling on user request; override in tests if needed.
  LiveUpdatePauseController get pauseController => liveUpdatePause;

  /// True when the widget is visible (TickerMode enabled), the app is foregrounded, and live
  /// updates have not been paused by the user.
  bool get pollActive =>
      _tickerEnabled && _appActive && !pauseController.paused;

  /// Called when [pollActive] becomes true after being false (pause/resume).
  void onPollResume();

  /// Called when [pollActive] becomes false.
  void onPollPause();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    pauseController.addListener(_notifyPollState);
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
    pauseController.removeListener(_notifyPollState);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
