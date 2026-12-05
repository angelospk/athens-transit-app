// Screen 11 · Widget "Η στάση μου": the first saved stop of the open city for this time of day (home in the
// morning, work after 15:00) and its lines' next arrivals, saved as clock times. The native widget
// (StopWidgetProvider.kt) redraws once a minute for the next half hour and counts down by itself.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../core/city.dart';
import '../core/eta.dart';
import '../core/go_home.dart';
import '../data/live.dart';
import '../data/store.dart';
import '../l10n/l10n.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

const _provider = 'StopWidgetProvider';
int _lastPush = 0;

// Home-screen widgets exist only on Android (iOS has no app group for them).
bool get _widgets => defaultTargetPlatform == TargetPlatform.android;

// The widget calls wait in one line: a push or a clear starts when the one before has finished, so their writes
// never interleave.
Future<void> _tail = Future.value();
Future<void> _serial(Future<void> Function() job) => _tail = _tail.then((_) => job());

// «Διαγραφή όλων» bumps it; a push takes the number when it builds its payload and writes nothing if the number
// moved on, so a push built before the delete cannot bring the data back after it.
int _generation = 0;

/// The number a producer takes before it asks for data (timetables, statics) and gives back to
/// [pushHomeWidget] as `gen`: an answer that comes after «Διαγραφή όλων» is then dropped.
int get widgetGeneration => _generation;

/// The widget's lines: colours, headsign, the next arrivals as clock times, and the delay of the first bus in the
/// app's words («αργεί 7′», «νωρίτερα 3′») when it is 90 s or more off the timetable. No `delay` key when the bus is
/// on time or the backend sends none (citybus.gr buses: delay_s is null), so the widget shows nothing.
List<Map<String, Object?>> widgetRows(AppStore store, List<(Arrival, List<Arrival>)> groups, int now) => [
      for (final (first, then) in groups)
        {
          'line': first.line,
          'bg': hex(lineColor(store, first.line).bg),
          'fg': hex(lineColor(store, first.line).fg),
          'note': '→ ${titleCase(first.headsign)}',
          'at': [for (final a in [first, ...then].take(3)) now + a.etaS],
          if (first.delayS case final d? when d.abs() >= 90) ...{'delay': delayWords(d), 'late': d > 0},
        }
    ];

Future<void> pushWidget(AppStore store, LiveHub live, {bool force = false}) async {
  if (!_widgets) return;
  // A timetable-only city has no vehicles, so the widget could never show an arrival: it leaves the widget
  // (another city's stop included) as it is.
  if (store.city.service == Service.timetable) return;
  final now = live.nowS;
  if (!force && now - _lastPush < 60) return;
  _lastPush = now;
  final gen = _generation;
  // The city and the stop are read now, before any await: a city switch while the writes wait must not
  // tag this stop with the other city.
  final city = store.city.id;
  final favs = store.favsByTime(DateTime.now().toUtc());
  if (favs.isEmpty) return _serial(() => gen == _generation ? _clearFor(city) : Future.value());
  final f = favs.first;
  final groups = groupArrivals(live.arrivalsNear(f.name, f.lat, f.lon, only: f.lines));
  final rows = widgetRows(store, groups, now);
  // Saved for the widget in the device's language at this update.
  final place = switch (f.place) { Place.home => l10n.commonHome, Place.work => l10n.commonWork, null => l10n.homeWidgetMyStop };
  final title = titleCase(f.name), sub = rows.isEmpty ? l10n.homeWidgetNoBus(place) : place, json = jsonEncode(rows);
  return _serial(() async {
    if (gen != _generation) return;
    try {
      await HomeWidget.saveWidgetData('w_title', title);
      await HomeWidget.saveWidgetData('w_sub', sub);
      await HomeWidget.saveWidgetData('w_rows', json);
      await HomeWidget.saveWidgetData('w_at', now);
      await HomeWidget.saveWidgetData('w_city', city);
      await HomeWidget.updateWidget(androidName: _provider);
      await HomeWidget.scheduleWidgetUpdates(
        [for (var m = 1; m <= 30; m++) DateTime.now().add(Duration(minutes: m))],
        androidName: _provider,
      );
    } catch (e) {
      debugPrint('widget: $e'); // no widget on the home screen, or iOS without the extension
    }
  });
}

// There is one widget for all the cities: it shows the stop of the city the app was last open in. A city
// without stops leaves another city's stop alone; only the city that owns it takes it away. A widget saved
// before `w_city` existed is Athens's.
Future<void> _clearFor(String city) async {
  try {
    final owner = await HomeWidget.getWidgetData<String>('w_city') ?? City.athens.id;
    if (owner != city) return;
    await _clearStop();
  } catch (e) {
    debugPrint('widget: $e');
  }
}

/// «Διαγραφή όλων»: both widgets lose their data, whichever city owns the stop one.
Future<void> clearAllWidgets() {
  if (!_widgets) return Future.value();
  _generation++;
  return _serial(() async {
    // Each widget on its own: a failed redraw of one must not leave the other's data behind.
    for (final clear in [_clearStop, _clearHome]) {
      try {
        await clear();
      } catch (e) {
        debugPrint('widget: $e');
      }
    }
  });
}

// Back to the layout's own text.
Future<void> _clearStop() async {
  for (final k in ['w_title', 'w_sub', 'w_rows', 'w_at', 'w_city']) {
    await HomeWidget.saveWidgetData<String>(k, null);
  }
  await HomeWidget.updateWidget(androidName: _provider);
}

const _homeProvider = 'HomeLastWidgetProvider';

/// Widget «Γυρνάς σπίτι»: today's last runs home from where the app last was (no location in the
/// background), the one that goes first on top, as clock times; the widget strikes the ones gone.
/// No direct way home from where the app is now: the runs of the place before must not stay.
Future<void> clearHomeWidget() async {
  if (!_widgets) return;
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

Future<void> pushHomeWidget(AppStore store, List<HomeLast> last, {required String from, int? gen}) async {
  if (!_widgets) return;
  final started = gen ?? _generation; // the caller's, when its data was asked for before a delete
  final now = DateTime.now().toUtc();
  final title = titleCase(from);
  final rows = jsonEncode([
    for (final x in last.take(4))
      {
        'line': x.line,
        'bg': hex(lineColor(store, x.line).bg),
        'fg': hex(lineColor(store, x.line).fg),
        't': x.at.millisecondsSinceEpoch ~/ 1000,
      }
  ]);
  return _serial(() async {
    if (started != _generation) return;
    try {
      await HomeWidget.saveWidgetData('h_from', title);
      await HomeWidget.saveWidgetData('h_at', now.millisecondsSinceEpoch ~/ 1000);
      await HomeWidget.saveWidgetData('h_rows', rows);
      await HomeWidget.updateWidget(androidName: _homeProvider);
      // «σε 18′» and the struck runs move on without the app: a redraw every 5′ for 2 hours.
      await HomeWidget.scheduleWidgetUpdates(
        [for (var m = 5; m <= 120; m += 5) DateTime.now().add(Duration(minutes: m))],
        androidName: _homeProvider,
      );
    } catch (e) {
      debugPrint('home widget: $e');
    }
  });
}
