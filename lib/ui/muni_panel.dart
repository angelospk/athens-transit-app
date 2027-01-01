// «Δημοτικά» on the map's sheet: a municipal line, or a stop of one. The times are the municipality's
// timetable, timed at a terminus (`at`), never at each stop: a row says where a time leaves from, and the
// sheet says the times are scheduled, not live.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/muni.dart';
import '../data/api.dart';
import '../l10n/l10n.dart';
import 'map_sel.dart';
import 'muni_report.dart';
import 'stop_screen.dart' show StopPlannerActions;
import 'theme.dart';
import 'widgets.dart';

const muniHex = '#8C7FA6'; // as the web's municipal pill and routes
const _muniColor = Color(
  0xFF6C5E8A,
); // >= 4.5:1 with white text (WCAG 2.2 SC 1.4.3)

class MuniBadge extends StatelessWidget {
  const MuniBadge(this.ref, {super.key});
  final String? ref;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 48),
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
    decoration: BoxDecoration(
      color: _muniColor,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      ref ?? context.l10n.muniBadge,
      textAlign: TextAlign.center,
      style: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w700,
        fontSize: 15,
      ),
    ),
  );
}

/// «08:50 · 10:50 από Πολύδροσο», «≈ 08:40 · 09:00» for a frequency.
String muniTimesText(({String? at, bool approx, List<String> times}) d) =>
    '${d.approx ? '≈ ' : ''}${d.times.join(' · ')}${d.at == null ? '' : l10n.muniFromStop(d.at!)}';

/// The next departures of a card's timetable lines, now in Athens; with two refs each row names its own.
List<String> muniNextRows(MuniCard c, MuniClock clock, {int n = 3}) => [
  for (final l in c.lines)
    for (final d in nextByStop(l, clock, n: n))
      '${c.lines.length > 1 && l.ref != null ? '${l.ref}: ' : ''}${muniTimesText(d)}',
];

String _date(String ymd) => ymd.split('-').reversed.map(int.parse).join('/');

// The shared state of both panels: the municipal data, and a clock that moves the next times on.
mixin _MuniLoad<T extends StatefulWidget> on State<T> {
  MuniData? muni;
  bool loaded = false;
  Timer? _tick;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_tick != null) return;
    _tick = Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
    Deps.of(context).api
        .muni()
        .then((m) => muni = m, onError: (_) => null)
        .whenComplete(() {
          if (mounted) setState(() => loaded = true);
        })
        .ignore();
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  MuniClock get clock => muniClock(DateTime.now().toUtc());
}

// Back and close on one row; the title under them at full width.
Widget _head(BuildContext context, String kind, Widget title) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    const Row(children: [BackSel(), Spacer(), CloseSel()]),
    Text(
      kind,
      style: TextStyle(
        fontSize: 13,
        color: context.tones.muted,
        fontWeight: FontWeight.w500,
      ),
    ),
    const SizedBox(height: 4),
    title,
  ],
);

Widget _scheduled(BuildContext context) => Padding(
  padding: const EdgeInsets.only(top: 6, bottom: 4),
  child: Row(
    children: [
      Icon(Icons.schedule, size: 16, color: context.tones.muted),
      const SizedBox(width: 6),
      Text(
        context.l10n.muniScheduled,
        style: TextStyle(fontSize: 13, color: context.tones.muted),
      ),
    ],
  ),
);

Widget _note(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 6),
  child: Text(text, style: TextStyle(fontSize: 13, color: context.tones.muted)),
);

Widget _link(String label, String url) => Align(
  alignment: Alignment.centerLeft,
  child: TextButton(
    style: TextButton.styleFrom(padding: EdgeInsets.zero),
    onPressed: () =>
        launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
    child: Text('$label ›'),
  ),
);

class MuniPanel extends StatefulWidget {
  const MuniPanel({super.key, required this.card, required this.scroll});
  final MuniCard card;
  final ScrollController scroll;

  @override
  State<MuniPanel> createState() => _MuniPanelState();
}

