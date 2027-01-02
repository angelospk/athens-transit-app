// The menu from the left (docs/DESIGN-home.md): every page that is not the map. Each opens over the
// map with a back arrow. «Διαδρομή» is here too: the planner had its own tab before.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/city.dart';
import '../background/widget.dart';
import '../core/models.dart';
import '../core/nearby.dart';
import '../core/server_status.dart';
import '../data/api.dart';
import '../data/store.dart';
import '../l10n/l10n.dart';
import 'about.dart';
import 'alerts_screen.dart';
import 'map_sel.dart';
import 'planner_screen.dart' show askPlace;
import 'rules_screen.dart';
import 'search.dart' show openSearchAfterCitySwitch;
import 'settings_screen.dart';
import 'stats_screen.dart';
import 'theme.dart';
import 'welcome.dart';
import 'widgets.dart';

class AppMenu extends StatelessWidget {
  const AppMenu({super.key});

  @override
  Widget build(BuildContext context) {
    final store = Deps.of(context).store;
    final city = store.city;
    final l = context.l10n;
    void go(String title, Widget page) {
      Scaffold.of(context).closeDrawer();
      openPage(title, page);
    }

    // [missing]: what the city lacks for this row (UX v2, 6A + 6B). The row stays in its place, faded, with «όχι
    // ακόμη στο Ηράκλειο» under it, and opens a page that says what is missing and why.
    Widget item(
      IconData icon,
      String label,
      VoidCallback onTap, {
      String? missing,
    }) {
      final t = context.tones;
      return ListTile(
        minTileHeight: 52,
        leading: Icon(icon, color: missing == null ? null : t.muted),
        title: Text(
          label,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: missing == null ? null : t.muted,
          ),
        ),
        subtitle: missing == null
            ? null
            : Text(
                l.menuNotYet(cityInName(city, l)),
                style: TextStyle(fontSize: 12.5, color: t.muted),
              ),
        onTap: missing == null
            ? onTap
            : () => go(label, MissingPage(reason: missing)),
      );
    }

