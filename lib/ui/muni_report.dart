// «Κάτι δεν ισχύει;» on a municipal line or stop (#120), as the web's MuniReport.svelte: what the panel showed
// is filled in, the user picks what went wrong and may add details. It goes to the feedback endpoint
// (feedback.dart) as one text, marked [Δημοτικά], for a person to check the timetable.

import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../core/athens_time.dart';
import '../core/muni.dart';
import '../data/diag.dart';
import '../data/feedback.dart';
import '../l10n/l10n.dart';
import 'about.dart' show deviceLine;
import 'theme.dart';
import 'widgets.dart';

/// A line a report can be about, with the times the panel showed for it (always in Greek: a person reads them).
typedef MuniReportItem = ({MuniTable table, MuniLine line, List<String> shown});

/// [text] is what the report says, whatever the app's language.
enum MuniReportKind {
  noShow('Δεν πέρασε'),
  otherTime('Πέρασε άλλη ώρα'),
  wrongRoute('Άλλη διαδρομή ή στάση'),
  discontinued('Δεν κυκλοφορεί πια'),
  other('Άλλο');

  const MuniReportKind(this.text);
  final String text;
}

/// The next [n] departures of [line] per stop they are timed at, as the report shows them.
List<String> muniShown(MuniLine line, MuniClock clock, {int n = 3}) {
  final el = lookupAppLocalizations(greek);
  return [
    for (final d in nextByStop(line, clock, n: n))
      '${d.approx ? '≈ ' : ''}${d.times.join(' · ')}${d.at == null ? '' : el.muniFromStop(d.at!)}',
  ];
}

String _two(int n) => n.toString().padLeft(2, '0');

/// What a person needs to check the report against the municipality's page: the web's reportText.
String muniReportText(
  MuniReportItem item, {
  required String? stop,
  required DateTime at, // UTC
  required MuniReportKind kind,
  required String details,
}) {
  final (:table, :line, :shown) = item;
  final w = athensWall(at);
  final s = [
    '[Δημοτικά] ${table.municipality} · γραμμή ${line.ref ?? line.name}',
    if (stop != null) 'Στάση: $stop',
    'Ώρες που έδειξε: ${shown.isEmpty ? '—' : shown.join(', ')}',
    'Πότε: ${athensDay(at)} ${_two(w.hour)}:${_two(w.minute)}',
    'Ωράριο: ${table.valid ?? 'χωρίς ημερομηνία'}, ελέγχθηκε ${table.checked}, πηγή ${table.source}',
    'Πρόβλημα: ${kind.text}',
    if (details.trim().isNotEmpty) details.trim(),
  ].join('\n');
  // A longer one is not sent at all; the details are last, so they are what gets cut.
  return s.length > maxText ? s.substring(0, maxText) : s;
}

/// The link under a panel's timetable.
class MuniReportLink extends StatelessWidget {
  const MuniReportLink({super.key, required this.items, this.stop});
  final List<MuniReportItem> items;
  final String? stop;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton(
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        foregroundColor: context.tones.muted,
      ),
      onPressed: () {
        final deps = Deps.of(context);
        showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          showDragHandle: true,
          // What the panel shows now: the sheet keeps it while the panel moves on.
          builder: (_) => _MuniReportForm(
            deps: deps,
            items: items,
            stop: stop,
            at: DateTime.now().toUtc(),
          ),
        );
      },
      child: Text(
        context.l10n.muniReportLink,
        style: const TextStyle(decoration: TextDecoration.underline),
      ),
    ),
  );
}

enum _Status { edit, sending, done, failed }

class _MuniReportForm extends StatefulWidget {
  const _MuniReportForm({
    required this.deps,
    required this.items,
    required this.stop,
    required this.at,
  });
  final Deps deps;
  final List<MuniReportItem> items;
  final String? stop;
  final DateTime at;

  @override
  State<_MuniReportForm> createState() => _MuniReportFormState();
}

class _MuniReportFormState extends State<_MuniReportForm> {
  final _details = TextEditingController();
  var _pick = 0;
  MuniReportKind? _kind;
  var _status = _Status.edit;

  bool get _busy => _status == _Status.sending;
  bool get _canSend =>
      _kind != null &&
      !_busy &&
      (_kind != MuniReportKind.other || canSendFeedback(_details.text));

