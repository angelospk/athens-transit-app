import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../background/disruption_push.dart';
import '../core/address_rules.dart';
import '../core/athens_time.dart';
import '../core/eta.dart';
import '../core/geo.dart';
import '../core/names.dart';
import '../core/nearby.dart';
import '../data/api.dart' show Api, Place;
import '../data/heading.dart';
import '../data/live.dart';
import '../data/store.dart' hide Place;
import '../l10n/l10n.dart';
import 'map_sel.dart';
import 'motion_fx.dart' show motionOff;
import 'stop_screen.dart' show StopRef;
import 'theme.dart';

export '../core/eta.dart'
    show earlyDelayThresholdS, freshGpsAgeS, lateDelayThresholdS;
export '../core/names.dart' show titleCase, headsignTo;

// The app's services, reachable from any screen.
class Deps extends InheritedWidget {
  const Deps({
    super.key,
    required this.store,
    required this.live,
    required this.api,
    this.disruptions,
    required super.child,
  });

  final AppStore store;
  final DisruptionPush? disruptions;
  final LiveHub live;
  final Api api;

  static Deps of(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<Deps>()!;

  /// Null outside the app's tree (a screen tested alone).
  static Deps? maybeOf(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<Deps>();

  @override
  bool updateShouldNotify(Deps old) => old.api != api || old.live != live; // a city switch
}

/// Wraps a status message in a polite live region (`Semantics(liveRegion: true, container: true)`)
/// so TalkBack and VoiceOver announce updates without moving focus (WCAG 2.2 SC 4.1.3).
/// Interactive controls (such as Retry buttons) must remain outside [LiveStatus].
class LiveStatus extends StatelessWidget {
  const LiveStatus({super.key, required this.child, this.label});

  /// Polite live region wrapping a status [Text] message.
  LiveStatus.text(
    String text, {
    super.key,
    TextStyle? style,
    TextAlign? textAlign,
    int? maxLines,
    TextOverflow? overflow,
    this.label,
  }) : child = Text(
         text,
         style: style,
         textAlign: textAlign,
         maxLines: maxLines,
         overflow: overflow,
       );

  /// Polite live region wrapping a labeled [CircularProgressIndicator].
  LiveStatus.loading({super.key, required String label, double? strokeWidth})
    : label = null,
      child = strokeWidth == null
          ? CircularProgressIndicator(semanticsLabel: label)
          : CircularProgressIndicator(
              semanticsLabel: label,
              strokeWidth: strokeWidth,
            );

  final Widget child;
  final String? label;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    container: true,
    label: label,
    excludeSemantics: label != null,
    child: child,
  );
}

/// Semantic heading (`Semantics(header: true)`) for screen and section titles so TalkBack and
/// VoiceOver heading navigation can jump between sections (WCAG 2.2 SC 1.3.1).
class SectionHeading extends StatelessWidget {
  const SectionHeading(
    this.text, {
    super.key,
    this.style = Ds.title,
    this.maxLines,
    this.overflow,
    this.textAlign,
  });

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: style ?? Ds.title,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
    ),
  );
}

/// A label-value row that aligns [label] beside [value] horizontally at standard text scales and
/// stacks [label] above [value] when `MediaQuery.textScalerOf(context)` exceeds [reflowTextScale]
/// or available width is narrower than [minHorizontalWidth] (WCAG 2.2 SC 1.4.4, Failure F69).
///
/// When stacked, [label] remains before [value] to preserve logical reading order and focus
/// traversal for TalkBack and VoiceOver.
class ResponsiveLabelValueRow extends StatelessWidget {
  const ResponsiveLabelValueRow({
    super.key,
    required this.label,
    required this.value,
    this.labelWidth,
    this.spacing = 8,
    this.stackedSpacing = 4,
    this.reflowTextScale = 1.3,
    this.minHorizontalWidth = 220,
    this.crossAxisAlignment = CrossAxisAlignment.start,
    this.stackedCrossAxisAlignment = CrossAxisAlignment.stretch,
  });

  final Widget label;
  final Widget value;

  /// Fixed width for [label] in horizontal layout (with [value] expanded). When null, [label] is
  /// expanded and [value] takes its intrinsic width.
  final double? labelWidth;
  final double spacing;
  final double stackedSpacing;
  final double reflowTextScale;
  final double minHorizontalWidth;
  final CrossAxisAlignment crossAxisAlignment;
  final CrossAxisAlignment stackedCrossAxisAlignment;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(
      builder: (context, constraints) {
        final stack =
            textScale > reflowTextScale ||
            constraints.maxWidth < minHorizontalWidth;
        if (stack) {
          return Column(
            crossAxisAlignment: stackedCrossAxisAlignment,
            mainAxisSize: MainAxisSize.min,
            children: [
              label,
              if (stackedSpacing > 0) SizedBox(height: stackedSpacing),
              value,
            ],
          );
        }
        return Row(
          crossAxisAlignment: crossAxisAlignment,
          children: [
            if (labelWidth != null)
              SizedBox(width: labelWidth, child: label)
            else
              Expanded(child: label),
            if (spacing > 0) SizedBox(width: spacing),
            if (labelWidth != null) Expanded(child: value) else value,
          ],
        );
      },
    );
  }
}

/// A box whose minimum width scales with `MediaQuery.textScalerOf(context)` so tabular numeric
/// readouts and short inline values expand instead of clipping at up to 200% text scale
/// (WCAG 2.2 SC 1.4.4, Technique G179, Advisory Technique C17).
class ScaledMinWidthBox extends StatelessWidget {
  const ScaledMinWidthBox({
    super.key,
    required this.minWidth,
    required this.child,
    this.referenceFontSize = 14,
    this.alignment = Alignment.center,
  }) : assert(minWidth >= 0),
       assert(referenceFontSize > 0);

  final double minWidth;
  final Widget child;
  final double referenceFontSize;
  final AlignmentGeometry? alignment;

  @override
  Widget build(BuildContext context) {
    final scale =
        MediaQuery.textScalerOf(context).scale(referenceFontSize) /
        referenceFontSize;
    final effectiveMinWidth = max(minWidth, minWidth * scale);
    return ConstrainedBox(
      constraints: BoxConstraints(minWidth: effectiveMinWidth),
      child: alignment == null
          ? child
          : Align(
              alignment: alignment!,
              widthFactor: 1,
              heightFactor: 1,
              child: child,
            ),
    );
  }
}