    final noLive = city.service == Service.timetable ? l.menuMissingLive : null;
    return Drawer(
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: SectionHeading(
                l.appName,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ListTile(
              minTileHeight: 52,
              leading: const Icon(Icons.location_city_outlined),
              title: Text(
                l.menuCity,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(city.localName),
              onTap: () {
                Scaffold.of(context).closeDrawer();
                pickCity(context);
              },
            ),
            // The same rows in every city, in the same order (UX v2, Harold 2026-12-10). What the backend lacks there is
            // a City flag: the planner (plan), stop alerts and statistics (city.alerts, city.stats); widgets need live
            // arrivals. Service updates read `/v2/alerts`.
            item(Icons.directions, l.menuPlanner, () {
              Scaffold.of(context).closeDrawer();
              showPlanner();
            }, missing: city.plan ? null : l.menuMissingPlanner),
            item(
              Icons.format_list_bulleted,
              l.menuLines,
              () => go(l.menuLines, const LinesScreen()),
            ),
            item(
              Icons.campaign_outlined,
              l.menuUpdates,
              () => go(l.menuUpdatesToday, const AlertsScreen()),
            ),
            item(
              Icons.notifications_outlined,
              l.menuAlerts,
              () => go(l.menuAlerts, const RulesScreen()),
              missing: city.alerts ? null : (noLive ?? l.menuMissingLive),
            ),
            item(
              Icons.place_outlined,
              l.menuPlaces,
              () => go(l.menuPlaces, const PlacesScreen()),
            ),
            // Both Android and iOS have home-screen widgets.
            if (defaultTargetPlatform == TargetPlatform.android ||
                defaultTargetPlatform == TargetPlatform.iOS)
              item(
                Icons.widgets_outlined,
                l.menuWidgets,
                () => go(l.menuWidgets, const WidgetsScreen()),
              ),
            item(Icons.query_stats, l.menuStats, () {
              Scaffold.of(context).closeDrawer();
              navKey.currentState?.push(
                MaterialPageRoute<void>(
                  settings: RouteSettings(name: l.menuStats),
                  builder: (_) => const StatsScreen(), // its own bar, with tabs
                ),
              );
            }, missing: city.stats ? null : (noLive ?? l.menuMissingLive)),
            item(
              Icons.settings_outlined,
              l.menuSettings,
              () => go(l.menuSettings, const SettingsScreen()),
            ),
            item(
              Icons.info_outline,
              l.menuAbout,
              () => go(l.menuAbout, const AboutScreen()),
            ),
            item(Icons.help_outline, l.menuHowItWorks, () {
              Scaffold.of(context).closeDrawer();
              navKey.currentState?.push(
                MaterialPageRoute<void>(
                  settings: RouteSettings(name: l.menuHowItWorks),
                  builder: (c) => WelcomeScreen(
                    onDone: () => Navigator.pop(c),
                  ), // full screen, no bar
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

/// «Πόλη»: the cities the app knows. A pick opens the map of that city (main.dart CityRoot).
/// Athens and Thessaloniki are two big buttons; the 28 citybus.gr cities are a list under them, with a
/// search and a tag when we cannot show their buses live (as the web's picker, NearbyPanel.svelte).
Future<void> pickCity(BuildContext context, {bool reopenSearch = false}) async {
  final store = Deps.of(context).store;
  final c = await showModalBottomSheet<City>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _CityPicker(current: store.city),
  );
  if (c != null && c != store.city) {
    if (reopenSearch) openSearchAfterCitySwitch();
    store.setCity(c);
  }
}

class _CityPicker extends StatefulWidget {
  const _CityPicker({required this.current});
  final City current;
  @override
  State<_CityPicker> createState() => _CityPickerState();
}

class _CityPickerState extends State<_CityPicker> {
  String _q = '';

  Widget _capPills(City city) {
    final t = context.tones;
    final l = context.l10n;
    final caps = cityCapabilities(city);
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final cap in caps)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: cap == CityCapability.timetableOnly
                  ? t.surface
                  : t.accentSoft,
              borderRadius: BorderRadius.circular(Ds.rPill),
              border: Border.all(
                color: cap == CityCapability.timetableOnly ? t.rule : t.outline,
              ),
            ),
            child: Text(
              cityCapabilityLabel(cap, l),
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                height: 1.15,
                color: cap == CityCapability.timetableOnly ? t.muted : t.ink,
              ),
            ),
          ),
      ],
    );
  }

  Widget _main(City city) {
    final t = context.tones;
    final l = context.l10n;
    final on = city == widget.current;
    final hint = city.rail
        ? '${cityAgency(city, l)} · ${l.commonMetro} · ${l.commonTram} · ${l.commonSuburban}'
        : '${cityAgency(city, l)} · ${l.menuCityBuses}';
    return Expanded(
      child: Semantics(
        button: true,
        selected: on,
        child: Material(
          color: on ? t.accentSoft : t.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: on ? t.accent : t.outline,
              width: on ? 2 : 1,
            ),
          ),
          child: AccessibleTap(
            selected: on,
            borderRadius: BorderRadius.circular(14),
            onTap: () => Navigator.pop(context, city),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    cityName(city, l),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    hint,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: t.muted),
                  ),
                  const SizedBox(height: 8),
                  _capPills(city),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    final found = findCities(_q);
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ), // the search stays above the keyboard
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: .75,
        minChildSize: .4,
        maxChildSize: .95,
        builder: (context, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            const SheetHandle(),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
              child: SectionHeading(
                l.menuCity,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (_q.trim().isNotEmpty)
              const SizedBox.shrink()
            else
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _main(City.athens),
                    const SizedBox(width: 10),
                    _main(City.thessaloniki),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
              child: SectionHeading(
                _q.trim().isEmpty ? l.menuCityOthers : l.menuCity,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: t.muted,
                ),
              ),
            ),
            TextField(
              decoration: InputDecoration(
                hintText: l.menuCityFind,
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              textInputAction: TextInputAction.search,
              onChanged: (v) => setState(() => _q = v),
            ),
            const SizedBox(height: 4),
            if (found.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(l.menuCityNone, style: TextStyle(color: t.muted)),
              ),
            for (final city in found)
              DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: t.rule)),
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 4,
                  ),
                  minTileHeight: 48,
                  selected: city == widget.current,
                  title: Text(
                    cityName(city, l),
                    style: const TextStyle(fontSize: 16),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: _capPills(city),
                  ),
                  trailing: city == widget.current
                      ? Icon(Icons.check, size: 20, color: t.accent)
                      : null,
                  onTap: () => Navigator.pop(context, city),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// Every line, with a filter; a tap opens the line on the map.
