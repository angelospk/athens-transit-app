// A line's speeds, from the bus sheet's "συνήθως": the bus now against the typical speed of the road
// ahead (path_speeds, from the backend's history), and the line's mean speed day by day (the daily
// statistics of the last 28 days), weekdays and weekends apart, and its place among all lines.

import 'package:flutter/material.dart';

import '../core/city.dart';
import '../core/models.dart';
import '../core/stats.dart';
import '../l10n/l10n.dart';
import 'theme.dart';
import 'widgets.dart';

List<String> get _days => [
  l10n.lineSpeedMon,
  l10n.lineSpeedTue,
  l10n.lineSpeedWed,
  l10n.lineSpeedThu,
  l10n.lineSpeedFri,
  l10n.lineSpeedSat,
  l10n.lineSpeedSun,
];

// The decimal comma in Greek, the point in English.
String _dec(double v) => l10n.localeName == 'el'
    ? v.toStringAsFixed(1).replaceAll('.', ',')
    : v.toStringAsFixed(1);

Future<void> showLineSpeed(
  BuildContext context, {
  required String line,
  Vehicle? vehicle,
}) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (c) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: .7,
    maxChildSize: .92,
    builder: (c, scroll) =>
        _LineSpeed(line: line, vehicle: vehicle, scroll: scroll),
  ),
);

class _LineSpeed extends StatefulWidget {
  const _LineSpeed({
    required this.line,
    required this.vehicle,
    required this.scroll,
  });
  final String line;
  final Vehicle? vehicle;
  final ScrollController scroll;

  @override
  State<_LineSpeed> createState() => _LineSpeedState();
}

class _LineSpeedState extends State<_LineSpeed> {
  Future<List<DayStats>>? _days$;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final api = Deps.of(context).api;
    _days$ ??= api.city.stats
        ? api.storedDays()
        : Future.value(const <DayStats>[]); // no GPS history: nothing to ask
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final v = widget.vehicle;
    return ListView(
      controller: widget.scroll,
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Row(
          children: [
            LineBadge(widget.line, big: true),
            const SizedBox(width: 12),
            Expanded(
              child: SectionHeading(
                context.l10n.lineSpeedTitle,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        if (v != null) ..._ahead(t, v),
        FutureBuilder<List<DayStats>>(
          future: _days$,
          builder: (context, snap) {
            if (snap.hasError)
              return Padding(
                padding: const EdgeInsets.only(top: 20),
                child: LiveStatus.text(
                  context.l10n.lineSpeedDaysFailed,
                  style: TextStyle(color: t.muted),
                ),
              );
            final days = snap.data;
            if (days == null)
              return Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: LiveStatus.loading(label: context.l10n.lineLoading),
                ),
              );
            return _history(t, days);
          },
        ),
      ],
    );
  }