  @override
  void initState() {
    super.initState();
    _details.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!_canSend) return;
    setState(() => _status = _Status.sending);
    final mq = MediaQuery.of(context);
    var ok = false;
    try {
      final info = await PackageInfo.fromPlatform();
      final r = await widget.deps.api.sendReport(
        feedbackPayload(
          text: muniReportText(
            widget.items[_pick],
            stop: widget.stop,
            at: widget.at,
            kind: _kind!,
            details: _details.text,
          ),
          version: '${info.version}+${info.buildNumber}',
          page: 'app/${widget.deps.store.city.id}/muni',
          ua: deviceLine(
            Platform.operatingSystem,
            Platform.operatingSystemVersion,
            mq.size,
            mq.devicePixelRatio,
          ),
          diag: diag.snapshot(),
        ),
      );
      ok = r.ok;
    } catch (e) {
      diag.error(e);
    }
    if (mounted) setState(() => _status = ok ? _Status.done : _Status.failed);
  }

  String _label(AppLocalizations l, MuniReportKind k) => switch (k) {
    MuniReportKind.noShow => l.muniReportNoShow,
    MuniReportKind.otherTime => l.muniReportOtherTime,
    MuniReportKind.wrongRoute => l.muniReportWrongRoute,
    MuniReportKind.discontinued => l.muniReportDiscontinued,
    MuniReportKind.other => l.muniReportOther,
  };

  static String _lineName(MuniLine l) =>
      l.ref == null ? l.name : '${l.ref} · ${l.name}';

  Widget _row(String label, Widget value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 92,
          child: Text(label, style: TextStyle(color: context.tones.muted)),
        ),
        Expanded(child: value),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    final item = widget.items[_pick];
    final w = athensWall(widget.at);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l.muniReportLink,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          if (_status == _Status.done) ...[
            Semantics(
              liveRegion: true,
              child: Text(
                l.muniReportThanks,
                style: const TextStyle(fontSize: 15),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l.commonClose),
            ),
          ] else ...[
            _row(
              l.muniReportMunicipality,
              Text(item.table.municipality.replaceFirst(RegExp('^Δήμος '), '')),
            ),
            _row(
              l.muniReportLine,
              widget.items.length == 1
                  ? Text(_lineName(item.line))
                  : DropdownButton<int>(
                      key: const ValueKey('muniReportLine'),
                      value: _pick,
                      isExpanded: true,
                      isDense: true,
                      onChanged: _busy
                          ? null
                          : (i) => setState(() => _pick = i!),
                      items: [
                        for (final (i, it) in widget.items.indexed)
                          DropdownMenuItem(
                            value: i,
                            child: Text(
                              _lineName(it.line),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                    ),
            ),
            if (widget.stop != null) _row(l.muniReportStop, Text(widget.stop!)),
            _row(
              l.muniReportShown,
              Text(
                item.shown.isEmpty
                    ? l.muniReportNoneShown
                    : item.shown.join('\n'),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              l.muniReportWhat,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              children: [
                for (final k in MuniReportKind.values)
                  ChoiceChip(
                    label: Text(_label(l, k)),
                    selected: _kind == k,
                    onSelected: _busy ? null : (_) => setState(() => _kind = k),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _details,
              readOnly: _busy,
              minLines: 3,
              maxLines: 6,
              maxLength: maxText - 400,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: _kind == MuniReportKind.other
                    ? l.muniReportDetails
                    : l.muniReportDetailsOptional,
                hintText: l.muniReportHint,
                hintMaxLines: 3,
                alignLabelWithHint: true,
                counterText: '',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l.muniReportNote(
                '${_two(w.day)}/${_two(w.month)}/${w.year}, ${_two(w.hour)}:${_two(w.minute)}',
              ),
              style: TextStyle(fontSize: 12, color: t.muted),
            ),
            if (_status == _Status.failed)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    l.muniReportFailed,
                    style: TextStyle(fontSize: 13, color: t.problemFg),
                  ),
                ),
              ),
            const SizedBox(height: 10),
            FilledButton(
              key: const ValueKey('muniReportSend'),
              onPressed: _canSend ? _send : null,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(46),
              ),
              child: Text(_busy ? l.aboutFeedbackSending : l.aboutFeedbackSend),
            ),
          ],
        ],
      ),
    );
  }
}