class LinesScreen extends StatefulWidget {
  const LinesScreen({super.key});
  @override
  State<LinesScreen> createState() => _LinesScreenState();
}

class _LinesScreenState extends State<LinesScreen> {
  Future<List<LineInfo>>? _all;
  String _q = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _all ??= Deps.of(context).api.lines();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    return FutureBuilder<List<LineInfo>>(
      future: _all,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LiveStatus.text(
                  context.l10n.menuLinesError,
                  style: TextStyle(color: t.muted),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () =>
                      setState(() => _all = Deps.of(context).api.lines()),
                  child: Text(context.l10n.commonRetry),
                ),
              ],
            ),
          );
        }
        final all = snap.data;
        if (all == null)
          return Center(
            child: LiveStatus.loading(label: context.l10n.lineLoading),
          );
        final f = fold(_q.trim());
        final shown = f.isEmpty
            ? all
            : all
                  .where(
                    (l) => fold(l.id).startsWith(f) || nameMatches(l.name, _q),
                  )
                  .toList();
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                onChanged: (q) => setState(() => _q = q),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: context.l10n.menuLinesHint,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28),
                  ),
                ),
              ),
            ),
            Expanded(
              child: ListView.separated(
                itemCount: shown.length,
                separatorBuilder: (_, _) => Divider(height: 1, color: t.rule),
                itemBuilder: (context, i) => ListTile(
                  leading: LineBadge(shown[i].id),
                  title: Text(
                    shown[i].name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => showOnMap(LineSel(shown[i].id)),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// A menu row the city has no data for (UX v2, 6A): says what is missing and why, and offers another city.
class MissingPage extends StatelessWidget {
  const MissingPage({super.key, required this.reason});
  final String reason;

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    final city = Deps.of(context).store.city;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      children: [
        Icon(Icons.hourglass_empty, size: 36, color: t.muted),
        const SizedBox(height: 14),
        SectionHeading(
          l.menuMissingTitle(cityInName(city, l)),
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          reason,
          style: TextStyle(fontSize: 15, height: 1.4, color: t.muted),
        ),
        const SizedBox(height: 8),
        Text(
          l.menuMissingMeanwhile,
          style: TextStyle(fontSize: 15, height: 1.4, color: t.muted),
        ),
        const SizedBox(height: 20),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.location_city_outlined, size: 18),
            label: Text(l.menuChangeCity),
            onPressed: () {
              final root = navKey.currentContext;
              Navigator.pop(context);
              if (root != null) pickCity(root);
            },
          ),
        ),
      ],
    );
  }
}

/// «Μέρη»: Σπίτι, Δουλειά and any other named place. They stay on the phone.
class PlacesScreen extends StatelessWidget {
  const PlacesScreen({super.key});

  Future<void> _addOther(BuildContext context) async {
    final added = await showDialog<({String name, String? emoji})>(
      context: context,
      builder: (_) => const _NewPlace(),
    );
    if (added == null || added.name.isEmpty || !context.mounted) return;
    await askPlace(context, added.name, emoji: added.emoji);
  }

