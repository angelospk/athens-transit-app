// «Ρυθμίσεις» in the menu, in five groups (#27): Εμφάνιση και γλώσσα (theme, language), Μετακινήσεις (walk to
// the home stop, how the planner shows its trips), Χάρτης (the map without network, how it reads), Ειδοποιήσεις
// (live cards, the last-bus nudge; gone in a city without stop alerts) and Δεδομένα («Διαγραφή όλων»).

import 'package:flutter/material.dart';

import '../background/disruption_push.dart';
import '../background/service.dart';
import '../background/widget.dart' show clearAllWidgets;
import '../core/city.dart';
import '../data/offline_map.dart';
import '../data/offline_pack.dart';
import '../l10n/l10n.dart';
import 'help.dart';
import 'map_sel.dart';
import 'theme.dart';
import 'welcome.dart';
import 'widgets.dart';
import 'widget_config_sheet.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final deps = Deps.of(context);
    final store = deps.store;
    final disruptions = deps.disruptions;
    final t = context.tones;
    final l = context.l10n;
    final error = Theme.of(context).colorScheme.error;
    Widget sub(String s) => Text(s, style: Ds.meta.copyWith(color: t.muted));
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Ds.gutter, 8, Ds.gutter, 24),
          children: [
            ..._group(
              t,
              l.settingsGroupLook,
              const ValueKey('settingsGroupLook'),
              first: true,
              [
                _SideBySide(
                  title: l.settingsTheme,
                  control: _segments<ThemeMode>(
                    t,
                    key: const ValueKey('settingsTheme'),
                    items: [
                      (ThemeMode.system, l.settingsThemeSystem),
                      (ThemeMode.light, l.settingsThemeLight),
                      (ThemeMode.dark, l.settingsThemeDark),
                    ],
                    selected: store.theme,
                    onChanged: store.setTheme,
                  ),
                ),
                // The app's language: the device's, or one chosen here (also the globe on the welcome).
                _SideBySide(
                  title: l.settingsLanguage,
                  control: _segments<String>(
                    t,
                    key: const ValueKey('settingsLanguage'),
                    items: [
                      ('', l.settingsLanguageSystem),
                      ('el', l.languageGreek),
                      ('en', l.languageEnglish),
                    ],
                    selected: store.localeCode ?? '',
                    onChanged: (v) => store.setLocaleCode(v.isEmpty ? null : v),
                  ),
                ),
              ],
            ),
            ..._group(
              t,
              l.settingsGroupTrips,
              const ValueKey('settingsGroupTrips'),
              [
                Padding(
                  key: const ValueKey('settingsWalk'),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: ResponsiveLabelValueRow(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    stackedSpacing: 8,
                    minHorizontalWidth: 300,
                    label: _texts(t, l.settingsWalk, l.settingsWalkNote),
                    value: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: l.commonLess,
                          color: t.accent,
                          onPressed: () => store.setWalkMin(store.walkMin - 1),
                          icon: const Icon(Icons.remove),
                        ),
                        ScaledMinWidthBox(
                          minWidth: 30,
                          referenceFontSize: 18,
                          child: Text(
                            l.minutesShort(store.walkMin),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              fontFeatures: Ds.tabular,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: l.commonMore,
                          color: t.accent,
                          onPressed: () => store.setWalkMin(store.walkMin + 1),
                          icon: const Icon(Icons.add),
                        ),
                      ],
                    ),
                  ),
                ),
                // UX v2 7A/7C: the planner's timed trips as rows or on one time axis. Under its note, full width.
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _texts(t, l.settingsPlanView, l.settingsPlanViewNote),
                      const SizedBox(height: 10),
                      _segments<bool>(
                        t,
                        key: const ValueKey('settingsPlanView'),
                        items: [
                          (false, l.plannerAsList),
                          (true, l.plannerAsTimeline),
                        ],
                        selected: store.planTimeline,
                        onChanged: store.setPlanTimeline,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            ..._group(
              t,
              l.settingsGroupMap,
              const ValueKey('settingsGroupMap'),
              [
                // #59: the city's map on the phone; its size, or when it comes.
                ValueListenableBuilder<int>(
                  valueListenable: offlineMapChanged,
                  builder: (context, _, _) => FutureBuilder<int?>(
                    future: offlineMapBytes(store.city),
                    builder: (context, size) => _switch(
                      t,
                      key: const ValueKey('settingsOfflineMap'),
                      title: l.settingsOfflineMap,
                      subtitle: store.offlineMap
                          ? (size.data == null
                                ? l.settingsOfflineMapWait
                                : l.settingsOfflineMapSize(
                                    (size.data! / 1e6).round(),
                                  ))
                          : null,
                      value: store.offlineMap,
                      onChanged: (v) {
                        store.setOfflineMap(v);
                        syncOfflineMap(
                          store.city,
                          enabled: v,
                        ); // off: deleted now; on: downloads if on Wi-Fi
                      },
                    ),
                  ),
                ),
                ListTile(
                  key: const ValueKey('settingsMapHelp'),
                  contentPadding: EdgeInsets.zero,
                  minVerticalPadding: 12,
                  iconColor: t.muted,
                  title: Text(l.settingsMapHelp, style: Ds.bodyStrong),
                  subtitle: sub(l.settingsMapHelpBody),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => showMapHelp(context),
                ),
              ],
            ),
            // Live cards come with stop alerts; the nudge reads the Athens «Σπίτι»: Athens only.
            ..._group(
              t,
              l.settingsGroupAlerts,
              const ValueKey('settingsGroupAlerts'),
              [
                if (store.city.alerts)
                  _switch(
                    t,
                    key: const ValueKey('settingsLiveCard'),
                    title: l.settingsLiveCard,
                    subtitle: l.settingsLiveCardBody,
                    value: store.liveDefault,
                    onChanged: store.setLiveDefault,
                  ),
                if (store.city == City.athens && disruptions != null)
                  ValueListenableBuilder<DisruptionStatus>(
                    valueListenable: disruptions,
                    builder: (context, status, _) => _switch(
                      t,
                      key: const ValueKey('settingsLineDisruptions'),
                      title: l.settingsLineDisruptions,
                      subtitle: switch (status) {
                        DisruptionStatus.waitingForLines =>
                          l.settingsLineDisruptionsNoLines,
                        DisruptionStatus.activeLimited =>
                          l.settingsLineDisruptionsLimited(
                            DisruptionPush.lineLimit,
                          ),
                        DisruptionStatus.pending =>
                          l.settingsLineDisruptionsPending,
                        DisruptionStatus.rejected =>
                          l.settingsLineDisruptionsRejected,
                        DisruptionStatus.permissionDenied =>
                          l.settingsLineDisruptionsPermission,
                        DisruptionStatus.removing =>
                          l.settingsLineDisruptionsRemoving,
                        _ => l.settingsLineDisruptionsBody,
                      },
                      value: disruptions.enabled,
                      onChanged: status == DisruptionStatus.syncing
                          ? null
                          : disruptions.setEnabled,
                    ),
                  ),
                if (store.city == City.athens)
                  _switch(
                    t,
                    key: const ValueKey('settingsLastBus'),
                    title: l.settingsLastBus,
                    subtitle: l.settingsLastBusBody,
                    value: store.lastBusNudge,
                    // The store listener moves the alarm (AlertService.init). On: ask for notifications first.
                    onChanged: (on) async {
                      if (on &&
                          !await AlertService.ensurePermissions(context)) {
                        return;
                      }
                      store.setLastBusNudge(on);
                    },
                  ),
              ],
            ),
            ..._group(
              t,
              l.settingsGroupData,
              const ValueKey('settingsGroupData'),
              [
                widgetPlaceTile(context, store),
                ListTile(
                  key: const ValueKey('settingsDeleteAll'),
                  contentPadding: EdgeInsets.zero,
                  minVerticalPadding: 12,
                  iconColor: error,
                  title: Text(
                    l.settingsDeleteAll,
                    style: Ds.bodyStrong.copyWith(color: error),
                  ),
                  subtitle: sub(l.settingsDeleteAllBody),
                  trailing: const Icon(Icons.delete_outline),
                  onTap: () => _deleteAll(context),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// A group: its header, then one card with a rule between the rows. No rows: no group.
List<Widget> _group(
  Tones t,
  String title,
  Key key,
  List<Widget> rows, {
  bool first = false,
}) => [
  if (rows.isNotEmpty) ...[
    Padding(
      padding: EdgeInsets.fromLTRB(4, first ? 4 : 20, 4, 8),
      child: SectionHeading(title),
    ),
    Container(
      key: key,
      decoration: Ds.card(t),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      // The rows' ink above the card's fill.
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            for (final (i, row) in rows.indexed) ...[
              if (i > 0) Divider(height: 1, color: t.rule),
              row,
            ],
          ],
        ),
      ),
    ),
  ],
];

Widget _texts(Tones t, String title, String? note) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Text(title, style: Ds.bodyStrong),
    if (note != null)
      Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Text(note, style: Ds.meta.copyWith(color: t.muted)),
      ),
  ],
);

