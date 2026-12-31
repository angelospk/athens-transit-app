// What the map's sheet shows: a stop, one bus, or a whole line. Any screen can open one on the map
// (a page from the menu, the search) instead of pushing a page: the map stays behind the sheet.
// The menu's pages open over the map (navKey); the map is the first route.

import 'dart:async' show unawaited;

import 'package:flutter/material.dart';

import '../background/watch_sync.dart' show clearWatchTrip;
import '../core/address_rules.dart';
import '../core/geo.dart';
import '../core/muni.dart';
import '../core/plan.dart' show TripDraw;
import '../l10n/l10n.dart';
import 'favs_screen.dart';
import 'planner_screen.dart';
import 'stop_screen.dart';
import 'search.dart' show closeSearchIfOpen;
import 'stopfix_bar.dart' show stopFix;
import 'trip_focus.dart' show ActiveTrip, syncActiveTripToWatch;
import 'widgets.dart' show titleCase;

sealed class MapSel {
  const MapSel();
}

class StopSel extends MapSel {
  const StopSel(this.stop);
  final StopRef stop;
}

class BusSel extends MapSel {
  const BusSel(this.line, this.vehicleId, {this.stop, this.at, this.variant});
  final String line, vehicleId;
  final StopRef? stop; // the stop it was opened from: its row is marked, and back returns to it
  final Pt? at; // where it was when opened, and its direction: for a bus outside the map's tiles
  final String? variant;
}

class LineSel extends MapSel {
  const LineSel(this.line, {this.variants, this.stop, this.notice});
  final Uri? notice;
  final String line;
  final Set<String>?
  variants; // one direction picked in the line's sheet; null: all
  final StopRef? stop; // the stop it was opened from: the card's own stop when the direction serves it
}

// A metro, ISAP or tram station (railId null), or a suburban rail station (railId: railway.gov.gr id).
// Opened from a step of a planned trip ([fromTrip]): the panel puts the trip's line and way first, and the
// entrance or exit of that step, and keeps the rest of the station one tap away.
class StationSel extends MapSel {
  const StationSel(
    this.name,
    this.at, {
    this.lines = const [],
    this.railId,
    this.focusLine,
    this.focusToward,
    this.focusExit,
    this.focusExitAt,
    this.fromTrip = false,
  });
  final String name;
  final Pt at;
  final List<String> lines; // metro/tram line ids, or suburban corridor ids
  final String? railId;
  final String? focusLine; // the trip's line here: a metro/tram line ('M3') or a suburban corridor id ('PIRAIR')
  final String?
  focusToward; // the trip's way on it: the line's end ('ΑΕΡΟΔΡΟΜΙΟ')
  final String? focusExit; // the named entrance or exit the trip uses here
  final Pt? focusExitAt; // where it is: Google Maps walking to it
  final bool fromTrip;
}

class PlaceSel extends MapSel {
  const PlaceSel(
    this.name,
    this.at, {
    this.detail = '',
    this.address,
    this.number,
    this.requested,
  });
  final String name; // an address or a place from the search
  final Pt at;
  final String detail;
  final AddressCheck?
  address; // unconfirmed/ambiguous: no route until a map pin is confirmed
  final String? number; // requested house number for the warning
  final String?
  requested; // the typed query, kept as the label after pin confirmation

  bool get needsPin =>
      address == AddressCheck.unconfirmed || address == AddressCheck.ambiguous;
}

/// Confirming a map pin for an unconfirmed/ambiguous search result: the result and the chosen point.
typedef AddressPin = ({PlaceSel place, Pt at});
final addressPin = ValueNotifier<AddressPin?>(null);

// A municipal line («Δημοτικά»): its routes, stops and the timetable's next departures. No live data.
class MuniSel extends MapSel {
  const MuniSel(this.card);
  final MuniCard card;
}

// A stop of a municipal line: the lines through it, with their next departures from where they are timed.
class MuniStopSel extends MapSel {
  const MuniStopSel(this.id, this.stop);
  final String id;
  final MuniStop stop;
}

final mapSel = ValueNotifier<MapSel?>(null)..addListener(_track);