  Future<void> _pickEmoji(
    BuildContext context,
    AppStore store,
    SavedPlace p,
  ) async {
    final l = context.l10n;
    final chosen = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionHeading(l.placeEmojiTitle, style: Ds.title),
              const SizedBox(height: 12),
              PlaceEmojiPicker(
                selected: p.displayEmoji,
                onSelect: (e) => Navigator.pop(context, e),
              ),
            ],
          ),
        ),
      ),
    );
    if (chosen != null && chosen != p.emoji) {
      await store.putPlace(p.withEmoji(chosen));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = Deps.of(context).store;
    final t = context.tones;
    final l = context.l10n;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        // Σπίτι and Δουλειά are stored under their Greek names: shown in the app's language.
        String shown(String name) => name == homeName
            ? l.commonHome
            : name == workName
            ? l.commonWork
            : name;
        SavedPlace? inCity(SavedPlace? p) =>
            p != null && Deps.of(context).api.city.containsPlace((p.lat, p.lon))
            ? p
            : null;
        Widget row(String name, IconData icon, SavedPlace? p) => ListTile(
          leading: p == null
              ? Icon(icon)
              : AccessibleTap(
                  key: ValueKey('placeEmoji-${p.name}'),
                  label: '${l.placeEmojiTitle}: ${shown(name)}',
                  excludeSemantics: true,
                  borderRadius: BorderRadius.circular(Ds.rPill),
                  onTap: () => _pickEmoji(context, store, p),
                  child: Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: t.surface,
                      shape: BoxShape.circle,
                      border: Border.all(color: t.rule),
                    ),
                    child: Text(
                      p.displayEmoji,
                      style: const TextStyle(fontSize: 20),
                    ),
                  ),
                ),
          title: Text(
            shown(name),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            p == null
                ? l.menuPlaceAdd
                : '${p.label}${p.approx ? ' · ${l.menuPlaceApprox}' : ''}',
          ),
          trailing: p == null
              ? const Icon(Icons.add)
              : IconButton(
                  tooltip: '${l.commonDelete}: ${shown(name)}',
                  icon: const Icon(Icons.close),
                  onPressed: () => store.removePlace(name),
                ),
          onTap: () => askPlace(context, name, emoji: p?.emoji),
        );
        return ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            row(homeName, Icons.home_outlined, inCity(store.home)),
            row(workName, Icons.work_outline, inCity(store.work)),
            for (final p in store.places)
              if (p.name != homeName && p.name != workName && inCity(p) != null)
                row(p.name, Icons.place_outlined, p),
            ListTile(
              leading: const Icon(Icons.add_location_alt_outlined),
              title: Text(l.menuOtherPlace),
              onTap: () => _addOther(context),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(
                l.menuPlacesNote,
                style: TextStyle(fontSize: 13, color: t.muted),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Horizontal curated emoji selector for saved places.
class PlaceEmojiPicker extends StatelessWidget {
  const PlaceEmojiPicker({
    super.key,
    required this.selected,
    required this.onSelect,
  });
  final String? selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).extension<Tones>() ?? Tones.light;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final emoji in placeEmojis)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Material(
                color: selected == emoji ? t.accentSoft : t.surface,
                shape: CircleBorder(
                  side: BorderSide(
                    color: selected == emoji ? t.accent : t.outline,
                    width: selected == emoji ? 2 : 1,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: AccessibleTap(
                  key: ValueKey('emoji-$emoji'),
                  selected: selected == emoji,
                  label: emoji,
                  excludeSemantics: true,
                  customBorder: const CircleBorder(),
                  onTap: () => onSelect(emoji),
                  child: SizedBox(
                    width: 42,
                    height: 42,
                    child: Center(
                      child: Text(emoji, style: const TextStyle(fontSize: 20)),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Saves a map result directly in the existing local places collection.
Future<void> savePlaceAt(
  BuildContext context, {
  required String label,
  required double lat,
  required double lon,
}) async {
  final l = context.l10n;
  String? chosenEmoji;
  final name = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setSheetState) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: PlaceEmojiPicker(
                selected: chosenEmoji,
                onSelect: (e) => setSheetState(() => chosenEmoji = e),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.home_outlined),
              title: Text(l.commonHome),
              onTap: () => Navigator.pop(context, homeName),
            ),
            ListTile(
              leading: const Icon(Icons.work_outline),
              title: Text(l.commonWork),
              onTap: () => Navigator.pop(context, workName),
            ),
            ListTile(
              leading: const Icon(Icons.place_outlined),
              title: Text(l.placeSaveOther),
              onTap: () => Navigator.pop(context, ''),
            ),
            ListTile(
              title: Text(l.commonCancel),
              onTap: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    ),
  );
  if (name == null || !context.mounted) return;
  String chosen;
  if (name.isNotEmpty) {
    chosen = name;
  } else {
    final added = await showDialog<({String name, String? emoji})>(
      context: context,
      builder: (_) => _NewPlace(save: true, initialEmoji: chosenEmoji),
    );
    if (added == null || added.name.isEmpty || !context.mounted) return;
    chosen = added.name;
    chosenEmoji = added.emoji ?? chosenEmoji;
  }
  final store = Deps.of(context).store;
  final old = store.placeNamed(chosen);
  final shown = chosen == homeName
      ? l.commonHome
      : chosen == workName
      ? l.commonWork
      : chosen;
  if (old != null && (old.lat != lat || old.lon != lon)) {
    final replace = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.placeReplaceQuestion(shown)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.commonCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.placeReplaceAction),
          ),
        ],
      ),
    );
    if (replace != true || !context.mounted) return;
  }
  var saved = false;
  try {
    saved = await store.putPlace(
      SavedPlace(
        name: chosen,
        label: label,
        lat: lat,
        lon: lon,
        approx: false,
        emoji: chosenEmoji ?? old?.emoji,
      ),
    );
  } catch (_) {
    /* Keep the selected address so the user can retry. */
  }
  if (!context.mounted) return;
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    SnackBar(content: Text(saved ? l.placeSavedAs(shown) : l.placeSaveFailed)),
  );
}