  // The typical speed of the next 2 km, 200 m a bar, with the bus's speed now as a line across.
  List<Widget> _ahead(Tones t, Vehicle v) {
    final steps = (v.pathSpeeds ?? const <double?>[]).take(10).toList();
    if (steps.isEmpty)
      return [
        const SizedBox(height: 16),
        Text(context.l10n.lineSpeedNoAhead, style: TextStyle(color: t.muted)),
      ];
    final now = (v.speed ?? 0) * 3.6;
    final top = [
      now,
      for (final s in steps) (s ?? 0) * 3.6,
    ].fold(10.0, (m, x) => x > m ? x : m);
    const h = 90.0;
    final l = context.l10n;
    final known = [
      for (final s in steps)
        if (s != null) (s * 3.6).round(),
    ];
    final minAhead = known.isEmpty ? 0 : known.reduce((a, b) => a < b ? a : b);
    final maxAhead = known.isEmpty ? 0 : known.reduce((a, b) => a > b ? a : b);
    final aheadRows = [
      for (var i = 0; i < steps.length; i++)
        [
          '${i * 200}–${(i + 1) * 200} m',
          steps[i] == null ? '–' : '${(steps[i]! * 3.6).round()} km/h',
        ],
    ];
    return [
      const SizedBox(height: 16),
      SectionHeading(
        l.lineSpeedNext2km,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
      ),
      Text(
        l.lineSpeedAheadHint(now.round()),
        style: TextStyle(fontSize: 13, color: t.muted),
      ),
      const SizedBox(height: 8),
      AccessibleChartFrame(
        tableKey: const ValueKey('lineSpeedAheadTableBtn'),
        summary: l.chartSummaryNext2km(now.round(), minAhead, maxAhead),
        columns: [l.chartColSegment, l.chartColSpeed],
        rows: aheadRows,
        child: SizedBox(
          height: h + 18,
          child: Stack(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final s in steps)
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            s == null ? '–' : '${(s * 3.6).round()}',
                            style: TextStyle(fontSize: 11, color: t.muted),
                          ),
                          Container(
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            height: s == null
                                ? 2
                                : 2 + (h - 16) * s * 3.6 / top,
                            decoration: BoxDecoration(
                              color: t.chartBar,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              if (v.speed != null)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 2 + (h - 16) * now / top,
                  child: Container(
                    height: 2,
                    color: now < top * .4 ? t.late : t.ink,
                  ),
                ),
            ],
          ),
        ),
      ),
    ];
  }

  Widget _history(Tones t, List<DayStats> days) {
    final line = widget.line;
    final per = [
      for (final d in days)
        if (d.byLine.where((l) => l.line == line && l.timeS > 600).firstOrNull
            case final l?)
          (date: d.date, kmh: l.distM / l.timeS * 3.6, l: l),
    ];
    if (per.isEmpty) {
      final text = Deps.of(context).api.city.stats
          ? context.l10n.lineSpeedNoData
          : context.l10n.lineSpeedNoStats;
      return Padding(
        padding: const EdgeInsets.only(top: 20),
        child: Text(text, style: TextStyle(color: t.muted)),
      );
    }
    double? pooled(bool weekend) {
      var dist = 0.0, time = 0.0;
      for (final p in per) {
        if (isWeekend(p.date) != weekend) continue;
        dist += p.l.distM;
        time += p.l.timeS;
      }
      return time > 0 ? dist / time * 3.6 : null;
    }

    final wd = pooled(false), we = pooled(true);
    final latest = days.last;
    final ranked = ranking(latest, 1000);
    final all = [...ranked.slow, ...ranked.fast.reversed];
    final place = all.indexWhere((r) => r.line == line);
    final top = per.fold(1.0, (m, p) => p.kmh > m ? p.kmh : m);
    final low = per.map((p) => p.kmh).reduce((a, b) => a < b ? a : b);
    final l = context.l10n;
    final historyRows = [
      for (final p in per)
        [
          _label(p.date),
          isWeekend(p.date) ? l.lineSpeedWeekend : l.lineSpeedWeekday,
          '${_dec(p.kmh)} km/h',
        ],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        SectionHeading(
          l.lineSpeedLastDays(per.length),
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            if (wd != null) _tile(t, _dec(wd), l.lineSpeedKmhWeekdays),
            if (wd != null && we != null) const SizedBox(width: 8),
            if (we != null) _tile(t, _dec(we), l.lineSpeedKmhWeekends),
          ],
        ),
        if (place >= 0) ...[
          const SizedBox(height: 8),
          Text(
            l.lineSpeedRank(place + 1, all.length),
            style: TextStyle(fontSize: 13, color: t.muted),
          ),
        ],
        const SizedBox(height: 12),
        AccessibleChartFrame(
          tableKey: const ValueKey('lineSpeedHistoryTableBtn'),
          summary: l.chartSummaryDailyHistory(per.length, _dec(low), _dec(top)),
          columns: [l.chartColDate, l.chartColDayType, l.chartColSpeed],
          rows: historyRows,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 110,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final p in per)
                      Expanded(
                        child: Tooltip(
                          message: l.lineSpeedDayKmh(p.date, _dec(p.kmh)),
                          child: PatternBar(
                            margin: const EdgeInsets.symmetric(horizontal: 1),
                            height: 4 + 100 * p.kmh / top,
                            color: isWeekend(p.date) ? t.late : t.onTime,
                            hatched: isWeekend(p.date),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Text(
                    _label(per.first.date),
                    style: TextStyle(fontSize: 11, color: t.muted),
                  ),
                  const Spacer(),
                  Text(
                    _label(per.last.date),
                    style: TextStyle(fontSize: 11, color: t.muted),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PatternSwatch(color: t.onTime),
                      const SizedBox(width: 5),
                      Text(
                        l.lineSpeedWeekday,
                        style: TextStyle(fontSize: 12, color: t.muted),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PatternSwatch(color: t.late, hatched: true),
                      const SizedBox(width: 5),
                      Text(
                        l.lineSpeedWeekend,
                        style: TextStyle(fontSize: 12, color: t.muted),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          l.lineSpeedFooter(cityAgency(Deps.of(context).store.city, l)),
          style: TextStyle(fontSize: 12, color: t.muted),
        ),
      ],
    );
  }

  String _label(String iso) {
    final d = DateTime.tryParse(iso);
    return d == null ? iso : '${_days[d.weekday - 1]} ${d.day}/${d.month}';
  }

  Widget _tile(Tones t, String big, String label) => Expanded(
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            big,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
          Text(label, style: TextStyle(fontSize: 12, color: t.muted)),
        ],
      ),
    ),
  );
}