/// Monotonic trigger incremented by explicit "Show full route" buttons so the map fits the active selection.
final mapFrameTrigger = ValueNotifier<int>(0);
void requestFitSelection() => mapFrameTrigger.value++;

// Opt-in framing: only explicit entry points (search, favourites, menu, planner, deep links) move the camera.
bool _frameNext = false;

/// Opens [s] on the map and opts in to camera framing for explicit entry points.
void frameMapSelection(MapSel s) {
  _frameNext = true;
  mapSel.value = s;
}

/// Reads and clears the pending opt-in camera frame flag.
bool takeFrameRequest() {
  final v = _frameNext;
  _frameNext = false;
  return v;
}

/// The planner's timed trip drawn on the map (walks dotted, rides in the line colour). Set when its route
/// screen opens; cleared when that screen is left by back, or when the map's sheet is closed.
final tripDraw = ValueNotifier<TripDraw?>(null);

/// Selected leg feature index in [tripDraw] for step-to-map highlighting; null: show all legs equally.
final tripPreviewLeg = ValueNotifier<int?>(null);

typedef TripEnds = ({Pt? from, Pt? to});
final tripEnds = ValueNotifier<TripEnds?>(null);

bool get tripInFocus => activeTrip.value != null || tripDraw.value != null;

void previewTrip(TripDraw? draw, PlanEnd from, PlanEnd to) {
  tripEnds.value = (from: from.pts.firstOrNull, to: to.pts.firstOrNull);
  tripPreviewLeg.value = null;
  tripDraw.value = draw;
}

void clearTripPreview() {
  final followed = activeTrip.value;
  tripEnds.value = followed == null
      ? null
      : (from: followed.from.pts.firstOrNull, to: followed.to.pts.firstOrNull);
  tripPreviewLeg.value = null;
  tripDraw.value = followed?.draw;
}

/// The trip the user follows on the map (trip focus mode, UX v2 7A frame 3); null: none. Set by «Ακολούθησε τη
/// διαδρομή» on the route screen ([startTripFocus]), cleared by «Σταμάτα» ([stopTripFocus]).
final activeTrip = ValueNotifier<ActiveTrip?>(null);

/// The bus the phone rides, as `'line|vehicle id'`, from the map's GPS check (`boardedOn`); null: none.
/// The bus card reads it: on that bus, its button turns from «Πες μου πότε να φύγω» to «Πού κατεβαίνεις;».
final onBus = ValueNotifier<String?>(null);

// What was open before, for back (the sheet's arrow and the phone's back button). Another direction of
// the same line, or the same bus again, replaces the step instead of adding one; closing forgets all.
final _history = <MapSel>[];
MapSel? _last;
bool _goingBack = false;
// The pages a jump to the map closed (showOnMap from a page): back from the first level reopens them.
List<MaterialPageRoute<dynamic>>? _return;

/// The card came from a search result (UX v2, 5A): back from its first level reopens the results, with the same
/// text and no keyboard. Set by the search on a pick; dropped when the card is closed.
VoidCallback? searchReturn;

void _track() {
  final v = mapSel.value;
  if (addressPin.value != null &&
      !(v is PlaceSel && identical(addressPin.value!.place, v))) {
    addressPin.value =
        null; // another selection or none: the pin in progress goes
  }
  final was = _last;
  _last = v;
  if (v == null) {
    _frameNext = false;
    _history.clear();
    _return = null;
    if (!_goingBack) searchReturn = null;
    // Closed: the trip goes; back to its pages keeps it, and so does a trip being followed.
    if (!_goingBack && activeTrip.value == null) clearTripPreview();
  } else if (!_goingBack &&
      was != null &&
      !identical(was, v) &&
      !_same(was, v)) {
    // Opening the bus's own line is a new step. Back returns to that bus.
    final fromBus = was is BusSel && v is LineSel && was.line == v.line;
    final seen = fromBus ? -1 : _history.indexWhere((h) => _same(h, v));
    if (seen >= 0) {
      // Returning to an earlier stop/station (e.g. «Απέναντι στάση» A → B → A) unwinds instead of ping-ponging.
      _history.removeRange(seen, _history.length);
    } else {
      _history.add(was);
      if (_history.length > 30) _history.removeAt(0);
    }
  }
}

