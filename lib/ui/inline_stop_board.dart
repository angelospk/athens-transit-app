// The board a trip step opens in place: the lines that pass the stop and their next minutes, asked again
// every 30 s while it is open, and a link to the stop's own card. It is not the route replaced by the stop:
// the steps stay on screen. The rows are StopArrivalSummary's, so a stop reads the same here, on the home
// tabs and on its page (lib/ui/stop_arrival_summary.dart, data/stop_board.dart).
import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import 'stop_arrival_summary.dart';
import 'theme.dart';

class InlineStopBoard extends StatelessWidget {
  const InlineStopBoard({
    super.key,
    required this.name,
    required this.lat,
    required this.lon,
    required this.lines,
    this.stopId,
    required this.onCard,
  });

  final String name;
  final double lat, lon;
  final List<String> lines; // the lines that pass here: the route's first, then the rest
  final String? stopId;
  final VoidCallback onCard; // the full stop card, as a step tap opened it before

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    return Container(
      key: const ValueKey('routeInlineBoard'),
      margin: const EdgeInsets.only(top: 2, bottom: 6, right: 4),
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
      // The same ground as a station's own step: a block under the step, not a card inside a card.
      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(Ds.rMd)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(l.stopNextArrivals, style: Ds.note.copyWith(color: t.ink))),
              TextButton(
                key: const ValueKey('routeInlineBoardCard'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 36),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: onCard,
                child: Text(l.stopCardLink, style: Ds.note.copyWith(color: t.accent)),
              ),
            ],
          ),
          StopArrivalSummary(name: name, lat: lat, lon: lon, lines: lines, stopId: stopId),
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(l.stopPollNote, style: Ds.meta.copyWith(fontSize: 11.5, color: t.muted)),
          ),
        ],
      ),
    );
  }
}
