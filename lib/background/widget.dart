// Screen 11 · Widget "Η στάση μου": the selected saved stop of the open city and its live or timetable arrivals, saved as clock times. The native widget
// (StopWidgetProvider.kt) redraws once a minute for the next half hour and counts down by itself.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../core/eta.dart';
import '../core/geo.dart' show Pt;
import '../core/plan.dart';
import '../data/stop_board.dart';
import '../core/go_home.dart';
import '../data/live.dart';
import '../data/locate.dart' show quietPosition;
import '../data/store.dart';
import '../l10n/l10n.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

const _provider = 'StopWidgetProvider';
int _lastPush = 0;
int _pushRequest = 0;
String? _lastWidgetTarget;
String? _lastWidgetSnapshot;

// Home-screen widgets exist on Android (AppWidgetProvider) and iOS (WidgetKit App Group).
bool get _isAndroid => defaultTargetPlatform == TargetPlatform.android;
bool get _isIOS => defaultTargetPlatform == TargetPlatform.iOS;
bool get _widgets => _isAndroid || _isIOS;

const _iosStopWidget = 'StopHomeWidget';
const _iosPlaceWidget = 'PlaceHomeWidget';
const widgetAppGroupId = 'group.gr.staseis.app';

String? _lastPlaceWidgetSnapshot;

// The widget calls wait in one line: a push or a clear starts when the one before has finished, so their writes
// never interleave.
Future<void> _tail = Future.value();
Future<void> _serial(Future<void> Function() job) =>
    _tail = _tail.then((_) => job());

/// Configures the shared container used by the iOS app and WidgetKit extension.
/// Android does not need this call.
Future<void> initWidgets() async {
  if (!_isIOS) return;
  try {
    await HomeWidget.setAppGroupId(widgetAppGroupId);
  } catch (e) {
    debugPrint('widget setup: $e');
  }
}

// «Διαγραφή όλων» bumps it; a push takes the number when it builds its payload and writes nothing if the number
// moved on, so a push built before the delete cannot bring the data back after it.
int _generation = 0;
int _placeGeneration = 0;

/// The number a producer takes before it asks for data (timetables, statics) and gives back to
/// [pushHomeWidget] as `gen`: an answer that comes after «Διαγραφή όλων» is then dropped.
int get widgetGeneration => _generation;

/// The widget's lines: colours, headsign, the next arrivals as clock times, and the delay of the first bus in the
/// app's words («αργεί 7′», «νωρίτερα 3′») when it is 60 s or more off the timetable. No `delay` key when the bus is
/// on time or the backend sends none (citybus.gr buses: delay_s is null), so the widget shows nothing.
List<Map<String, Object?>> widgetRows(
  AppStore store,
  List<(Arrival, List<Arrival>)> groups,
  int now,
) => [
  for (final (first, then) in groups)
    {
      'line': first.line,
      'bg': hex(lineColor(store, first.line).bg),
      'fg': hex(lineColor(store, first.line).fg),
      'note': '→ ${titleCase(first.headsign)}',
      'at': [
        for (final a in [first, ...then].take(3)) now + a.etaS,
      ],
      if (first.delayS case final d?
          when d >= lateDelayThresholdS || d <= earlyDelayThresholdS) ...{
        'delay': delayWords(d),
        'late': d >= lateDelayThresholdS,
      },
    },
];

