// "Τι σημαίνει κάθε σύμβολο" (the web's HelpPop) and where the data comes from: from the ? of the map's
// layers sheet and from Περισσότερα. The level legend is shared with the layers sheet.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/city.dart';
import '../core/live_quality.dart';
import '../l10n/l10n.dart';
import 'levels.dart';
import 'theme.dart';
import 'widgets.dart' show Deps;

/// Non-color shape + color marker for a [QualityLevel] (WCAG 2.2 SC 1.4.1, G14 / G111):
/// - [QualityLevel.normal]: solid circle
/// - [QualityLevel.worse]: filled upward triangle
/// - [QualityLevel.muchWorse]: filled rounded square with a high-contrast inner dash
/// - [QualityLevel.unknown]: hollow dashed circle
class LevelShape extends StatelessWidget {
  const LevelShape(this.level, {super.key, this.size = 14});
  final QualityLevel level;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: CustomPaint(
      painter: _LevelShapePainter(
        level: level,
        color: levelFill(level),
        contrast: context.tones.ground,
      ),
    ),
  );
}

class _LevelShapePainter extends CustomPainter {
  const _LevelShapePainter({
    required this.level,
    required this.color,
    required this.contrast,
  });
  final QualityLevel level;
  final Color color;
  final Color contrast;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final cy = h / 2;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    switch (level) {
      case QualityLevel.normal:
        canvas.drawCircle(Offset(cx, cy), w * 0.44, fill);
      case QualityLevel.worse:
        final p = Path()
          ..moveTo(cx, h * 0.08)
          ..lineTo(w * 0.94, h * 0.9)
          ..lineTo(w * 0.06, h * 0.9)
          ..close();
        canvas.drawPath(p, fill);
      case QualityLevel.muchWorse:
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.1, h * 0.1, w * 0.8, h * 0.8),
          Radius.circular(w * 0.18),
        );
        canvas.drawRRect(rect, fill);
        canvas.drawLine(
          Offset(w * 0.28, cy),
          Offset(w * 0.72, cy),
          Paint()
            ..color = contrast
            ..strokeWidth = math.max(1.6, w * 0.14)
            ..strokeCap = StrokeCap.round,
        );
      case QualityLevel.unknown:
        final r = w * 0.4;
        final stroke = Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.6, w * 0.14)
          ..strokeCap = StrokeCap.round
          ..isAntiAlias = true;
        const dashes = 6;
        final step = (2 * math.pi) / dashes;
        for (var i = 0; i < dashes; i++) {
          canvas.drawArc(
            Rect.fromCircle(center: Offset(cx, cy), radius: r),
            i * step,
            step * 0.55,
            false,
            stroke,
          );
        }
    }
  }

  @override
  bool shouldRepaint(_LevelShapePainter old) =>
      old.level != level || old.color != color || old.contrast != contrast;
}