bool _sameStop(StopRef a, StopRef b) =>
    (a.stopId != null && b.stopId != null && a.stopId == b.stopId) ||
    (a.name == b.name &&
        (a.lat - b.lat).abs() < 1e-5 &&
        (a.lon - b.lon).abs() < 1e-5);

bool _sameStation(StationSel a, StationSel b) =>
    a.name == b.name &&
    (a.at.$1 - b.at.$1).abs() < 1e-5 &&
    (a.at.$2 - b.at.$2).abs() < 1e-5;

bool _same(MapSel a, MapSel b) => switch ((a, b)) {
  (LineSel(line: final x), LineSel(line: final y)) => x == y,
  (
    BusSel(line: final l1, vehicleId: final v1),
    BusSel(line: final l2, vehicleId: final v2),
  ) =>
    l1 == l2 && v1 == v2,
  (MuniSel(card: final x), MuniSel(card: final y)) => x.id == y.id,
  (StopSel(stop: final x), StopSel(stop: final y)) => _sameStop(x, y),
  (StationSel() && final x, StationSel() && final y) => _sameStation(x, y),
  _ => false,
};

// A bus opened with its stop (a tapped notification) goes back to that stop even without history.
bool canMapBack() =>
    _history.isNotEmpty ||
    _return != null ||
    searchReturn != null ||
    switch (mapSel.value) {
      BusSel(stop: _?) => true,
      _ => false,
    };

/// What «‹ Πίσω» goes back to, in words: the level before, or the home sheet.
String backLabel() {
  final prev =
      _history.lastOrNull ??
      switch (mapSel.value) {
        BusSel(stop: final s?) => StopSel(s),
        _ => null,
      };
  return switch (prev) {
    null =>
      searchReturn != null
          ? l10n.searchBackLabel
          : _return == null
          ? l10n.mapNearYou
          : _return!.last.settings.name ?? l10n.mapSelBack,
    StopSel(:final stop) => titleCase(stop.name),
    BusSel(:final line) || LineSel(:final line) => l10n.mapSelLine(line),
    StationSel(:final name) || PlaceSel(:final name) => titleCase(name),
    MuniSel(:final card) =>
      card.ref == null ? card.name : l10n.mapSelLine(card.ref!),
    MuniStopSel(:final stop) => stop.name ?? l10n.mapSelStop,
  };
}

/// The phone's back button leaves the app only from here: nothing open on the map, the home sheet folded to its bar,
/// no trip followed.
bool atHome() =>
    mapSel.value == null &&
    !homeOpen.value &&
    activeTrip.value == null &&
    plannerMapPick.value == null;

/// The phone's back button, one step at a time: the open menu (it covers the rest), then the search, then the
/// stop fix, then a followed trip (trip focus mode, with Undo), then the sheet (see [mapBack]).
void phoneBack(ScaffoldState? menu) {
  if (menu != null && menu.isDrawerOpen) return menu.closeDrawer();
  if (closeSearchIfOpen()) return; // back to the map as it was
  if (finishPlannerMapPick()) return;
  if (stopFix.value != null) return stopFix.value = null;
  if (activeTrip.value != null && mapSel.value == null) {
    final stopped = stopTripFocus();
    if (stopped != null && menu != null && menu.mounted) {
      showTripStoppedUndo(menu.context, stopped);
    }
    return;
  }
  mapBack();
}

/// Shows a brief Undo SnackBar after hardware Back stops a followed trip.
void showTripStoppedUndo(BuildContext context, ActiveTrip trip) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 5),
        content: Text(l10n.tripStopped),
        action: SnackBarAction(
          label: l10n.tripRerouteUndo,
          onPressed: () {
            if (activeTrip.value == null) startTripFocus(trip, city: trip.city);
          },
        ),
      ),
    );
}