/// A full-width minimum-height [ButtonStyle] for primary [FilledButton] and [FilledButton.icon]
/// controls so buttons keep their baseline minimum height at 100% scale and expand vertically
/// without clipping when labels wrap at up to 200% text scale (WCAG 2.2 SC 1.4.4, Technique G179).
ButtonStyle fullWidthButtonStyle({
  double minHeight = 48,
  EdgeInsetsGeometry padding = const EdgeInsets.symmetric(
    horizontal: 20,
    vertical: 12,
  ),
}) {
  assert(minHeight >= 0);
  return FilledButton.styleFrom(
    minimumSize: Size(double.infinity, minHeight),
    padding: padding,
  );
}

/// A square box whose minimum width and height scale with `MediaQuery.textScalerOf(context)` so
/// scaled glyphs (such as emoji leading slots) expand instead of clipping at up to 200% text scale
/// (WCAG 2.2 SC 1.4.4, Technique G179).
class ScaledSquareBox extends StatelessWidget {
  const ScaledSquareBox({
    super.key,
    required this.minSize,
    required this.child,
    this.referenceFontSize = 14,
    this.alignment = Alignment.center,
  }) : assert(minSize >= 0),
       assert(referenceFontSize > 0);

  final double minSize;
  final Widget child;
  final double referenceFontSize;
  final AlignmentGeometry? alignment;

  @override
  Widget build(BuildContext context) {
    final scale =
        MediaQuery.textScalerOf(context).scale(referenceFontSize) /
        referenceFontSize;
    final effectiveMinSize = max(minSize, minSize * scale);
    return ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: effectiveMinSize,
        minHeight: effectiveMinSize,
      ),
      child: alignment == null
          ? child
          : Align(
              alignment: alignment!,
              widthFactor: 1,
              heightFactor: 1,
              child: child,
            ),
    );
  }
}

/// The warning under a numbered-address result: unconfirmed house number or ambiguous match; null for a confirmed
/// or ordinary place.
String? addressWarning(
  BuildContext context,
  Api api,
  String query,
  Place p, {
  Pt? near,
}) {
  if (!api.checkAddress(query, p, near: near)) return null;
  final tx = context.l10n;
  if (p.address == AddressCheck.ambiguous) return tx.addressAmbiguous;
  final number = p.number ?? api.numberInQuery(query);
  return number == null
      ? tx.addressNumberUnknown
      : tx.addressNumberUnconfirmed(number);
}

/// The warning on a place card for an unconfirmed or ambiguous selection; null once a map pin is confirmed.
String? placeSelWarning(BuildContext context, PlaceSel p) {
  if (!p.needsPin) return null;
  final tx = context.l10n;
  if (p.address == AddressCheck.ambiguous) return tx.addressAmbiguous;
  final number = p.number;
  return number == null
      ? tx.addressNumberUnknown
      : tx.addressNumberUnconfirmed(number);
}

// Each line's operator colours (lines.json `color`, `text_color`) of the open city, as the web shows them. Empty
// until the city's lines load; a city switch loads them again (main.dart).
final operatorColors = ValueNotifier<Map<String, LineColor>>(const {});
Api? _colorsOf;

Future<void> loadLineColors(Api api) async {
  _colorsOf = api;
  try {
    final lines = await api.lines();
    if (!identical(_colorsOf, api)) return; // another city opened meanwhile
    operatorColors.value = {
      for (final l in lines)
        if (hexColor(l.color) case final bg?)
          l.id: LineColor(bg, badgeTextColor(bg, hexColor(l.textColor))),
    };
  } catch (_) {
    /* badges stay neutral */
  }
}

// "#1a56c4" → the colour; null for anything else.
Color? hexColor(String s) {
  final v = s.length == 7 && s.startsWith('#')
      ? int.tryParse(s.substring(1), radix: 16)
      : null;
  return v == null ? null : Color(0xFF000000 | v);
}

const _neutral = LineColor(Color(0xFFEFF0EC), Color(0xFF16181B));

// A badge's colours: the line's, or for a line with none the theme's surface and ink (light and dark).
LineColor badgeColor(BuildContext context, String line) {
  final c = lineColor(Deps.of(context).store, line);
  final t = context.tones;
  return identical(c, _neutral) ? LineColor(t.surface, t.ink) : c;
}

// A line keeps its palette slot by its place among the user's lines (its route on the map has that colour);
// other lines take their operator colour, neutral until the lines load.
LineColor lineColor(AppStore store, String line) {
  final i = store.myLines.indexOf(line);
  return i < 0
      ? operatorColors.value[line] ?? _neutral
      : palette[i % palette.length];
}

// The shared line badge (docs/design-unify-2026-11.md in the web repo): min 44 × 30, radius 8, 14 / 800.
class LineBadge extends StatelessWidget {
  const LineBadge(this.line, {super.key, this.big = false, this.quiet = false});
  final String line;
  final bool big, quiet;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: operatorColors,
    builder: (context, _, _) {
      final c = badgeColor(context, line);
      final t = context.tones;
      return Container(
        constraints: BoxConstraints(
          minWidth: big ? 50 : 44,
          minHeight: big ? 34 : 30,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: quiet ? null : c.bg,
          border: quiet ? Border.all(color: t.rule) : null,
          borderRadius: BorderRadius.circular(Ds.rSm),
        ),
        // Factors of 1: only as wide as its text, also where the width offered is larger (a ListTile's leading).
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            line,
            textAlign: TextAlign.center,
            style: Ds.badge.copyWith(
              color: quiet ? t.ink : c.fg,
              fontSize: big ? 16 : 14,
            ),
          ),
        ),
      );
    },
  );
}

// A number that changes in place (the minutes to the next bus): the old digits leave upward and the new ones
// rise in, once, 150 ms (vertical slide + fade). Nothing moves when the system turns animations off.
class Flip extends StatelessWidget {
  const Flip({super.key, required this.value, required this.child});
  final Object value;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (motionOff(context)) return child;
    final key = ValueKey(value);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 150),
      transitionBuilder: (c, a) {
        final entering = c.key == key;
        return FadeTransition(
          opacity: a,
          child: SlideTransition(
            position: Tween(
              begin: Offset(0, entering ? .5 : -.5),
              end: Offset.zero,
            ).animate(a),
            child: c,
          ),
        );
      },
      child: KeyedSubtree(key: key, child: child),
    );
  }
}

