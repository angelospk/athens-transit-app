import 'package:flutter/material.dart';

import '../core/stats.dart';
import '../l10n/l10n.dart';
import 'theme.dart';
import 'widgets.dart';

/// The share of scheduled runs not seen in the last 28 complete OASA daily files.
class LineReliability extends StatefulWidget {
  const LineReliability({super.key, required this.line});
  final String line;

  @override
  State<LineReliability> createState() => _LineReliabilityState();
}

class _LineReliabilityState extends State<LineReliability> {
  Future<LineReliabilityData>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final api = Deps.of(context).api;
    if (!api.city.stats) return;
    _future ??= api.storedDays().then(
      (days) =>
          lineReliability(days, widget.line, citybus: api.city.code != null),
    );
  }

  @override
  void didUpdateWidget(LineReliability oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.line != widget.line) _future = null;
  }

  @override
  Widget build(BuildContext context) {
    final api = Deps.of(context).api;
    if (!api.city.stats) return const SizedBox.shrink();
    return FutureBuilder<LineReliabilityData>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) {
          return Text(
            l.lineReliabilityUnavailable,
            style: TextStyle(fontSize: 11, color: context.tones.muted),
          );
        }
        final data = snap.data;
        if (data == null || (data.weekday == null && data.weekend == null))
          return const SizedBox.shrink();
        final t = context.tones;
        final l = context.l10n;
        String pct(ReliabilityPart p) =>
            '${(100 * p.missed / p.measured).round()}%';
        String count(ReliabilityPart p) => '${p.missed}/${p.measured}';
        return Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 4),
          child: Wrap(
            spacing: 10,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                l.lineReliabilityLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: t.ink,
                ),
              ),
              if (data.weekday case final p?)
                Text(
                  '${l.lineReliabilityWeekdays} ${pct(p)} (${count(p)})',
                  style: TextStyle(fontSize: 12, color: t.muted),
                ),
              if (data.weekend case final p?)
                Text(
                  '${l.lineReliabilityWeekend} ${pct(p)} (${count(p)})',
                  style: TextStyle(fontSize: 12, color: t.muted),
                ),
              SizedBox(
                width: double.infinity,
                child: Text(
                  l.lineReliabilityNote,
                  style: TextStyle(fontSize: 11, color: t.muted),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