Widget _switch(
  Tones t, {
  required Key key,
  required String title,
  String? subtitle,
  required bool value,
  required ValueChanged<bool>? onChanged,
}) => SwitchListTile(
  key: key,
  contentPadding: EdgeInsets.zero,
  minVerticalPadding: 12,
  activeTrackColor: t.accent,
  activeThumbColor: t.onAccent,
  title: Text(title, style: Ds.bodyStrong),
  subtitle: subtitle == null
      ? null
      : Text(subtitle, style: Ds.meta.copyWith(color: t.muted)),
  value: value,
  onChanged: onChanged,
);

// A segmented choice on the surface; the chosen one in the accent wash with an accent edge.
Widget _segments<T>(
  Tones t, {
  required Key key,
  required List<(T, String)> items,
  required T selected,
  required ValueChanged<T> onChanged,
}) => SegmentedButton<T>(
  key: key,
  showSelectedIcon: false,
  style: ButtonStyle(
    backgroundColor: WidgetStatePropertyAll(t.surface),
    foregroundColor: WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.selected) ? t.accent : t.muted,
    ),
    textStyle: const WidgetStatePropertyAll(
      TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
    ),
    padding: const WidgetStatePropertyAll(EdgeInsets.all(2)),
    side: const WidgetStatePropertyAll(BorderSide.none),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(Ds.rMd - 2)),
    ),
  ),
  segments: [
    for (final (value, label) in items)
      ButtonSegment(
        value: value,
        // The full width of the segment, its own height: the 48 dp touch area around it stays outside the
        // clipped shape.
        label: Align(
          heightFactor: 1,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
            decoration: value == selected
                ? BoxDecoration(
                    color: t.accentSoft,
                    border: Border.all(color: t.accent),
                    borderRadius: BorderRadius.circular(Ds.rSm),
                  )
                : null,
            child: Text(label, textAlign: TextAlign.center),
          ),
        ),
      ),
  ],
  selected: {selected},
  onSelectionChanged: (s) => onChanged(s.first),
);

