// The line card's quality disclosure (staseis-rt docs/QUALITY.md; web QualityPill.svelte): collapsed by default
// under «Ποιότητα γραμμής» so historical stats do not clutter live stops/buses. Opening it reveals the
// day's summary («Χθες / Προχθές · αναμονή ~4′» on a 3-bar meter), the 7-day chart (fetched only then),
// and the line's «Στατιστικά» button. Hidden when neither quality data nor statistics are available.

import 'dart:math';

import 'package:flutter/material.dart';

import '../core/quality.dart';
import '../l10n/l10n.dart';
import 'line_speed.dart' show showLineSpeed;
import 'motion_fx.dart' show motionOff;
import 'theme.dart';
import 'widgets.dart';

/// Theme-aware WCAG-compliant colors for quality levels (3 = normal, 2 = worse, 1 = much worse).
/// Active colors reach >= 4.5:1 (SC 1.4.3); historical chart colors reach >= 3.0:1 (SC 1.4.11).
Color? qualityLevelColor(
  Brightness brightness,
  int level, {
  bool historical = false,
}) {
  final dark = brightness == Brightness.dark;
  if (dark) {
    return switch (level) {
      3 => historical ? const Color(0xFF349E50) : const Color(0xFF3FB95F),
      2 => historical ? const Color(0xFFB58D22) : const Color(0xFFD4A72C),
      1 => historical ? const Color(0xFFE05A5A) : const Color(0xFFFF6B6B),
      _ => null,
    };
  }
  return switch (level) {
    3 => historical ? const Color(0xFF2E7D45) : const Color(0xFF146C2E),
    2 => historical ? const Color(0xFF9A7000) : const Color(0xFF8A6500),
    1 => historical ? const Color(0xFFC94444) : const Color(0xFFC92A2A),
    _ => null,
  };
}

class QualityPill extends StatefulWidget {
  const QualityPill({
    super.key,
    required this.line,
    this.headsign,
    this.onStats,
    this.statsLabel,
  });
  final String line;
  final String? headsign; // the shown direction's; null: all directions (the on-time share only)
  final VoidCallback? onStats; // overrides default showLineSpeed(line: line) (e.g. to include vehicle)
  final String? statsLabel; // optional custom label for the stats button inside the expanded section

  @override
  State<QualityPill> createState() => _QualityPillState();
}

