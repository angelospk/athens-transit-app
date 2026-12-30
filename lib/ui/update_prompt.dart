// The launch update prompt: one check after the first usable frame, deferred while the welcome or another
// modal is visible. Dismissal is not saved, so a later launch asks again while the store still has the update.

import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../data/app_update.dart';
import '../l10n/l10n.dart';
import 'theme.dart';
import 'welcome.dart';
import 'widgets.dart' show SectionHeading;

class UpdatePromptSheet extends StatelessWidget {
  const UpdatePromptSheet({
    super.key,
    required this.update,
    required this.onUpdate,
    required this.onLater,
  });
  final AppUpdate update;
  final VoidCallback onUpdate, onLater;

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .75,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: SectionHeading(l.updateTitle, style: Ds.titleLg),
                  ),
                  IconButton(
                    onPressed: onLater,
                    tooltip: l.commonClose,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                l.updateVersions(
                  update.installedVersion,
                  update.availableVersion,
                ),
                style: TextStyle(fontSize: 14, color: t.muted),
              ),
              const SizedBox(height: 18),
              if (update.notes.isNotEmpty) ...[
                SectionHeading(l.aboutWhatsNew, style: Ds.title),
                const SizedBox(height: 8),
                for (final note in update.notes)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('•  ', style: TextStyle(color: t.muted)),
                        Expanded(
                          child: Text(
                            note,
                            style: const TextStyle(fontSize: 15, height: 1.35),
                          ),
                        ),
                      ],
                    ),
                  ),
              ] else
                Text(
                  l.updateFallback,
                  style: const TextStyle(fontSize: 15, height: 1.35),
                ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: onUpdate,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(46),
                ),
                child: Text(l.updateNow),
              ),
              const SizedBox(height: 4),
              TextButton(onPressed: onLater, child: Text(l.updateLater)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Checks once per process launch and shows [UpdatePromptSheet] when a newer store version exists.
class UpdateGate extends StatefulWidget {
  const UpdateGate({
    super.key,
    required this.updates,
    required this.child,
    this.welcome,
  });
  final AppUpdateService updates;
  final Widget child;
  final ValueListenable<bool>? welcome;

  @override
  State<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends State<UpdateGate> with WidgetsBindingObserver {
  late ValueListenable<bool> _welcome;
  StreamSubscription<void>? _flexible;
  Timer? _retry;
  bool _started = false;
  bool _showing = false;
  bool _flexiblePending = false;
  bool _flexibleCompleting = false;
  bool _flexibleCompleted = false;
  AppUpdate? _pending;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _welcome = widget.welcome ?? showWelcome;
    _welcome.addListener(_onWelcome);
    _flexible = widget.updates.flexibleDownloaded.listen(
      (_) => _onFlexibleDownloaded(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeCheck());
  }

  @override
  void didUpdateWidget(UpdateGate old) {
    super.didUpdateWidget(old);
    final next = widget.welcome ?? showWelcome;
    if (!identical(next, _welcome)) {
      _welcome.removeListener(_onWelcome);
      _welcome = next..addListener(_onWelcome);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _welcome.removeListener(_onWelcome);
    _flexible?.cancel();
    _retry?.cancel();
    super.dispose();
  }

  bool get _resumed =>
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _flexiblePending)
      unawaited(_completeFlexible());
  }

  void _onWelcome() {
    if (_welcome.value) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeCheck();
      _scheduleShow();
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  Future<void> _maybeCheck() async {
    if (!mounted || _started || _welcome.value) return;
    _started = true;
    final update = await widget.updates.check();
    if (!mounted || update == null) return;
    _pending = update;
    _scheduleShow();
  }

  void _scheduleShow() {
    if (!mounted || _pending == null || _showing || _welcome.value) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) {
      _retry?.cancel();
      _retry = Timer(const Duration(milliseconds: 300), _scheduleShow);
      return;
    }
    _show(_pending!);
  }

  Future<void> _show(AppUpdate update) async {
    _showing = true;
    final action = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => UpdatePromptSheet(
        update: update,
        onUpdate: () => Navigator.of(sheetContext).pop(true),
        onLater: () => Navigator.of(sheetContext).pop(false),
      ),
    );
    _showing = false;
    _pending = null;
    if (!mounted || action != true) return;
    final outcome = await widget.updates.update(update);
    if (!mounted) return;
    if (outcome == UpdateOutcome.failed) _snack(context.l10n.updateFailed);
  }

  void _onFlexibleDownloaded() {
    if (!mounted || _flexibleCompleted || _flexibleCompleting) return;
    _flexiblePending = true;
    if (_resumed) unawaited(_completeFlexible());
  }

  Future<void> _completeFlexible() async {
    if (!mounted || _flexibleCompleting || !_flexiblePending || !_resumed)
      return;
    _flexibleCompleting = true;
    _flexiblePending = false;
    ScaffoldMessenger.of(context).clearSnackBars();
    _snack(context.l10n.updateFlexibleReady);
    await WidgetsBinding.instance.endOfFrame;
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    if (!_resumed) {
      _flexibleCompleting = false;
      _flexiblePending = true;
      return;
    }
    final ok = await widget.updates.completeFlexible();
    if (!mounted) return;
    _flexibleCompleting = false;
    if (ok) {
      _flexibleCompleted = true;
    } else {
      _flexiblePending = true;
      ScaffoldMessenger.of(context).clearSnackBars();
      _snack(
        context.l10n.updateCompleteFailed,
        actionLabel: context.l10n.commonRetry,
        onAction: () => unawaited(_completeFlexible()),
      );
    }
  }

  void _snack(String text, {String? actionLabel, VoidCallback? onAction}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        action: actionLabel == null || onAction == null
            ? null
            : SnackBarAction(label: actionLabel, onPressed: onAction),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