// The board plate: a live arrival time (from a vehicle's GPS) as amber digits on a dark plate, as on a stop's
// departure board. «5′»: the prime at 70 % of the digits. «τώρα»: the word on the same plate, 17 (19 on a 28 plate).
// Only the digits flip; the plate stays still.
class BoardPlate extends StatelessWidget {
  const BoardPlate(this.text, {super.key, this.size = 24, this.spoken});
  final String text;
  final String? spoken; // what a screen reader says for [text], when it is not read as written
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    final now = text.endsWith(l.commonNow);
    final short = now || text == l.commonAtStop;
    final style = TextStyle(
      color: t.amber,
      fontSize: short ? (size > 24 ? 19 : 17) : size,
      fontWeight: FontWeight.w800,
      height: 1.05,
      letterSpacing: short ? 0 : -0.4,
      fontFeatures: Ds.tabular,
    );
    final prime = !short && text.endsWith('′');
    return Semantics(
      label: l.widgetsLive(spoken ?? text),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: t.plate,
          borderRadius: BorderRadius.circular(Ds.rXs),
          border: Border.all(color: t.plateEdge),
        ),
        child: Flip(
          value: text,
          child: prime
              ? Text.rich(
                  TextSpan(
                    style: style,
                    children: [
                      TextSpan(text: text.substring(0, text.length - 1)),
                      TextSpan(
                        text: '′',
                        style: TextStyle(fontSize: size * .7),
                      ),
                    ],
                  ),
                )
              : Text(text, style: style),
        ),
      ),
    );
  }
}

/// Unified 3-tier arrival confidence language shared across cards and rows.
enum EtaTier {
  /// Fresh live vehicle GPS (`<= 90s`): amber digits on dark [BoardPlate].
  live,

  /// Projected, stale, offline, or uncertain range estimate: neutral outlined tabular chip.
  estimate,

  /// Timetable departure with no live vehicle fix: clock icon + `HH:MM`.
  scheduled,
}

/// How the stop card shows a live bus: its range, «περίπου» or, with neither, the one number of [mins]. From 3′
/// to 10′ the server's range; further away, or still at its first stop, about so many minutes.
({int? lowMin, int? highMin, int? about}) etaRange(Arrival a) {
  const none = (lowMin: null, highMin: null, about: null);
  if (a.atStop || a.etaS < 45) return none;
  final shown = (a.etaS / 60).round();
  final low = a.lowS, high = a.highS;
  if (a.waiting) return (lowMin: null, highMin: null, about: shown);
  if (low == null || high == null || shown < 3) return none;
  if (shown > 10) return (lowMin: null, highMin: null, about: shown);
  return (
    lowMin: max(1, (low / 60).floor()),
    highMin: (high / 60).ceil(),
    about: null,
  );
}

/// Formats an arrival display string from an optional `[lowMin, highMin]` range.
/// When [lowMin] and [highMin] are both set, renders `low–high′` (or `~low′` / `low′` when equal).
String formatEtaText(
  String fallback, {
  EtaTier tier = EtaTier.live,
  int? lowMin,
  int? highMin,
}) {
  if (lowMin != null && highMin != null) {
    final lo = min(lowMin, highMin);
    final hi = max(lowMin, highMin);
    if (lo < hi) return '$lo–$hi′';
    return tier == EtaTier.estimate ? '~$lo′' : '$lo′';
  }
  return fallback;
}

// An arrival time in the shared 3-tier ETA style:
// - live → the amber [BoardPlate];
// - estimate → neutral outlined tabular chip (supports optional low–high′ range);
// - scheduled → clock icon + muted tabular `HH:MM`.
// Row size 24, «τώρα» 17; [big] (a stop's first row) 28, «τώρα» 19.
class EtaText extends StatelessWidget {
  const EtaText(
    this.text, {
    super.key,
    this.live = false,
    this.tier,
    this.lowMin,
    this.highMin,
    this.big = false,
    this.spoken,
  });
  final String text;
  final String? spoken; // [BoardPlate.spoken], for a live time
  final bool live, big;
  final EtaTier? tier;
  final int? lowMin, highMin;

  @override
  Widget build(BuildContext context) {
    final effectiveTier = tier ?? (live ? EtaTier.live : EtaTier.estimate);
    final shown = formatEtaText(
      text,
      tier: effectiveTier,
      lowMin: lowMin,
      highMin: highMin,
    );
    final t = context.tones;
    final l = context.l10n;
    if (effectiveTier == EtaTier.live)
      return BoardPlate(shown, size: big ? 28 : 24, spoken: spoken);
    final now = shown.endsWith(l.commonNow);
    final size = now ? (big ? 19.0 : 17.0) : (big ? 28.0 : 24.0);
    if (effectiveTier == EtaTier.scheduled) {
      return Semantics(
        label: l.etaScheduledSemantics(shown),
        excludeSemantics: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.schedule, size: big ? 20 : 17, color: t.muted),
            const SizedBox(width: 4),
            Text(
              shown,
              style: TextStyle(
                fontSize: big ? 22 : 18,
                height: 1.05,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
                color: t.muted,
                fontFeatures: Ds.tabular,
              ),
            ),
          ],
        ),
      );
    }
    return Semantics(
      label: l.etaEstimateSemantics(shown),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: BorderRadius.circular(Ds.rXs),
          border: Border.all(color: t.outline),
        ),
        child: Text(
          shown,
          style: TextStyle(
            fontSize: size,
            height: 1.05,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            color: t.muted,
            fontFeatures: Ds.tabular,
          ),
        ),
      ),
    );
  }
}

