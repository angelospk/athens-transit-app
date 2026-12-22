import 'package:flutter/material.dart';

import '../background/widget.dart';
import '../data/stop_board.dart';
import '../data/store.dart';
import '../l10n/l10n.dart';
import 'theme.dart';
import 'widgets.dart';

/// Lets the user choose the saved place shown by the place widget. The selected
/// place and its payload are shared with both native widget implementations.
Future<void> showWidgetPlacePicker(
  BuildContext context,
  AppStore store, {
  List<Map<String, Object?>>? rows,
  bool? offline,
}) async {
  final picked = await showModalBottomSheet<SavedPlace>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          for (final place in store.places)
            ListTile(
              leading: const Icon(Icons.place_outlined),
              title: Text(place.name),
              subtitle: Text(place.label),
              onTap: () => Navigator.pop(context, place),
            ),
          if (store.places.isEmpty)
            const ListTile(title: Text('Save a place first')),
        ],
      ),
    ),
  );
  if (picked == null) return;
  var resolvedRows = rows ?? const <Map<String, Object?>>[];
  var resolvedOffline = offline ?? false;
  if (rows == null && context.mounted) {
    final deps = Deps.maybeOf(context);
    final stop = _stopForPlace(store, picked);
    if (deps != null && stop != null) {
      final board = StopBoard(
        deps.live,
        name: stop.name,
        lat: stop.lat,
        lon: stop.lon,
        selected: stop.lines,
        stopId: stop.stopId,
      );
      try {
        await board.load();
      } catch (_) {
        resolvedOffline = true;
      }
      final groups = groupArrivals(board.arrivals);
      resolvedRows = widgetRows(store, groups, deps.live.nowS);
      for (final p in board.planned) {
        if (groups.any(
          (g) => g.$1.line == p.line && headsignTo(g.$1.headsign).to == p.head,
        )) {
          continue;
        }
        resolvedRows.add({
          'line': p.line,
          'bg': hex(lineColor(store, p.line).bg),
          'fg': hex(lineColor(store, p.line).fg),
          'note': '→ ${titleCase(p.head)} · ${l10n.stopArrivalsSchedule}',
          'at': [for (final eta in p.etas) deps.live.nowS + eta],
          'scheduled': true,
        });
      }
      resolvedRows.sort(
        (a, b) => ((a['at'] as List).first as int).compareTo(
          (b['at'] as List).first as int,
        ),
      );
      resolvedOffline = resolvedOffline || board.offline;
    }
  }
  await pushPlaceWidget(
    store,
    picked,
    resolvedRows,
    offline: resolvedOffline,
  );
}

FavStop? _stopForPlace(AppStore store, SavedPlace place) {
  if (place.name == homeName) {
    final homeStop = store.favs.where((f) => f.place == Place.home).firstOrNull;
    if (homeStop != null) return homeStop;
  }
  if (place.name == workName) {
    final workStop = store.favs.where((f) => f.place == Place.work).firstOrNull;
    if (workStop != null) return workStop;
  }
  return store.widgetStop ?? store.favs.firstOrNull;
}

Widget widgetPlaceTile(BuildContext context, AppStore store) => ListTile(
  key: const ValueKey('settingsWidgetPlace'),
  contentPadding: EdgeInsets.zero,
  minVerticalPadding: 12,
  leading: Icon(Icons.widgets_outlined, color: context.tones.muted),
  title: const Text('Place widget', style: Ds.bodyStrong),
  subtitle: Text(
    store.places.isEmpty
        ? 'Save Home or Work first'
        : 'Choose Home, Work, or another saved place',
    style: Ds.meta.copyWith(color: context.tones.muted),
  ),
  trailing: const Icon(Icons.chevron_right),
  onTap: store.places.isEmpty
      ? null
      : () => showWidgetPlacePicker(context, store),
);