void mapBack() {
  if (mapSel.value == null) {
    homeOpen.value = false; // an open home tab folds to the bar first
    return;
  }
  _goingBack = true;
  try {
    if (_history.isNotEmpty) {
      mapSel.value = _history.removeLast();
    } else if (mapSel.value case BusSel(stop: final s?)) {
      mapSel.value = StopSel(s);
    } else if (searchReturn case final back?) {
      searchReturn = null;
      mapSel.value = null;
      back();
    } else {
      final pages = _return;
      mapSel.value = null;
      for (final p in pages ?? const <MaterialPageRoute<dynamic>>[]) {
        navKey.currentState?.push(
          MaterialPageRoute<void>(
            builder: p.builder,
            settings: RouteSettings(
              name: p.settings.name,
              arguments: _Reopened(_kept[p]),
            ),
          ),
        );
      }
    }
  } finally {
    _goingBack = false;
  }
}

final followBus = ValueNotifier(false); // the map keeps the open bus in view
final homeTab = ValueNotifier(0); // the home sheet's tab, the last one while folded: 0 «Κοντά σου», 1 «Αγαπημένα»
final homeOpen = ValueNotifier(
  false,
); // the home sheet is open on [homeTab]; folded, only the bar shows on the map

/// A tap on a tab of the home bar: folded, the sheet opens on it; on the open tab it folds; the other tab switches
/// (the sheet keeps its height).
void tapHomeTab(int i) {
  if (homeOpen.value && homeTab.value == i) {
    homeOpen.value = false;
    return;
  }
  homeTab.value = i;
  homeOpen.value = true;
}

final navKey = GlobalKey<NavigatorState>();

/// The routes of navKey, the map first: a jump to the map keeps the pages over it to reopen them.
class PageLog extends NavigatorObserver {
  final routes = <Route<dynamic>>[];
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute == null)
      routes.clear(); // a new navigator (a test, a restart)
    routes.add(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      routes.remove(route);
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      routes.remove(route);
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final i = oldRoute == null ? -1 : routes.indexOf(oldRoute);
    if (i >= 0 && newRoute != null) routes[i] = newRoute;
  }

  // The full pages over the map, not the sheets and dialogs on them.
  List<MaterialPageRoute<dynamic>> get pages =>
      routes.skip(1).whereType<MaterialPageRoute<dynamic>>().toList();
}

final pageLog = PageLog();

// What each page keeps of itself (keepPageState), by its route: back gives it to the page it reopens.
final _kept = Expando<Object>('kept');

class _Reopened {
  const _Reopened(this.state);
  final Object? state;
}

/// A page keeps what it shows, so the page back reopens after a jump to the map shows the same.
void keepPageState(BuildContext context, Object state) {
  final r = ModalRoute.of(context);
  if (r != null) _kept[r] = state;
}

/// What the page kept, when back reopened it (see showOnMap); null for a page opened anew.
Object? reopenedState(BuildContext context) =>
    switch (ModalRoute.of(context)?.settings.arguments) {
      _Reopened(:final state) => state,
      _ => null,
    };

/// A page over the map, with its title and a back arrow. The title also names it for «‹ Πίσω».
Future<void> openPage(String title, Widget body) =>
    navKey.currentState?.push(
      MaterialPageRoute<void>(
        settings: RouteSettings(name: title),
        // The Android navigation bar (3 buttons or gestures) and the iPhone home indicator lie over the page's foot.
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: SafeArea(top: false, child: body),
        ),
      ),
    ) ??
    Future.value();

var _toMapping = false;

void _toMap({bool keepTrip = false}) {
  if (!keepTrip) clearTripPreview();
  _toMapping = keepTrip;
  try {
    navKey.currentState?.popUntil((r) => r.isFirst);
  } finally {
    _toMapping = false;
  }
}

/// A route screen was left (its pop callback also fires for the jump to the map, which keeps the trip).
void leftTripPage() {
  if (!_toMapping) clearTripPreview();
}