Future<void> pushWidget(
  AppStore store,
  LiveHub live, {
  bool force = false,
}) async {
  if (!_widgets) return;
  final now = live.nowS;
  if (!force && now - _lastPush < 60) return;
  _lastPush = now;
  final gen = _generation, request = ++_pushRequest;
  final city = store.city.id, f = store.widgetStop;
  if (f == null) {
    return _serial(
      () => gen == _generation && request == _pushRequest
          ? _clearStop()
          : Future.value(),
    );
  }
  final selectedLines = List<String>.of(f.lines);
  final board = StopBoard(
    live,
    name: f.name,
    lat: f.lat,
    lon: f.lon,
    selected: selectedLines,
    stopId: f.stopId,
  );
  final title = titleCase(f.name);
  Future<void> write(
    List<Map<String, Object?>> rows,
    String sub, {
    bool loading = false,
  }) => _serial(() async {
    if (gen != _generation ||
        request != _pushRequest ||
        store.city.id != city ||
        store.widgetStop?.key != f.key ||
        !listEquals(store.widgetStop?.lines, selectedLines)) {
      return;
    }
    final target = '$city|${f.key}|${selectedLines.join(',')}';
    // A background refresh can arrive every minute while the same stop is loading. Do not
    // rewrite the placeholder, and never schedule launcher alarms for that placeholder.
    if (loading && _lastWidgetTarget == target) return;
    final snapshot = '$target|$sub|${jsonEncode(rows)}';
    if (!loading && _lastWidgetSnapshot == snapshot) return;
    try {
      await HomeWidget.saveWidgetData('w_title', title);
      await HomeWidget.saveWidgetData('w_sub', sub);
      await HomeWidget.saveWidgetData('w_rows', jsonEncode(rows));
      await HomeWidget.saveWidgetData('w_at', live.nowS);
      await HomeWidget.saveWidgetData('w_city', city);
      await HomeWidget.updateWidget(
        androidName: _provider,
        iOSName: _iosStopWidget,
      );
      _lastWidgetTarget = target;
      _lastWidgetSnapshot = snapshot;
      if (!loading && _isAndroid) {
        await HomeWidget.scheduleWidgetUpdates([
          for (var m = 1; m <= 30; m++)
            DateTime.now().add(Duration(minutes: m)),
        ], androidName: _provider);
      }
    } catch (e) {
      debugPrint('widget: $e');
    }
  });
  // Replace another city's content before waiting for a timetable or a tile response.
  await write(const [], l10n.stopArrivalsLoading, loading: true);
  try {
    await board.load();
  } catch (_) {
    /* show unavailable, never another city's stop */
  }
  final groups = groupArrivals(board.arrivals);
  final rows = widgetRows(store, groups, live.nowS);
  for (final p in board.planned) {
    if (groups.any(
      (g) => g.$1.line == p.line && headsignTo(g.$1.headsign).to == p.head,
    )) {
      continue;
    }
    rows.add({
      'line': p.line,
      'bg': hex(lineColor(store, p.line).bg),
      'fg': hex(lineColor(store, p.line).fg),
      'note': '→ ${titleCase(p.head)} · ${l10n.stopArrivalsSchedule}',
      'at': [for (final eta in p.etas) live.nowS + eta],
      'scheduled': true,
    });
  }
  rows.sort(
    (a, b) => ((a['at'] as List).first as int).compareTo(
      (b['at'] as List).first as int,
    ),
  );
  final sub = [
    if (board.code case final code?) l10n.stopArrivalsCode(code),
    if (board.offline) l10n.widgetsOffline,
    if (rows.isEmpty)
      board.hasArrivalCoverage
          ? l10n.stopArrivalsEmpty
          : l10n.stopArrivalsUnknown,
  ].join(' · ');
  await write(rows, sub.isEmpty ? l10n.homeWidgetMyStop : sub);
}

/// «Διαγραφή όλων»: all widgets lose their data, whichever city owns the stop one.
Future<void> clearAllWidgets() {
  if (!_widgets) return Future.value();
  _generation++;
  _placeGeneration++;
  return _serial(() async {
    // Each widget on its own: a failed redraw of one must not leave the other's data behind.
    for (final clear in [_clearStop, _clearPlace, if (_isAndroid) _clearHome]) {
      try {
        await clear();
      } catch (e) {
        debugPrint('widget: $e');
      }
    }
  });
}

/// Clears only the saved-place widget after its place is deleted.
Future<void> clearPlaceWidget() {
  if (!_widgets) return Future.value();
  _placeGeneration++;
  return _serial(() async {
    try {
      await _clearPlace();
    } catch (e) {
      debugPrint('place widget: $e');
    }
  });
}

