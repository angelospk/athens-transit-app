// Service alerts today screen: powered by `/v2/alerts`, putting disruptions affecting the
// user's favourite lines/stops first, with concise impact labels and 1-tap expansion.

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/alerts.dart';
import '../l10n/l10n.dart';
import 'motion_fx.dart' show motionOff;
import 'theme.dart';
import 'widgets.dart';

class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key});

  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  Future<AlertsData>? _future;
  final _expanded = <String>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= Deps.of(context).api.alerts();
  }

  void _reload() {
    setState(() {
      _future = Deps.of(context).api.alerts();
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = Deps.of(context);
    final t = context.tones;
    final l = context.l10n;
    return FutureBuilder<AlertsData>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [SkeletonBoard(rows: 4, label: l.stopArrivalsLoading)],
          );
        }
        if (snap.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.cloud_off_outlined, size: 36, color: t.muted),
                  const SizedBox(height: 12),
                  LiveStatus.text(
                    l.alertsError,
                    textAlign: TextAlign.center,
                    style: Ds.bodyStrong.copyWith(color: t.muted),
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    key: const ValueKey('alerts-retry'),
                    onPressed: _reload,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: Text(l.commonRetry),
                  ),
                ],
              ),
            ),
          );
        }
        final data = snap.data;
        final favLines = {
          ...d.store.myLines,
          for (final f in d.store.favs) ...f.lines,
        };
        final favStops = {
          for (final f in d.store.favs)
            if (f.stopId != null && f.stopId!.isNotEmpty) f.stopId!,
        };
        final nowS = d.live.nowS;
        final sorted = sortAlertsForUser(
          (data?.alerts ?? const <ServiceAlert>[])
              .where((a) => a.isActiveAt(nowS))
              .toList(),
          favLines: favLines,
          favStops: favStops,
        );
        if (sorted.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.check_circle_outline, size: 36, color: t.onTime),
                  const SizedBox(height: 12),
                  LiveStatus.text(
                    l.alertsEmpty,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, color: t.muted),
                  ),
                ],
              ),
            ),
          );
        }
        final yours = sorted
            .where((a) => a.affects(favLines: favLines, favStops: favStops))
            .toList();
        final rest = sorted
            .where((a) => !a.affects(favLines: favLines, favStops: favStops))
            .toList();

        Widget header(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
          child: SectionHeading(
            text,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: t.muted,
            ),
          ),
        );

        Widget card(ServiceAlert a, {required bool mine}) => _AlertCard(
          key: ValueKey('alert-${a.id}'),
          alert: a,
          mine: mine,
          expanded: _expanded.contains(a.id),
          onToggle: () => setState(() {
            if (!_expanded.remove(a.id)) _expanded.add(a.id);
          }),
        );

        return RefreshIndicator(
          onRefresh: () async {
            _reload();
            await _future?.catchError(
              (_) => (alerts: const <ServiceAlert>[], updatedAt: null),
            );
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              if (yours.isNotEmpty) ...[
                header(l.alertsYourLines),
                for (final a in yours) card(a, mine: true),
              ],
              if (rest.isNotEmpty) ...[
                if (yours.isNotEmpty) header(l.alertsAll),
                for (final a in rest) card(a, mine: false),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _AlertCard extends StatelessWidget {
  const _AlertCard({
    super.key,
    required this.alert,
    required this.mine,
    required this.expanded,
    required this.onToggle,
  });

  final ServiceAlert alert;
  final bool mine;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    final (label, bg, fg) = switch (alert.impact) {
      AlertImpact.strike => (l.alertsImpactStrike, t.problemBg, t.problemFg),
      AlertImpact.stopSkipped => (l.alertsImpactStopSkipped, t.surface, t.late),
      AlertImpact.diversion => (l.alertsImpactDiversion, t.surface, t.late),
      AlertImpact.general => (l.alertsImpactGeneral, t.surface, t.muted),
    };
    final dateText = _formatDateRange(alert, l);
    final lines = alert.bareLines;
    final uri = alert.safeUri;

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(Ds.rPill),
                      border: Border.all(color: fg),
                    ),
                    child: Text(
                      label,
                      style: Ds.note.copyWith(color: fg, fontSize: 11.5),
                    ),
                  ),
                  if (dateText != null)
                    Text(
                      dateText,
                      style: Ds.meta.copyWith(color: t.muted, fontSize: 12),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              expanded ? Icons.expand_less : Icons.expand_more,
              size: 20,
              color: t.muted,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          alert.title,
          maxLines: expanded ? null : 2,
          overflow: expanded ? TextOverflow.visible : TextOverflow.ellipsis,
          style: Ds.bodyStrong.copyWith(height: 1.3),
        ),
        if (lines.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final line in lines.take(expanded ? lines.length : 5))
                LineBadge(line),
              if (!expanded && lines.length > 5)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 6,
                    horizontal: 2,
                  ),
                  child: Text(
                    '+${lines.length - 5}',
                    style: Ds.meta.copyWith(color: t.muted),
                  ),
                ),
            ],
          ),
        ],
        if (expanded) ...[
          const SizedBox(height: 10),
          if (alert.impact == AlertImpact.diversion)
            Padding(
              key: ValueKey('alert-diversion-note-${alert.id}'),
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                context.l10n.localeName == 'en'
                    ? 'The map shows the normal route: OASA does not provide diversion geometry.'
                    : 'Ο χάρτης δείχνει την κανονική διαδρομή: ο ΟΑΣΑ δεν δίνει γεωμετρία εκτροπής.',
                style: Ds.meta.copyWith(color: t.muted, fontSize: 12.5),
              ),
            ),
          if (uri != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                ),
                onPressed: () async {
                  try {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                        SnackBar(content: Text(l.noticeOpenFailed)),
                      );
                    }
                  }
                },
                icon: const Icon(Icons.open_in_new, size: 16),
                label: Text(l.alertsOpenNotice),
              ),
            ),
        ],
      ],
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: t.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Ds.rLg),
          side: BorderSide(
            color: mine ? t.accent : t.rule,
            width: mine ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: AccessibleTap(
          expanded: expanded,
          onTap: onToggle,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: motionOff(context)
                ? body
                : AnimatedSize(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: body,
                  ),
          ),
        ),
      ),
    );
  }

  String? _formatDateRange(ServiceAlert a, AppLocalizations l) {
    if (a.from != null && a.until != null) {
      return a.from == a.until ? a.from! : l.alertsPeriod(a.from!, a.until!);
    }
    if (a.from != null) return a.from!;
    if (a.until != null) return a.until!;
    if (a.published > 0)
      return dataClock(
        a.published,
        DateTime.now().millisecondsSinceEpoch ~/ 1000,
      );
    return null;
  }
}