// The compact form (home pills, favourites rows, route rows), height 24, stadium:
// - live → plate fill and amber text;
// - estimate → neutral outlined tabular chip (with optional low–high′ range);
// - scheduled → clock icon + muted tabular `HH:MM`.
class EtaChip extends StatelessWidget {
  const EtaChip(
    this.text, {
    super.key,
    this.live = false,
    this.tier,
    this.lowMin,
    this.highMin,
    this.style,
    this.spoken,
  });
  final String text;
  final String? spoken; // [BoardPlate.spoken], for a live or estimated time
  final bool live;
  final EtaTier? tier;
  final int? lowMin, highMin;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final effectiveTier = tier ?? (live ? EtaTier.live : EtaTier.estimate);
    final shown = formatEtaText(
      text,
      tier: effectiveTier,
      lowMin: lowMin,
      highMin: highMin,
    );
    final t = context.tones;
    final l = context.l10n;
    if (effectiveTier == EtaTier.scheduled) {
      return Semantics(
        label: l.etaScheduledSemantics(shown),
        excludeSemantics: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.schedule, size: 14, color: style?.color ?? t.muted),
            const SizedBox(width: 3),
            Text(
              shown,
              style:
                  style ??
                  TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    height: 1,
                    fontFeatures: Ds.tabular,
                    color: t.muted,
                  ),
            ),
          ],
        ),
      );
    }
    // Not live (estimate / range): neutral outlined tabular chip; motion is for live times only.
    if (effectiveTier == EtaTier.estimate) {
      return Semantics(
        label: l.etaEstimateSemantics(spoken ?? shown),
        excludeSemantics: true,
        child: Container(
          constraints: const BoxConstraints(minHeight: 24),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: BorderRadius.circular(Ds.rPill),
            border: Border.all(color: t.outline),
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              shown,
              style:
                  style ??
                  TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    height: 1,
                    fontFeatures: Ds.tabular,
                    color: t.muted,
                  ),
            ),
          ),
        ),
      );
    }
    return Semantics(
      label: l.widgetsLive(spoken ?? shown),
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 24),
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          color: t.plate,
          borderRadius: BorderRadius.circular(Ds.rPill),
          border: Border.all(color: t.plateEdge),
        ),
        // heightFactor 1: 24 tall (more only for large text), never the full height of the row around it
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Flip(
            value: shown,
            child: Text(
              shown,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                height: 1,
                fontFeatures: Ds.tabular,
                color: t.amber,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// "23:08:14": the Athens clock at Unix time s, to the second.
String clockAt(int s) {
  final w = athensWall(
    DateTime.fromMillisecondsSinceEpoch(s * 1000, isUtc: true),
  );
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(w.hour)}:${two(w.minute)}:${two(w.second)}';
}

// "14:32" the Athens clock of Unix time [s]; "3/12 14:32" when its Athens day is not [nowS]'s.
String dataClock(int s, int nowS) {
  final w = athensWall(
    DateTime.fromMillisecondsSinceEpoch(s * 1000, isUtc: true),
  );
  String two(int n) => n.toString().padLeft(2, '0');
  final hm = '${two(w.hour)}:${two(w.minute)}';
  final sameDay =
      athensDay(DateTime.fromMillisecondsSinceEpoch(s * 1000, isUtc: true)) ==
      athensDay(DateTime.fromMillisecondsSinceEpoch(nowS * 1000, isUtc: true));
  return sameDay ? hm : '${w.day}/${w.month} $hm';
}

/// The bar at the bottom with no network (UX v2, 4A): «Χωρίς σύνδεση · δεδομένα 14:32», then «· πριν 15′» after 2′,
/// «δεδομένα χθες 22:10» from the day before; with no data at all, «Χωρίς δίκτυο · ενημέρωση μόλις επανέλθει».
String netBarText(
  AppLocalizations l,
  int? dataAt,
  int nowS, {
  bool includeAgo = true,
}) {
  if (dataAt == null) return l.netDown;
  final w = athensWall(
    DateTime.fromMillisecondsSinceEpoch(dataAt * 1000, isUtc: true),
  );
  final hm =
      '${w.hour.toString().padLeft(2, '0')}:${w.minute.toString().padLeft(2, '0')}';
  final n = athensWall(
    DateTime.fromMillisecondsSinceEpoch(nowS * 1000, isUtc: true),
  );
  final dayGap = DateTime.utc(
    n.year,
    n.month,
    n.day,
  ).difference(DateTime.utc(w.year, w.month, w.day)).inDays;
  if (dayGap == 1) return l.netDownData(l.netYesterday(hm));
  if (dayGap > 1) return l.netDownData(dataClock(dataAt, nowS));
  if (!includeAgo) return l.netDownData(hm);
  final age = nowS - dataAt;
  return age < 120
      ? l.netDownData(hm)
      : '${l.netDownData(hm)} · ${l.netDownAgo(ago(age))}';
}

// "8″" under a minute, "4′" after.
String ago(int s) => s < 60 ? '$s″' : '${s ~/ 60}′';

// In the device's language (also in the background service): «τώρα» under 45 s, else «5′».
String mins(int s) => l10n.countdown(s);

// A delay as words under the minutes: "αργεί 20′" (>= +120 s), "νωρίτερα 3′" (<= -60 s), "στην ώρα του" otherwise.
String delayWords(int delayS) => delayS >= lateDelayThresholdS
    ? l10n.widgetsLate((delayS / 60).round())
    : delayS <= earlyDelayThresholdS
    ? l10n.widgetsEarly((-delayS / 60).round())
    : l10n.commonOnTime;

// "αργεί 2′", "νωρίτερα 2′", "στην ώρα του", or null when unmatched.
(String, Color)? delayNote(BuildContext c, int? delayS) {
  final t = c.tones;
  if (delayS == null) return null;
  if (delayS >= lateDelayThresholdS) return (delayWords(delayS), t.late);
  if (delayS <= earlyDelayThresholdS) return (delayWords(delayS), t.onTime);
  return (l10n.commonOnTime, t.onTime);
}

// One line at a stop: badge, headsign, note, the next arrival big and the one after.
class ArrivalRow extends StatelessWidget {
  const ArrivalRow({
    super.key,
    required this.first,
    this.then = const [],
    this.estimate = false,
    this.timetable = false,
    this.trailing,
    this.onTap,
    this.big = false,
    this.minutesOnly = false,
    this.range = false,
    this.gpsAgeS,
  });

  final Arrival first;
  final List<Arrival> then;
  final bool estimate; // offline: the times are estimates from the last data
  final bool timetable; // no GPS: the time is from the timetable (muted, clock icon, «από το πρόγραμμα»)
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool big;
  final bool minutesOnly; // the stop card: the line, where it goes, and the minutes; the rest is on the bus card
  final bool range; // the stop card: the first bus as [etaRange] says
  final int?
  gpsAgeS; // seconds since the first bus's GPS fix; null when not known

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final note = delayNote(context, first.delayS);
    final left = first.stopsLeft;
    // One fact under the headsign: an estimate, or a delay, or how far the bus is.
    final live = !estimate && !timetable;
    final tier = timetable
        ? EtaTier.scheduled
        : estimate
        ? EtaTier.estimate
        : EtaTier.live;
    final atStop = live && first.atStop;
    final l = context.l10n;
    final (:lowMin, :highMin, :about) = range && live
        ? etaRange(first)
        : (lowMin: null, highMin: null, about: null);
    // Also with an older fix: a parked bus sends its position less often.
    final atStart =
        range && !timetable && !atStop && first.waiting && first.etaS >= 45;
    final late = live && !atStart && (first.delayS ?? 0) >= lateDelayThresholdS;
    final far = live && !atStop && !atStart && !late && left != null;
    final aged = !timetable && gpsAgeS != null && gpsAgeS! > freshGpsAgeS;
    final fixAge = aged ? l.stopFixAge(ago(gpsAgeS!)) : null;
    final fact = timetable
        ? l.widgetsFromTimetable
        : aged
        ? late
              ? '$fixAge · ${note!.$1}'
              : atStart
              ? '${l.widgetsAtStart} · $fixAge'
              : far
              ? '${l.widgetsStopsAway(left)} · $fixAge'
              : fixAge!
        : atStart
        ? l.widgetsAtStart
        : estimate
        ? l.widgetsEstimate
        : late
        ? note!.$1
        : far
        ? l.widgetsStopsAway(left)
        : note?.$1 ?? '';
    final tilde = estimate ? '~' : '';
    return AccessibleTap(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            LineBadge(first.line, big: big),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '→ ${towards(first)}',
                    style: Ds.bodyStrong,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (!minutesOnly || estimate || atStart || aged) ...[
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        if (far) ...[
                          StopsDots(
                            left,
                            color: lineColor(
                              Deps.of(context).store,
                              first.line,
                            ).bg,
                          ),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: Text(
                            fact,
                            overflow: TextOverflow.ellipsis,
                            style: Ds.note.copyWith(
                              color: late
                                  ? t.late
                                  : aged
                                  ? t.muted
                                  : live && !far && !atStart && note != null
                                  ? t.onTime
                                  : t.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                EtaText(
                  atStop
                      ? l.commonAtStop
                      : about != null
                      ? '~${l.minutesShort(about)}'
                      : '$tilde${mins(first.etaS)}',
                  tier: tier,
                  big: big,
                  lowMin: lowMin,
                  highMin: highMin,
                  spoken: about != null
                      ? l.etaAboutSpoken(about)
                      : lowMin != null && highMin != null && lowMin < highMin
                      ? l.etaRangeSpoken(lowMin, highMin)
                      : null,
                ),
                // The next buses of the same line and way, muted under the first: also on the stop card, so a busy
                // stop shows them on this one row.
                if (then.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      l.widgetsThen(
                        then
                            .take(2)
                            .map((a) => '$tilde${mins(a.etaS)}')
                            .join(', '),
                      ),
                      style: TextStyle(fontSize: 12, color: t.muted),
                    ),
                  ),
              ],
            ),
            if (trailing != null) ...[const SizedBox(width: 10), trailing!],
          ],
        ),
      ),
    );
  }
}