// Back to the layout's own text.
Future<void> _clearStop() async {
  _lastWidgetTarget = null;
  _lastWidgetSnapshot = null;
  for (final k in ['w_title', 'w_sub', 'w_rows', 'w_at', 'w_city']) {
    await HomeWidget.saveWidgetData<String>(k, null);
  }
  await HomeWidget.updateWidget(
    androidName: _provider,
    iOSName: _iosStopWidget,
  );
}

Future<void> _clearPlace() async {
  _lastPlaceWidgetSnapshot = null;
  for (final k in ['p_place', 'p_title', 'p_sub', 'p_payload']) {
    await HomeWidget.saveWidgetData<String>(k, null);
  }
  await HomeWidget.updateWidget(
    androidName: _provider,
    iOSName: _iosPlaceWidget,
  );
}

const _homeProvider = 'HomeLastWidgetProvider';

/// Widget «Γυρνάς σπίτι»: today's last runs home from where the app last was (no location in the
/// background), the one that goes first on top, as clock times; the widget strikes the ones gone.
/// No direct way home from where the app is now: the runs of the place before must not stay.
Future<void> clearHomeWidget() async {
  if (!_isAndroid) return;
  final gen = _generation;
  return _serial(() async {
    if (gen != _generation) return;
    try {
      await _clearHome();
    } catch (e) {
      debugPrint('home widget: $e');
    }
  });
}

Future<void> _clearHome() async {
  for (final k in ['h_from', 'h_at', 'h_rows']) {
    await HomeWidget.saveWidgetData<String>(k, null);
  }
  await HomeWidget.updateWidget(androidName: _homeProvider);
}

Future<void> pushHomeWidget(
  AppStore store,
  List<HomeLast> last, {
  required String from,
  int? gen,
}) async {
  if (!_isAndroid) return;
  final started =
      gen ??
      _generation; // the caller's, when its data was asked for before a delete
  final now = DateTime.now().toUtc();
  final title = titleCase(from);
  final rows = jsonEncode([
    for (final x in last.take(4))
      {
        'line': x.line,
        'bg': hex(lineColor(store, x.line).bg),
        'fg': hex(lineColor(store, x.line).fg),
        't': x.at.millisecondsSinceEpoch ~/ 1000,
      },
  ]);
  return _serial(() async {
    if (started != _generation) return;
    try {
      await HomeWidget.saveWidgetData('h_from', title);
      await HomeWidget.saveWidgetData(
        'h_at',
        now.millisecondsSinceEpoch ~/ 1000,
      );
      await HomeWidget.saveWidgetData('h_rows', rows);
      await HomeWidget.updateWidget(androidName: _homeProvider);
      // «σε 18′» and the struck runs move on without the app: a redraw every 5′ for 2 hours.
      await HomeWidget.scheduleWidgetUpdates([
        for (var m = 5; m <= 120; m += 5)
          DateTime.now().add(Duration(minutes: m)),
      ], androidName: _homeProvider);
    } catch (e) {
      debugPrint('home widget: $e');
    }
  });
}

/// Payload helper for a saved place widget. Callers may provide live rows or rows built
/// from the cached timetable. The same row shape is used by Android and WidgetKit.
Map<String, Object?> placeWidgetPayload(
  SavedPlace place,
  List<Map<String, Object?>> rows, {
  bool offline = false,
  int? now,
}) => {
  'name': place.name,
  'label': place.label,
  'lat': place.lat,
  'lon': place.lon,
  'rows': rows,
  'offline': offline,
  'at': now ?? DateTime.now().millisecondsSinceEpoch ~/ 1000,
};

String _planLineLabel(String? id) {
  if (id == null) return '';
  final i = id.indexOf(':');
  return i >= 0 && i < id.length - 1 ? id.substring(i + 1) : id;
}

