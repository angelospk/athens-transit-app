// Active service notices on a line or stop card, as the web's DisruptionRows.svelte:
// one short row each (impact label, affected lines, date range) that expands to the full
// title, the diversion note and the official HTTPS notice link.

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/alerts.dart';
import '../l10n/l10n.dart';
import 'motion_fx.dart' show motionOff;
import 'theme.dart';
import 'widgets.dart';

class DisruptionRows extends StatefulWidget {
  const DisruptionRows({
    super.key,
    required this.alerts,
    this.lines = const [],
  });

  final List<ServiceAlert> alerts;

  /// The card's lines; a stop card names which of them each notice is about.
  final List<String> lines;

  @override
  State<DisruptionRows> createState() => _DisruptionRowsState();
}

class _DisruptionRowsState extends State<DisruptionRows> {
  final _open = <String>{};

  static String _dm(String? d) {
    if (d == null || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(d)) return '';
    return '${int.parse(d.substring(8, 10))}/${int.parse(d.substring(5, 7))}';
  }

  static String _when(ServiceAlert a) {
    final from = _dm(a.from), until = _dm(a.until);
    if (from.isEmpty) return until;
    if (until.isEmpty) return from;
    return from == until ? from : '$from–$until';
  }

  static String _label(AlertImpact impact, AppLocalizations l) =>
      switch (impact) {
        AlertImpact.strike => l.alertsImpactStrike,
        AlertImpact.stopSkipped => l.alertsImpactStopSkipped,
        AlertImpact.diversion => l.alertsImpactDiversion,
        AlertImpact.general => l.alertsImpactGeneral,
      };

  @override
  Widget build(BuildContext context) {
    if (widget.alerts.isEmpty) return const SizedBox.shrink();
    final t = context.tones;
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final a in widget.alerts)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: _row(context, a, t, l),
          ),
      ],
    );
  }

  Widget _row(
    BuildContext context,
    ServiceAlert a,
    Tones t,
    AppLocalizations l,
  ) {
    final open = _open.contains(a.id);
    final impact = a.impact;
    final which = alertLinesIn(a, widget.lines).join(', ');
    final when = _when(a);
    final uri = a.safeUri;

    final summary = [
      _label(impact, l),
      if (which.isNotEmpty) which,
      if (when.isNotEmpty) '· $when',
    ].join(' ');

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.warning_amber_outlined, size: 18, color: t.late),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                summary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Ds.meta.copyWith(
                  color: t.ink,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              open ? Icons.expand_less : Icons.expand_more,
              size: 20,
              color: t.muted,
            ),
          ],
        ),
        if (open) ...[
          const SizedBox(height: 6),
          Text(
            a.title,
            key: ValueKey('alert-title-${a.id}'),
            style: Ds.meta.copyWith(color: t.ink, fontSize: 13, height: 1.3),
          ),
          if (impact == AlertImpact.diversion)
            Padding(
              key: ValueKey('alert-diversion-note-${a.id}'),
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                l.alertsDiversionNote,
                style: Ds.meta.copyWith(color: t.muted, fontSize: 12.5),
              ),
            ),
          if (uri != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: ValueKey('alert-open-${a.id}'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                ),
                onPressed: () async {
                  var opened = false;
                  try {
                    opened = await launchUrl(
                      uri,
                      mode: LaunchMode.externalApplication,
                    );
                  } catch (_) {}
                  if (!opened && context.mounted) {
                    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                      SnackBar(content: Text(l.noticeOpenFailed)),
                    );
                  }
                },
                icon: const Icon(Icons.open_in_new, size: 16),
                label: Text(l.alertsOpenNotice),
              ),
            ),
        ],
      ],
    );

    return Material(
      key: ValueKey('alert-row-${a.id}'),
      color: t.surface,
      borderRadius: BorderRadius.circular(Ds.rSm),
      clipBehavior: Clip.antiAlias,
      child: AccessibleTap(
        expanded: open,
        onTap: () =>
            setState(() => open ? _open.remove(a.id) : _open.add(a.id)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
          child: motionOff(context)
              ? body
              : AnimatedSize(
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: body,
                ),
        ),
      ),
    );
  }
}