/// The rows of a stop card: the starred lines on top (all of them), then the others by arrival, up to
/// [cap] rows in all unless [all]; [hidden] is how many «Όλες οι γραμμές» would add.
({
  List<(Arrival, List<Arrival>)> mine,
  List<(Arrival, List<Arrival>)> others,
  int hidden,
})
stopRows(
  List<(Arrival, List<Arrival>)> groups,
  Set<String> starred, {
  bool all = false,
  int cap = 6,
}) {
  final mine = groups.where((x) => starred.contains(x.$1.line)).toList();
  final rest = groups.where((x) => !starred.contains(x.$1.line)).toList();
  final room = all ? rest.length : (cap - mine.length).clamp(0, rest.length);
  return (
    mine: mine,
    others: rest.take(room).toList(),
    hidden: rest.length - room,
  );
}

// Groups arrivals by line and where they go (the headsign's end, case, accents and punctuation aside): first,
// then the next ones. The way back of a loop is its own direction: the bus runs the other way along the same
// headsign.
List<(Arrival, List<Arrival>)> groupArrivals(List<Arrival> all) {
  final by = <String, List<Arrival>>{};
  for (final a in all) {
    (by['${a.line}|${_wayKey(headsignTo(a.headsign).to)}|${a.back == null ? '' : _wayKey(a.back!)}'] ??=
            [])
        .add(a);
  }
  final out = [for (final g in by.values) (g.first, g.sublist(1))];
  out.sort((a, b) => a.$1.etaS.compareTo(b.$1.etaS));
  return out;
}

final _notLetterRe = RegExp(r'[^\p{L}\p{N}]+', unicode: true);
String _wayKey(String s) => fold(s).replaceAll(_notLetterRe, ' ').trim();

// Where the bus goes: the headsign's last place (no brackets), or on a loop after the turn, the way back.
String towards(Arrival a) => a.back == null
    ? titleCase(headsignTo(a.headsign).to)
    : l10n.widgetsReturn(titleCase(a.back!));

// The bus (a dot in its line's colour), the stops in between, and your stop as a ring: "●··◯".
class StopsDots extends StatelessWidget {
  const StopsDots(this.left, {super.key, required this.color});
  final int left; // stops from the bus to yours
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final between = (left - 1).clamp(0, 3);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Dot(color, size: 8),
        for (var i = 0; i < between; i++)
          Padding(
            padding: const EdgeInsets.only(left: 3),
            child: Dot(t.grabber, size: 5),
          ),
        Container(
          width: 9,
          height: 9,
          margin: const EdgeInsets.only(left: 3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: t.ink, width: 2),
          ),
        ),
      ],
    );
  }
}

class Dot extends StatelessWidget {
  const Dot(this.color, {super.key, this.size = 8});
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

// «τελ. ενημέρωση: 23:08:14» (the last fetch that worked; it changes with each automatic refresh; nothing
// before the first one) or the offline note.
class LiveNote extends StatelessWidget {
  const LiveNote({super.key, this.dataAt});
  final int?
  dataAt; // optional override (e.g. a stop board's own cached timestamp)
  @override
  Widget build(BuildContext context) {
    final d = Deps.of(context);
    final live = d.live;
    final t = context.tones;
    return ListenableBuilder(
      listenable: Listenable.merge([live, d.api.net]),
      builder: (context, _) {
        final at = live.lastOkAt;
        final l = context.l10n;
        if (live.isOffline || !d.api.net.value) {
          final ts =
              dataAt ?? live.dataAt; // the data's own time, not the fetch's
          final when = ts == null
              ? ''
              : ' · ${l.widgetsLastData(dataClock(ts, live.nowS))}';
          // No Flexible: the note often sits in a Row beside an Expanded, where its width is unbounded.
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Dot(t.late),
              const SizedBox(width: 6),
              Text(
                '${l.widgetsOffline}$when',
                style: TextStyle(fontSize: 12, color: t.muted),
              ),
            ],
          );
        }
        if (at == null) return const SizedBox.shrink();
        return Text(
          l.widgetsLastUpdate(clockAt(at)),
          style: TextStyle(fontSize: 12, color: t.muted),
        );
      },
    );
  }
}