/// Trip focus mode: the map alone (the pages over it close, its sheet too), the trip drawn on it and followed
/// step by step (trip_focus.dart).
void startTripFocus(ActiveTrip trip, {String? city}) {
  activeTrip.value = trip;
  mapSel.value = null;
  _toMap(
    keepTrip: true,
  ); // the route screen's back must not take the trip off the map
  previewTrip(trip.draw, trip.from, trip.to);
  syncActiveTripToWatch(trip, city: city);
}

/// «Σταμάτα»: the trip leaves the map. Returns the stopped trip so Back can offer Undo.
ActiveTrip? stopTripFocus() {
  final prev = activeTrip.value;
  activeTrip.value = null;
  mapSel.value = null;
  clearTripPreview();
  unawaited(clearWatchTrip(city: prev?.city ?? ''));
  return prev;
}

/// A trip for the planner to plan: its ends (label and points). A null start keeps the planner's; a null
/// end («Ταξίδι από εδώ») leaves the end for the user to pick.
typedef PlanEnd = ({String label, List<Pt> pts});
final planRequest = ValueNotifier<({PlanEnd? from, PlanEnd? to})?>(null);

typedef PlannerMapPick = ({
  bool from,
  Pt? other,
  Map<PlanEnd, List<String>> stopLines,
  Object Function(Pt?) restore,
});
final plannerMapPick = ValueNotifier<PlannerMapPick?>(null);

void startPlannerMapPick(PlannerMapPick pick) {
  plannerMapPick.value = pick;
  _toMap();
}

/// A point replaces one end. Cancel (including system Back) restores both ends.
bool finishPlannerMapPick([Pt? at]) {
  final pick = plannerMapPick.value;
  if (pick == null) return false;
  plannerMapPick.value = null;
  openPlannerPage(
    PlannerScreen(stopLines: pick.stopLines),
    restored: pick.restore(at),
  );
  return true;
}

void showPlanner({
  PlanEnd? from,
  PlanEnd? to,
  bool keepTrip = false,
  Map<PlanEnd, List<String>> stopLines = const {},
}) {
  plannerMapPick.value = null;
  if (!keepTrip && activeTrip.value != null)
    stopTripFocus(); // a new trip to plan: the followed one leaves the map
  _toMap(keepTrip: keepTrip); // first: a planner already open closes, and leaves the request to the new one
  planRequest.value = (from: from, to: to);
  openPlannerPage(PlannerScreen(stopLines: stopLines));
}

void openPlannerPage(PlannerScreen planner, {Object? restored}) {
  navKey.currentState?.push(
    MaterialPageRoute<void>(
      settings: RouteSettings(
        name: l10n.plannerTitle,
        arguments: restored == null ? null : _Reopened(restored),
      ),
      builder: (_) => planner,
    ),
  );
}

/// Opens s on the map's sheet. From a page: back from s reopens the pages it closed.
void showOnMap(MapSel s, {bool frame = true, bool keepTripPreview = false}) {
  if (activeTrip.value != null) {
    if (keepTripPreview) {
      final prev = activeTrip.value;
      activeTrip.value = null;
      unawaited(clearWatchTrip(city: prev?.city ?? ''));
    } else {
      stopTripFocus();
    }
  }
  final pages = pageLog.pages;
  _toMap(
    keepTrip: true,
  ); // a trip on the map stays: back reopens its route screen
  followBus.value = false;
  if (frame) _frameNext = true;
  mapSel.value = s;
  if (pages.isNotEmpty) {
    _history.clear(); // what was open on the map before the pages is not on the way back to them
    _return = pages;
  }
}

/// The whole trip on the map with [at] (its end) open: the map frames the trip (map_screen `_onSel`). Back
/// from there reopens the route screen.
void showTripOnMap(TripDraw d, MapSel at) {
  tripDraw.value = d;
  showOnMap(at, keepTripPreview: true);
}

/// The saved stops, full page (the evening notification: its last-bus card is there).
void showFavs() {
  if (navKey.currentState == null) {
    // A tapped notification at a cold start comes before the app is built: once it is.
    WidgetsBinding.instance.addPostFrameCallback((_) => showFavs());
    return;
  }
  _toMap();
  homeTab.value = 1;
  homeOpen.value = true;
  openPage(l10n.mapFavorites, const FavsScreen());
}
