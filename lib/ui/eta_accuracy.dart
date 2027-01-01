// The «Ακρίβεια των αφίξεων» section under «Τάσεις», as the web's EtaAccuracy.svelte.

import 'package:flutter/material.dart';

import '../core/eta_accuracy.dart';
import '../core/server_status.dart';
import '../l10n/l10n.dart';
import 'theme.dart';
import 'widgets.dart';

class EtaAccuracySection extends StatelessWidget {
  const EtaAccuracySection(this.a, {super.key});

  final EtaAccuracy a;

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    final muted = TextStyle(fontSize: 13, color: t.muted);

    String range(String label) =>
        label == '0-5′' ? l.statsAccuracyUpTo5 : label.replaceFirst('-', '–');

    Widget row(String label, String err, String within, TextStyle style) => Row(
      children: [
        Expanded(child: Text(label, style: style)),
        Expanded(
          child: Text(err, textAlign: TextAlign.right, style: style),
        ),
        Expanded(
          child: Text(within, textAlign: TextAlign.right, style: style),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 32),
        SectionHeading(
          l.statsAccuracyTitle,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
        ),
        const SizedBox(height: 6),
        Text(
          l.statsAccuracyRead(
            expiryDayMonth(a.from),
            expiryDayMonth(a.to),
            a.measured,
            a.stops.round(),
          ),
          style: muted,
        ),
        const SizedBox(height: 8),
        ExcludeSemantics(
          child: row(
            l.statsAccuracyColIn,
            l.statsAccuracyColUsually,
            l.statsAccuracyColWithin,
            TextStyle(fontSize: 12, color: t.muted),
          ),
        ),
        for (final b in a.buckets)
          Semantics(
            container: true,
            label: l.statsAccuracySaid(
              range(b.label),
              fmtErr(b.medianS, l.localeName),
              (100 * b.within120).round(),
            ),
            child: ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: row(
                  range(b.label),
                  '±${fmtErr(b.medianS, l.localeName)}',
                  '${(100 * b.within120).round()}%',
                  const TextStyle(fontSize: 14, fontFeatures: Ds.tabular),
                ),
              ),
            ),
          ),
        const SizedBox(height: 8),
        Text(
          l.statsAccuracyNote(a.unseenPct),
          style: TextStyle(fontSize: 12, color: t.muted),
        ),
      ],
    );
  }
}