// The grab handle at the top of a sheet or floating bar.
class SheetHandle extends StatelessWidget {
  const SheetHandle({
    super.key,
    this.width = 32,
    this.height = 4,
    this.margin = const EdgeInsets.only(top: 6, bottom: 6),
  });
  final double width;
  final double height;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: width,
      height: height,
      margin: margin,
      decoration: BoxDecoration(
        color: context.tones.grabber,
        borderRadius: BorderRadius.circular(2),
      ),
    ),
  );
}

// Closes what the map's sheet shows; the sheet goes back to the nearest stop.
class CloseSel extends StatelessWidget {
  const CloseSel({super.key});
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: context.l10n.commonClose,
    constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
    visualDensity: VisualDensity.compact,
    padding: EdgeInsets.zero,
    icon: const Icon(Icons.close),
    onPressed: () => mapSel.value = null,
  );
}

// The sheet's compact back icon button, top left; the previous level's name is kept in its tooltip/semantics.
class BackSel extends StatelessWidget {
  const BackSel({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: mapSel,
    builder: (context, sel, _) => sel == null
        ? const SizedBox.shrink()
        : IconButton(
            tooltip: backLabel(),
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            color: context.tones.ink,
            onPressed: mapBack,
            icon: const Icon(Icons.chevron_left, size: 26),
          ),
  );
}

// A line's badge that opens the line: the badge with a small arrow, so it reads as a button.
class LineButton extends StatelessWidget {
  const LineButton(this.line, {super.key, this.variants, this.stop});
  final String line;
  final Set<String>? variants;
  final StopRef?
  stop; // the stop the bus was opened from: the line card's own stop

  @override
  Widget build(BuildContext context) {
    final c = lineColor(Deps.of(context).store, line);
    return Tooltip(
      message: context.l10n.widgetsLineTooltip(line),
      child: Material(
        color: c.bg,
        borderRadius: BorderRadius.circular(8),
        child: AccessibleTap(
          borderRadius: BorderRadius.circular(8),
          onTap: () =>
              mapSel.value = LineSel(line, variants: variants, stop: stop),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 2, 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  line,
                  style: TextStyle(
                    color: c.fg,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Icon(Icons.chevron_right, size: 18, color: c.fg),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// "08:12": the Athens clock time in s seconds from now.
String clockIn(int s) {
  final w = athensWall(DateTime.now().toUtc().add(Duration(seconds: s)));
  return '${w.hour.toString().padLeft(2, '0')}:${w.minute.toString().padLeft(2, '0')}';
}

/// «↗ προς ΜΟΥΣΕΙΟ · ΠΟΛΥΓΩΝΟ»: which way the buses leave a stop. With the phone's compass the arrow turns
/// with the phone (accent colour), so «↑» is straight ahead of the user; without it, north up. No bearing,
/// no arrow.
class TowardRow extends StatefulWidget {
  const TowardRow(this.toward, {super.key, this.size = 13, this.maxLines = 1});
  final Toward toward;
  final double size;
  final int maxLines;

  @override
  State<TowardRow> createState() => _TowardRowState();
}

// Shared ref-counted quantized compass heading so N visible TowardRows share one sensor stream
// and only repaint their rotated arrow icon rather than rebuilding the whole row.
class _SharedCompass {
  static final ValueNotifier<double?> heading = ValueNotifier<double?>(null);
  static StreamSubscription<double>? _sub;
  static int _refs = 0;

  static void attach() {
    _refs++;
    if (_refs > 1) return;
    _sub = phoneHeading().listen(
      (h) {
        final old = heading.value;
        if (old == null || ((h - old + 540) % 360 - 180).abs() >= 3)
          heading.value = h;
      },
      onError: (_) {
        /* no compass: north up */
      },
    );
  }

  static void detach() {
    _refs--;
    if (_refs <= 0) {
      _refs = 0;
      _sub?.cancel();
      _sub = null;
      heading.value = null;
    }
  }
}

class _TowardRowState extends State<TowardRow> {
  bool _attached = false;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(TowardRow old) {
    super.didUpdateWidget(old);
    if ((old.toward.bearing == null) != (widget.toward.bearing == null))
      _sync();
  }

  void _sync() {
    final want = widget.toward.bearing != null;
    if (want && !_attached) {
      _attached = true;
      _SharedCompass.attach();
    } else if (!want && _attached) {
      _attached = false;
      _SharedCompass.detach();
    }
  }

  @override
  void dispose() {
    if (_attached) {
      _attached = false;
      _SharedCompass.detach();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size, t = context.tones;
    final style = TextStyle(fontSize: size, color: t.muted);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.toward.bearing case final b?) ...[
          RepaintBoundary(
            child: ValueListenableBuilder<double?>(
              valueListenable: _SharedCompass.heading,
              builder: (_, h, _) => Transform.rotate(
                angle: (b - (h ?? 0)) * pi / 180,
                child: Icon(
                  Icons.north,
                  size: size + 1,
                  color: h == null ? t.muted : t.accent,
                ),
              ),
            ),
          ),
          const SizedBox(width: 3),
        ],
        Flexible(
          child: Text(
            towardText(widget.toward),
            style: style,
            maxLines: widget.maxLines,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

/// A time from a timetable, not live (a metro or tram of STASY): muted clock icon and tabular digits, never a
/// live plate ([EtaChip], [BoardPlate]) or decorative pill.
class EstimateChip extends StatelessWidget {
  const EstimateChip(this.text, {super.key, this.suffix, this.size = 14.5});
  final String text;
  final String? suffix; // «εκτ.» after the minutes
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.schedule, size: size - 1, color: t.muted),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            style: TextStyle(
              fontSize: size,
              fontWeight: FontWeight.w700,
              color: t.muted,
              fontFeatures: Ds.tabular,
            ),
          ),
        ),
        if (suffix case final s?) ...[
          const SizedBox(width: 3),
          Text(
            s,
            style: TextStyle(fontSize: size - 2.5, color: t.muted),
          ),
        ],
      ],
    );
  }
}

/// A cancelled run: the theme's error pill («ακυρώθηκε»), not the orange of a delay.
class CancelledChip extends StatelessWidget {
  const CancelledChip({super.key, this.text});
  final String? text; // the theme's «ακυρώθηκε» when null

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: t.problemBg,
        borderRadius: BorderRadius.circular(Ds.rPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.cancel_outlined, size: 14, color: t.problemFg),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text ?? context.l10n.mapCancelled,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: t.problemFg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Reusable skeleton bar with a subtle pulse animation that respects [motionOff].
class SkeletonLine extends StatefulWidget {
  const SkeletonLine({
    super.key,
    this.width = double.infinity,
    this.height = 14,
    this.radius = Ds.rXs,
  });
  final double width, height, radius;

  @override
  State<SkeletonLine> createState() => _SkeletonLineState();
}

class _SkeletonLineState extends State<SkeletonLine>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (motionOff(context)) {
      _ctrl?.dispose();
      _ctrl = null;
    } else {
      _ctrl ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1100),
      )..repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final box = Container(
      width: widget.width,
      height: widget.height,
      decoration: BoxDecoration(
        color: t.rule,
        borderRadius: BorderRadius.circular(widget.radius),
      ),
    );
    final ctrl = _ctrl;
    if (ctrl == null) return box;
    return AnimatedBuilder(
      animation: ctrl,
      builder: (_, child) => Opacity(
        opacity: 0.45 + 0.45 * Curves.easeInOut.transform(ctrl.value),
        child: child,
      ),
      child: box,
    );
  }
}

/// Arrival-board skeleton placeholder matching [LineBadge] + headsign + [EtaChip] proportions.
class SkeletonBoard extends StatelessWidget {
  const SkeletonBoard({
    super.key,
    this.rows = 3,
    this.label,
    this.liveRegion = true,
  });
  final int rows;
  final String? label;
  final bool liveRegion;

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final semantics = label ?? context.l10n.stopArrivalsLoading;
    final board = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < rows; i++)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: i < rows - 1
                ? BoxDecoration(
                    border: Border(bottom: BorderSide(color: t.rule)),
                  )
                : null,
            child: Row(
              children: [
                const SkeletonLine(width: 44, height: 30, radius: Ds.rSm),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonLine(width: i.isEven ? 168 : 132, height: 14),
                      const SizedBox(height: 6),
                      SkeletonLine(width: i.isEven ? 96 : 112, height: 11),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                const SkeletonLine(width: 52, height: 28, radius: Ds.rXs),
              ],
            ),
          ),
      ],
    );
    if (liveRegion) {
      return LiveStatus(label: semantics, child: board);
    }
    return Semantics(label: semantics, excludeSemantics: true, child: board);
  }
}