class _QualityPillState extends State<QualityPill> {
  ({Map<String, dynamic> day, bool yesterday})? _day;
  List<Map<String, dynamic>> _dirs = const [];
  bool _asked = false, _open = false, _weekAsked = false;
  List<(String, Map<String, dynamic>?)>? _week;
  int _gen =
      0; // each open of the detail; a late answer of an older one is dropped
  Object? _barsKey;
  List<DayBar?>? _barsCache;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_asked) _load();
  }

  @override
  void didUpdateWidget(QualityPill old) {
    super.didUpdateWidget(old);
    if (old.line != widget.line) {
      _day = null;
      _dirs = const [];
      _open = false;
      _weekAsked = false;
      _week = null;
      _load();
    } else if (old.headsign != widget.headsign && _open) {
      _maybeLoadWeek();
    }
  }

  Future<void> _load() async {
    _asked = true;
    final api = Deps.of(context).api, line = widget.line;
    try {
      final d = await api.qualityDay();
      if (!mounted || line != widget.line) return;
      setState(() => _day = d);
      _maybeLoadWeek();
      // A frequent line's wait is per direction of the stats, which only the timetable names.
      final hw = d?.day['headways'];
      final has =
          hw is Map &&
          hw['by_line'] is List &&
          (hw['by_line'] as List).any((h) => h is Map && h['line'] == line);
      if (!has) return;
      final j = await api.cachedSchedule(line);
      if (!mounted || line != widget.line) return;
      setState(
        () => _dirs = [
          for (final x in j?['directions'] as List? ?? const [])
            if (x is Map<String, dynamic>) x,
        ],
      );
      _maybeLoadWeek();
    } catch (_) {
      // No disclosure for now. A failed first load (offline, a server error; a missing day file is null,
      // not an error) is tried again in 30 s and at the next change of the card's dependencies.
      if (!mounted || line != widget.line) return;
      _asked = false;
      Future.delayed(const Duration(seconds: 30), () {
        if (mounted && !_asked && line == widget.line) _load();
      });
    }
  }

  void _maybeLoadWeek() {
    if (!_open || _weekAsked) return;
    final d = _day;
    if (d == null) return;
    final end = d.day['date'] as String?;
    if (end == null) return;
    final h = widget.headsign;
    final dir = h == null || _dirs.isEmpty ? null : matchDirection(_dirs, h);
    if (lineQuality(d.day, widget.line, dir) != null) _loadWeek(end);
  }

  // Every open asks the 7 day files again: the api keeps the found ones and retries a failed one (an empty slot now).
  Future<void> _toggle(String? end) async {
    final opening = !_open;
    setState(() {
      _open = opening;
      _weekAsked = false;
      _week = null;
    });
    if (!opening) {
      _gen++;
      return;
    }
    if (end != null) {
      await _loadWeek(end);
    } else {
      _maybeLoadWeek();
    }
  }

  Future<void> _loadWeek(String end) async {
    _weekAsked = true;
    final gen = ++_gen;
    final api = Deps.of(context).api, line = widget.line;
    final week = await Future.wait([
      for (final d in lastDates(end, 7))
        api
            .qualityDayOn(d)
            .then<Map<String, dynamic>?>((x) => x)
            .catchError((Object _) => null)
            .then((x) => (d, x)),
    ]);
    if (mounted && gen == _gen && line == widget.line)
      setState(() => _week = week);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tones, d = _day, api = Deps.of(context).api;
    final h = widget.headsign;
    final dir = h == null || _dirs.isEmpty ? null : matchDirection(_dirs, h);
    final q = lineQuality(d?.day, widget.line, dir);
    final stats = api.city.stats;
    if (q == null && !stats) return const SizedBox.shrink();
    final l = context.l10n;
    final date = d?.day['date'] as String?;
    final word = d == null
        ? ''
        : (d.yesterday ? l.qualityYesterday : l.qualityDayBefore);
    final summaryFigure = q == null
        ? null
        : q.kind == QualityKind.wait
        ? q.value
        : '${(q.raw * 100).round()}%';
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Material(
        color: t.surface,
        borderRadius: BorderRadius.circular(Ds.rMd),
        clipBehavior: Clip.antiAlias,
        child: AnimatedSize(
          duration: motionOff(context)
              ? Duration.zero
              : const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                button: true,
                expanded: _open,
                child: InkWell(
                  key: const ValueKey('qualityDisclosure'),
                  onTap: () => _toggle(q != null ? date : null),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.insights, size: 18, color: t.muted),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l.qualitySectionTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: t.ink,
                            ),
                          ),
                        ),
                        if (summaryFigure != null && q != null) ...[
                          Text(
                            summaryFigure,
                            key: const ValueKey('qualityInlineSummary'),
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color:
                                  qualityLevelColor(
                                    Theme.of(context).brightness,
                                    q.level,
                                  ) ??
                                  t.muted,
                              fontFeatures: Ds.tabular,
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        AnimatedRotation(
                          turns: _open ? .25 : 0,
                          duration: motionOff(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 200),
                          child: Icon(
                            Icons.chevron_right,
                            size: 20,
                            color: t.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_open) ...[
                Divider(height: 1, color: t.rule),
                if (q != null && d != null) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                    child: _summary(context, t, l, q, word),
                  ),
                  _detail(context, t, l, q, dir, word),
                ],
                if (stats)
                  Padding(
                    padding: EdgeInsets.fromLTRB(4, q != null ? 0 : 4, 4, 4),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        key: const ValueKey('qualityStatsButton'),
                        onPressed:
                            widget.onStats ??
                            () => showLineSpeed(context, line: widget.line),
                        icon: const Icon(Icons.insights, size: 18),
                        label: Text(widget.statsLabel ?? l.lineStats),
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _summary(
    BuildContext context,
    Tones t,
    AppLocalizations l,
    LineQuality q,
    String word,
  ) {
    final brightness = Theme.of(context).brightness;
    final plain = TextSpan(
      style: TextStyle(fontSize: 13, color: t.muted),
      children: [
        TextSpan(text: '$word · '),
        if (q.kind == QualityKind.wait) ...[
          TextSpan(text: l.qualityWait),
          TextSpan(
            text: ' ${q.value}',
            style: TextStyle(fontWeight: FontWeight.w700, color: t.ink),
          ),
          if (q.usual case final u?) TextSpan(text: ' ${l.qualityUsual(u)}'),
        ] else
          TextSpan(text: l.qualityOnTime(q.value)),
      ],
    );
    final level = q.level == 3
        ? l.qualityLevelNormal
        : q.level == 2
        ? l.qualityLevelWorse
        : l.qualityLevelMuchWorse;
    return Row(
      children: [
        // The meter: lit bars in the level's colour, the rest muted.
        for (var b = 1; b <= 3; b++)
          Container(
            width: 4,
            height: 6.0 + b * 3,
            margin: const EdgeInsets.only(right: 2),
            decoration: BoxDecoration(
              color: b <= q.level
                  ? qualityLevelColor(brightness, q.level)
                  : t.muted.withValues(alpha: .3),
              borderRadius: BorderRadius.circular(1),
            ),
          ),
        const SizedBox(width: 6),
        Expanded(
          child: Text.rich(
            plain,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            semanticsLabel: '${plain.toPlainText()}, $level',
          ),
        ),
      ],
    );
  }

  Widget _detail(
    BuildContext context,
    Tones t,
    AppLocalizations l,
    LineQuality q,
    int? dir,
    String word,
  ) {
    final small = TextStyle(fontSize: 12, color: t.muted, height: 1.4);
    final head = small.copyWith(fontWeight: FontWeight.w600);
    final week = _week;
    final bKey = week == null ? null : (week, q.kind, widget.line, dir);
    final bars = bKey == null
        ? null
        : (_barsKey == bKey
              ? _barsCache
              : (
                  _barsCache = dayBars(week!, q.kind, widget.line, dir),
                  _barsKey = bKey,
                ).$1);
    final wait = q.kind == QualityKind.wait;
    final row = q.row ?? const <String, dynamic>{};
    final names = l.qualityWeekdays.split('|');
    String nameOf(int i) => i == 6
        ? word.toLowerCase()
        : names[DateTime.parse('${week![i].$1}T12:00:00Z').weekday % 7];
    final ref = wait
        ? ((row['mean_headway_s'] as num?)?.toDouble() ?? 0) / 2 / 60
        : .8;
    String fmt(double v) => wait ? '${halfMin(v)}′' : '${(v * 100).round()}%';

    int count(String k) => (row[k] as num?)?.round() ?? 0;
    Widget key(Color c, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          margin: const EdgeInsets.only(right: 4),
          decoration: BoxDecoration(
            color: c,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        Text(text, style: small),
      ],
    );

    final brightness = Theme.of(context).brightness;
    final earlyColor = qualityLevelColor(brightness, 1)!;
    final onTimeColor = qualityLevelColor(brightness, 3)!;
    final lateColor = qualityLevelColor(brightness, 2)!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      child: Semantics(
        container: true,
        label: l.qualityDetailLabel,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!wait) ...[
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 4),
                child: Text(
                  l.qualityOtpHead(word, '${count('measured')}'),
                  style: head,
                ),
              ),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: SizedBox(
                  height: 14,
                  child: Row(
                    children: [
                      for (final (k, c) in [
                        ('early', earlyColor),
                        ('on_time', onTimeColor),
                        ('late', lateColor),
                      ])
                        if (count(k) > 0)
                          Expanded(
                            flex: count(k),
                            child: Container(
                              margin: const EdgeInsets.only(right: 1),
                              color: c,
                            ),
                          ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 5),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  key(earlyColor, l.qualityKeyEarly('${count('early')}')),
                  key(onTimeColor, l.qualityKeyOnTime('${count('on_time')}')),
                  key(lateColor, l.qualityKeyLate('${count('late')}')),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 4),
                child: Text(l.qualityOtpTitle, style: head),
              ),
            ] else
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 4),
                child: Text(l.qualityWaitTitle, style: head),
              ),
            if (bars == null)
              Text(l.qualityLoading, style: small)
            else
              AccessibleChartFrame(
                tableKey: const ValueKey('qualityChartTableBtn'),
                summary: l.chartSummaryQuality7d(
                  wait ? l.qualityWaitTitle : l.qualityOtpTitle,
                  bars.length,
                  bars.isNotEmpty && bars.last != null
                      ? fmt(bars.last!.value)
                      : l.qualityNoData,
                  fmt(ref),
                ),
                columns: [l.chartColDay, l.chartColValue, l.chartColLevel],
                rows: [
                  for (var i = 0; i < bars.length; i++)
                    [
                      nameOf(i),
                      bars[i] == null ? l.qualityNoData : fmt(bars[i]!.value),
                      bars[i] == null
                          ? l.qualityNoData
                          : switch (bars[i]!.level) {
                              3 => l.qualityLevelNormal,
                              2 => l.qualityLevelWorse,
                              _ => l.qualityLevelMuchWorse,
                            },
                    ],
                ],
                child: RepaintBoundary(
                  child: AspectRatio(
                    aspectRatio: _w / (_h + 30),
                    child: CustomPaint(
                      painter: _Chart(
                        bars: bars,
                        names: [
                          for (var i = 0; i < bars.length; i++) nameOf(i),
                        ],
                        ref: ref,
                        wait: wait,
                        fmt: fmt,
                        brightness: brightness,
                        ink: t.ink,
                        muted: t.muted,
                        rule: t.rule,
                      ),
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                wait
                    ? '${l.qualityWaitNote} ${l.qualityWaitPasses(word, '${count('n') + 1}', q.fromH != null && q.toH != null ? ' ${q.fromH.toString().padLeft(2, '0')}–${q.toH.toString().padLeft(2, '0')}' : '', halfMin(((row['mean_headway_s'] as num?)?.toDouble() ?? 0) / 60), row['off_headway_share'] is num ? l.qualityOffHeadway('${((row['off_headway_share'] as num) * 10).round()}') : '')}'
                    : l.qualityOtpNote(onTimeWindow(q.limits, l)),
                style: small,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Chart geometry in the web's SVG user units (it scales to the card's width): 7 bars, a dashed line at the
// reference (wait: evenly spaced buses; on time: 80%), the value above each bar, the day under it; the last day
// (the one the pill shows) is full, the others at 55%.
const _w = 320.0, _h = 92.0;

class _Chart extends CustomPainter {
  _Chart({
    required this.bars,
    required this.names,
    required this.ref,
    required this.wait,
    required this.fmt,
    required this.brightness,
    required this.ink,
    required this.muted,
    required this.rule,
  });
  final List<DayBar?> bars;
  final List<String> names;
  final double ref;
  final bool wait;
  final String Function(double) fmt;
  final Brightness brightness;
  final Color ink, muted, rule;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / _w);
    canvas.translate(0, 14); // the viewBox starts at y = -14
    final peak = wait
        ? max(ref, bars.fold<double>(0, (m, b) => max(m, b?.value ?? 0))) * 1.15
        : 1.0;
    final top = peak > 0 ? peak : 1.0; // all zero: no division by zero
    double y(double v) => _h - v / top * _h;
    void text(String s, double cx, double cy, {Color? c, bool bold = false}) {
      final tp = TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(
            fontSize: 11,
            color: c ?? muted,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(cx - tp.width / 2, cy - tp.height * .75));
    }

    final bw = _w / bars.length;
    for (var i = 0; i < bars.length; i++) {
      final b = bars[i], last = i == bars.length - 1, cx = i * bw + bw / 2;
      if (b != null) {
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(
            i * bw + bw * .18,
            y(b.value),
            bw * .64,
            _h - y(b.value),
          ),
          const Radius.circular(3),
        );
        canvas.drawRRect(
          rect,
          Paint()
            ..color = qualityLevelColor(
              brightness,
              b.level,
              historical: !last,
            )!,
        );
        text(fmt(b.value), cx, y(b.value) - 4, c: ink, bold: last);
      } else {
        text('—', cx, _h - 4);
      }
      text(names[i], cx, _h + 14, bold: last);
    }
    canvas.drawLine(
      const Offset(0, _h),
      const Offset(_w, _h),
      Paint()..color = rule,
    );
    final dash = Paint()
      ..color = ink.withValues(alpha: .70)
      ..strokeWidth = 1;
    for (var x = 0.0; x < _w; x += 6) {
      canvas.drawLine(Offset(x, y(ref)), Offset(min(x + 3, _w), y(ref)), dash);
    }
  }

  @override
  bool shouldRepaint(_Chart old) =>
      old.bars != bars ||
      old.names != names ||
      old.ref != ref ||
      old.brightness != brightness ||
      old.ink != ink ||
      old.wait != wait;
}
