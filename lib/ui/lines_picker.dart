// "Ποιες γραμμές σε νοιάζουν εδώ;" — chips, at most maxLines lines across the app.

import 'package:flutter/material.dart';

import '../data/store.dart';
import '../l10n/l10n.dart';
import 'widgets.dart';

Future<Set<String>?> pickLines(
  BuildContext context,
  List<String> lines,
  Set<String> initial,
) {
  return showModalBottomSheet<Set<String>>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * .85,
    ),
    builder: (context) => _Picker(lines: lines, initial: initial),
  );
}

class _Picker extends StatefulWidget {
  const _Picker({required this.lines, required this.initial});
  final List<String> lines;
  final Set<String> initial;
  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  late final sel = {...widget.initial};

  @override
  Widget build(BuildContext context) {
    final store = Deps.of(context).store;
    final others = store.myLines.where((l) => !widget.lines.contains(l)).length;
    final room = maxLines - others;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l10n.addStopWhichLines,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 4),
          Text(
            context.l10n.linesPickerMax(maxLines),
            style: const TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 12),
          Flexible(
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final l in widget.lines)
                    FilterChip(
                      label: Text(
                        l,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      selected: sel.contains(l),
                      onSelected: !sel.contains(l) && sel.length >= room
                          ? null
                          : (on) => setState(() {
                              if (!on) {
                                sel.remove(l);
                              } else if (sel.length < room) {
                                sel.add(l);
                              }
                            }),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            style: fullWidthButtonStyle(minHeight: 48),
            onPressed: () => Navigator.pop(context, sel),
            child: Text(context.l10n.commonSave),
          ),
        ],
      ),
    );
  }
}
