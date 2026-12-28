import 'package:flutter/material.dart';

import '../core/city.dart';
import '../core/stats.dart';
import '../data/api.dart';
import '../l10n/l10n.dart';
import 'theme.dart';
import 'widgets.dart';

/// The share of the line's scheduled runs that were not seen, weekdays and weekends apart (Athens only: the
/// one city planned from a daily timetable). The backend's central file, else the same count from the day
/// files. A run not seen may only have lost its GPS, so it is never called cancelled.
class LineReliability extends StatefulWidget {
  const LineReliability({super.key, required this.line});
  final String line;

  @override
  State<LineReliability> createState() => _LineReliabilityState();
}

class _LineReliabilityState extends State<LineReliability> {
  Future<LineReliabilityData?>? _future;
  Api? _api;

  static Future<LineReliabilityData?> _load(Api api, String line) async {
    if (api.city != City.athens) return null;
    final Map<String, LineReliabilityData> file;
    try {
      file = await api.reliability();
    } catch (_) {
      return lineReliability(await api.storedDays(), line);
    }
    return file[line];
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final api = Deps.of(context).api;
    if (identical(api, _api)) return;
    _api = api;
    _future = _load(api, widget.line);
  }

  @override
  void didUpdateWidget(LineReliability oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.line != widget.line) _future = _load(_api!, widget.line);
  }

  // "2026-11-29" → "29/11".
  static String _dayMonth(String date) =>
      '${date.substring(8, 10)}/${date.substring(5, 7)}';

  static String _share(ReliabilityPart p) =>
      '${(100 * p.missed / p.measured).round()}% (${p.missed}/${p.measured})';

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<LineReliabilityData?>(
      future: _future,
      builder: (context, snap) {
        // While another line loads, the snapshot still holds the last line's figures.
        if (snap.connectionState != ConnectionState.done) {
          return const SizedBox.shrink();
        }
        final t = context.tones;
        final l = context.l10n;
        if (snap.hasError) {
          return Text(
            l.lineReliabilityUnavailable,
            style: TextStyle(fontSize: 11, color: t.muted),
          );
        }
        final data = snap.data, window = data?.window;
        final parts = [
          if (data?.weekday case final p?)
            '${l.lineReliabilityWeekdays} ${_share(p)}',
          if (data?.weekend case final p?)
            '${l.lineReliabilityWeekend} ${_share(p)}',
        ];
        if (parts.isEmpty || window == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  text: l.lineReliabilityLabel,
                  style: TextStyle(fontWeight: FontWeight.w600, color: t.ink),
                  children: [
                    TextSpan(
                      text: ' ${parts.join(' · ')}',
                      style: TextStyle(
                        fontWeight: FontWeight.w400,
                        color: t.muted,
                      ),
                    ),
                  ],
                ),
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 2),
              Text(
                l.lineReliabilityNote(
                  _dayMonth(window.from),
                  _dayMonth(window.to),
                  window.usedDays,
                ),
                style: TextStyle(fontSize: 11, color: t.muted),
              ),
            ],
          ),
        );
      },
    );
  }
}