/// Payload for the Home place widget when the planner finds routes from where the user is: up to
/// three options with their line badges, transfer/walk summary, leave-in and total minutes.
Map<String, Object?> homeRouteWidgetPayload(
  SavedPlace home,
  List<Itinerary> itineraries, {
  int? now,
  AppStore? store,
}) {
  final at = now ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final l = l10n;
  final rows = <Map<String, Object?>>[];
  for (final it in itineraries.take(3)) {
    final rides = it.rides;
    final lines = [
      for (final ride in rides)
        if (_planLineLabel(ride.line) case final label when label.isNotEmpty)
          label,
    ];
    if (lines.isEmpty) continue;
    final changes = it.transfers > 0
        ? it.transfers
        : (rides.length - 1).clamp(0, 99);
    final totalS = it.durationS > 0
        ? it.durationS
        : (it.arriveAt - it.departAt).clamp(0, 1 << 30);
    final leaveS = (it.departAt - at).clamp(0, 1 << 30);
    final totalMin = (totalS / 60).round().clamp(1, 9999);
    final leaveMin = ((leaveS + 30) ~/ 60).clamp(0, 9999);
    final color = store == null ? null : lineColor(store, lines.first);
    final summary = [
      if (changes == 0)
        l.plannerDirect
      else if (changes == 1)
        l.plannerOneChange
      else
        l.plannerChanges(changes),
      if (it.walkM > 0) l.plannerWalkM(it.walkM),
    ].join(' · ');
    rows.add({
      'line': lines.join('·'),
      'bg': color == null ? '#24282C' : hex(color.bg),
      'fg': color == null ? '#FFFFFF' : hex(color.fg),
      'note': '$summary · $totalMin′',
      'at': [it.departAt, it.arriveAt],
      'leaveS': leaveS,
      'totalS': totalS,
      'leaveMin': leaveMin,
      'totalMin': totalMin,
      'lines': lines,
      'transfers': changes,
      'walkM': it.walkM,
    });
  }
  return placeWidgetPayload(home, rows, offline: itineraries.isEmpty, now: at);
}

Future<void> pushPlaceWidget(
  AppStore store,
  SavedPlace place,
  List<Map<String, Object?>> rows, {
  bool offline = false,
  int? now,
}) async {
  if (!_widgets) return;
  final gen = _placeGeneration;
  final payload = placeWidgetPayload(place, rows, offline: offline, now: now);
  final snapshot = jsonEncode(payload);
  return _serial(() async {
    if (gen != _placeGeneration || _lastPlaceWidgetSnapshot == snapshot) return;
    try {
      await HomeWidget.saveWidgetData('p_place', place.name);
      await HomeWidget.saveWidgetData('p_payload', snapshot);
      await HomeWidget.saveWidgetData('p_title', place.name);
      await HomeWidget.saveWidgetData(
        'p_sub',
        offline ? 'Offline' : place.label,
      );
      await HomeWidget.updateWidget(
        androidName: _provider,
        iOSName: _iosPlaceWidget,
      );
      _lastPlaceWidgetSnapshot = snapshot;
      if (_isAndroid) {
        await HomeWidget.scheduleWidgetUpdates([
          for (var m = 1; m <= 30; m++)
            DateTime.now().add(Duration(minutes: m)),
        ], androidName: _provider);
      }
    } catch (e) {
      debugPrint('place widget: $e');
    }
  });
}