/// Shared accessible tap target: wraps [InkWell] with button semantics, optional state flags
/// (selected, toggled, expanded), and a high-contrast focus ring during keyboard/switch navigation.
class AccessibleTap extends StatefulWidget {
  const AccessibleTap({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.onHover,
    this.borderRadius,
    this.customBorder,
    this.focusNode,
    this.autofocus = false,
    this.label,
    this.selected,
    this.toggled,
    this.expanded,
    this.excludeSemantics = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final ValueChanged<bool>? onHover;
  final BorderRadius? borderRadius;
  final ShapeBorder? customBorder;
  final FocusNode? focusNode;
  final bool autofocus;
  final String? label;
  final bool? selected;
  final bool? toggled;
  final bool? expanded;
  final bool excludeSemantics;

  @override
  State<AccessibleTap> createState() => _AccessibleTapState();
}

class _AccessibleTapState extends State<AccessibleTap> {
  bool _focused = false;
  FocusHighlightMode _highlightMode = FocusManager.instance.highlightMode;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addHighlightModeListener(_onHighlightMode);
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_onHighlightMode);
    super.dispose();
  }

  void _onHighlightMode(FocusHighlightMode mode) {
    if (_highlightMode != mode && mounted) {
      setState(() => _highlightMode = mode);
    }
  }

  ShapeBorder _focusShape(Color color) {
    final side = BorderSide(color: color, width: 2);
    final custom = widget.customBorder;
    if (custom is OutlinedBorder) return custom.copyWith(side: side);
    return RoundedRectangleBorder(
      borderRadius: widget.borderRadius ?? BorderRadius.circular(Ds.rSm),
      side: side,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).extension<Tones>() ?? Tones.light;
    final showRing =
        _focused && _highlightMode == FocusHighlightMode.traditional;
    final enabled = widget.onTap != null || widget.onLongPress != null;
    return Semantics(
      // A row with no action is plain content, not a disabled button.
      button: enabled,
      enabled: enabled ? true : null,
      label: widget.label,
      selected: widget.selected,
      toggled: widget.toggled,
      expanded: widget.expanded,
      excludeSemantics: widget.excludeSemantics,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: showRing
            ? ShapeDecoration(shape: _focusShape(t.accent))
            : const BoxDecoration(),
        child: InkWell(
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          onHover: widget.onHover,
          borderRadius: widget.borderRadius,
          customBorder: widget.customBorder,
          focusNode: widget.focusNode,
          autofocus: widget.autofocus,
          excludeFromSemantics: true,
          onFocusChange: (f) {
            if (_focused != f && mounted) setState(() => _focused = f);
          },
          child: widget.child,
        ),
      ),
    );
  }
}

/// Shared accessible stateful toggle [IconButton] primitive (WCAG 2.2 SC 4.1.2, G10 / G135).
///
/// Requires [isToggled] and [tooltip] so toggle icon buttons cannot omit programmatic state
/// at compile time. Exposes both `IconButton.isSelected` and `Semantics(toggled: ...)` on the
/// merged button semantics node.
class AccessibleToggleIconButton extends StatelessWidget {
  const AccessibleToggleIconButton({
    super.key,
    required this.isToggled,
    required this.tooltip,
    required this.icon,
    this.selectedIcon,
    this.onPressed,
    this.constraints,
    this.padding,
    this.visualDensity,
    this.style,
  });

  final bool isToggled;
  final String tooltip;
  final Widget icon;
  final Widget? selectedIcon;
  final VoidCallback? onPressed;
  final BoxConstraints? constraints;
  final EdgeInsetsGeometry? padding;
  final VisualDensity? visualDensity;
  final ButtonStyle? style;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      isSelected: isToggled,
      tooltip: tooltip,
      onPressed: onPressed,
      constraints: constraints,
      padding: padding,
      visualDensity: visualDensity,
      style: style,
      icon: Semantics(toggled: isToggled, child: icon),
      selectedIcon: selectedIcon == null
          ? null
          : Semantics(toggled: isToggled, child: selectedIcon),
    );
  }
}

/// Shared accessible drag/grip handle: supports keyboard focus, Enter/Space activation via
/// [FocusableActionDetector], button semantics, optional vertical drag gestures, and a
/// high-contrast focus ring during keyboard/switch navigation.
class AccessibleHandle extends StatefulWidget {
  const AccessibleHandle({
    super.key,
    required this.label,
    required this.child,
    this.onActivate,
    this.onVerticalDragUpdate,
    this.onVerticalDragEnd,
    this.behavior = HitTestBehavior.opaque,
    this.borderRadius,
    this.focusNode,
    this.autofocus = false,
  });