// The title, and the control beside it when both fit; else the control under it.
class _SideBySide extends StatelessWidget {
  const _SideBySide({required this.title, required this.control});

  final String title;
  final Widget control;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: OverflowBar(
      alignment: MainAxisAlignment.spaceBetween,
      spacing: 8,
      overflowSpacing: 10,
      children: [
        Text(title, style: Ds.bodyStrong),
        control,
      ],
    ),
  );
}

// Asks first. Then: every saved choice, the rules and their alarms, our notifications and the saved
// network answers go, and the welcome opens as on a new install.
Future<void> _deleteAll(BuildContext context) async {
  final d = Deps.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(c.l10n.settingsDeleteAllTitle),
      content: Text(c.l10n.settingsDeleteAllWarning),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: Text(c.l10n.commonCancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(c).colorScheme.error,
            foregroundColor: Theme.of(c).colorScheme.onError,
          ),
          onPressed: () => Navigator.pop(c, true),
          child: Text(c.l10n.commonDelete),
        ),
      ],
    ),
  );
  if (ok != true) return;
  // iPhone: the push server's alerts first, while their ids are still saved (#37).
  var pushLeft = const <String>[];
  try {
    pushLeft = await AlertService.forgetPush();
  } catch (_) {
    /* no plugins (tests) */
  }
  if (d.disruptions case final push?) {
    await push.reset();
  } else {
    await d.store.reset();
  }
  try {
    await AlertService.keepPush(pushLeft);
  } catch (_) {}
  await clearAllWidgets(); // the home-screen widgets too, whichever city's stop one shows
  try {
    await AlertService.forgetAll(d.store);
  } catch (_) {
    /* no notification plugins (tests): nothing runs */
  }
  cancelOfflinePack(); // a run in progress would write the timetables back
  await d.api.clearCache();
  await deleteOfflineMaps(); // the city maps too (#59)
  navKey.currentState?.popUntil((r) => r.isFirst);
  showWelcome.value = true;
}
