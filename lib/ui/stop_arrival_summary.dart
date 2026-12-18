import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../data/stop_board.dart';
import '../l10n/l10n.dart';
import 'theme.dart';
import 'widgets.dart';

/// The same board under a stop name on both home tabs and the saved stops page.
class StopArrivalSummary extends StatefulWidget {
  const StopArrivalSummary({
    super.key,
    required this.name,
    required this.lat,
    required this.lon,
    required this.lines,
    this.stopId,
  });
  final String name;
  final double lat, lon;
  final List<String> lines;
  final String? stopId;
  @override
  State<StopArrivalSummary> createState() => _StopArrivalSummaryState();
}

class _StopArrivalSummaryState extends State<StopArrivalSummary> {
  StopBoard? _board;
  Timer? _timer;
  StopBoard? _loadingBoard;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncBoard();
    _timer ??= Timer.periodic(const Duration(seconds: 30), (_) => _load());
  }

  @override
  void didUpdateWidget(StopArrivalSummary oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncBoard();
  }

  void _syncBoard() {
    final hub = Deps.of(context).live, board = _board;
    if (board == null ||
        !identical(board.hub, hub) ||
        board.name != widget.name ||
        board.lat != widget.lat ||
        board.lon != widget.lon ||
        board.stopId != widget.stopId ||
        !listEquals(board.selected, widget.lines)) {
      _board = StopBoard(
        hub,
        name: widget.name,
        lat: widget.lat,
        lon: widget.lon,
        selected: List.of(widget.lines),
        stopId: widget.stopId,
      );
      _load();
    }
  }

  Future<void> _load() async {
    final board = _board!;
    if (identical(_loadingBoard, board)) return;
    _loadingBoard = board;
    try {
      await board.load();
    } catch (_) {
      /* no data: retain any valid schedule */
    } finally {
      if (identical(_loadingBoard, board)) _loadingBoard = null;
    }
    if (mounted && identical(_board, board)) setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final board = _board!,
        d = Deps.of(context),
        t = context.tones,
        l = context.l10n;
    return ListenableBuilder(
      listenable: Listenable.merge([d.live, d.api.net]),
      builder: (context, _) {
        final live = groupArrivals(board.arrivals);
        // A direction with a live vehicle keeps its live row. Schedule rows cover the remaining directions.
        final planned = board.planned.where(
          (p) => !live.any(
            (g) =>
                g.$1.line == p.line && headsignTo(g.$1.headsign).to == p.head,
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (board.code case final code?) StopCode(code),
            if (board.offline)
              Text(l.widgetsOffline, style: Ds.meta.copyWith(color: t.muted)),
            for (final g in live)
              ArrivalRow(first: g.$1, then: g.$2, minutesOnly: true),
            if (!board.offline)
              for (final line in board.offlineLines)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    LineBadge(line),
                    const SizedBox(width: 8),
                    Text(l.stopArrivalsStale, style: Ds.meta.copyWith(color: t.muted)),
                  ]),
                ),
            for (final p in planned.take(4))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    LineBadge(p.line),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '→ ${titleCase(p.head)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Ds.meta,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(Icons.schedule, size: 15, color: t.muted),
                    const SizedBox(width: 4),
                    Text(
                      '${clockIn(p.etas.first)} · ${l.stopArrivalsSchedule}',
                      style: Ds.meta.copyWith(color: t.muted),
                    ),
                  ],
                ),
              ),
            if (live.isEmpty && planned.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  !board.loaded
                      ? l.stopArrivalsLoading
                      : board.schedules.isEmpty
                      ? l.stopArrivalsUnknown
                      : l.stopArrivalsEmpty,
                  style: Ds.meta.copyWith(color: t.muted),
                ),
              ),
          ],
        );
      },
    );
  }
}

class StopCode extends StatelessWidget {
  const StopCode(this.code, {super.key});
  final String code;
  @override
  Widget build(BuildContext context) => Semantics(
    label: context.l10n.stopArrivalsCode(code.split('').join(' ')),
    excludeSemantics: true,
    child: Text(
      context.l10n.stopArrivalsCode(code),
      style: Ds.meta.copyWith(color: context.tones.muted),
    ),
  );
}