/// The stop used to build a saved-place widget. Home and Work keep their marked
/// stop when available, then use the selected widget stop as a safe fallback.
FavStop? widgetStopForPlace(AppStore store, SavedPlace place) {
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

Future<({List<Map<String, Object?>> rows, bool offline})> _placeBoardRows(
  AppStore store,
  LiveHub live,
  SavedPlace place,
  int now,
) async {
  final stop = widgetStopForPlace(store, place);
  if (stop == null) {
    return (rows: const <Map<String, Object?>>[], offline: true);
  }
  final board = StopBoard(
    live,
    name: stop.name,
    lat: stop.lat,
    lon: stop.lon,
    selected: stop.lines,
    stopId: stop.stopId,
  );
  var offline = false;
  try {
    await board.load();
  } catch (_) {
    offline = true;
  }
  final groups = groupArrivals(board.arrivals);
  final rows = widgetRows(store, groups, now);
  for (final p in board.planned) {
    if (groups.any(
      (g) => g.$1.line == p.line && headsignTo(g.$1.headsign).to == p.head,
    )) {
      continue;
    }
    rows.add({
      'line': p.line,
      'bg': hex(lineColor(store, p.line).bg),
      'fg': hex(lineColor(store, p.line).fg),
      'note': '→ ${titleCase(p.head)} · ${l10n.stopArrivalsSchedule}',
      'at': [for (final eta in p.etas) now + eta],
      'scheduled': true,
    });
  }
  rows.sort(
    (a, b) => ((a['at'] as List).first as int).compareTo(
      (b['at'] as List).first as int,
    ),
  );
  return (rows: rows, offline: offline || board.offline);
}

int _lastHomeRouteRefresh = 0;

/// Refreshes the Home widget with real routes from [from] to Home: up to three options (line
/// badges, transfer/walk summary, leave-in and total minutes). Without a position or a plan it
/// falls back to the stop-board place widget (the Home stop's next arrivals).
Future<void> pushHomeRouteWidget(
  AppStore store,
  LiveHub live, {
  Pt? from,
  bool force = false,
}) async {
  if (!_widgets) return;
  final home = store.home;
  if (home == null) return;
  final now = live.nowS;
  if (!force && now - _lastHomeRouteRefresh < 60) return;
  _lastHomeRouteRefresh = now;
  final gen = _placeGeneration;
  Future<void> fallback() async {
    if (gen != _placeGeneration) return;
    final built = await _placeBoardRows(store, live, home, now);
    if (gen != _placeGeneration) return;
    await pushPlaceWidget(
      store,
      home,
      built.rows,
      offline: built.offline,
      now: now,
    );
  }

  if (from == null) return fallback();
  PlanResponse? plan;
  try {
    plan = (await live.api.planTry(from, (home.lat, home.lon))).plan;
  } catch (_) {
    plan = null;
  }
  if (plan == null || plan.itineraries.isEmpty) return fallback();
  if (gen != _placeGeneration) return;
  final payload = homeRouteWidgetPayload(
    home,
    plan.itineraries,
    now: now,
    store: store,
  );
  await pushPlaceWidget(
    store,
    home,
    (payload['rows'] as List).cast<Map<String, Object?>>(),
    offline: false,
    now: now,
  );
}

int _lastPlaceRefresh = 0;
Future<void> _placeRefreshTail = Future.value();

/// Refreshes the selected place widget from the same live board as the stop
/// widget. The one-minute guard keeps live listeners from queueing duplicate
/// network requests.
Future<void> refreshPlaceWidget(
  AppStore store,
  LiveHub live, {
  bool force = false,
}) {
  return _placeRefreshTail = _placeRefreshTail.then(
    (_) => _refreshPlaceWidget(store, live, force: force),
  );
}

Future<void> _refreshPlaceWidget(
  AppStore store,
  LiveHub live, {
  required bool force,
}) async {
  if (!_widgets) return;
  final place = store.widgetPlace;
  if (place == null) return;
  if (store.widgetPlaceCity != null && store.widgetPlaceCity != store.city.id) {
    await clearPlaceWidget();
    return;
  }
  final refreshCity = store.city.id;
  final now = live.nowS;
  if (!force && now - _lastPlaceRefresh < 60) return;
  _lastPlaceRefresh = now;
  if (place.name == homeName) {
    final from = await quietPosition();
    if (store.widgetPlace?.name != place.name ||
        store.widgetPlaceCity != refreshCity ||
        store.city.id != refreshCity) {
      return;
    }
    await pushHomeRouteWidget(store, live, from: from, force: true);
    return;
  }
  final built = await _placeBoardRows(store, live, place, now);
  if (store.widgetPlace?.name != place.name ||
      store.widgetPlaceCity != refreshCity ||
      store.city.id != refreshCity) {
    return;
  }
  await pushPlaceWidget(
    store,
    place,
    built.rows,
    offline: built.offline,
    now: now,
  );
}

@visibleForTesting
void resetWidgetCacheForTest() {
  _tail = Future.value();
  _placeGeneration = 0;
  _placeRefreshTail = Future.value();
  _lastPush = 0;
  _lastWidgetTarget = null;
  _lastWidgetSnapshot = null;
  _lastPlaceWidgetSnapshot = null;
  _lastPlaceRefresh = 0;
  _lastHomeRouteRefresh = 0;
}
