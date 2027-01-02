import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../core/eta.dart';
import '../core/models.dart';
import '../data/stop_board.dart';
import '../l10n/l10n.dart';
import 'active_poll.dart';
import 'stop_screen.dart' show StopRef;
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
    this.knownLines = const [],
  });
  final String name;
  final double lat, lon;
  final List<String> lines, knownLines;
  final String? stopId;
  @override
  State<StopArrivalSummary> createState() => _StopArrivalSummaryState();
}

class _StopArrivalSummaryState extends State<StopArrivalSummary>
    with WidgetsBindingObserver, ActivePollMixin {
  StopBoard? _board;
  Timer? _timer;
  Timer? _tickTimer;
  StopBoard? _loadingBoard;

  void _startTimer() {
    if (!pollActive) return;
    _timer ??= Timer.periodic(const Duration(seconds: 30), (_) {
      if (pollActive) _load();
    });
    _tickTimer ??= Timer.periodic(const Duration(seconds: 15), (_) {
      final board = _board;
      if (mounted &&
          pollActive &&
          board != null &&
          (board.offline || board.server?.fromCache == true)) {
        setState(() {});
      }
    });
  }

  @override
  void onPollPause() {
    _timer?.cancel();
    _timer = null;
    _tickTimer?.cancel();
    _tickTimer = null;
  }

  @override
  void onPollResume() {
    _startTimer();
    if (_board != null) _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncBoard();
    _startTimer();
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
        !listEquals(board.selected, widget.lines) ||
        !listEquals(board.knownLines, widget.knownLines)) {
      _board = StopBoard(
        hub,
        name: widget.name,
        lat: widget.lat,
        lon: widget.lon,
        selected: List.of(widget.lines),
        knownLines: List.of(widget.knownLines),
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
      await board.load(
        onUpdate: () {
          if (mounted && identical(_board, board)) setState(() {});
        },
      );
    } catch (_) {
      /* no data: retain any valid schedule */
    } finally {
      if (identical(_loadingBoard, board)) _loadingBoard = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _tickTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final board = _board!,
        d = Deps.of(context),
        t = context.tones,
        l = context.l10n;
    return ListenableBuilder(
      listenable: Listenable.merge([
        d.live.listenableForLines(board.lines),
        d.api.net,
      ]),
      builder: (context, _) {
        final arrivals = board.displayArrivals;
        final nowS = d.live.nowS;
        bool isStale(Arrival a) =>
            a.estimate ||
            !d.api.net.value ||
            (a.positionAt > 0 && nowS - a.positionAt > freshGpsAgeS);
        final live = groupArrivals(arrivals);
        final planned = board.plannedAfter(arrivals).take(4).toList();
        final offlineLines = board.offlineLines;
        final quiet = board.offline
            ? <String>[]
            : board.lines
                  .where(
                    (line) =>
                        !live.any((g) => g.$1.line == line) &&
                        !planned.any((p) => p.line == line) &&
                        !offlineLines.contains(line),
                  )
                  .toList();
        final stop = StopRef(
          name: board.name,
          lat: board.lat,
          lon: board.lon,
          lines: board.lines,
          stopId: board.resolvedStopId,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (board.offline || board.server?.fromCache == true)
              Text(
                (!d.api.net.value || board.server?.fromCache == true) &&
                        board.dataAt != null
                    ? netBarText(l, board.dataAt, d.live.nowS)
                    : l.widgetsOffline,
                style: Ds.meta.copyWith(color: t.muted),
              ),
            for (final g in live)
              ArrivalRow(
                first: g.$1,
                then: g.$2,
                estimate: isStale(g.$1),
                minutesOnly: true,
              ),
            if (!board.offline)
              for (final line in offlineLines)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      LineButton(line, stop: stop),
                      const SizedBox(width: 8),
                      Text(
                        l.stopArrivalsStale,
                        style: Ds.meta.copyWith(color: t.muted),
                      ),
                    ],
                  ),
                ),
            for (final p in planned)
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
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            EtaChip(
                              '~${mins(p.etas.first)}',
                              tier: EtaTier.estimate,
                            ),
                            const SizedBox(width: 6),
                            EtaChip(
                              clockIn(p.etas.first),
                              tier: EtaTier.scheduled,
                            ),
                          ],
                        ),
                        if (p.etas.length > 1)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              l.widgetsThen(
                                p.etas
                                    .skip(1)
                                    .take(2)
                                    .map((e) => '~${mins(e)}')
                                    .join(', '),
                              ),
                              style: TextStyle(fontSize: 12, color: t.muted),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            if (live.isEmpty && planned.isEmpty)
              !board.loaded
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: SkeletonBoard(
                        rows: 2,
                        label: l.stopArrivalsLoading,
                      ),
                    )
                  : Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        board.hasLiveCoverage
                            ? l.stopNoBus
                            : l.stopArrivalsUnknown,
                        style: Ds.meta.copyWith(color: t.muted),
                      ),
                    ),
            if (quiet.isNotEmpty) StopLineLinks(stop: stop, lines: quiet),
          ],
        );
      },
    );
  }
}

class StopLineLinks extends StatelessWidget {
  const StopLineLinks({super.key, required this.stop, required this.lines});
  final StopRef stop;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final statics = Deps.of(context).live.statics;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final line in lines)
            LineButton(
              line,
              stop: stop,
              variants: _variantsAt(statics[line], stop.stopId),
            ),
        ],
      ),
    );
  }
}

Set<String>? _variantsAt(LineStatic? st, String? id) {
  if (st == null || id == null) return null;
  final variants = {
    for (final e in st.variants.entries)
      if (e.value.stops.contains(id)) e.key,
  };
  return variants.isEmpty ? null : variants;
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