class _MuniPanelState extends State<MuniPanel> with _MuniLoad {
  @override
  Widget build(BuildContext context) {
    final c = widget.card;
    final table = c.table;
    final rows = muniNextRows(c, clock);
    final page = c.routes.map((r) => r.timetableUrl).nonNulls.firstOrNull;
    return ListView(
      controller: widget.scroll,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        const SheetHandle(),
        _head(
          context,
          context.l10n.muniLine(c.municipality),
          Row(
            children: [
              MuniBadge(c.ref),
              const SizedBox(width: 10),
              Expanded(
                child: SectionHeading(
                  c.name,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        _scheduled(context),
        if (table == null) ...[
          _note(context, context.l10n.muniNoTimetable),
          if (page != null) _link(context.l10n.muniTimetableLink, page),
        ] else ...[
          const SizedBox(height: 8),
          SectionHeading(
            context.l10n.muniNextDepartures,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          if (rows.isEmpty) _note(context, context.l10n.muniNoMoreToday),
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(r, style: const TextStyle(fontSize: 16)),
            ),
          if (rows.any((r) => r.contains('≈')))
            _note(context, context.l10n.muniApproxNote),
          for (final l in c.lines)
            if (l.note != null) _note(context, l.note!),
          const SizedBox(height: 8),
          _note(
            context,
            context.l10n.muniTimetableChecked(
              table.municipality,
              _date(table.checked),
            ),
          ),
          if (isWebLink(table.source))
            _link(context.l10n.muniPageLink, table.source),
          if (c.lines.isNotEmpty)
            MuniReportLink(
              items: [
                for (final l in c.lines)
                  (table: table, line: l, shown: muniShown(l, clock)),
              ],
            ),
        ],
        const SizedBox(height: 8),
        Text(
          context.l10n.muniRouteSource(
            muni?.data.attribution ?? '© OpenStreetMap contributors (ODbL)',
          ),
          style: TextStyle(fontSize: 11, color: context.tones.muted),
        ),
      ],
    );
  }
}

class MuniStopPanel extends StatefulWidget {
  const MuniStopPanel({
    super.key,
    required this.id,
    required this.stop,
    required this.scroll,
  });
  final String id;
  final MuniStop stop;
  final ScrollController scroll;

  @override
  State<MuniStopPanel> createState() => _MuniStopPanelState();
}

class _MuniStopPanelState extends State<MuniStopPanel> with _MuniLoad {
  @override
  Widget build(BuildContext context) {
    final cards = muni == null
        ? const <MuniCard>[]
        : cardsAtStop(muni!.cards, widget.id);
    final now = clock;
    // The lines through this stop that have a checked timetable, with the two departures each row shows.
    final here = {
      for (final r in muni?.data.routes ?? const <MuniRoute>[])
        if (r.stops.contains(widget.id)) r.id,
    };
    final report = <MuniReportItem>[
      for (final c in cards)
        if (c.table case final table?)
          for (final l in c.lines)
            if (l.routes.any(here.contains))
              (table: table, line: l, shown: muniShown(l, now, n: 2)),
    ];
    return ListView(
      controller: widget.scroll,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        const SheetHandle(),
        _head(
          context,
          context.l10n.muniStopKicker,
          SectionHeading(
            widget.stop.name ?? context.l10n.mapSelStop,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          ),
        ),
        StopPlannerActions(
          name: widget.stop.name ?? context.l10n.mapSelStop,
          at: (widget.stop.lat, widget.stop.lon),
          lines: [for (final card in cards) card.ref ?? card.name],
        ),
        _scheduled(context),
        if (!loaded)
          Padding(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: LiveStatus.loading(label: context.l10n.lineLoading),
            ),
          )
        else if (cards.isEmpty)
          LiveStatus(child: _note(context, context.l10n.muniLinesFailed))
        else ...[
          for (final c in cards)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: MuniBadge(c.ref),
              title: Text(c.name, maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                c.table == null
                    ? context.l10n.muniNoCheckedTimetable
                    : switch (muniNextRows(c, now, n: 2)) {
                        [] => context.l10n.muniNoMoreTodayShort,
                        final rows => rows.join('\n'),
                      },
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => mapSel.value = MuniSel(c),
            ),
          _note(context, context.l10n.muniTimesFromStart),
          if (report.isNotEmpty)
            MuniReportLink(
              items: report,
              stop: widget.stop.name ?? context.l10n.mapSelStop,
            ),
        ],
      ],
    );
  }
}
