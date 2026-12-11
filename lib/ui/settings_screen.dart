// «Ρυθμίσεις» in the menu: theme, walking time to the home stop, live cards, how the map reads, and
// «Διαγραφή όλων των δεδομένων».

import 'package:flutter/material.dart';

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

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = Deps.of(context).store;
    final t = context.tones;
    final l = context.l10n;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), children: [
          Text(l.settingsTheme, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<ThemeMode>(
              segments: [
                ButtonSegment(value: ThemeMode.system, label: Text(l.settingsThemeSystem)),
                ButtonSegment(value: ThemeMode.light, label: Text(l.settingsThemeLight)),
                ButtonSegment(value: ThemeMode.dark, label: Text(l.settingsThemeDark)),
              ],
              selected: {store.theme},
              onSelectionChanged: (s) => store.setTheme(s.first),
            ),
          ),
          const SizedBox(height: 20),
          // The app's language: the device's, or one chosen here (also the globe on the welcome).
          Row(children: [
            const Icon(Icons.language, size: 20),
            const SizedBox(width: 8),
            Text(l.settingsLanguage, style: const TextStyle(fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              key: const ValueKey('settingsLanguage'),
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: '', label: Text(l.settingsLanguageSystem)),
                ButtonSegment(value: 'el', label: Text(l.languageGreek)),
                ButtonSegment(value: 'en', label: Text(l.languageEnglish)),
              ],
              selected: {store.localeCode ?? ''},
              onSelectionChanged: (s) => store.setLocaleCode(s.first.isEmpty ? null : s.first),
            ),
          ),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(child: Text(l.settingsWalk, style: const TextStyle(fontWeight: FontWeight.w600))),
            IconButton(tooltip: l.commonLess, onPressed: () => store.setWalkMin(store.walkMin - 1), icon: const Icon(Icons.remove)),
            Text(l.minutesShort(store.walkMin), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            IconButton(tooltip: l.commonMore, onPressed: () => store.setWalkMin(store.walkMin + 1), icon: const Icon(Icons.add)),
          ]),
          Text(l.settingsWalkNote, style: TextStyle(fontSize: 13, color: t.muted)),
          const SizedBox(height: 20),
          // UX v2 7A/7C: the planner's timed trips as rows or on one time axis.
          Text(l.settingsPlanView, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: false, icon: const Icon(Icons.view_agenda_outlined), label: Text(l.plannerAsList)),
                ButtonSegment(value: true, icon: const Icon(Icons.view_timeline_outlined), label: Text(l.plannerAsTimeline)),
              ],
              selected: {store.planTimeline},
              onSelectionChanged: (s) => store.setPlanTimeline(s.first),
            ),
          ),
          const SizedBox(height: 6),
          Text(l.settingsPlanViewNote, style: TextStyle(fontSize: 13, color: t.muted)),
          const SizedBox(height: 12),
          // #59: the city's map on the phone; its size, or when it comes.
          ValueListenableBuilder<int>(
            valueListenable: offlineMapChanged,
            builder: (context, _, _) => FutureBuilder<int?>(
              future: offlineMapBytes(store.city),
              builder: (context, size) => SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.map_outlined),
                title: Text(l.settingsOfflineMap),
                subtitle: store.offlineMap
                    ? Text(size.data == null ? l.settingsOfflineMapWait : l.settingsOfflineMapSize((size.data! / 1e6).round()))
                    : null,
                value: store.offlineMap,
                onChanged: (v) {
                  store.setOfflineMap(v);
                  syncOfflineMap(store.city, enabled: v); // off: deleted now; on: downloads if on Wi-Fi
                },
              ),
            ),
          ),
          // Live cards come with stop alerts; the nudge reads the Athens «Σπίτι»: Athens only.
          if (store.city.alerts)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.lock_clock_outlined),
              title: Text(l.settingsLiveCard),
              subtitle: Text(l.settingsLiveCardBody),
              value: store.liveDefault,
              onChanged: store.setLiveDefault,
            ),
          if (store.city == City.athens)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.nightlight_outlined),
              title: Text(l.settingsLastBus),
              subtitle: Text(l.settingsLastBusBody),
              value: store.lastBusNudge,
              // The store listener moves the alarm (AlertService.init). On: ask for notifications first.
              onChanged: (on) async {
                if (on && !await AlertService.ensurePermissions(context)) return;
                store.setLastBusNudge(on);
              },
            ),
          Divider(color: t.rule),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.help_outline),
            title: Text(l.settingsMapHelp),
            subtitle: Text(l.settingsMapHelpBody),
            onTap: () => showMapHelp(context),
          ),
          Divider(color: t.rule),
          ListTile(
            contentPadding: EdgeInsets.zero,
            iconColor: Theme.of(context).colorScheme.error,
            textColor: Theme.of(context).colorScheme.error,
            leading: const Icon(Icons.delete_forever_outlined),
            title: Text(l.settingsDeleteAll),
            subtitle: Text(l.settingsDeleteAllBody),
            onTap: () => _deleteAll(context),
          ),
        ]),
      ),
    );
  }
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
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.l10n.commonCancel)),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Theme.of(c).colorScheme.error, foregroundColor: Theme.of(c).colorScheme.onError),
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
  } catch (_) {/* no plugins (tests) */}
  await d.store.reset();
  try {
    await AlertService.keepPush(pushLeft);
  } catch (_) {}
  await clearAllWidgets(); // the home-screen widgets too, whichever city's stop one shows
  try {
    await AlertService.forgetAll(d.store);
  } catch (_) {/* no notification plugins (tests): nothing runs */}
  cancelOfflinePack(); // a run in progress would write the timetables back
  await d.api.clearCache();
  await deleteOfflineMaps(); // the city maps too (#59)
  navKey.currentState?.popUntil((r) => r.isFirst);
  showWelcome.value = true;
}