// The new place's name and emoji. The field's controller lives as long as the dialog, its closing animation too.
class _NewPlace extends StatefulWidget {
  const _NewPlace({this.save = false, this.initialEmoji});
  final bool save;
  final String? initialEmoji;
  @override
  State<_NewPlace> createState() => _NewPlaceState();
}

class _NewPlaceState extends State<_NewPlace> {
  final _c = TextEditingController();
  late String? _emoji = widget.initialEmoji;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.l10n.menuNewPlace),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _c,
          onChanged: (_) => setState(() {}),
          autofocus: true,
          decoration: InputDecoration(hintText: context.l10n.menuNewPlaceHint),
        ),
        const SizedBox(height: 14),
        PlaceEmojiPicker(
          selected: _emoji ?? '📍',
          onSelect: (e) => setState(() => _emoji = e),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l10n.commonCancel),
      ),
      TextButton(
        onPressed: _c.text.trim().isEmpty
            ? null
            : () =>
                  Navigator.pop(context, (name: _c.text.trim(), emoji: _emoji)),
        child: Text(
          widget.save ? context.l10n.commonSave : context.l10n.commonNext,
        ),
      ),
    ],
  );
}

class WidgetsScreen extends StatelessWidget {
  const WidgetsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final d = Deps.of(context);
    final l = context.l10n;
    final canPin = defaultTargetPlatform == TargetPlatform.android;
    return ListenableBuilder(
      listenable: d.store,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          ListTile(
            title: Text(l.menuWidgetStop),
            subtitle: Text(d.store.city.localName),
          ),
          if (d.store.favs.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(l.widgetStopEmpty),
            ),
          RadioGroup<String>(
            groupValue: d.store.widgetStop?.key,
            onChanged: (key) async {
              final stop = d.store.favs.where((f) => f.key == key).firstOrNull;
              if (stop == null) return;
              d.store.setWidgetStop(stop);
              await pushWidget(d.store, d.live, force: true);
            },
            child: Column(
              children: [
                for (final stop in d.store.favs)
                  RadioListTile<String>(
                    value: stop.key,
                    title: Text(titleCase(stop.name)),
                    subtitle: stop.lines.isEmpty
                        ? null
                        : Text(stop.lines.join(' · ')),
                  ),
              ],
            ),
          ),
          if (canPin)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: FilledButton.icon(
                icon: const Icon(Icons.add),
                label: Text(l.widgetStopAdd),
                onPressed: d.store.widgetStop == null
                    ? null
                    : () async {
                        await pushWidget(d.store, d.live, force: true);
                        await HomeWidget.requestPinWidget(
                          androidName: 'StopWidgetProvider',
                        );
                      },
              ),
            ),
          if (!canPin)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(l.menuWidgetStopBody),
            ),
          if (canPin && d.store.city == City.athens)
            ListTile(
              leading: const Icon(Icons.home_outlined),
              title: Text(l.menuWidgetHome),
              subtitle: Text(l.menuWidgetHomeBody),
              trailing: const Icon(Icons.add),
              onTap: () => HomeWidget.requestPinWidget(
                androidName: 'HomeLastWidgetProvider',
              ),
            ),
        ],
      ),
    );
  }
}

List<(String, String, IconData)> _links(AppLocalizations l) => [
  (
    l.menuLinkWrongStop,
    'https://github.com/angelospk/athens-transit-map/issues/new',
    Icons.wrong_location_outlined,
  ),
  (
    l.menuLinkAbout,
    'https://angelospk.github.io/staseis-rt/',
    Icons.info_outline,
  ),
  (l.menuLinkWeb, 'https://bus.haroldpoi.dev', Icons.public),
];

// The site's legal pages (athens-transit-map: staseis.gr).
const termsUrl = 'https://staseis.gr/terms/',
    privacyUrl = 'https://staseis.gr/privacy/';