  final String label;
  final Widget child;
  final VoidCallback? onActivate;
  final GestureDragUpdateCallback? onVerticalDragUpdate;
  final GestureDragEndCallback? onVerticalDragEnd;
  final HitTestBehavior behavior;
  final BorderRadius? borderRadius;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  State<AccessibleHandle> createState() => _AccessibleHandleState();
}

class _AccessibleHandleState extends State<AccessibleHandle> {
  bool _showHighlight = false;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).extension<Tones>() ?? Tones.light;
    final enabled = widget.onActivate != null;
    final actions = enabled
        ? <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onActivate?.call();
                return null;
              },
            ),
            ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
              onInvoke: (_) {
                widget.onActivate?.call();
                return null;
              },
            ),
          }
        : const <Type, Action<Intent>>{};
    Widget gestures(Widget child) => GestureDetector(
      behavior: widget.behavior,
      onTap: widget.onActivate,
      onVerticalDragUpdate: widget.onVerticalDragUpdate,
      onVerticalDragEnd: widget.onVerticalDragEnd,
      child: child,
    );
    final translucent = widget.behavior == HitTestBehavior.translucent;
    final focus = FocusableActionDetector(
      enabled: enabled,
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      actions: actions,
      onShowFocusHighlight: (show) {
        if (_showHighlight != show && mounted) {
          setState(() => _showHighlight = show);
        }
      },
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: _showHighlight
            ? BoxDecoration(
                borderRadius:
                    widget.borderRadius ?? BorderRadius.circular(Ds.rPill),
                border: Border.all(color: t.accent, width: 2),
              )
            : const BoxDecoration(),
        child: translucent ? widget.child : gestures(widget.child),
      ),
    );
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      onTap: widget.onActivate,
      // The focus ring and mouse region would otherwise block drags
      // on the sheet below the translucent handle.
      child: translucent ? gestures(IgnorePointer(child: focus)) : focus,
    );
  }
}

/// Pairs a visual chart with a concise [Semantics] summary (WCAG 2.2 SC 1.1.1, G95) and an
/// expandable text data table (G92 / F13) so screen-reader and low-vision commuters can inspect
/// exact values without horizontal scrolling.
class AccessibleChartFrame extends StatefulWidget {
  const AccessibleChartFrame({
    super.key,
    required this.summary,
    required this.columns,
    required this.rows,
    required this.child,
    this.tableKey,
    this.initiallyExpanded = false,
  });

  final String summary;
  final List<String> columns;
  final List<List<String>> rows;
  final Widget child;
  final Key? tableKey;
  final bool initiallyExpanded;

  @override
  State<AccessibleChartFrame> createState() => _AccessibleChartFrameState();
}

class _AccessibleChartFrameState extends State<AccessibleChartFrame> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          label: widget.summary,
          child: ExcludeSemantics(child: widget.child),
        ),
        if (widget.rows.isNotEmpty) ...[
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: Semantics(
              button: true,
              expanded: _expanded,
              child: TextButton.icon(
                key: widget.tableKey,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: const Size(48, 36),
                  tapTargetSize: MaterialTapTargetSize.padded,
                ),
                onPressed: () => setState(() => _expanded = !_expanded),
                icon: Icon(
                  _expanded ? Icons.expand_less : Icons.table_rows_outlined,
                  size: 16,
                ),
                label: Text(
                  _expanded ? l.chartHideTable : l.chartShowTable,
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            ),
          ),
          if (_expanded)
            Container(
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: t.surface,
                borderRadius: BorderRadius.circular(Ds.rSm),
                border: Border.all(color: t.rule),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.columns.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        children: [
                          for (var i = 0; i < widget.columns.length; i++)
                            Expanded(
                              child: Text(
                                widget.columns[i],
                                textAlign: i == 0
                                    ? TextAlign.start
                                    : TextAlign.end,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: t.muted,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  for (var r = 0; r < widget.rows.length; r++)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(
                        border: Border(top: BorderSide(color: t.rule)),
                      ),
                      child: Semantics(
                        container: true,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var c = 0; c < widget.rows[r].length; c++)
                              Expanded(
                                child: Text(
                                  widget.rows[r][c],
                                  textAlign: c == 0
                                      ? TextAlign.start
                                      : TextAlign.end,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: t.ink,
                                    fontFeatures: Ds.tabular,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

/// A chart bar that pairs color with a non-color diagonal hatch pattern and crisp border when
/// [hatched] is true so weekday vs weekend series stay distinguishable in grayscale (SC 1.4.1).
class PatternBar extends StatelessWidget {
  const PatternBar({
    super.key,
    required this.height,
    required this.color,
    this.hatched = false,
    this.margin,
    this.borderRadius = BorderRadius.zero,
  });

  final double height;
  final Color color;
  final bool hatched;
  final EdgeInsetsGeometry? margin;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    return Container(
      margin: margin,
      height: height,
      child: ClipRRect(
        borderRadius: borderRadius,
        child: hatched
            ? CustomPaint(
                painter: _HatchPainter(
                  fill: color,
                  stripe: t.ground.withValues(alpha: .72),
                  border: color,
                ),
                child: const SizedBox.expand(),
              )
            : DecoratedBox(decoration: BoxDecoration(color: color)),
      ),
    );
  }
}

/// Legend swatch matching [PatternBar]: solid for weekdays, hatched with border for weekends.
class PatternSwatch extends StatelessWidget {
  const PatternSwatch({
    super.key,
    required this.color,
    this.hatched = false,
    this.size = 11,
  });

  final Color color;
  final bool hatched;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: PatternBar(
      height: size,
      color: color,
      hatched: hatched,
      borderRadius: BorderRadius.circular(2),
    ),
  );
}

class _HatchPainter extends CustomPainter {
  const _HatchPainter({
    required this.fill,
    required this.stripe,
    required this.border,
  });

  final Color fill;
  final Color stripe;
  final Color border;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = fill);
    final line = Paint()
      ..color = stripe
      ..strokeWidth = 1.4
      ..isAntiAlias = true;
    const step = 4.5;
    for (var x = -size.height; x < size.width + size.height; x += step) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), line);
    }
    canvas.drawRect(
      rect.deflate(.5),
      Paint()
        ..color = border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_HatchPainter old) =>
      old.fill != fill || old.stripe != stripe || old.border != border;
}
