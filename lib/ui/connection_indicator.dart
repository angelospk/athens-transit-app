// Crisp animated vector indicator for Online ↔ Reconnecting ↔ Offline/Estimated states.
// Pure CustomPainter geometry respecting theme.dart / Ds.* and motionOff(context).

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'motion_fx.dart' show motionOff;
import 'theme.dart';

enum ConnectionPhase { online, reconnecting, offline }

/// Maps network and LiveHub flags to a single user-facing connection phase.
ConnectionPhase connectionPhaseOf({
  required bool netUp,
  required bool hubOffline,
  required bool backOnline,
}) {
  if (!netUp || hubOffline) return ConnectionPhase.offline;
  if (backOnline) return ConnectionPhase.reconnecting;
  return ConnectionPhase.online;
}

/// Animated geometric signal-wave glyph (CustomPainter) communicating connection state
/// without glow, capsules, or emoji.
class ConnectionGlyph extends StatefulWidget {
  const ConnectionGlyph({
    super.key,
    required this.phase,
    this.size = 16,
    this.color,
  });

  final ConnectionPhase phase;
  final double size;
  final Color? color;

  @override
  State<ConnectionGlyph> createState() => _ConnectionGlyphState();
}

class _ConnectionGlyphState extends State<ConnectionGlyph>
    with TickerProviderStateMixin {
  late final AnimationController _slash = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
    value: widget.phase == ConnectionPhase.offline ? 1 : 0,
  );
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = motionOff(context);
    _syncAnimations();
  }

  @override
  void didUpdateWidget(ConnectionGlyph oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.phase != widget.phase) _syncAnimations();
  }

  void _syncAnimations() {
    final targetSlash = widget.phase == ConnectionPhase.offline ? 1.0 : 0.0;
    if (_reduceMotion) {
      _slash.value = targetSlash;
      _sweep
        ..stop()
        ..value = 0;
      return;
    }
    _slash.animateTo(targetSlash, curve: Curves.easeOutCubic);
    if (widget.phase == ConnectionPhase.reconnecting) {
      if (!_sweep.isAnimating) _sweep.repeat();
    } else {
      _sweep
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _slash.dispose();
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final activeColor =
        widget.color ??
        switch (widget.phase) {
          ConnectionPhase.online => t.onTime,
          ConnectionPhase.reconnecting => t.accent,
          ConnectionPhase.offline => t.late,
        };
    return RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: AnimatedBuilder(
          animation: Listenable.merge([_slash, _sweep]),
          builder: (context, _) => CustomPaint(
            painter: ConnectionSignalPainter(
              phase: widget.phase,
              color: activeColor,
              mutedColor: t.outline,
              slashProgress: _slash.value,
              sweepPhase: _sweep.value,
            ),
          ),
        ),
      ),
    );
  }
}

@visibleForTesting
class ConnectionSignalPainter extends CustomPainter {
  ConnectionSignalPainter({
    required this.phase,
    required this.color,
    required this.mutedColor,
    required this.slashProgress,
    required this.sweepPhase,
  });

  final ConnectionPhase phase;
  final Color color;
  final Color mutedColor;
  final double slashProgress;
  final double sweepPhase;

  /// Effective arc color for the current [phase] (opaque [mutedColor] when offline).
  @visibleForTesting
  Color get offlineArcColor => mutedColor;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = math.max(1.4, w * 0.115);
    final pivot = Offset(w * 0.5, h * 0.78);
    final isOffline = phase == ConnectionPhase.offline;
    final arcBase = isOffline ? mutedColor : color;

    double arcAlpha(int index) {
      if (phase == ConnectionPhase.reconnecting) {
        final wave = math.sin((sweepPhase * 2 * math.pi) - index * 1.15);
        return (0.42 + 0.58 * ((wave + 1) * 0.5)).clamp(0.32, 1.0);
      }
      return 1.0;
    }

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    // Two concentric rounded-cap signal arcs above the pivot.
    const startAngle = -math.pi * 0.78;
    const sweepAngle = math.pi * 0.56;
    for (final (i, radiusFactor) in const [0.33, 0.58].indexed) {
      final r = w * radiusFactor;
      paint.color = arcBase.withValues(alpha: arcAlpha(i));
      canvas.drawArc(
        Rect.fromCircle(center: pivot, radius: r),
        startAngle,
        sweepAngle,
        false,
        paint,
      );
    }

    // Pivot dot belonging to the vector signal glyph.
    final dotPaint = Paint()
      ..style = PaintingStyle.fill
      ..color = arcBase.withValues(alpha: arcAlpha(2));
    canvas.drawCircle(pivot, stroke * 0.62, dotPaint);

    // Animated diagonal slash for Offline / Estimated mode.
    if (slashProgress > 0.01) {
      final from = Offset(w * 0.18, h * 0.18);
      final to = Offset(w * 0.82, h * 0.84);
      final end = Offset.lerp(from, to, slashProgress)!;
      final slashPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke * 1.05
        ..strokeCap = StrokeCap.round
        ..color = color;
      canvas.drawLine(from, end, slashPaint);
    }
  }

  @override
  bool shouldRepaint(ConnectionSignalPainter old) =>
      old.phase != phase ||
      old.color != color ||
      old.mutedColor != mutedColor ||
      old.slashProgress != slashProgress ||
      old.sweepPhase != sweepPhase;
}