String _gtfsPage(City city) => switch (city.id) {
  'athens' =>
    'https://data.gov.gr/dataset/fb049bb1-aea6-4443-95fa-8b941dd6a057',
  'thessaloniki' =>
    'https://data.gov.gr/dataset/42c9a7da-c86c-48b1-914c-f340e8bef00d',
  _ => 'https://citybus.gr/',
};

String _gtfsHost(City city) => city.id == 'athens' || city.id == 'thessaloniki'
    ? 'data.gov.gr'
    : 'citybus.gr';

/// «Σχετικά»: the version, the feedback form (about.dart), «Τι νέο», links, the terms, the privacy policy and the
/// open-source licenses. One scrolling column: the form keeps its draft while the user scrolls.
class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key, this.pickImage = pickScreenshot});
  final PickImage pickImage;

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  final _info = PackageInfo.fromPlatform();
  Api? _api;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final api = Deps.maybeOf(context)?.api;
    if (!identical(_api, api)) {
      _api?.serverStatus.removeListener(_onStatus);
      _api = api;
      api?.serverStatus.addListener(_onStatus);
      if (api != null && api.serverStatus.value == null)
        unawaited(api.refreshStatus());
    }
  }

  void _onStatus() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _api?.serverStatus.removeListener(_onStatus);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    final api = _api;
    final status = api?.serverStatus.value;
    final expires = status?.gtfsExpires;
    final expired =
        api != null &&
        expires != null &&
        gtfsExpired(
          expires,
          DateTime.fromMillisecondsSinceEpoch(api.nowMs, isUtc: true),
        );
    final city = api?.city ?? City.athens;
    final agencyThe = switch (city.id) {
      'athens' => l.cityAthensAgencyThe,
      'thessaloniki' => l.cityThessalonikiAgencyThe,
      _ => l.cityCitybusAgencyThe,
    };
    Widget link(String label, String url, IconData icon) => ListTile(
      leading: Icon(icon),
      title: Text(label),
      trailing: const Icon(Icons.open_in_new, size: 18),
      onTap: () =>
          launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
    );
    Widget section(Widget child) =>
        Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: child);
    return FutureBuilder<PackageInfo>(
      future: _info,
      builder: (context, snap) {
        final v = snap.data == null
            ? null
            : '${snap.data!.version} (${snap.data!.buildNumber})';
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.asset(
                        'assets/app_icon.png',
                        key: const ValueKey('about-app-icon'),
                        width: 48,
                        height: 48,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SectionHeading(
                            l.appName,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            v == null ? ' ' : l.menuVersion(v),
                            style: TextStyle(fontSize: 14, color: t.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (expired)
                section(
                  Container(
                    key: const ValueKey('gtfsExpiredNotice'),
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    decoration: BoxDecoration(
                      color: t.late.withValues(alpha: .10),
                      border: Border.all(color: t.late),
                      borderRadius: BorderRadius.circular(Ds.rMd),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SectionHeading(
                          l.aboutExpiredTitle(
                            cityAgency(city, l),
                            expiryDayMonth(expires),
                          ),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l.aboutExpiredBody(agencyThe),
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.35,
                            color: t.ink,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: () => launchUrl(
                              Uri.parse(_gtfsPage(city)),
                              mode: LaunchMode.externalApplication,
                            ),
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              foregroundColor: t.accent,
                            ),
                            child: Text(
                              l.aboutExpiredLink(_gtfsHost(city)),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              section(
                Material(
                  color: t.card, // a Material, not a coloured box: «Τι στέλνεται» draws its ink on it
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: t.rule),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                    child: FeedbackForm(
                      version: v ?? '',
                      pickImage: widget.pickImage,
                    ),
                  ),
                ),
              ),
              section(const WhatsNew()),
              Divider(color: t.rule),
              for (final (label, url, icon) in _links(l))
                link(label, url, icon),
              Divider(color: t.rule),
              link(l.menuTerms, termsUrl, Icons.description_outlined),
              link(l.menuPrivacy, privacyUrl, Icons.lock_outline),
              ListTile(
                leading: const Icon(Icons.code),
                title: Text(l.menuLicenses),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: l.appName,
                  applicationVersion: v,
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  '${l.menuUnofficialNote}\n\n'
                  '${l.menuDataSources}\n\n'
                  '© 2026 Άγγελος Παπαμιχαήλ & Antonios Freris',
                  style: TextStyle(fontSize: 12, color: t.muted),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