/// The level colours and distinct shapes of the ring round a vehicle and of a slow part of the
/// route (web v0.2.38): always against the usual service of the same hour and day type.
class LevelLegend extends StatelessWidget {
  const LevelLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l.levelLegendTitle,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: t.muted,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 14,
          runSpacing: 6,
          children: [
            for (final (level, label) in [
              (QualityLevel.normal, l.levelLegendNormal),
              (QualityLevel.worse, l.levelLegendWorse),
              (QualityLevel.muchWorse, l.levelLegendMuchWorse),
              (QualityLevel.unknown, l.levelLegendUnknown),
            ])
              Semantics(
                container: true,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LevelShape(
                      level,
                      key: ValueKey('levelShape-${level.name}'),
                    ),
                    const SizedBox(width: 6),
                    Text(label, style: const TextStyle(fontSize: 13)),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

Future<void> showMapHelp(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (c) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: .75,
    maxChildSize: .95,
    builder: (c, scroll) {
      final l = c.l10n;
      final city =
          c.dependOnInheritedWidgetOfExactType<Deps>()?.store.city ??
          City.athens;
      final agency = cityAgency(city, l);
      return ListView(
        controller: scroll,
        padding: EdgeInsets.fromLTRB(
          24,
          0,
          24,
          24 + MediaQuery.paddingOf(c).bottom,
        ),
        children: [
          Text(
            l.mapLegend,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          _Item(const _Bus(fill: Color(0xFF0072B2)), l.helpBus),
          _Item(
            const _Bus(fill: Color(0xFF0072B2), level: Color(0xFFA87C00)),
            l.helpLevelBus,
          ),
          const Padding(
            padding: EdgeInsets.only(left: 44, bottom: 10),
            child: LevelLegend(),
          ),
          _Item(const _Glyph('▲'), l.helpDirection),
          _Item(const _Bus(fill: Color(0xFF0072B2), faded: true), l.helpFaded),
          _Item(
            const _Bus(fill: Color(0xFF0072B2), ring: Color(0xFF1A73E8)),
            l.helpBlueRing,
          ),
          _Item(const _Glyph('›', box: true), l.helpRoute),
          _Item(const _Slow(), l.helpSlowRoute),
          _Item(
            const _Bus(
              fill: Colors.white,
              ring: Color(0xFF5B5F66),
              small: true,
            ),
            l.helpStop,
          ),
          _Item(const Icon(Icons.touch_app_outlined), l.helpTapEmpty),
          const SizedBox(height: 16),
          Text(
            l.helpDataTitle,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          _Para(l.helpPosition, l.helpPositionText(agency)),
          _Para(
            l.helpEta,
            // Only Athens has the measurements behind the range.
            city == City.athens
                ? '${l.helpEtaText(agency)}\n\n${l.helpEtaRangeText}'
                : l.helpEtaText(agency),
          ),
          _Para(l.helpDelay, l.helpDelayText(agency)),
          _Para(l.helpTilde, l.helpTildeText),
        ],
      );
    },
  ),
);

class _Item extends StatelessWidget {
  const _Item(this.icon, this.text);
  final Widget icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 32, child: Center(child: icon)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(text, style: const TextStyle(fontSize: 15, height: 1.35)),
        ),
      ],
    ),
  );
}

class _Para extends StatelessWidget {
  const _Para(this.title, this.text);
  final String title, text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$title. ',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          TextSpan(text: text),
        ],
      ),
      style: const TextStyle(fontSize: 15, height: 1.4),
    ),
  );
}

class _Bus extends StatelessWidget {
  const _Bus({
    required this.fill,
    this.ring = Colors.white,
    this.level,
    this.faded = false,
    this.small = false,
  });
  final Color fill, ring;
  final Color? level; // the live level: a ring outside the edge
  final bool faded, small;

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      width: small ? 12 : 22,
      height: small ? 12 : 22,
      decoration: BoxDecoration(
        color: fill,
        shape: BoxShape.circle,
        border: Border.all(color: ring, width: ring == Colors.white ? 1.5 : 3),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 2)],
      ),
    );
    return Opacity(
      opacity: faded ? .35 : 1,
      child: level == null
          ? dot
          : Container(
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                color: level,
                shape: BoxShape.circle,
                border: Border.all(
                  color: context.tones.ink.withValues(alpha: .65),
                  width: 1,
                ),
              ),
              child: dot,
            ),
    );
  }
}

// A slow part of a route: the route's colour with a yellow halo and crisp border round it.
class _Slow extends StatelessWidget {
  const _Slow();

  @override
  Widget build(BuildContext context) => Container(
    width: 36,
    height: 13,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: levelFill(QualityLevel.worse).withValues(alpha: .85),
      borderRadius: BorderRadius.circular(7),
      border: Border.all(color: context.tones.ink.withValues(alpha: .55)),
    ),
    child: Container(
      height: 5,
      decoration: BoxDecoration(
        color: const Color(0xFF0072B2),
        borderRadius: BorderRadius.circular(3),
      ),
    ),
  );
}

class _Glyph extends StatelessWidget {
  const _Glyph(this.g, {this.box = false});
  final String g;
  final bool box;

  @override
  Widget build(BuildContext context) => Container(
    padding: box ? const EdgeInsets.symmetric(horizontal: 6) : null,
    decoration: box
        ? BoxDecoration(
            color: const Color(0xFF0072B2),
            borderRadius: BorderRadius.circular(4),
          )
        : null,
    child: Text(
      g,
      style: TextStyle(
        fontSize: box ? 18 : 16,
        fontWeight: FontWeight.w700,
        color: box ? Colors.white : context.tones.ink,
      ),
    ),
  );
}
