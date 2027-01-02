// The home screen (docs/DESIGN-home.md): the map, a floating bar of two tabs and one sheet. Every vehicle from
// the snapshot tiles of the view (contract rev 5), or only the user's lines from /v1/lines; buses glide
// along their `path` between updates. A stop, a bus or a line opens in the sheet (one level at a time,
// «‹ Πίσω» and ✕), not on a new page; its route is drawn with arrows in travel direction, as on the
// web. With nothing open only the bar shows, as iOS Find My: «Κοντά σου» (the smart card, then the nearest
// stops grouped by stop) and «Αγαπημένα» each open the sheet half way. The layers and «πού είμαι» buttons
// share one capsule under the search field.

import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math';
import 'dart:ui' show ImageFilter;
import 'dart:ui' as ui show ImageByteFormat, MaskFilter, PictureRecorder;

import 'package:flutter/foundation.dart' show Uint8List;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey, rootBundle;
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/address_rules.dart' show AddressCheck;
import '../core/plan.dart' show TripDraw, applyPreviewLegHighlight;
import '../core/board.dart';
import '../core/city.dart' show Service, cityInName, inAnyCity, nearestCity;
import '../core/directions.dart';
import '../core/geo.dart';
import '../core/home_sheet.dart';
import '../core/live_quality.dart';
import '../core/map_geo.dart';
import '../core/marker.dart';
import '../core/models.dart';
import '../core/motion.dart';
import '../core/rider_progress.dart';
import '../core/rules.dart' show RuleKind, ruleLineKey;
import '../core/muni.dart';
import '../core/near_home.dart';
import '../core/nearby.dart';
import '../core/rail.dart';
import '../core/train_marker.dart';
import '../core/stopfix.dart';
import '../core/style_loads.dart';
import '../data/api.dart' show Api, MuniData, Place;
import '../data/basemap.dart';
import '../data/live.dart' show LiveHub;
import '../data/locate.dart';
import '../data/offline_map.dart' show prefetchCorridor;
import '../data/stopfix_store.dart';
import '../data/store.dart' hide Place;
import '../l10n/l10n.dart';
import 'connection_indicator.dart';
import 'go_home_card.dart';
import 'help.dart';
import 'favs_screen.dart';
import 'levels.dart';
import 'line_panel.dart';
import 'map_load_status.dart';
import 'map_draggable_sheet.dart';
import 'map_sel.dart';
import 'motion_fx.dart';
import 'muni_panel.dart';
import 'search.dart';
import 'station_panel.dart';
import 'stop_screen.dart';
import 'stop_arrival_summary.dart';
import 'menu.dart' show WidgetsScreen, savePlaceAt;
import 'stopfix_bar.dart';
import 'theme.dart';
import 'trip_focus.dart' show ActiveTrip, TripFocusOverlay;
import 'walk_directions.dart';
import 'vehicle_screen.dart';
import 'widgets.dart';

const _style = 'https://tiles.openfreemap.org/styles/';
const _lanePx = 3.0; // each direction drawn to the right of its travel direction (two lanes), as on the web
const _smoothMax = 60; // buses on the map up to which they move at 10 frames a second; more, once a second
// A home tab opens the sheet half way, as a line; folded, only the home bar shows (HomeBar).
const _half = .5, _mid = .54, _full = .92;

// The folded sheet: its handle (22) and one row (48: a card's back · star · close), a little air.
const _barDp = 76.0;

// The search bar under the status bar (8 + the field + 6, with air): a framed point stays below it.
const _searchDp = 72.0;

// The home bar (iOS Find My): 300 × 76 folded (its handle and the tabs), 66 open, 12 over the safe area, at least
// 16 from the sides.
const _tabsW = 300.0, _tabsDp = 76.0, _tabsOpenDp = 66.0, _tabsGap = 12.0;

// The map buttons' capsule: 50 × 147 for three buttons, 48 more for north up, 12 under the search field (its foot 56
// under the status bar).
const _capW = 50.0, _capDp = 147.0, _northDp = 48.0, _capTop = 68.0;

/// The home bar shows with nothing open on the map: a line, a bus or a stop, a followed trip and a stop fix hide it.
bool showsHomeBar(MapSel? sel, {required bool trip, required bool fixing}) =>
    sel == null && !trip && !fixing;

/// Returns true when the 100 ms `_glide` timer should run a frame. Intermediate 10 Hz frames
/// ([vehiclesOnly]) are skipped when system Reduce Motion / Remove Animations is enabled
/// ([motionReduced]), and all frames are skipped while the app is backgrounded ([paused]) or
/// the map is hidden (![shown]).
bool shouldGlideFrame({
  required bool vehiclesOnly,
  required bool motionReduced,
  required bool paused,
  required bool shown,
  required bool busy,
  required int vehiclesShown,
  required int smoothMax,
}) {
  if (paused || !shown) return false;
  if (vehiclesOnly &&
      (motionReduced ||
          busy ||
          vehiclesShown == 0 ||
          vehiclesShown > smoothMax)) {
    return false;
  }
  return true;
}

/// The map's foot the folded home bar covers ([navBottom]: the navigation bar or home indicator), as a sheet extent.
double homeBarExtent(double h, double navBottom) =>
    (_tabsGap + _tabsDp + navBottom) / h;

/// Keep routes, vehicles and stops balanced so a generous strip of map stays visible above the sheet.
double sheetExtentFor(MapSel? sel) => switch (sel) {
  StationSel(fromTrip: true) => _half,
  StopSel() || StationSel() => _mid,
  BusSel() || LineSel() || MuniSel() || PlaceSel() || MuniStopSel() => _half,
  null => _half,
};

/// The sheet folded (map-first): a thin bar of its handle and one row, above the navigation bar or home indicator
/// ([navBottom]) of a map [h] high; on a tiny map at most a third of it.
double collapsedExtent(double h, double navBottom) =>
    ((_barDp + navBottom) / h).clamp(.05, .33);

/// A tap on the sheet's handle (as the web's sheets, #27): folded, it opens to its place ([rest]); at its place or
/// between, to all of it; all of it folds it.
double sheetTapExtent(
  double at, {
  required double collapsed,
  required double rest,
}) {
  if (at <= collapsed + .03) return rest;
  if (at < _full - .03) return _full;
  return collapsed;
}

/// The sheet size a selection's camera frames for: its own when the map above it has room (a bus, a place, home);
/// a sheet that opens high (a stop or station) leaves a strip, so the camera frames the map a swipe down shows.
double viewExtent(double extent, double collapsed) =>
    extent <= .6 ? extent : collapsed;

/// Where a focused point sits, logical px from the map's top: midway between the search bar ([top]) and the sheet.
double focusY(double h, double top, double extent) =>
    (top + h * (1 - extent)) / 2;

// MapLibre's world: 512 logical px at zoom 0, on Android and iOS alike (the platforms' screen points differ:
// physical px on Android, points on iOS, so the camera is placed by this arithmetic, not by toScreenLocation).
double _worldPx(double zoom) => 512 * pow(2, zoom).toDouble();
double _mx(double lon, double s) => (lon + 180) / 360 * s;
double _my(double lat, double s) {
  final r = lat * pi / 180;
  return (1 - log(tan(r) + 1 / cos(r)) / pi) / 2 * s;
}

/// Where [p] lies on the map, in logical px from the camera's centre (x right, y down), for a camera at [centre],
/// [zoom] and [bearing] (degrees, the direction up on the screen). Web Mercator, no tilt.
Offset screenOffset(Pt centre, double zoom, double bearing, Pt p) {
  final s = _worldPx(zoom), b = bearing * pi / 180;
  final dx = _mx(p.$2, s) - _mx(centre.$2, s),
      dy = _my(p.$1, s) - _my(centre.$1, s);
  return Offset(dx * cos(b) + dy * sin(b), -dx * sin(b) + dy * cos(b));
}

/// The camera centre that shows [p] at [at] (logical px from the centre) at [zoom] and [bearing]: screenOffset's inverse.
Pt centreFor(Pt p, double zoom, double bearing, Offset at) {
  final s = _worldPx(zoom), b = bearing * pi / 180;
  final wx = at.dx * cos(b) - at.dy * sin(b),
      wy = at.dx * sin(b) + at.dy * cos(b);
  final x = _mx(p.$2, s) - wx, y = _my(p.$1, s) - wy;
  return (atan(_sinh(pi * (1 - 2 * y / s))) * 180 / pi, x / s * 360 - 180);
}

double _sinh(double x) => (exp(x) - exp(-x)) / 2;

/// The points a line's camera fit frames: its picked directions ([variants]); all of them when none is picked, or
/// none of the picked is in the static any more.
List<Pt> lineFramePts(LineStatic st, Set<String>? variants) {
  final picked = [
    for (final e in st.variants.entries)
      if (variants?.contains(e.key) ?? true) ...e.value.shape,
  ];
  return picked.isNotEmpty
      ? picked
      : [for (final v in st.variants.values) ...v.shape];
}

/// Metro, tram and suburban rail station dots on the map: kept visible and tappable even while a bus or line
/// card is open so riders can explore freely. Only rail tracks step aside via [railTracksVisible].
(bool, bool, bool) railLayers(
  MapSel? sel, {
  required bool city,
  required bool metro,
  required bool tram,
  required bool rail,
}) {
  return (city && metro, city && tram, city && rail);
}

/// Rail tracks (and live rail trains) step aside while a bus or line card is open so the active route reads clearly.
bool railTracksVisible(MapSel? sel, {required bool tracks}) =>
    tracks && !(sel is BusSel || sel is LineSel || sel is MuniSel);

/// A camera fit's top and bottom padding on a map [h] high: together at most 65% of it, or the fit has no room left
/// for its points. The top (the search bar) gives way first, down to 80; then both shrink in proportion. The bottom
/// keeps the points above the half-open sheet as long as it can.
({double top, double bottom}) fitPadding(double h, double top, double bottom) {
  final cap = h * .65;
  if (top + bottom <= cap) return (top: top, bottom: bottom);
  final t = max(min(top, 80.0), cap - bottom);
  if (t + bottom <= cap) return (top: t, bottom: bottom);
  final k = cap / (t + bottom);
  return (top: t * k, bottom: bottom * k);
}

/// The grey of a line's directions that were not picked (UX v2 2D/2E).
const mutedRouteHex = '#9AA0A6';

/// The routes of the open lines, as core/map_geo.dart `routesGeo`. With [others] (a line opened on picked
/// directions, UX v2 2D/2E), its other directions come first, thin and grey (`muted`, no casing, no arrows), so
/// they lie under the picked ones, which are then drawn bold. `w` and `op`: the line's width and opacity.
List<Map<String, Object>> lineRouteFeatures(
  Iterable<DrawnLine> lines, {
  bool others = false,
}) {
  Map<String, Object> feature(
    DrawnLine l,
    MapEntry<String, Variant> e,
    Map<String, Object> look,
  ) => {
    'type': 'Feature',
    'properties': {'line': l.line, 'variant': e.key, 'color': l.color, ...look},
    'geometry': {
      'type': 'LineString',
      'coordinates': [
        for (final p in e.value.shape) [p.$2, p.$1],
      ],
    },
  };
  bool picked(DrawnLine l, String v) => l.only == null || l.only!.contains(v);
  bool hasOthers(DrawnLine l) =>
      others && l.only != null && l.st.variants.keys.any((v) => !picked(l, v));
  return [
    for (final l in lines)
      if (hasOthers(l))
        for (final e in l.st.variants.entries)
          if (!picked(l, e.key))
            feature(l, e, {
              'color': mutedRouteHex,
              'w': 3.5,
              'op': .45,
              'muted': true,
            }),
    for (final l in lines)
      for (final e in l.st.variants.entries)
        if (picked(l, e.key))
          feature(l, e, hasOthers(l) ? {'w': 5.5, 'op': .9} : const {}),
  ];
}

/// The stop of a line's route tap: its stop id stays explicit even without a trips index.
@visibleForTesting
StopRef routeStopRef(LineStatic st, String stopId, TripIndex? ix) {
  final s = st.stops[stopId]!;
  final lines = ix == null
      ? const <String>[]
      : linesAt(ix, s.name, s.lat, s.lon, stopId: stopId);
  return StopRef(
    name: s.name,
    lat: s.lat,
    lon: s.lon,
    lines: lines.isEmpty ? [st.id] : lines,
    stopId: stopId,
  );
}

/// Where a followed trip starts, gets on, changes, gets off and ends: each place once, in order.
List<Pt> tripStopPts(ActiveTrip trip) {
  final out = <Pt>[];
  void add(Pt? p) {
    if (p != null && !out.contains(p)) out.add(p);
  }

  add(trip.from.pts.firstOrNull);
  for (final s in trip.steps) {
    add(s.fromAt);
    add(s.toAt);
  }
  add(trip.to.pts.firstOrNull);
  return out;
}

/// Whether an empty-map tap should dismiss the currently open card instead of dropping a nearby pin.
bool handleEmptyMapTap() {
  if (mapSel.value != null) {
    mapSel.value = null;
    return true;
  }
  return false;
}

/// Whether a map selection should move/zoom the camera.
/// Selections from explicit entry points (search, favourites, menu, planner, deep links) opt in;
/// direct map taps, in-card taps, direction toggles and Back leave the camera calm unless [autoFrame] is on.
bool shouldFrameSelection({
  required bool fromMap,
  bool force = false,
  bool autoFrame = false,
}) => force || autoFrame || !fromMap;

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});
  @override
  State<MapScreen> createState() => MapScreenState();
}

// A newer style load took over: this setup stops.
class _Superseded implements Exception {
  const _Superseded();
}

class MapScreenState extends State<MapScreen> with WidgetsBindingObserver {
  MapLibreMapController? _map;
  final _searchScope = FocusScopeNode(debugLabel: 'searchOverlay');
  final _searchTriggerFocus = FocusNode(debugLabel: 'searchTrigger');

  @visibleForTesting
  MapLibreMapController? get controller => _map;
  @visibleForTesting
  (bool, bool, bool)? get visibleRail =>
      _rail == null ? null : (_rail!.$1, _rail!.$2, _rail!.$3);
  @visibleForTesting
  bool get visibleTracks => _rail?.$4 ?? false;
  @visibleForTesting
  Pt? shownBus(String line, String id) => _motion.shown('$line|$id');
  @visibleForTesting
  void attachMapForTest(MapLibreMapController controller) {
    _map = controller;
    _styled = true;
  }

  @visibleForTesting
  Future<void> drawForTest({bool vehiclesOnly = false}) =>
      _draw(vehiclesOnly: vehiclesOnly);

  bool _styled = false;
  bool _retrySetup =
      false; // the current style's setup failed: _loadTiles runs it again
  final _loads =
      StyleLoads(); // one setup per style load, then its metro, rail and stops
  final _tiles = <String, List<Vehicle>>{}; // "z/x/y" → vehicles
  Set<String> _want = {};
  int _z = 13;
  Timer? _refresh, _glide;
  final _motion = Motion();
  // "Am I on a bus?": the phone's fixes and the shown buses near it, the last 90 s.
  Timer? _boardTimer;
  final _myTrack = <Fix>[];
  final _busTrack = <String, List<Fix>>{};
  String? _offered;
  int _onBusT = 0; // when the GPS check last put the phone on a bus (s)
  Pt? _me;
  ({Pt at, double accuracy, double speed, int t})? _deviceFix;
  final _riderAlong = <String, double>{};
  final _riderProgressCache =
      <String, ({int t, String variant, RiderProgress? progress})>{};
  Pt? _nearPin;

  void _pinNearby(Pt at) {
    FocusScope.of(context).unfocus();
    closeSearchIfOpen();
    mapSel.value = null;
    homeTab.value = 0;
    homeOpen.value = true;
    setState(() {
      _nearPin = at;
      _centred = _compass = false;
    });
    _sheetTo(_half);
    _draw();
    _focus(at.$1, at.$2, 16, _half);
  }

  void _clearPin() {
    if (_nearPin == null) return;
    setState(() => _nearPin = null);
    _draw();
  }

  // The user's fix outside every city (Lefkada): only the blue dot and a message; the nearby stops, the
  // planner and the camera ignore it.
  Pt? _away;
  // «Πού είμαι» as in Google Maps: a first tap centres on the user, a second turns the map with the phone's
  // compass (MapLibre's own heading), a third puts north back up. A drag leaves the compass mode.
  bool _centred = false, _compass = false;
  bool _pendingInitialFrame =
      false; // an opt-in selection arrived before MapLibre controller existed
  void _selectFromMap(MapSel sel) {
    mapSel.value = sel;
  }

  void _onFrameTrigger() {
    if (!mounted || mapSel.value == null) return;
    _frame(mapSel.value, force: true);
  }

  final _bearing = ValueNotifier<double>(
    0,
  ); // the map's rotation, degrees; a needle shows when it is not north-up
  bool _located = false; // the first position request has answered (with a place or without)
  List<Station> _metroSt = const [],
      _railSt = const []; // for the nearest stops
  Map<String, String> _corridorNames =
      const {}; // a suburban corridor's id → «Πειραιάς – Αεροδρόμιο»
  TripIndex? _ix;
  String? _styleFor;
  final _sheetKey = GlobalKey<MapDraggableSheetState>();
  double? get _sheetSize {
    final sheet = _sheetKey.currentState;
    return sheet != null && sheet.isAttached ? sheet.size : null;
  }

  // The sheet's size, set while it is dragged: only the map buttons and the search listen, so a drag never
  // rebuilds the map.
  final _extent = ValueNotifier<double>(0);
  AppStore? _store; // drawn again when they change (didChangeDependencies)
  LiveHub? _live;
  Api? _api;
  int _cityGen =
      0; // bumped on a city change, so an old city's tile answer is ignored
  ActiveTrip? _trip; // the followed trip whose steps are listened to
  String _routesKey =
      ''; // what the route layers show now: redrawn only when it changes
  String _placesKey = ''; // what the saved-places layer shows now: redrawn only when places/theme/trip change
  final Map<String, String> _placeImages =
      {}; // emoji|dark -> MapLibre image id registered on the current style
  List<SavedPlace> _drawnPlaces = const [];
  int _routesGen =
      0; // the newest route draw; an older one stops before writing
  String?
  _routesPending; // the key being drawn: the same draw is not started twice
  Future<void> _routeWriteTail = Future.value();
  // Live quality (web v0.2.38): the lines whose levels are asked for (the open line, my lines), the slow segments drawn
  // as a halo under the open route (redrawn when the levels or the route change), and the words of each for a tap.
  String _qKey = '';
  int _qAt = 0;
  String _haloKey = '';
  Map<String, LineStatic> _drawnStatics = {};
  Map<String, Set<String>?> _drawnOnly = {};
  Map<String, ({String text, QualityLevel level})> _haloTips = {};
  Pt? _followedAt; // where "follow" last centred the bus
  (bool, bool, bool, bool)?
  _rail; // metro, tram and suburban rail visibility applied to the map
  Map<String, dynamic>?
  _metroJson; // metro.json: a tapped station is found by its index
  double _h = 700; // the map's height: the sheet's sizes are fractions of it
  double _top = 120; // the search bar's foot, logical px from the map's top: framed points stay below it
  double _collapsed = .12; // the folded sheet (collapsedExtent)
  double _barCover =
      .12; // the map's foot the folded home bar covers (homeBarExtent)
  double _homeAt = _half; // the open home sheet's size when a selection covered it: closing it comes back to it
  MapSel? _selWas; // the selection before the newest one
  LineSel? _browsed; // the user moved the map while this line was loading
  LineStatic? _routeSt; // the line whose stops are drawn on its route: a tap on one opens it
  Map<String, MuniStop>?
  _muniStops; // the open municipal line's stops are drawn: a tap opens one
  String?
  _dark,
  _light; // cached style JSON; the remote URL only until the first cache read
  final _near = NearMemo(); // the home sheet's nearest stops, searched again only when they can change

  bool _paused = false;
  bool _vehiclesWasEmpty = true;
  int _vehiclesShown = 0; // drawn by the last draw; the 10 Hz in-between frames run only for a few (cost per frame)
  bool _vehiclesBusy = false; // an in-between frame still on its way to the map
  int _fullAt = 0; // ms of the last full draw from the timer
  bool _drawBusy = false;
  bool _fullDrawPending = false;
  VoidCallback? _retryCb;

  @override
  void initState() {
    super.initState();
    mapLoadStatus.reset();
    _retryCb = _retryInitialLoad;
    mapLoadStatus.onRetry = _retryCb;
    _glide = Timer.periodic(const Duration(milliseconds: 100), (_) {
      // Draw intermediate vehicle frames between the once-a-second full map updates (by the clock: ticks can be
      // skipped). Only while few buses are drawn (a line or the city zoomed in): each frame sends all of them.
      if (!mounted) return;
      final now = DateTime.now().millisecondsSinceEpoch;
      final vehiclesOnly = now - _fullAt < 1000;
      if (!shouldGlideFrame(
        vehiclesOnly: vehiclesOnly,
        motionReduced: motionOff(context),
        paused: _paused,
        shown: mapShown(context),
        busy: _vehiclesBusy,
        vehiclesShown: _vehiclesShown,
        smoothMax: _smoothMax,
      )) {
        return;
      }
      if (!vehiclesOnly) {
        _fullAt = now;
        _draw();
        return;
      }
      _vehiclesBusy = true;
      _draw(vehiclesOnly: true).whenComplete(() => _vehiclesBusy = false);
    });
    _refresh = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!_paused && mapShown(context)) _loadTiles(force: true);
    });
    _boardTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _sampleBoard(),
    );
    Future.wait([cachedStyle(dark: true), cachedStyle(dark: false)])
        .then((styles) {
          if (!mounted) return;
          final dark = styles[0], light = styles[1];
          if (dark != null || light != null)
            setState(() {
              _dark = dark ?? _dark;
              _light = light ?? _light;
            });
          Future.wait([darkStyle(), lightStyle()]).then((styles) {
            if (!mounted) return;
            final dark = styles[0], light = styles[1];
            if (dark != null || light != null)
              setState(() {
                _dark = dark ?? _dark;
                _light = light ?? _light;
              });
          });
        });
    mapSel.addListener(_onSel);
    mapFrameTrigger.addListener(_onFrameTrigger);
    homeOpen.addListener(_onHome);
    homeTab.addListener(_clearPin);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && mapSel.value == null && homeOpen.value)
        _sheetTo(_half); // «Αγαπημένα» from a notification
    });
    if (mapSel.value != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && mapSel.value != null) _onSel();
      });
    }
    tripDraw.addListener(_onTripDraw);
    tripEnds.addListener(_drawTrip);
    tripPreviewLeg.addListener(_drawTrip);
    activeTrip.addListener(_onActiveTrip);
    _trip = activeTrip.value?..currentLegIndex.addListener(_onLeg);
    stopFix.addListener(_onFix);
    addressPin.addListener(_onAddrPin);
    plannerMapPick.addListener(_onPlannerMapPick);
    WidgetsBinding.instance.addObserver(this);
    knownPosition(anywhere: true).then((p) {
      if (!mounted) return;
      final away = p != null && !inAnyCity(p.$1, p.$2);
      setState(() {
        _located = true;
        if (away) {
          _away = p;
        } else {
          _me = p ?? _me;
        }
      });
      if (p == null || away) return;
      if (mapSel.value == null && _nearPin == null && _inCity(p))
        _focus(p.$1, p.$2, 15, _cover());
      _offerCity(p);
    });
  }

  // A fix outside every city: the dot and a message, the camera stays. true: it was outside.
  bool _outside(Pt p) {
    if (inAnyCity(p.$1, p.$2)) return false;
    setState(() => _away = p);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.l10n.mapOutsideCities)));
    return true;
  }

  // The location counts for the map's start only in the open city: from Athens, Thessaloniki starts at its centre.
  // The city of a fix is the nearest centre within its radius, as the web (app#61: 30 cities).
  bool _inCity(Pt p) => nearestCity(p.$1, p.$2) == Deps.of(context).api.city;

  // A fix in another city the app knows (Patras with Athens open): one message that opens it, never a switch
  // by itself (the user picked the open city).
  void _offerCity(Pt p) {
    final d = Deps.of(context);
    final c = nearestCity(p.$1, p.$2);
    if (c == null || c == d.api.city) return;
    final l = context.l10n;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar() // the newest fix's offer only
      ..showSnackBar(
        SnackBar(
          content: Text(l.mapInCityGo(cityInName(c, l))),
          duration: const Duration(seconds: 8),
          action: SnackBarAction(
            label: l.mapInCityOpen,
            onPressed: () => d.store.setCity(c),
          ),
        ),
      );
  }

  // The map is drawn again when the store or the live data change, not on every build.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final d = Deps.of(context);
    if (!identical(_store, d.store)) {
      _store?.removeListener(_onData);
      _store = d.store..addListener(_onData);
    }
    if (!identical(_live, d.live)) {
      _live?.removeListener(_onData);
      _live = d.live..addListener(_onData);
    }
    if (!identical(_api, d.api)) {
      _api = d.api;
      _cityGen++;
    }
  }

  void _onData() => _draw();

  // Follow mode keeps the city's markers on the map and steps into the trip's corridor once.
  void _onActiveTrip() {
    final t = activeTrip.value;
    if (identical(t, _trip)) return;
    _trip?.currentLegIndex.removeListener(_onLeg);
    _trip = t?..currentLegIndex.addListener(_onLeg);
    if (!mounted) return;
    setState(() {});
    _routesKey = '';
    _haloKey = '';
    _routesPending = null;
    _routesGen++;
    _drawTrip();
    _draw();
    if (t != null) {
      if (!_tripFramed && _map != null) {
        _tripFramed = true;
        _fitTripFocus(t);
      }
      final points = t.draw?.points ?? tripStopPts(t);
      unawaited(
        prefetchCorridor(
          points,
          dark: Theme.of(context).brightness == Brightness.dark,
        ),
      );
    }
  }

  // The next step: the bus shown is the next one to ride.
  void _onLeg() => _draw();

  void _focusTripPoint(Pt p) {
    final m = _map;
    if (m == null) return;
    // Put the rider in the open band between the guidance card and the controls.
    final top = min(360.0, _h * .5), bottom = min(110.0, _h * .2);
    final y = (top + _h - bottom) / 2;
    final c = centreFor(
      p,
      16,
      m.cameraPosition?.bearing ?? 0,
      Offset(0, y - _h / 2),
    );
    m.animateCamera(CameraUpdate.newLatLngZoom(LatLng(c.$1, c.$2), 16));
  }

  void _fitTripFocus(ActiveTrip trip) {
    final pts = trip.draw?.points ?? const <Pt>[];
    _fitPts(
      pts.isNotEmpty ? pts : tripStopPts(trip),
      top: min(220, _h * .35),
      bottom: min(110, _h * .2),
    );
  }

  @override
  void dispose() {
    mapSel.removeListener(_onSel);
    mapFrameTrigger.removeListener(_onFrameTrigger);
    homeOpen.removeListener(_onHome);
    homeTab.removeListener(_clearPin);
    tripDraw.removeListener(_onTripDraw);
    tripEnds.removeListener(_drawTrip);
    tripPreviewLeg.removeListener(_drawTrip);
    activeTrip.removeListener(_onActiveTrip);
    _trip?.currentLegIndex.removeListener(_onLeg);
    _store?.removeListener(_onData);
    _live?.removeListener(_onData);
    _extent.dispose();
    _searchScope.dispose();
    _searchTriggerFocus.dispose();
    stopFix.removeListener(_onFix);
    stopFix.value = null;
    addressPin.removeListener(_onAddrPin);
    addressPin.value = null;
    plannerMapPick.removeListener(_onPlannerMapPick);
    plannerMapPick.value = null;
    WidgetsBinding.instance.removeObserver(this);
    _refresh?.cancel();
    _glide?.cancel();
    _boardTimer?.cancel();
    _bearing.dispose();
    if (mapLoadStatus.onRetry == _retryCb) mapLoadStatus.onRetry = null;
    super.dispose();
  }

  void _retryInitialLoad() {
    if (!mounted) return;
    _loadTiles(force: true, retry: true).ignore();
  }

  // Paused: the boarding check starts its minute again.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _paused = true;
      _forgetTracks();
    } else {
      _paused = false;
      _draw();
      // Back in the app, maybe elsewhere or from the location settings: the nearest stops from a new
      // fix (never asks).
      quietPosition().then((p) {
        if (mounted && p != null) setState(() => _me = p);
      });
    }
  }

  void _forgetTracks() {
    _myTrack.clear();
    _busTrack.clear();
  }

  // A new selection: the sheet opens to its size (sheetExtentFor) and the map moves to it.
  // «Λάθος θέση στάσης;»: the blue pin follows the fix; at its start the map closes in on the stop.
  StopFix? _fixWas;
  void _onFix() {
    final f = stopFix.value;
    if (f != null && _fixWas == null)
      _map?.animateCamera(
        CameraUpdate.newLatLngZoom(LatLng(f.from.$1, f.from.$2), 18),
      );
    _fixWas = f;
    _map?.setGeoJsonSource('fixpin', {
      'type': 'FeatureCollection',
      'features': [
        if (f != null)
          {
            'type': 'Feature',
            'properties': <String, Object>{},
            'geometry': {
              'type': 'Point',
              'coordinates': [f.at.$2, f.at.$1],
            },
          },
      ],
    });
    if (mounted) setState(() {});
  }

  // Address confirmation (PlacePanel): a blue pin the user moves by tapping the map. It starts at the result's
  // point (or the first Cadastre candidate) and the map closes in above the card. Only a confirmed point routes.
  AddressPin? _addrWas;
  void _onAddrPin() {
    final a = addressPin.value;
    if (a != null && _addrWas == null) {
      _focus(
        a.at.$1,
        a.at.$2,
        17,
        viewExtent(sheetExtentFor(mapSel.value), _collapsed),
      );
    }
    _addrWas = a;
    final at = plannerMapPick.value?.other ?? a?.at;
    _map?.setGeoJsonSource('addrpin', {
      'type': 'FeatureCollection',
      'features': [
        if (at != null)
          {
            'type': 'Feature',
            'properties': <String, Object>{},
            'geometry': {
              'type': 'Point',
              'coordinates': [at.$2, at.$1],
            },
          },
      ],
    });
    if (mounted) {
      setState(() {});
      _draw();
    }
  }

  void _onPlannerMapPick() {
    if (plannerMapPick.value?.other case final other?) {
      _focus(other.$1, other.$2, 15, 0);
    }
    _onAddrPin();
  }

  bool _addrTap(LatLng at) {
    final a = addressPin.value;
    if (a == null) return false;
    addressPin.value = (place: a.place, at: (at.latitude, at.longitude));
    return true;
  }

  TripDraw? _vehicleDraw;
  Vehicle? _plannedVehicle;
  bool _plannedVehicleBusy = false;
  int _plannedVehicleAsked = 0;
  TripDraw? _askedVehicleDraw;

  Future<void> _loadPlannedVehicle() async {
    final draw = tripDraw.value;
    final tracked = draw?.firstVehicle;
    if (tracked == null || _plannedVehicleBusy || !mapShown(context)) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (_askedVehicleDraw == draw && now - _plannedVehicleAsked < 20000) return;
    _askedVehicleDraw = draw;
    _plannedVehicleAsked = now;
    _plannedVehicleBusy = true;
    try {
      final vehicle = await Deps.of(context).api.plannedVehicle(tracked);
      if (!mounted || tripDraw.value != draw) return;
      final first = _vehicleDraw != draw;
      _vehicleDraw = draw;
      if (vehicle != null || first) {
        _plannedVehicle = vehicle;
      }
      _draw();
    } finally {
      _plannedVehicleBusy = false;
    }
  }

  bool _tripFramed = false;
  int? _hoveredTripLeg;
  bool _checkingTripLeg = false;

  void _onTripDraw() {
    if (!tripInFocus) _tripFramed = false;
    _hoveredTripLeg = null;
    _drawTrip();
    unawaited(_draw());
  }

  void _drawTrip() {
    if (!_styled) return; // the style's setup draws it once it is ready
    final draw = tripDraw.value;
    _map?.setGeoJsonSource(
      'trip-plan',
      draw == null
          ? _empty
          : applyPreviewLegHighlight(
              draw.geo,
              _hoveredTripLeg ?? tripPreviewLeg.value,
            ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_loadPlannedVehicle());
    });
    final trip = activeTrip.value;
    final ends = tripEnds.value;
    _map?.setGeoJsonSource('trip-stops', {
      'type': 'FeatureCollection',
      'features': [
        if (trip != null)
          for (final p in tripStopPts(trip))
            {
              'type': 'Feature',
              'properties': <String, Object>{},
              'geometry': {
                'type': 'Point',
                'coordinates': [p.$2, p.$1],
              },
            },
        for (final (label, point) in [('A', ends?.from), ('B', ends?.to)])
          if (point case final p?)
            {
              'type': 'Feature',
              'properties': {'end': label},
              'geometry': {
                'type': 'Point',
                'coordinates': [p.$2, p.$1],
              },
            },
      ],
    });
  }

  // A tap on the map while fixing a stop moves the pin there, and does nothing else.
  bool _fixTap(LatLng at) {
    final f = stopFix.value;
    if (f == null) return false;
    stopFix.value = f.moved((at.latitude, at.longitude));
    return true;
  }

  Future<bool> _sendFix(StopFix f) async {
    final d = Deps.of(context);
    final info = await PackageInfo.fromPlatform();
    final prefs = d.store.prefs;
    final ok = await d.api.sendFeedback(
      text: stopReportText(
        stop: f.id,
        name: f.name,
        from: f.from,
        at: f.at,
        device: deviceId(prefs),
      ),
      version: '${info.version}+${info.buildNumber}',
      page: 'app/stop/${f.id}',
      ua: 'Στάσεις app · ${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
    );
    if (ok) await markReported(prefs, f.id);
    return ok;
  }

  void _onSel() {
    if (!mounted) return;
    setState(() {});
    final s = mapSel.value;
    final wantFrame = takeFrameRequest();
    final browsed = _browsed;
    _browsed = null;
    // Over an open home tab: closing the selection comes back to the tab at the height it had.
    final size = _sheetSize;
    if (_selWas == null && s != null && homeOpen.value && size != null)
      _homeAt = size.clamp(_half, _full);
    _selWas = s;
    followBus.value = false; // never jerk the camera chasing a bus unless the user explicitly asks to follow
    // Closed: the map as it was before, the home tab open or only its bar.
    final to = s != null
        ? sheetExtentFor(s)
        : homeOpen.value
        ? _homeAt
        : _collapsed;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _sheetKey.currentState?.moveTo(
        to,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
    _routesKey = '';
    _haloKey = '';
    _routesPending = null;
    _routesGen++;
    _draw();
    if (s != null && wantFrame && _map == null) {
      _pendingInitialFrame = true;
    } else if (s == null) {
      _pendingInitialFrame = false;
    }
    _frame(s, previous: browsed, fromMap: !wantFrame);
  }

  // A home tab opens the sheet half way; folded, it goes down under the bar and hides (the sheet's Offstage). Another
  // tab keeps the height. A selection keeps the sheet: the home state waits under it.
  void _onHome() {
    if (!mounted) return;
    setState(() {});
    if (mapSel.value != null) return;
    _homeAt = _half;
    if (!homeOpen.value) _clearPin();
    if (!homeOpen.value && (_sheetSize ?? 1) <= _collapsed + .03)
      return; // dragged down there already
    if (!homeOpen.value) {
      _sheetTo(_collapsed);
      return;
    }
    // A changed tab restores its list offset after layout. That jump cancels
    // motion on the shared scroll position, so start opening after it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && homeOpen.value && mapSel.value == null) _sheetTo(_half);
    });
  }

  // How much of the map's foot the sheet or the folded home bar covers now, as a sheet extent: a framed point stays
  // above it.
  double _cover() {
    if (mapSel.value == null && !homeOpen.value) return _barCover;
    return viewExtent(_sheetSize ?? _extent.value, _collapsed);
  }

  // The camera goes to a selection, framed in the map its sheet leaves free (viewExtent). Before the map exists (a
  // link opened the app) onMapCreated calls it again.
  void _frame(
    MapSel? s, {
    LineSel? previous,
    bool fromMap = false,
    bool force = false,
  }) {
    if (tripInFocus && fromMap && !force) return;
    if (!shouldFrameSelection(
      fromMap: fromMap,
      force: force,
      autoFrame: Deps.of(context).store.autoFrame,
    ))
      return;
    final ext = viewExtent(sheetExtentFor(s), _collapsed);
    switch (s) {
      case StopSel(:final stop):
        _reveal(stop.lat, stop.lon, ext);
      case BusSel(:final line, :final vehicleId, :final at):
        final v = _vehicles(Deps.of(context).store)
            .where((x) => x.id == vehicleId && x.line == line)
            .firstOrNull;
        final p = v == null
            ? at
            : _glidePos(
                v,
                DateTime.now().millisecondsSinceEpoch / 1000,
              ); // where it is drawn
        if (p != null) {
          _followedAt = p; // this focus is the first follow step
          _focus(p.$1, p.$2, max(_map?.cameraPosition?.zoom ?? 15, 15), ext);
        }
      case PlaceSel(:final at):
        // The end of a trip shown whole (the route screen's map button): the trip is framed, not the place.
        if (tripDraw.value case final d?) {
          if (!_tripFramed && _map != null) {
            _tripFramed = true;
            _fitPts(d.points, extent: ext);
          }
        } else {
          _focus(at.$1, at.$2, 16, ext);
        }
      case StationSel(:final at):
        _reveal(at.$1, at.$2, ext);
      case LineSel(:final line, :final variants):
        // The static can come seconds later: by then the user may be looking elsewhere on the map.
        Deps.of(context).api.lineStatic(line).then((st) {
          if (!mounted || !identical(mapSel.value, s) || identical(_browsed, s))
            return;
          // LinePanel resolves the default direction of a two-way line after loading.
          // It is still the same selection, even though its variants have just appeared.
          final resolving =
              previous?.line == line && previous?.variants == null;
          // When explicitly forced (e.g. «Όλη η γραμμή» button), always fit the active variants.
          if (!force &&
              (variants == null || resolving) &&
              directionGroups(st).length == 2)
            return;
          _fitPts(lineFramePts(st, variants), extent: ext);
        }).ignore();
      case MuniSel(:final card):
        _fitPts([
          for (final r in card.routes)
            for (final part in r.shape) ...part,
        ], extent: ext);
      case MuniStopSel(:final stop):
        _reveal(stop.lat, stop.lon, ext);
      case null:
    }
  }

  // Puts a point midway between the search bar and a sheet at [extent] (focusY), in one glide. The centre comes from
  // the map's own arithmetic (centreFor): no round trip through screen pixels, whose unit differs per platform.
  Future<void> _focus(
    double lat,
    double lon,
    double zoom,
    double extent,
  ) async {
    final m = _map;
    if (m == null) return;
    final c = centreFor(
      (lat, lon),
      zoom,
      m.cameraPosition?.bearing ?? 0,
      Offset(0, focusY(_h, _top, extent) - _h / 2),
    );
    await m.animateCamera(CameraUpdate.newLatLngZoom(LatLng(c.$1, c.$2), zoom));
  }

  // A stop: the map keeps its zoom (from far out, 15) and moves only when the stop is off screen or
  // under the sheet at [extent], so a tap on a stop does not jump the map.
  Future<void> _reveal(double lat, double lon, double extent) async {
    final m = _map;
    final cam = m?.cameraPosition;
    if (m == null || cam == null) return;
    final z = cam.zoom;
    if (z < 14) return _focus(lat, lon, 15, extent); // stops show from 14
    final w = MediaQuery.sizeOf(context).width;
    final o = screenOffset(
      (cam.target.latitude, cam.target.longitude),
      z,
      cam.bearing,
      (lat, lon),
    );
    final x = w / 2 + o.dx, y = _h / 2 + o.dy;
    if (x > 24 && x < w - 24 && y > _top && y < _h * (1 - extent) - 24) return;
    await _focus(lat, lon, z, extent);
  }

  // Compute one north-up camera, with no native padding. On Android a padded bounds
  // fit can shift the next point focus too, putting a selected bus under the search bar.
  void _fitPts(
    Iterable<Pt> pts, {
    double? top,
    double? bottom,
    double extent = _half,
  }) {
    var s = 90.0, w = 180.0, n = -90.0, e = -180.0;
    for (final p in pts) {
      s = min(s, p.$1);
      n = max(n, p.$1);
      w = min(w, p.$2);
      e = max(e, p.$2);
    }
    if (s > n || !mounted) return;
    final pad = fitPadding(_h, top ?? _top, bottom ?? _h * extent + 24);
    final size = screenOffset((n, w), 0, 0, (s, e));
    final width = max(1.0, MediaQuery.sizeOf(context).width - 64);
    final height = _h - pad.top - pad.bottom;
    final scale = min(width / size.dx, height / size.dy);
    final zoom = (log(scale) / ln2).clamp(0.0, 18.0);
    final mid = centreFor((n, w), 0, 0, -size / 2);
    final target = centreFor(
      mid,
      zoom,
      0,
      Offset(0, (pad.top - pad.bottom) / 2),
    );
    _map?.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(target: LatLng(target.$1, target.$2), zoom: zoom),
      ),
    );
  }

  // Each style load gets its own setup (core/style_loads.dart): in dark mode the lightened style
  // replaces the first one while its setup can still run, and the new style starts empty.
  // A setup that failed on the current style (a native error while the style settles) is tried again
  // at the next tile refresh; before, that style stayed without lines.
  Future<void> _onStyle() => _loads.load(
    (current) => _addLayers(current).catchError((Object e) {
      if (e is _Superseded || !current() || !mounted) return;
      debugPrint('map setup failed, tried again at the next refresh: $e');
      _retrySetup = true;
    }),
  );

  Future<void> _addLayers(bool Function() current) async {
    final m = _map!;
    if (!mounted) return;
    final style = _styleFor;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final halo = dark ? '#1B1D21' : '#FFFFFF';
    // A newer style load or style stops this setup; iOS can report one load twice, so what the style
    // already has is skipped (adding it again throws sourceAlreadyExists).
    void check() {
      if (!current() || !mounted || _styleFor != style)
        throw const _Superseded();
    }

    const iconNames = [
      'stop',
      'metro',
      'tram',
      'bus',
      'darkbus',
      'train',
      'streetcar',
    ];
    final (sources, layers, iconData) = await (
      m.getSourceIds(),
      m.getLayerIds(),
      Future.wait([
        for (final icon in iconNames) rootBundle.load('assets/map/$icon.png'),
      ]),
    ).wait;
    final have = {...sources, for (final id in layers) '$id'};
    Future<void> add(String id, Future<void> Function() step) async {
      check();
      if (!have.contains(id)) await step();
    }

    _styled = false;
    _retrySetup = false;
    _routesKey = '';
    _placesKey = '';
    _placeImages.clear();
    _haloKey = '';
    _routesPending = null;
    _routesGen++;
    _rail = null;
    if (!mounted) return;
    final showTracks = Deps.of(context).store.showTracks;
    final walkColor = dark ? '#B8C4D4' : '#4A5568';
    final walkCasing = dark ? '#1B1D21' : '#FFFFFF';
    // MapLibre iOS decodes at screen scale, Android at raw pixel size.
    // The station and stop artwork comes from staseis-map's mapIcons.ts.
    final px = (Platform.isIOS ? View.of(context).devicePixelRatio : 1.0) / 128;
    check();
    await Future.wait([
      for (final (i, icon) in iconNames.indexed)
        m.addImage(
          'staseis-$icon',
          iconData[i].buffer.asUint8List(
            iconData[i].offsetInBytes,
            iconData[i].lengthInBytes,
          ),
        ),
    ]);
    await add('metro', () => m.addGeoJsonSource('metro', _empty));
    for (final tram in [false, true]) {
      final k = tram ? 'tram' : 'metro';
      await add(
        '$k-track',
        () => m.addLineLayer(
          'metro',
          '$k-track',
          const LineLayerProperties(
            lineColor: ['get', 'color'],
            lineWidth: [
              'interpolate',
              ['linear'],
              ['zoom'],
              10,
              2,
              14,
              4,
              17,
              6,
            ],
            lineOpacity: .85,
            lineJoin: 'round',
            lineCap: 'round',
          ),
          filter: [
            'all',
            [
              '==',
              ['geometry-type'],
              'LineString',
            ],
            [
              '==',
              ['get', 'tram'],
              tram,
            ],
          ],
          enableInteraction: false,
        ),
      );
      await m.setLayerVisibility('$k-track', showTracks);
    }
    // Suburban rail (Προαστιακός): its lines dashed, under the buses; stations tappable.
    await add('rail', () => m.addGeoJsonSource('rail', _empty));
    await add(
      'rail-track',
      () => m.addLineLayer(
        'rail',
        'rail-track',
        const LineLayerProperties(
          lineColor: ['get', 'color'],
          lineWidth: [
            'interpolate',
            ['linear'],
            ['zoom'],
            9,
            1.5,
            14,
            3.5,
          ],
          lineDasharray: [2, 1.2],
          lineOpacity: .9,
        ),
        filter: [
          '==',
          ['geometry-type'],
          'LineString',
        ],
        enableInteraction: false,
      ),
    );
    await m.setLayerVisibility('rail-track', showTracks);
    await add('stops', () => m.addGeoJsonSource('stops', _empty));
    await add(
      'stop-sign',
      () => m.addSymbolLayer(
        'stops',
        'stop-sign',
        SymbolLayerProperties(
          iconImage: 'staseis-stop',
          iconSize: [
            'interpolate',
            ['linear'],
            ['zoom'],
            14,
            11 * px,
            16,
            20 * px,
            18,
            26 * px,
          ],
          iconAllowOverlap: true,
          iconIgnorePlacement: true,
        ),
        minzoom: 14,
        enableInteraction: false,
      ),
    );
    // A stop is a few pixels wide: a clear circle around it takes the taps.
    await add(
      'stop-hit',
      () => m.addCircleLayer(
        'stops',
        'stop-hit',
        const CircleLayerProperties(
          circleRadius: [
            'interpolate',
            ['linear'],
            ['zoom'],
            14,
            9,
            16,
            14,
          ],
          circleColor: '#000000',
          circleOpacity: 0,
        ),
        minzoom: 14,
      ),
    );
    // Slow segments of the open route (live quality, web v0.2.38): a wide halo under it, yellow, or red when much
    // slower than usual; a tap on one says the speeds. The route keeps its colour.
    await add('halos', () => m.addGeoJsonSource('halos', _empty));
    await add(
      'route-halo',
      () => m.addLineLayer(
        'halos',
        'route-halo',
        LineLayerProperties(
          lineColor: [
            'match',
            ['get', 'level'],
            'much_worse',
            hex(levelFill(QualityLevel.muchWorse)),
            hex(levelFill(QualityLevel.worse)),
          ],
          lineWidth: 13,
          lineOpacity: .85,
          lineOffset: _lanePx,
          lineJoin: 'round',
          lineCap: 'round',
        ),
      ),
    );
    // The open line's route: a white casing, the colour offset into its lane, and arrows. The directions not picked
    // (lineRouteFeatures `muted`) are thin and grey under it, without casing or arrows.
    await add('routes', () => m.addGeoJsonSource('routes', _empty));
    await add(
      'route-casing',
      () => m.addLineLayer(
        'routes',
        'route-casing',
        const LineLayerProperties(
          lineColor: '#FFFFFF',
          lineWidth: 8,
          lineOpacity: .9,
          lineOffset: _lanePx,
          lineJoin: 'round',
          lineCap: 'round',
        ),
        filter: [
          '!',
          ['has', 'muted'],
        ],
        enableInteraction: false,
      ),
    );
    await add(
      'route',
      () => m.addLineLayer(
        'routes',
        'route',
        const LineLayerProperties(
          lineColor: ['get', 'color'],
          lineWidth: [
            'coalesce',
            ['get', 'w'],
            5,
          ],
          lineOpacity: [
            'coalesce',
            ['get', 'op'],
            1,
          ],
          lineOffset: _lanePx,
          lineJoin: 'round',
          lineCap: 'round',
        ),
      ),
    );
    // Rotate each arrow along its route.
    await add(
      'route-arrows',
      () => m.addSymbolLayer(
        'routes',
        'route-arrows',
        const SymbolLayerProperties(
          symbolPlacement: 'line',
          symbolSpacing: 70,
          textField: '›',
          textFont: ['Noto Sans Bold'],
          textSize: 20,
          textColor: '#FFFFFF',
          textHaloColor: '#33000000',
          textHaloWidth: 1,
          textRotationAlignment: 'map',
          textKeepUpright: false,
          textOffset: [
            0,
            .1,
          ], // into the lane (line-offset), a little under the glyph's centre
          textAllowOverlap: true,
          textIgnorePlacement: true,
        ),
        filter: [
          '!',
          ['has', 'muted'],
        ],
        enableInteraction: false,
      ),
    );
    await add('route-stops', () => m.addGeoJsonSource('route-stops', _empty));
    await add(
      'route-stop',
      () => m.addCircleLayer(
        'route-stops',
        'route-stop',
        const CircleLayerProperties(
          circleRadius: [
            'interpolate',
            ['linear'],
            ['zoom'],
            11,
            3,
            16,
            6,
          ],
          circleColor: '#FFFFFF',
          circleStrokeColor: ['get', 'color'],
          circleStrokeWidth: 2.5,
        ),
        enableInteraction: false,
      ),
    );
    await add(
      'route-stop-hit',
      () => m.addCircleLayer(
        'route-stops',
        'route-stop-hit',
        const CircleLayerProperties(
          circleRadius: [
            'interpolate',
            ['linear'],
            ['zoom'],
            11,
            8,
            16,
            14,
          ],
          circleColor: '#000000',
          circleOpacity: 0,
        ),
      ),
    );
    // The planner's timed trip (tripDraw): rides in their line's colour on a white casing, walks dotted
    // grey (as the web), a ringed pin where to get on, change and get off.
    await add('trip-plan', () => m.addGeoJsonSource('trip-plan', _empty));
    await add(
      'trip-plan-casing',
      () => m.addLineLayer(
        'trip-plan',
        'trip-plan-casing',
        const LineLayerProperties(
          lineColor: '#FFFFFF',
          lineWidth: [
            'coalesce',
            ['get', 'cw'],
            9,
          ],
          lineOpacity: [
            'coalesce',
            ['get', 'op'],
            1,
          ],
          lineJoin: 'round',
          lineCap: 'round',
        ),
        filter: [
          '==',
          ['get', 'kind'],
          'ride',
        ],
        enableInteraction: false,
      ),
    );
    await add(
      'trip-plan-ride',
      () => m.addLineLayer(
        'trip-plan',
        'trip-plan-ride',
        const LineLayerProperties(
          lineColor: ['get', 'color'],
          lineWidth: [
            'coalesce',
            ['get', 'w'],
            5,
          ],
          lineOpacity: [
            'coalesce',
            ['get', 'op'],
            1,
          ],
          lineJoin: 'round',
          lineCap: 'round',
        ),
        filter: [
          '==',
          ['get', 'kind'],
          'ride',
        ],
        enableInteraction: false,
      ),
    );
    await add(
      'trip-plan-walk-casing',
      () => m.addLineLayer(
        'trip-plan',
        'trip-plan-walk-casing',
        LineLayerProperties(
          lineColor: walkCasing,
          lineWidth: const [
            'coalesce',
            ['get', 'cw'],
            6.5,
          ],
          lineOpacity: const [
            'coalesce',
            ['get', 'op'],
            1,
          ],
          lineDasharray: const [2.2, 1.6],
          lineJoin: 'round',
          lineCap: 'butt',
        ),
        filter: [
          '==',
          ['get', 'kind'],
          'walk',
        ],
        enableInteraction: false,
      ),
    );
    await add(
      'trip-plan-walk',
      () => m.addLineLayer(
        'trip-plan',
        'trip-plan-walk',
        LineLayerProperties(
          lineColor: walkColor,
          lineWidth: const [
            'coalesce',
            ['get', 'w'],
            4.5,
          ],
          lineOpacity: const [
            'coalesce',
            ['get', 'op'],
            1,
          ],
          lineDasharray: const [2.2, 1.6],
          lineJoin: 'round',
          lineCap: 'butt',
        ),
        filter: [
          '==',
          ['get', 'kind'],
          'walk',
        ],
        enableInteraction: false,
      ),
    );
    await add(
      'trip-plan-pin',
      () => m.addCircleLayer(
        'trip-plan',
        'trip-plan-pin',
        const CircleLayerProperties(
          circleRadius: [
            'interpolate',
            ['linear'],
            ['zoom'],
            11,
            4,
            16,
            7,
          ],
          circleColor: '#FFFFFF',
          circleStrokeColor: ['get', 'color'],
          circleStrokeWidth: 3,
        ),
        filter: [
          '==',
          ['get', 'kind'],
          'pin',
        ],
        enableInteraction: false,
      ),
    );
    await add(
      'trip-plan-hit',
      () => m.addLineLayer(
        'trip-plan',
        'trip-plan-hit',
        const LineLayerProperties(lineWidth: 18, lineOpacity: .01),
        filter: const [
          '==',
          ['geometry-type'],
          'LineString',
        ],
      ),
    );
    // Trip focus mode: where the followed trip starts, gets on, changes, gets off and ends (tripStopPts).
    await add('trip-stops', () => m.addGeoJsonSource('trip-stops', _empty));
    await add(
      'trip-stop',
      () => m.addCircleLayer(
        'trip-stops',
        'trip-stop',
        const CircleLayerProperties(
          circleRadius: [
            'interpolate',
            ['linear'],
            ['zoom'],
            11,
            4,
            16,
            6.5,
          ],
          circleColor: '#1A1C1E',
          circleStrokeColor: '#FFFFFF',
          circleStrokeWidth: 2.5,
        ),
        enableInteraction: false,
      ),
    );
    await add('picked', () => m.addGeoJsonSource('picked', _empty));
    await add(
      'picked-stop',
      () => m.addCircleLayer(
        'picked',
        'picked-stop',
        const CircleLayerProperties(
          circleRadius: 7,
          circleColor: '#FFFFFF',
          circleStrokeColor: '#1A1C1E',
          circleStrokeWidth: 3,
        ),
        enableInteraction: false,
      ),
    );
    await add(
      'fixpin',
      () => m.addGeoJsonSource('fixpin', _empty),
    ); // «Λάθος θέση στάσης;»: where the user says the pole stands
    await add(
      'fixpin-dot',
      () => m.addCircleLayer(
        'fixpin',
        'fixpin-dot',
        const CircleLayerProperties(
          circleRadius: 9,
          circleColor: '#1A73E8',
          circleStrokeColor: '#FFFFFF',
          circleStrokeWidth: 3,
        ),
        enableInteraction: false,
      ),
    );
    await add(
      'addrpin',
      () => m.addGeoJsonSource('addrpin', _empty),
    ); // address confirmation: the chosen map point
    await add(
      'addrpin-dot',
      () => m.addCircleLayer(
        'addrpin',
        'addrpin-dot',
        const CircleLayerProperties(
          circleRadius: 10,
          circleColor: '#1A73E8',
          circleStrokeColor: '#FFFFFF',
          circleStrokeWidth: 3,
        ),
        enableInteraction: false,
      ),
    );
    await add('saved-places', () => m.addGeoJsonSource('saved-places', _empty));
    await add(
      'saved-place-icon',
      () => m.addSymbolLayer(
        'saved-places',
        'saved-place-icon',
        SymbolLayerProperties(
          iconImage: ['get', 'icon'],
          iconSize:
              (34.0 / 96.0) *
              (Platform.isIOS ? View.of(context).devicePixelRatio : 1.0),
          iconAllowOverlap: true,
          iconIgnorePlacement: true,
        ),
      ),
    );
    await add(
      'saved-place-name',
      () => m.addSymbolLayer(
        'saved-places',
        'saved-place-name',
        SymbolLayerProperties(
          textField: ['get', 'label'],
          textFont: ['Noto Sans Bold'],
          textSize: 11,
          textOffset: [0, 1.8],
          textColor: dark ? '#ECEDE9' : '#16181B',
          textHaloColor: halo,
          textHaloWidth: 1.5,
        ),
        minzoom: 13,
        enableInteraction: false,
      ),
    );
    await add(
      'rail-station',
      () => m.addCircleLayer(
        'rail',
        'rail-station',
        const CircleLayerProperties(
          circleRadius: [
            'interpolate',
            ['linear'],
            ['zoom'],
            9,
            2.5,
            15,
            7,
          ],
          circleColor: '#FFFFFF',
          circleStrokeColor: ['get', 'color'],
          circleStrokeWidth: 3,
        ),
        filter: [
          '==',
          ['geometry-type'],
          'Point',
        ],
      ),
    );
    await add(
      'rail-name',
      () => m.addSymbolLayer(
        'rail',
        'rail-name',
        SymbolLayerProperties(
          textField: ['get', 'name'],
          textFont: ['Noto Sans Regular'],
          textSize: 11,
          textOffset: [0, 1.2],
          textColor: dark ? '#C9CCD1' : '#43474E',
          textHaloColor: halo,
          textHaloWidth: 1.5,
        ),
        filter: [
          '==',
          ['geometry-type'],
          'Point',
        ],
        minzoom: 12,
        enableInteraction: false,
      ),
    );
    for (final tram in [false, true]) {
      final k = tram ? 'tram' : 'metro';
      final pt = [
        'all',
        [
          '==',
          ['geometry-type'],
          'Point',
        ],
        [
          '==',
          ['get', 'tram'],
          tram,
        ],
      ];
      await add(
        '$k-station',
        () => m.addCircleLayer(
          'metro',
          '$k-station',
          const CircleLayerProperties(
            circleRadius: [
              'interpolate',
              ['linear'],
              ['zoom'],
              10,
              3,
              15,
              7,
            ],
            circleColor: '#FFFFFF',
            circleStrokeColor: ['get', 'color'],
            circleStrokeWidth: 3,
          ),
          filter: pt,
        ),
      );
      // At street scale distinguish modes even where the tracks are hidden.
      // Keep the station circle as the tap target, including when glyphs are offline.
      await add(
        '$k-mark',
        () => m.addSymbolLayer(
          'metro',
          '$k-mark',
          SymbolLayerProperties(
            iconImage: 'staseis-$k',
            iconSize: 14 * px,
            iconAllowOverlap: true,
            iconIgnorePlacement: true,
          ),
          filter: pt,
          minzoom: 15,
          enableInteraction: false,
        ),
      );
      await add(
        '$k-name',
        () => m.addSymbolLayer(
          'metro',
          '$k-name',
          SymbolLayerProperties(
            textField: ['get', 'name'],
            textFont: ['Noto Sans Regular'],
            textSize: 11,
            textOffset: [0, 1.2],
            textColor: dark ? '#C9CCD1' : '#43474E',
            textHaloColor: halo,
            textHaloWidth: 1.5,
          ),
          filter: pt,
          minzoom: 13,
          enableInteraction: false,
        ),
      );
    }
    await add('trains', () => m.addGeoJsonSource('trains', _empty));
    await add(
      'train-disc',
      () => m.addCircleLayer(
        'trains',
        'train-disc',
        const CircleLayerProperties(
          circleRadius: 11,
          circleStrokeWidth: 1.5,
          circleStrokeColor: '#FFFFFF',
          circleColor: ['get', 'color'],
          circleOpacity: ['get', 'op'],
          circleStrokeOpacity: ['get', 'op'],
        ),
        minzoom: 12,
      ),
    );
    await add(
      'train-icon',
      () => m.addSymbolLayer(
        'trains',
        'train-icon',
        SymbolLayerProperties(
          iconImage: ['get', 'icon'],
          iconSize: 24 * px,
          iconOpacity: ['get', 'op'],
          iconAllowOverlap: true,
          iconIgnorePlacement: true,
          textField: ['get', 'label'],
          textFont: ['Noto Sans Bold'],
          textSize: 11,
          textAnchor: 'top',
          textOffset: [0, 1.2],
          textColor: dark ? '#FFFFFF' : '#1A1C1E',
          textHaloColor: halo,
          textHaloWidth: 1.5,
          textOpacity: ['get', 'op'],
          textAllowOverlap: true,
          textIgnorePlacement: true,
          iconOptional: true,
          textOptional: true,
        ),
        minzoom: 12,
        enableInteraction: false,
      ),
    );
    // Buses as on the web: filled with their line's colour (my lines) or blue, a ring outside for the live level, a
    // dark triangle ahead in travel direction, faded when the position is old, and its age beside.
    await add('vehicles', () => m.addGeoJsonSource('vehicles', _empty));
    // The live level (web v0.2.38): a ring outside the dot's edge, green / yellow / red / grey, on the vehicles of
    // the open line and of my lines. The arrow stays above it.
    await add(
      'veh-ring',
      () => m.addCircleLayer(
        'vehicles',
        'veh-ring',
        const CircleLayerProperties(
          // MapLibre draws the dot's stroke wholly outside its radius, so the ring is the dot's radius + its stroke
          // ('rw', 1.5-3.5) + 2.5: always 2.5 dp of ring, as the web's 2.5 px, also round the open line's buses.
          circleRadius: [
            'interpolate',
            ['linear'],
            ['zoom'],
            10,
            [
              '+',
              5.5,
              ['get', 'rw'],
            ],
            13,
            [
              '+',
              9.5,
              ['get', 'rw'],
            ],
            16,
            [
              '+',
              13.5,
              ['get', 'rw'],
            ],
          ],
          circleColor: ['get', 'lv'],
          circleOpacity: ['get', 'op'],
        ),
        filter: ['has', 'lv'],
        enableInteraction: false,
      ),
    );
    await add(
      'veh-arrow',
      () => m.addSymbolLayer(
        'vehicles',
        'veh-arrow',
        const SymbolLayerProperties(
          textField: '▲',
          textFont: ['Noto Sans Bold'],
          textSize: [
            'interpolate',
            ['linear'],
            ['zoom'],
            13,
            8,
            16,
            11,
          ],
          textRotate: ['get', 'hd'],
          textRotationAlignment: 'map',
          textOffset: [
            0,
            -1.25,
          ], // rotated with the glyph: always ahead of the dot
          textColor: '#222222',
          textHaloColor: '#FFFFFF',
          textHaloWidth: 1,
          textOpacity: ['get', 'op'],
          textAllowOverlap: true,
          textIgnorePlacement: true,
        ),
        filter: ['has', 'hd'],
        minzoom: 13,
        enableInteraction: false,
      ),
    );
    await add(
      'veh-dot',
      () => m.addCircleLayer(
        'vehicles',
        'veh-dot',
        const CircleLayerProperties(
          circleRadius: [
            'interpolate',
            ['linear'],
            ['zoom'],
            10,
            3,
            13,
            7,
            16,
            11,
          ],
          circleColor: ['get', 'bg'],
          circleStrokeColor: ['get', 'ring'],
          circleStrokeWidth: ['get', 'rw'],
          circleOpacity: ['get', 'op'],
          circleStrokeOpacity: ['get', 'op'],
        ),
      ),
    );
    await add(
      'veh-bus',
      () => m.addSymbolLayer(
        'vehicles',
        'veh-bus',
        SymbolLayerProperties(
          iconImage: ['get', 'icon'],
          iconSize: [
            'interpolate',
            ['linear'],
            ['zoom'],
            13,
            11 * px,
            16,
            17 * px,
          ],
          iconOpacity: ['get', 'op'],
          iconAllowOverlap: true,
          iconIgnorePlacement: true,
        ),
        minzoom: 13,
        enableInteraction: false,
      ),
    );
    await add(
      'veh-label',
      () => m.addSymbolLayer(
        'vehicles',
        'veh-label',
        SymbolLayerProperties(
          textField: ['get', 'line'],
          textFont: ['Noto Sans Bold'],
          textSize: [
            'interpolate',
            ['linear'],
            ['zoom'],
            13,
            8,
            16,
            11,
          ],
          textAnchor: 'top',
          textOffset: [0, 1.45],
          textColor: dark ? '#FFFFFF' : '#1A1C1E',
          textHaloColor: halo,
          textHaloWidth: 1.5,
          textOpacity: ['get', 'op'],
          textAllowOverlap: true,
          textIgnorePlacement: true,
        ),
        minzoom: 13,
        enableInteraction: false,
      ),
    );
    await add(
      'veh-age',
      () => m.addSymbolLayer(
        'vehicles',
        'veh-age',
        SymbolLayerProperties(
          textField: ['get', 'age'],
          textFont: ['Noto Sans Bold'],
          textSize: 10.5,
          textAnchor: 'left',
          textOffset: [1.3, 0],
          textColor: ['get', 'agec'],
          textHaloColor: halo,
          textHaloWidth: 1.5,
          textAllowOverlap: true,
          textIgnorePlacement: true,
        ),
        filter: ['has', 'age'],
        minzoom: 13,
        enableInteraction: false,
      ),
    );
    await add(
      'trip-end',
      () => m.addSymbolLayer(
        'trip-stops',
        'trip-end',
        const SymbolLayerProperties(
          textField: ['get', 'end'],
          textFont: ['Noto Sans Bold'],
          textSize: 13,
          textColor: '#1A1C1E',
          textHaloColor: '#FFFFFF',
          textHaloWidth: 2,
          textAnchor: 'bottom',
          textOffset: [0, -.5],
          textAllowOverlap: true,
        ),
        filter: const ['has', 'end'],
        enableInteraction: false,
      ),
    );
    check();
    _styled = true;
    _drawTrip();
    _onAddrPin();
    _loadTiles(force: true).ignore(); // fills the metro, rail and stops too; not awaited, so slow tiles never hold up the next style's setup
  }

  // The style's metro and rail lines and its stops. One that failed (offline, slow start) is tried
  // again at the next camera idle or tile refresh, until it is on this style.
  Future<void> _fillStatics(MapLibreMapController m) {
    final api = Deps.of(context).api;
    return _loads.fill({
      'metro': () async {
        final j = await api.metro();
        _metroJson = j;
        if (mounted) setState(() => _metroSt = metroStations(j));
        await m.setGeoJsonSource('metro', metroGeo(j, name: titleCase));
      },
      'rail': () async {
        final sub = await api.suburban();
        if (mounted) {
          setState(() {
            _railSt = suburbanStations(sub);
            _corridorNames = {
              for (final c in sub.corridors.values) c.id: c.name,
            };
          });
        }
        await m.setGeoJsonSource('rail', railGeo(sub, name: titleCase));
      },
      'stops': () async {
        final ix = _ix ??= await api.trips();
        if (mounted) setState(() {}); // the search can look up stops now
        await m.setGeoJsonSource('stops', {
          'type': 'FeatureCollection',
          'features': [
            for (final (i, s) in ix.s.indexed)
              {
                'type': 'Feature',
                'id': 's$i',
                'properties': {'i': i},
                'geometry': {
                  'type': 'Point',
                  'coordinates': [s.$3, s.$2],
                },
              },
          ],
        });
      },
    });
  }

  static const _empty = {'type': 'FeatureCollection', 'features': <Object>[]};

  // Tile set of the view, padded by ~300 m and clamped to the box (contract rule 1).
  Future<void> _loadTiles({bool force = false, bool retry = false}) async {
    final m = _map;
    if (m != null && !_styled && _retrySetup && mounted) {
      _retrySetup = false;
      _onStyle().ignore();
    }
    if (m != null && _styled && mounted) {
      _fillStatics(m).ignore();
      unawaited(_loadPlannedVehicle());
    }
    if (m == null || !_styled) {
      _draw();
      return;
    }
    final b = await m.getVisibleRegion();
    if (!mounted) return;
    _visibleRegion = b;
    final onlyMine = Deps.of(context).store.onlyMine;
    mapLoadStatus.eligible =
        !onlyMine && Deps.of(context).api.city.service != Service.timetable;
    if (onlyMine) {
      _draw();
      return;
    }
    final api = Deps.of(context).api;
    final gen = _cityGen;
    final zoom = m.cameraPosition?.zoom ?? 13;
    final z = zoom >= 13 ? 13 : 9;
    if (z != _z) _tiles.clear();
    _z = z;
    const pad = 0.003;
    final box = api.city.box; // tiles exist only here
    final s = max(b.southwest.latitude - pad, box.s),
        n = min(b.northeast.latitude + pad, box.n);
    final w = max(b.southwest.longitude - pad, box.w),
        e = min(b.northeast.longitude + pad, box.e);
    if (s >= n || w >= e) return;
    final (x0, y0) = _tile(n, w, z);
    final (x1, y1) = _tile(s, e, z);
    final want = {
      for (var x = x0; x <= x1; x++)
        for (var y = y0; y <= y1; y++) '$z/$x/$y',
    };
    if (want.length > 40)
      return; // zoomed far out at z 13: wait for the next move
    _tiles.removeWhere((k, _) => !want.contains(k));
    _want = want;
    final missing = [
      for (final k in want)
        if (force || !_tiles.containsKey(k)) k,
    ];
    if (missing.isNotEmpty &&
        !mapLoadStatus.done &&
        !mapLoadStatus.busy &&
        (retry || !mapLoadStatus.showFailed)) {
      mapLoadStatus.start();
    }
    var loaded = 0, failed = 0;
    await Future.wait([
      for (final k in missing)
        () async {
          final p = k.split('/').map(int.parse).toList();
          try {
            final t = await api.tile(p[0], p[1], p[2]);
            if (!mounted || gen != _cityGen) return;
            if (_want.contains(k)) {
              _tiles[k] = t.vehicles;
              loaded++;
            }
          } catch (_) {
            if (!mounted || gen != _cityGen) return;
            if (_want.contains(k)) failed++;
            /* kept until the next refresh */
          }
        }(),
    ]);
    if (!mounted || gen != _cityGen) return;
    if (!mapLoadStatus.done) {
      if (loaded > 0) {
        mapLoadStatus.succeed();
      } else if (failed > 0) {
        mapLoadStatus.fail();
      }
    }
    _draw();
  }

  (int, int) _tile(double lat, double lon, int z) {
    final n = 1 << z;
    final r = lat * pi / 180;
    return (
      ((lon + 180) / 360 * n).floor(),
      ((1 - log(tan(r) + 1 / cos(r)) / pi) / 2 * n).floor(),
    );
  }

  // Where a vehicle is shown now: it drives along its path from the fix (typical speeds, stops), and a
  // new fix is joined smoothly instead of a jump (core/motion.dart, as on the web).
  Pt _glidePos(Vehicle v, double nowS, {double horizon = horizonS}) {
    final id = '${v.line}|${v.id}';
    _motion.update(
      id,
      path: v.path,
      speed: v.speed,
      positionAt: v.positionAt,
      pathSpeeds: v.pathSpeeds,
      fix: (v.lat, v.lon),
      nowS: nowS,
      pathStops: v.pathStops,
      route: _shapeOf(v),
      alongM: v.alongM,
      horizon: horizon,
    );
    return _motion.step(id, nowS);
  }

  bool _onboard(Vehicle v, ActiveTrip? trip, AppStore store, int nowS) {
    final key = '${v.line}|${v.id}';
    if (onBus.value == key) return true;
    if (trip?.bus == '${trip?.run.leg}|${v.id}' &&
        trip?.activeBusLine == v.line)
      return true;
    final line = v.line;
    if (line == null || line.isEmpty) return false;
    final lineKey = ruleLineKey(store.city.id, line);
    final now = DateTime.fromMillisecondsSinceEpoch(nowS * 1000, isUtc: true);
    return store.rules.any(
      (r) =>
          r.kind == RuleKind.ride &&
          r.vehicle == v.id &&
          r.lineKey == lineKey &&
          r.activeAt(now),
    );
  }

  Pt? _fuseOnboard(
    Vehicle v,
    Pt backend,
    int nowS,
    ActiveTrip? trip,
    AppStore store,
  ) {
    final fix = _deviceFix;
    final line = v.line, variantId = v.variant;
    if (fix == null ||
        line == null ||
        variantId == null ||
        nowS - fix.t > 30 ||
        !_onboard(v, trip, store, nowS))
      return null;
    final st = Deps.of(context).live.statics[line];
    final variant = st?.variants[variantId];
    if (st == null || variant == null) return null;
    final key = '$line|${v.id}';
    final cached = _riderProgressCache[key];
    final RiderProgress? progress;
    if (cached != null && cached.t == fix.t && cached.variant == variantId) {
      progress = cached.progress;
    } else {
      progress = RiderProgress.estimate(
        staticLine: st,
        variantId: variantId,
        position: fix.at,
        accuracyM: fix.accuracy,
        previousAlongM: _riderAlong[key],
        speedMps: fix.speed,
      );
      _riderProgressCache[key] = (
        t: fix.t,
        variant: variantId,
        progress: progress,
      );
      if (progress != null) _riderAlong[key] = progress.alongM;
    }
    if (progress == null) return null;
    final route = variant.shape.length >= 2
        ? variant.shape
        : [
            for (final id in variant.stops)
              if (st.stops[id] case final s?) (s.lat, s.lon),
          ];
    return fuseOnboardBusPosition(
      backendPosition: backend,
      route: route,
      riderAlongM: progress.alongM,
      backendAgeS: max(0, nowS - v.positionAt),
      riderOffRouteM: progress.offRouteM,
    );
  }

  // The static shape of a vehicle with along_m (contract rev 20), so it drives on along the whole
  // shape. Its line's file is asked for with a concurrency cap (4) and LRU-capped history (64);
  // stop offsets are read from cache only so the DP solver never stalls a 10 Hz animation frame.
  final _shapes = Expando<ShapeRoute>();
  final _askedStatics =
      <String, int>{}; // LRU map: line -> last request time (ms)
  final _staticFlights = <String>{};
  final _pendingOffsets = <String>{};
  static const _maxStaticFlights = 4;
  static const _maxAskedStatics = 64;
  LatLngBounds? _visibleRegion;

  bool _inViewport(double lat, double lon) {
    final b = _visibleRegion;
    if (b == null) return true;
    final dLat = (b.northeast.latitude - b.southwest.latitude).abs() * 0.15;
    final dLon = (b.northeast.longitude - b.southwest.longitude).abs() * 0.15;
    return lat >= b.southwest.latitude - dLat &&
        lat <= b.northeast.latitude + dLat &&
        lon >= b.southwest.longitude - dLon &&
        lon <= b.northeast.longitude + dLon;
  }

  void _warmOffsets(LineStatic st, String variant, Variant va) {
    final key = '${st.id}|$variant';
    if (!_pendingOffsets.add(key)) return;
    final shape = va.shape;
    final pts = <Pt>[];
    for (final id in va.stops) {
      final s = st.stops[id];
      pts.add(
        s != null ? (s.lat, s.lon) : (pts.isNotEmpty ? pts.last : shape.first),
      );
    }
    stopOffsetsOff(shape, pts)
        .then((offs) {
          st.setOffsets(variant, offs);
          _shapes[va] = ShapeRoute(
            shape: va.shape,
            cum: cumulative(va.shape),
            lengthM: va.lengthM,
            stopS: offs,
          );
        })
        .whenComplete(() => _pendingOffsets.remove(key));
  }

  ShapeRoute? _shapeOf(Vehicle v) {
    final line = v.line, variant = v.variant;
    if (v.alongM == null || line == null || variant == null) return null;
    final live = Deps.of(context).live;
    final st = live.statics[line];
    if (st == null) {
      if (_staticFlights.length >= _maxStaticFlights ||
          _staticFlights.contains(line))
        return null;
      final now = DateTime.now().millisecondsSinceEpoch,
          asked = _askedStatics[line];
      if (asked == null || now - asked > 60000) {
        _askedStatics.remove(line);
        _askedStatics[line] = now;
        while (_askedStatics.length > _maxAskedStatics) {
          _askedStatics.remove(_askedStatics.keys.first);
        }
        _staticFlights.add(line);
        live
            .loadStatics([line])
            .whenComplete(() => _staticFlights.remove(line));
      }
      return null;
    }
    final va = st.variants[variant];
    if (va == null || va.shape.length < 2) return null;
    final existing = _shapes[va];
    if (existing != null) return existing;
    final cached = st.cachedOffsetsFor(variant);
    if (cached == null) _warmOffsets(st, variant, va);
    return _shapes[va] = ShapeRoute(
      shape: va.shape,
      cum: cumulative(va.shape),
      lengthM: va.lengthM,
      stopS: cached ?? const [],
    );
  }

  // With the map open and location already allowed: a bus that moved with the phone for a minute
  // is offered once ("Είσαι στο 040;"), and its sheet has «Πού κατεβαίνω;».
  Future<void> _sampleBoard() async {
    // No sign of the bus for ten minutes (no GPS, the map hidden): off it.
    if (onBus.value != null &&
        DateTime.now().millisecondsSinceEpoch ~/ 1000 - _onBusT > 600)
      onBus.value = null;
    bool shown() => mounted && mapShown(context);
    if (!shown()) {
      _myTrack.clear(); // a gap: the minute together starts again
      _busTrack.clear();
      return;
    }
    final sample = await quietPositionSample();
    if (!mounted || !shown()) {
      _myTrack.clear();
      _busTrack.clear();
      return;
    }
    if (sample == null) {
      _myTrack.clear();
      _busTrack.clear();
      return;
    }
    final t = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final p = (sample.latitude, sample.longitude);
    _deviceFix = (at: p, accuracy: sample.accuracy, speed: sample.speed, t: t);
    // A gap (the app was paused, a page over the map): the minute together starts again.
    if (_myTrack.isNotEmpty && t - _myTrack.last.t > 25) {
      _myTrack.clear();
      _busTrack.clear();
    }
    _myTrack
      ..add((t: t, at: p))
      ..removeWhere((f) => t - f.t > 90);
    for (final v in _vehicles(Deps.of(context).store)) {
      final id = '${v.line}|${v.id}';
      final at = _motion.shown(id) ?? (v.lat, v.lon);
      if (distM(at, p) <= 400) (_busTrack[id] ??= []).add((t: t, at: at));
    }
    for (final l in _busTrack.values) {
      l.removeWhere((f) => t - f.t > 90);
    }
    _busTrack.removeWhere((_, l) => l.isEmpty);
    final id = boardedOn(_myTrack, _busTrack);
    // Off the bus: two minutes with no bus beside a phone that moves (one missed bus fix does not count;
    // standing still in traffic says nothing), or ten minutes with no sign at all.
    if (id != null) {
      onBus.value = id;
      _onBusT = t;
    } else if (onBus.value != null &&
        (t - _onBusT > 600 ||
            (t - _onBusT > 120 &&
                _myTrack.length > 1 &&
                distM(_myTrack.first.at, _myTrack.last.at) >= 150))) {
      onBus.value = null;
    }
    if (id == null || id == _offered) return;
    _offered = id;
    final cut = id.indexOf('|');
    final line = id.substring(0, cut), vehicle = id.substring(cut + 1);
    if (mapSel.value case BusSel(line: final l, vehicleId: final v)
        when l == line && v == vehicle)
      return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 20),
        content: Text(context.l10n.mapOnBusSnack(line)),
        action: SnackBarAction(
          label: context.l10n.mapOnBusSnackAction,
          onPressed: () => showOnMap(BusSel(line, vehicle)),
        ),
      ),
    );
  }

  List<Vehicle> _vehicles(AppStore store) {
    final live = Deps.of(context).live;
    if (store.onlyMine) {
      return [
        for (final l in store.myLines)
          if (!store.hiddenLines.contains(l))
            ...?live.lives[l]?.vehicles.map(
              (v) => v.line == null ? v.withLine(l) : v,
            ),
      ];
    }
    final seen = <String, Vehicle>{};
    for (final list in _tiles.values) {
      for (final v in list) {
        final o = seen[v.id];
        if (o == null || v.positionAt > o.positionAt) seen[v.id] = v;
      }
    }
    return seen.values.toList();
  }

  // A line shown on the map in its own colour: one of mine keeps its slot, any other line is blue.
  String _hexOf(AppStore store, String line) => store.myLines.contains(line)
      ? hex(lineColor(store, line).bg)
      : hex(palette[0].bg);

  // The lines drawn in detail: the open line or bus, and my lines.
  Set<String> _detailLines(AppStore store, MapSel? sel) => {
    ...store.myLines,
    if (sel case LineSel(:final line) || BusSel(:final line)) line,
  };

  // Asks for the levels of those lines when they change and every 20 s after (the hub asks a line at most every 10 s).
  void _askLevels(LiveHub live, Set<String> lines) {
    final key = (lines.toList()..sort()).join(',');
    final now = DateTime.now().millisecondsSinceEpoch;
    if (lines.isEmpty || (key == _qKey && now - _qAt < 20000)) return;
    _qKey = key;
    _qAt = now;
    live.loadQuality(lines);
  }

  // The slow segments of the routes drawn now, as a halo under them. Only when the levels or the routes change.
  Future<void> _drawHalos(MapLibreMapController m, LiveHub live) async {
    // The lines whose levels are still "now" are in the key: held levels older than 10 min drop their halos too.
    final key =
        '${live.qualityVersion}|$_routesKey|${[for (final l in _drawnOnly.keys)
          if (live.qualityOf(l) != null) l]}';
    if (key == _haloKey) return;
    _haloKey = key;
    final segs = {
      for (final l in _drawnOnly.keys)
        if (live.qualityOf(l) case final h?) l: h.value.segments,
    };
    final r = haloFeatures(
      statics: _drawnStatics,
      only: _drawnOnly,
      segs: segs,
      name: titleCase,
    );
    _haloTips = r.tips;
    await m.setGeoJsonSource('halos', {
      'type': 'FeatureCollection',
      'features': r.features,
    });
  }

  final _trainFeeds = <bool, List<TrainMarker>>{};
  final _trainPollAt = <bool, int>{};
  final _trainLoading = <bool>{};
  final _visibleTrains = <String, TrainMarker>{};

  // Independent feeds: a failed GPS refresh must not stall timetable motion.
  Future<void> _pollTrains(bool suburban, int now) async {
    if (now < (_trainPollAt[suburban] ?? 0) || !_trainLoading.add(suburban))
      return;
    _trainPollAt[suburban] = now + 30;
    try {
      final rows = await Deps.of(context).api.trains(suburban: suburban);
      if (mounted) _trainFeeds[suburban] = rows;
    } catch (_) {
      // Keep the previous snapshot only until its positions expire.
    } finally {
      _trainLoading.remove(suburban);
    }
  }

  Future<void> _drawTrains(
    MapLibreMapController m,
    (bool, bool, bool) rail,
    bool enabled,
    double now,
  ) async {
    final hadTrains = _visibleTrains.isNotEmpty;
    _visibleTrains.clear();
    final features = <Object>[];
    if (enabled && (m.cameraPosition?.zoom ?? 14) >= 12) {
      if (rail.$1 || rail.$2) unawaited(_pollTrains(false, now.floor()));
      if (rail.$3) unawaited(_pollTrains(true, now.floor()));
      for (final feed in _trainFeeds.values) {
        for (final train in feed) {
          final show = switch (train.mode) {
            TrainMode.metro => rail.$1,
            TrainMode.tram => rail.$2,
            TrainMode.suburban => rail.$3,
          };
          if (!show) continue;
          final p = train.position(now);
          if (p == null) continue;
          _visibleTrains[train.id] = train;
          features.add({
            'type': 'Feature',
            'id': train.id,
            'geometry': {
              'type': 'Point',
              'coordinates': [p.$2, p.$1],
            },
            'properties': {
              'icon': train.mode == TrainMode.tram
                  ? 'staseis-streetcar'
                  : 'staseis-train',
              'label': train.label,
              'color': train.color,
              'op': now - train.at > 90 ? .45 : 1.0,
            },
          });
        }
      }
    }
    if (hadTrains || features.isNotEmpty) {
      await m.setGeoJsonSource('trains', {
        'type': 'FeatureCollection',
        'features': features,
      });
    }
  }

  // A draw runs on while the screen goes (a city switch rebuilds it): the map's calls and `context` then fail.
  // Only those failures are dropped; while the screen is up, an error still shows.
  Future<void> _draw({bool vehiclesOnly = false}) async {
    // MapLibre calls are asynchronous. Coalesce redraw requests while one is
    // running, and keep a full redraw ahead of a cheap vehicle frame.
    if (_drawBusy) {
      if (!vehiclesOnly) _fullDrawPending = true;
      return;
    }
    _drawBusy = true;
    try {
      var onlyVehicles = vehiclesOnly;
      while (mounted) {
        try {
          await _drawNow(vehiclesOnly: onlyVehicles);
        } catch (e, s) {
          if (mounted) {
            FlutterError.reportError(
              FlutterErrorDetails(
                exception: e,
                stack: s,
                library: 'map redraw',
              ),
            );
          }
        }
        if (!_fullDrawPending) break;
        _fullDrawPending = false;
        onlyVehicles = false;
      }
    } finally {
      _drawBusy = false;
    }
  }

  Future<void> _drawNow({required bool vehiclesOnly}) async {
    final m = _map;
    if (m == null || !_styled || !mounted) return;
    final store = Deps.of(context).store;
    final live = Deps.of(context).live;
    final trip = activeTrip.value;
    final studying = tripInFocus;
    final sel = studying ? null : mapSel.value;
    final nowS = live.api.nowMs / 1000;
    final now = live.nowS;
    final features = <Object>[];
    final shown = <String>{};
    Pt? followedPos;
    final focus =
        sel is BusSel ||
        sel is LineSel ||
        sel is MuniSel; // «the others» setting dims the rest
    // Live levels (contract rev 23) of the lines in detail: the open line and my lines.
    final detail = _detailLines(store, sel);
    if (!vehiclesOnly) _askLevels(live, detail);
    // No network (UX v2, 4A): every bus is an estimate. Faded, «~» beside it, running on along its route from its last
    // fix for up to 30′ (offlineHorizonS); older than that it is hidden, as the estimate is no longer worth it.
    final offline = live.isOffline || !Deps.of(context).api.net.value;
    final tracked = _vehicleDraw == tripDraw.value ? _plannedVehicle : null;
    final vehicles = [
      ..._vehicles(store).where(
        (v) => tracked == null || v.id != tracked.id || v.line != tracked.line,
      ),
      ?tracked,
    ];
    for (final v in vehicles) {
      final line = v.line ?? '';
      if (offline && now - v.positionAt > offlineHorizonS) continue;
      final on =
          identical(v, tracked) ||
          switch (sel) {
            BusSel(line: final l, :final vehicleId) =>
              l == line && vehicleId == v.id,
            LineSel(line: final l, :final variants) =>
              l == line && (variants == null || variants.contains(v.variant)),
            _ => false,
          };
      // Online, a bus with no fix for over 10′ is gone (the web's GONE_POS_S = 600); the open one still shows.
      if (!offline && goneOnline(v, now, on: on)) continue;
      // The open bus or line always shows; the filters and "the others" apply to the rest.
      if (!on &&
          !keptBy(v, now, fresh: store.onlyFresh, onTime: store.onlyOnTime))
        continue;
      if (focus && !on && store.others == Others.hide) continue;
      // Viewport culling: skip off-screen non-selected vehicles (15% padding prevents edge pop-in).
      if (!on && !_inViewport(v.lat, v.lon)) continue;
      final mine = store.myLines.contains(line);
      final age = now - v.positionAt;
      final stale = age > staleS;
      final op = focus && !on && store.others == Others.dim
          ? .22
          : offline
          ? .45
          : (stale
                ? (mine ? .7 : .55)
                : 1.0); // old fixes fade, but late buses stay readable
      // Colour on a vehicle means its live level (web v0.2.38): the ring round it, on the lines in detail. The delay
      // colours are gone (docs/QUALITY.md, step 4): every vehicle is its line's colour, or blue.
      final lv = detail.contains(line)
          ? live.qualityOf(line)?.value.levelOf(v.id)
          : null;
      final c = lineColor(store, line);
      var p = _glidePos(v, nowS, horizon: offline ? offlineHorizonS : horizonS);
      p = _fuseOnboard(v, p, now, trip, store) ?? p;
      final mid = '${v.line}|${v.id}';
      shown.add(mid);
      if (followBus.value &&
          sel is BusSel &&
          sel.vehicleId == v.id &&
          sel.line == line) {
        followedPos = p;
      }
      final hd = _motion.heading(mid, nowS, fallback: () => headingOf(v, p));
      features.add({
        'type': 'Feature',
        'id': 'v|$line|${v.id}',
        'properties': {
          'line': line,
          'bg': mine ? hex(c.bg) : hex(palette[0].bg),
          'icon': mine && c.fg == Colors.black
              ? 'staseis-darkbus'
              : 'staseis-bus',
          'ring': on ? '#1A73E8' : '#FFFFFF',
          'rw': on ? 3.5 : (mine ? 3.0 : 1.5),
          'lv': ?(lv == null ? null : hex(levelFill(lv))),
          'op': op,
          'hd': ?hd,
          if (offline)
            'age': '~'
          else if (store.showAges || stale)
            'age': ago(age),
          'agec': offline
              ? '#5B5F66'
              : stale
              ? '#D9480F'
              : '#5B5F66',
        },
        'geometry': {
          'type': 'Point',
          'coordinates': [p.$2, p.$1],
        },
      });
    }
    _motion.retain(shown);
    _riderAlong.removeWhere((k, _) => !shown.contains(k));
    _riderProgressCache.removeWhere((k, _) => !shown.contains(k));
    if (features.isNotEmpty || !_vehiclesWasEmpty) {
      _vehiclesWasEmpty = features.isEmpty;
      _vehiclesShown = features.length;
      await m.setGeoJsonSource('vehicles', {
        'type': 'FeatureCollection',
        'features': features,
      });
    }
    if (vehiclesOnly || studying != tripInFocus) return;
    if (followBus.value && sel is BusSel) {
      final v = vehicles
          .where((x) => x.id == sel.vehicleId && x.line == sel.line)
          .firstOrNull;
      if (v != null) {
        final base = _motion.shown('${v.line}|${v.id}') ?? _glidePos(v, nowS);
        final p =
            followedPos ?? _fuseOnboard(v, base, now, trip, store) ?? base;
        // Only after it moved: each focus ends in a camera-idle draw, which must not move the map again.
        if (_followedAt == null || distM(_followedAt!, p) > 40) {
          _followedAt = p;
          _focus(
            p.$1,
            p.$2,
            m.cameraPosition?.zoom ?? 16,
            viewExtent(_sheetSize ?? _extent.value, _collapsed),
          );
        }
      }
    } else {
      _followedAt = null;
    }
    // Route geometry may require a network request. Do not hold the redraw
    // lock while waiting, because vehicle frames must keep moving.
    unawaited(
      _drawRoutes(
        m,
        store,
        sel,
        vehicles: vehicles,
        focusMode: studying,
      ).then<void>(
        (_) {},
        onError: (Object e, StackTrace s) {
          if (mounted) {
            FlutterError.reportError(
              FlutterErrorDetails(
                exception: e,
                stack: s,
                library: 'map routes',
              ),
            );
          }
        },
      ),
    );
    if (!mounted || studying != tripInFocus) return;
    await _drawPlaces(m, store, focusMode: studying);
    await _drawHalos(m, live);
    // Metro, tram and rail station dots stay visible & tappable; only tracks step aside while a bus/line is open.
    final rail = railLayers(
      sel,
      city: store.city.rail,
      metro: store.showMetro,
      tram: store.showTram,
      rail: store.showRail,
    );
    final trains = railTracksVisible(sel, tracks: store.showTracks);
    final tracks = trains && !studying;
    await _drawTrains(m, rail, trains && stopFix.value == null, nowS);
    if ((rail.$1, rail.$2, rail.$3, tracks) != _rail) {
      _rail = (rail.$1, rail.$2, rail.$3, tracks);
      for (final id in ['rail-track', 'rail-station', 'rail-name']) {
        await m.setLayerVisibility(
          id,
          rail.$3 && (id != 'rail-track' || tracks),
        );
      }
      for (final id in [
        'metro-track',
        'metro-station',
        'metro-mark',
        'metro-name',
      ]) {
        await m.setLayerVisibility(
          id,
          rail.$1 && (id != 'metro-track' || tracks),
        );
      }
      for (final id in [
        'tram-track',
        'tram-station',
        'tram-mark',
        'tram-name',
      ]) {
        await m.setLayerVisibility(
          id,
          rail.$2 && (id != 'tram-track' || tracks),
        );
      }
    }
  }

  // The routes of what is open: one bus's direction, every direction of a line, or with "only my lines"
  // every visible line of mine; and the stop that is open.
  // A studied trip uses its own geometry in trip-plan.
  Future<void> _drawRoutes(
    MapLibreMapController m,
    AppStore store,
    MapSel? sel, {
    required List<Vehicle> vehicles,
    bool focusMode = false,
  }) async {
    final live = Deps.of(context).live;
    final api = Deps.of(context).api;
    final want = <String, Set<String>?>{}; // line → variants (null: all)
    switch (sel) {
      case _ when focusMode:
        break;
      case BusSel(:final line, :final vehicleId, :final variant):
        final v =
            vehicles
                .where((x) => x.id == vehicleId && x.line == line)
                .firstOrNull ??
            (store.myLines.contains(line)
                ? live.lives[line]?.vehicles
                      .where((x) => x.id == vehicleId)
                      .firstOrNull
                : null); // the hub keeps unwatched lines stale
        final vv = v?.variant ?? variant;
        want[line] = vv == null ? null : {vv};
      case LineSel(:final line, :final variants):
        want[line] = variants;
      case StopSel() ||
          PlaceSel() ||
          StationSel() ||
          MuniSel() ||
          MuniStopSel():
        break;
      case null:
        if (store.onlyMine) {
          for (final l in store.myLines.where(
            (l) => !store.hiddenLines.contains(l),
          )) {
            want[l] = null;
          }
        }
    }
    final pin = _nearPin;
    final picked = switch (sel) {
      null when pin != null && !focusMode => (
        name: 'pin|$pin',
        lat: pin.$1,
        lon: pin.$2,
      ),
      StopSel(:final stop) => (name: stop.name, lat: stop.lat, lon: stop.lon),
      PlaceSel(:final name, :final at) when addressPin.value == null => (
        name: name,
        lat: at.$1,
        lon: at.$2,
      ),
      StationSel(:final name, :final at) => (
        name: name,
        lat: at.$1,
        lon: at.$2,
      ),
      MuniStopSel(:final id, :final stop) => (
        name: 'muni|$id',
        lat: stop.lat,
        lon: stop.lon,
      ),
      _ => null,
    };
    final mc = sel is MuniSel ? sel.card : null;
    final key =
        '${want.entries.map((e) => '${e.key}:${e.value}').join(',')}|${picked?.name}|${mc?.id}|${store.myLines}|$focusMode';
    if (key == _routesPending) return;
    if (key == _routesKey) {
      if (_routesPending != null) {
        _routesGen++; // back to what is drawn: the pending draw must not write
        _routesPending = null;
      }
      return;
    }
    _routesPending = key;
    final gen = ++_routesGen;
    bool stale() => !mounted || gen != _routesGen || !identical(_map, m);
    final statics = <String, LineStatic>{};
    for (final l in want.keys) {
      final st =
          live.statics[l] ??
          await api
              .lineStatic(l)
              .then<LineStatic?>((x) => x, onError: (_) => null);
      if (st != null) statics[l] = st;
    }
    final muniStops = mc == null
        ? null
        : (await api.muni().then<MuniData?>(
            (x) => x,
            onError: (_) => null,
          ))?.data.stops;
    if (stale())
      return; // a newer draw (selection, filter, style) writes its own
    final drawn = [
      for (final e in want.entries)
        if (statics[e.key] case final st?)
          (line: e.key, color: _hexOf(store, e.key), st: st, only: e.value),
    ];
    // A line opened on picked directions shows the others grey under them (UX v2 2D/2E).
    final others = sel is LineSel && sel.variants != null;
    final routeGeo = mc != null
        ? muniRoutesGeo(mc, muniHex)
        : {
            'type': 'FeatureCollection',
            'features': lineRouteFeatures(drawn, others: others),
          };
    final one = sel is BusSel || sel is LineSel ? drawn.firstOrNull : null;
    final stopsGeo = mc != null && muniStops != null
        ? muniStopsGeo(mc, muniStops, muniHex)
        : one == null
        ? _empty
        : lineStopsGeo(one.st, one.color, variants: one.only);
    final pickedGeo = {
      'type': 'FeatureCollection',
      'features': [
        if (picked != null)
          {
            'type': 'Feature',
            'properties': <String, Object>{},
            'geometry': {
              'type': 'Point',
              'coordinates': [picked.lon, picked.lat],
            },
          },
      ],
    };
    final write = _routeWriteTail.then<void>((_) async {
      if (stale()) return;
      await m.setGeoJsonSource('routes', routeGeo);
      if (stale()) return;
      await m.setGeoJsonSource('route-stops', stopsGeo);
      if (stale()) return;
      await m.setGeoJsonSource('picked', pickedGeo);
    });
    final writeResult = write.then<bool>(
      (_) => true,
      onError: (Object e, StackTrace s) {
        if (mounted && gen == _routesGen) _routesPending = null;
        if (mounted) {
          FlutterError.reportError(
            FlutterErrorDetails(
              exception: e,
              stack: s,
              library: 'map route layers',
            ),
          );
        }
        return false;
      },
    );
    _routeWriteTail = writeResult.then<void>((_) {});
    if (!await writeResult || stale()) return;
    _drawnStatics = statics;
    _drawnOnly = mc != null ? {} : {for (final e in drawn) e.line: e.only};
    _haloKey = ''; // the routes changed: the halos are cut again
    _routeSt = one?.st;
    _muniStops = muniStops;
    if (stale()) return;
    _routesPending = null;
    if (statics.length == want.length && (mc == null || muniStops != null))
      _routesKey = key; // a failed load is tried again on the next draw
  }

  Future<Uint8List> _renderEmojiPin(String emoji, {required bool dark}) async {
    const size = 96.0;
    const center = Offset(size / 2, size / 2);
    const radius = 36.0;
    final tones = dark ? Tones.dark : Tones.light;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawCircle(
      center.translate(0, 2),
      radius,
      Paint()
        ..color = const Color(0x33000000)
        ..maskFilter = const ui.MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawCircle(center, radius, Paint()..color = tones.card);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = tones.rule
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    final tp = TextPainter(
      text: TextSpan(text: emoji, style: const TextStyle(fontSize: 40)),
      textDirection: TextDirection.ltr,
    )..layout();
    try {
      tp.paint(canvas, Offset((size - tp.width) / 2, (size - tp.height) / 2));
    } finally {
      tp.dispose();
    }
    final img = await recorder.endRecording().toImage(
      size.toInt(),
      size.toInt(),
    );
    try {
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    } finally {
      img.dispose();
    }
  }

  Future<void> _drawPlaces(
    MapLibreMapController m,
    AppStore store, {
    required bool focusMode,
  }) async {
    if (!mounted) return;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final l = context.l10n;
    final inCity = focusMode ? const <SavedPlace>[] : savedPlacesInCity(store);
    final key =
        '$dark|$focusMode|${store.city.id}|${l.localeName}|${inCity.map((p) => '${p.name}:${p.displayEmoji}:${p.lat}:${p.lon}').join('|')}';
    if (key == _placesKey) return;
    final features = <Map<String, Object>>[];
    for (final p in inCity) {
      final emoji = p.displayEmoji;
      final cacheKey = '$emoji|$dark';
      var imgId = _placeImages[cacheKey];
      if (imgId == null) {
        imgId = 'saved-place-${emoji.runes.join('-')}-${dark ? 'd' : 'l'}';
        try {
          final bytes = await _renderEmojiPin(emoji, dark: dark);
          if (!mounted || !identical(_map, m) || !_styled) return;
          await m.addImage(imgId, bytes);
          _placeImages[cacheKey] = imgId;
        } catch (_) {
          continue;
        }
      }
      features.add({
        'type': 'Feature',
        'id': 'sp|${p.name}',
        'properties': {'icon': imgId, 'label': savedPlaceTitle(p, l)},
        'geometry': {
          'type': 'Point',
          'coordinates': [p.lon, p.lat],
        },
      });
    }
    if (!mounted || !identical(_map, m) || !_styled || focusMode != tripInFocus)
      return;
    _drawnPlaces = inCity;
    await m.setGeoJsonSource('saved-places', {
      'type': 'FeatureCollection',
      'features': features,
    });
    _placesKey = key;
  }

  // A tap on a slow segment says its stops and speeds (web v0.2.38: «Καλλιθέα → Φιξ · πιο αργό: 14 km/h, συνήθως 19»).
  // The text is split at ' · ' and ':', which Greek and English segment texts share.
  void _showSegment(String id) {
    final tip = _haloTips[id];
    if (tip == null) return;
    final t = context.tones;
    final text = tip.text,
        cut = text.indexOf(' · '),
        colon = cut < 0 ? -1 : text.indexOf(':', cut);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: t.ground,
          showCloseIcon: true,
          closeIconColor: t.muted,
          duration: const Duration(seconds: 10),
          content: Text.rich(
            TextSpan(
              style: TextStyle(color: t.ink, fontSize: 14),
              children: [
                if (colon < 0)
                  TextSpan(text: text)
                else ...[
                  TextSpan(
                    text: text.substring(0, cut),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const TextSpan(text: ' · '),
                  TextSpan(
                    text: text.substring(cut + 3, colon),
                    style: TextStyle(
                      color: levelText(context, tip.level),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  TextSpan(text: text.substring(colon)),
                ],
              ],
            ),
          ),
        ),
      );
  }

  // The id of a slow segment's halo near a tap (the plugin's own 10 px box round the point), else null.
  // Null too when the halos were redrawn meanwhile: their ids start again at hs|0 on every draw.
  Future<String?> _haloAt(Point<double> p) async {
    final m = _map, tips = _haloTips;
    if (m == null || tips.isEmpty) return null;
    try {
      final hits = await m.queryRenderedFeaturesInRect(
        Rect.fromLTRB(p.x - 10, p.y - 10, p.x + 10, p.y + 10),
        const ['route-halo'],
        null,
      );
      if (!identical(tips, _haloTips)) return null;
      for (final f in hits) {
        if (f is Map && f['id'] is String && tips.containsKey(f['id']))
          return f['id'] as String;
      }
    } catch (_) {
      /* no halo */
    }
    return null;
  }

  void _tap(
    Point<double> point,
    LatLng at,
    String id,
    String layer,
    Annotation? annotation,
  ) {
    if (finishPlannerMapPick((at.latitude, at.longitude)) ||
        _addrTap(at) ||
        _fixTap(at))
      return;
    if (_visibleTrains[id] case final train?) {
      final age = max(
        0,
        DateTime.now().millisecondsSinceEpoch ~/ 1000 - train.at,
      );
      final source = train.gps
          ? 'GPS · ${ago(age)}'
          : context.l10n.eveningTimetable;
      final title = train.destination.isEmpty
          ? train.line
          : '${train.line} → ${titleCase(train.destination)}';
      unawaited(
        showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          builder: (context) => SafeArea(
            top: false,
            child: ListTile(
              key: const ValueKey('trainMarkerCard'),
              leading: Icon(
                train.mode == TrainMode.tram
                    ? Icons.tram_outlined
                    : Icons.train_outlined,
              ),
              title: Text(title),
              subtitle: Text(source),
            ),
          ),
        ),
      );
      return;
    }
    if (id.startsWith('trip-leg|') && tripDraw.value != null) {
      if (activeTrip.value == null) {
        _hoveredTripLeg = null;
        final leg = int.tryParse(id.substring('trip-leg|'.length));
        if (leg != null) tripPreviewLeg.value = leg;
      }
    } else if (id.startsWith('hs|')) {
      _showSegment(id);
    } else if (id.startsWith('sp|')) {
      final name = id.substring(3);
      final p =
          _drawnPlaces.where((x) => x.name == name).firstOrNull ??
          Deps.of(context).store.placeNamed(name);
      if (p != null) {
        _selectFromMap(
          PlaceSel(savedPlaceTitle(p, context.l10n), (
            p.lat,
            p.lon,
          ), detail: p.label),
        );
      }
    } else if (id.startsWith('r|')) {
      Deps.of(context).api.suburban().then((sub) {
        final st = sub.stations[id.substring(2)];
        if (st != null)
          _selectFromMap(
            StationSel(
              st.name,
              (st.lat, st.lon),
              lines: st.corridors,
              railId: st.id,
            ),
          );
      });
    } else if (RegExp(r'^m\d+$').hasMatch(id) && _metroJson != null) {
      final list = _metroJson!['stations'] as List;
      final i = int.parse(id.substring(1));
      if (i >= list.length) return;
      final st = list[i] as Map<String, dynamic>;
      _selectFromMap(
        StationSel(
          st['name'] as String,
          ((st['lat'] as num).toDouble(), (st['lon'] as num).toDouble()),
          lines: [for (final l in st['lines'] as List) l as String],
        ),
      );
    } else if (id.startsWith('ms|') && _muniStops?[id.substring(3)] != null) {
      _selectFromMap(
        MuniStopSel(id.substring(3), _muniStops![id.substring(3)]!),
      );
    } else if (id.startsWith('v|')) {
      final p = id.split('|');
      final stop = switch (mapSel.value) {
        StopSel(:final stop) => stop,
        BusSel(:final stop) => stop,
        _ => null,
      };
      _selectFromMap(BusSel(p[1], p[2], stop: stop));
    } else if (id.startsWith('s') && _ix != null) {
      final i = int.tryParse(id.substring(1));
      if (i == null || i >= _ix!.s.length) return;
      final s = _ix!.s[i];
      final sid = i < _ix!.ids.length && _ix!.ids[i].isNotEmpty
          ? _ix!.ids[i]
          : null;
      _selectFromMap(
        StopSel(
          StopRef(
            name: s.$1,
            lat: s.$2,
            lon: s.$3,
            lines: linesAt(_ix!, s.$1, s.$2, s.$3, stopId: sid),
            stopId: sid,
          ),
        ),
      );
    } else if (id.startsWith('rs|') &&
        _routeSt?.stops[id.substring(3)] != null) {
      _selectFromMap(StopSel(routeStopRef(_routeSt!, id.substring(3), _ix)));
    } else if (layer == 'route') {
      // The halo lies under the route, and the map gives a tap to the topmost layer: the route takes every tap on a
      // slow segment. As the web, the segment's speeds come first.
      final sel = mapSel
          .value; // the selection the tap was on: another one meanwhile wins
      _haloAt(point).then((halo) {
        if (!mounted || !identical(sel, mapSel.value)) return;
        if (halo != null) return _showSegment(halo);
        // A route opens its line, in the tapped direction (route features have no id: the line comes from
        // the open selection, the direction from the bus).
        if (sel is BusSel) {
          final v = _vehicles(Deps.of(context).store)
              .where((x) => x.id == sel.vehicleId && x.line == sel.line)
              .firstOrNull;
          final vv = v?.variant ?? sel.variant;
          _selectFromMap(
            LineSel(
              sel.line,
              variants: vv == null ? null : {vv},
              stop: sel.stop,
            ),
          );
        }
      });
    }
  }

  Future<void> _hoverTrip(Point<double> point, LatLng _) async {
    final map = _map, draw = tripDraw.value;
    if (map == null ||
        draw == null ||
        activeTrip.value != null ||
        plannerMapPick.value != null ||
        !_styled ||
        _checkingTripLeg) {
      return;
    }
    _checkingTripLeg = true;
    try {
      final features = await map.queryRenderedFeatures(point, const [
        'trip-plan-hit',
      ], null);
      if (!mounted || !identical(map, _map) || !identical(draw, tripDraw.value))
        return;
      final hit = features.firstOrNull;
      final id = hit is Map ? hit['id'] : null;
      final leg = id is String && id.startsWith('trip-leg|')
          ? int.tryParse(id.substring('trip-leg|'.length))
          : null;
      if (leg != _hoveredTripLeg) {
        _hoveredTripLeg = leg;
        _drawTrip();
      }
    } catch (_) {
      // The style can be replaced while MapLibre resolves a hover.
    } finally {
      _checkingTripLeg = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = Deps.of(context);
    final t = context.tones;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final style = dark
        ? _dark ?? '${_style}dark'
        : _light ?? '${_style}positron';
    if (_styleFor != null && _styleFor != style) _styled = false;
    _styleFor = style;
    final start = _me != null && _inCity(_me!) ? _me! : d.api.city.centre;
    final sel = mapSel.value;
    final pick = plannerMapPick.value;
    final trip = activeTrip.value; // trip focus mode: the map, the trip's card and bar; no sheet, search or buttons
    // Back closes the menu, the search, pops one sheet level, then folds an open home tab; only from there it leaves
    // the app. A followed trip is left first.
    return ListenableBuilder(
      listenable: Listenable.merge([
        homeOpen,
        searchOpen,
        activeTrip,
        plannerMapPick,
      ]),
      builder: (context, child) => PopScope(
        canPop: atHome() && !searchOpen.value,
        onPopInvokedWithResult: (popped, _) {
          if (popped) return;
          phoneBack(Scaffold.maybeOf(context));
        },
        child: child!,
      ),
      child: ListenableBuilder(
        listenable: d.store,
        builder: (context, _) {
          // No draw here: the store and live listeners draw (didChangeDependencies), and a rebuild draws nothing.
          // LiveHub is intentionally NOT listened to here so 10s ticks never rebuild MapLibreMap, SearchField, or FABs.
          return LayoutBuilder(
            builder: (context, box) {
              final h = _h = box.maxHeight;
              final inset = MediaQuery.viewPaddingOf(context);
              _top = inset.top + _searchDp;
              // Down (map-first), the sheet is a thin bar above the navigation bar (3 buttons, gestures) or home indicator.
              final peek = _collapsed = collapsedExtent(h, inset.bottom);
              _barCover = homeBarExtent(h, inset.bottom);
              final rest = sheetExtentFor(sel);
              final folded =
                  sel == null &&
                  !homeOpen
                      .value; // only the home bar: the sheet hides under it
              return Stack(
                children: [
                  // A drag or pinch on the map stops following the bus, as in every map app.
                  RepaintBoundary(
                    child: Listener(
                      onPointerMove: (_) {
                        followBus.value = false;
                        activeTrip.value?.cameraFollowing.value = false;
                        _centred = false;
                        if (mapSel.value case final LineSel line)
                          _browsed = line;
                      },
                      child: MapLibreMap(
                        styleString: style,
                        // Features use style layers. The unused managers can race map disposal on a city switch.
                        annotationOrder: const [],
                        initialCameraPosition: CameraPosition(
                          target: LatLng(start.$1, start.$2),
                          zoom: 14,
                        ),
                        myLocationEnabled: _me != null || _away != null,
                        myLocationTrackingMode: _compass && _me != null
                            ? MyLocationTrackingMode.trackingCompass
                            : MyLocationTrackingMode.none,
                        myLocationRenderMode: _me != null || _away != null
                            ? MyLocationRenderMode.compass
                            : MyLocationRenderMode.normal,
                        onCameraTrackingDismissed: () {
                          if (mounted && _compass)
                            setState(() => _compass = false);
                        },
                        onCameraMove: (c) {
                          // Not a setState: a rebuild redraws every layer, and the compass turns the map all the time.
                          final b = c.bearing % 360;
                          if (((b - _bearing.value + 540) % 360 - 180).abs() >
                                  2 ||
                              (b == 0) != (_bearing.value == 0))
                            _bearing.value = b;
                        },
                        trackCameraPosition: true,
                        compassEnabled: false,
                        // OSM credit: in the layers sheet; the button sits under the map's sheet
                        attributionButtonPosition:
                            AttributionButtonPosition.bottomLeft,
                        attributionButtonMargins: const Point(4, 4),
                        onMapCreated: (c) {
                          _map = c;
                          c.onFeatureTapped.add(_tap);
                          c.onMapMouseMove.add(_hoverTrip);
                          if (_pendingInitialFrame && mapSel.value != null) {
                            _pendingInitialFrame = false;
                            _frame(mapSel.value, force: true); // an opt-in selection made before the map existed
                          }
                        },
                        // Feature taps go to _tap. An empty-map tap closes an open card first; only on the bare map does it drop a pin.
                        onMapClick: (_, at) {
                          if (finishPlannerMapPick((
                                at.latitude,
                                at.longitude,
                              )) ||
                              _addrTap(at) ||
                              _fixTap(at))
                            return;
                          if (handleEmptyMapTap()) return;
                          if (tripInFocus) return;
                          _pinNearby((at.latitude, at.longitude));
                        },
                        onStyleLoadedCallback: _onStyle,
                        onCameraIdle: _loadTiles,
                      ),
                    ),
                  ),
                  // Direct Trip Planner pill opposite MapControls so riders can plan a trip in one tap.
                  if (pick == null &&
                      trip == null &&
                      sel == null &&
                      stopFix.value == null &&
                      !searchOpen.value &&
                      d.store.city.plan)
                    Positioned(
                      left: Ds.gutter,
                      top: inset.top + _capTop,
                      child: ValueListenableBuilder<double>(
                        valueListenable: _extent,
                        builder: (context, ext, child) {
                          final foot = inset.top + _capTop + 44 + 8;
                          final covered = !folded && h * (1 - ext) < foot;
                          return IgnorePointer(
                            ignoring: covered,
                            child: AnimatedOpacity(
                              opacity: covered ? 0 : 1,
                              duration: MediaQuery.disableAnimationsOf(context)
                                  ? Duration.zero
                                  : const Duration(milliseconds: 150),
                              child: child!,
                            ),
                          );
                        },
                        child: _Glass(
                          child: AccessibleTap(
                            key: const ValueKey('homePlannerBtn'),
                            customBorder: const StadiumBorder(),
                            onTap: showPlanner,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.directions,
                                    size: 19,
                                    color: t.accent,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    context.l10n.plannerTitle,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: t.ink,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  // Layers and «πού είμαι» in one capsule under the search field; it fades out where the sheet would cover
                  // it. Only it and the search follow a drag (_extent): the map is not rebuilt.
                  if (pick == null && trip == null)
                    Positioned(
                      right: Ds.gutter,
                      top: inset.top + _capTop,
                      child: ExcludeFocus(
                        excluding: searchOpen.value,
                        child: ListenableBuilder(
                          listenable: Listenable.merge([
                            _extent,
                            _bearing,
                            d.store,
                          ]),
                          builder: (context, _) {
                            final b = _bearing.value;
                            final north = !_compass && b > 2 && b < 358;
                            final foot =
                                inset.top +
                                _capTop +
                                _capDp +
                                (north ? _northDp : 0) +
                                8;
                            final covered =
                                !folded && h * (1 - _extent.value) < foot;
                            return IgnorePointer(
                              ignoring: covered,
                              child: AnimatedOpacity(
                                opacity: covered ? 0 : 1,
                                duration:
                                    MediaQuery.disableAnimationsOf(context)
                                    ? Duration.zero
                                    : const Duration(milliseconds: 150),
                                child: MapControls(
                                  autoFrame: d.store.autoFrame,
                                  layersOn: d.store.onlyMine,
                                  compass: _compass,
                                  centred: _centred,
                                  bearing: b,
                                  onAutoFrame: () =>
                                      d.store.setAutoFrame(!d.store.autoFrame),
                                  onLayers: () => _mapSheet(context, d.store),
                                  onNorth: () => _map?.animateCamera(
                                    CameraUpdate.bearingTo(0),
                                  ),
                                  onLocate: _locate,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  // While fixing a stop, the sheet stays (hidden) and the fix bar sits at the bottom.
                  if (stopFix.value case final f?
                      when pick == null && trip == null)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Material(
                        color: t.ground,
                        elevation: 8,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(Ds.rXl),
                        ),
                        child: SafeArea(
                          top: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                            child: StopFixBar(
                              key: ValueKey(f.id),
                              name: titleCase(f.name),
                              from: f.from,
                              at: f.at,
                              send: () => _sendFix(f),
                              onClose: () => stopFix.value = null,
                            ),
                          ),
                        ),
                      ),
                    ),
                  // Kept (hidden) while fixing a stop or following a trip, so it comes back as it was.
                  // Folded home: hidden once it is down under the bar, so the bar floats over the map alone.
                  ValueListenableBuilder<double>(
                    key: const ValueKey(
                      'sheet',
                    ), // found again when the children before it come and go
                    valueListenable: _extent,
                    builder: (context, e, sheet) {
                      final hidden =
                          pick != null ||
                          stopFix.value != null ||
                          (trip != null && sel == null) ||
                          (folded && e <= peek + .03);
                      return Offstage(
                        offstage: hidden,
                        child: ExcludeFocus(
                          excluding: searchOpen.value,
                          child: TickerMode(enabled: !hidden, child: sheet!),
                        ),
                      );
                    },
                    child: NotificationListener<DraggableScrollableNotification>(
                      onNotification: (n) {
                        // Dragged down under the half sheet to the bar: an open home tab folds.
                        if (mapSel.value == null &&
                            homeOpen.value &&
                            n.extent < _extent.value &&
                            n.extent <= peek + .03)
                          homeOpen.value = false;
                        if ((n.extent - _extent.value).abs() > .01)
                          _extent.value =
                              n.extent; // not a setState: see _extent
                        return false;
                      },
                      child: RepaintBoundary(
                        child: MapDraggableSheet(
                          key: _sheetKey,
                          minExtent: peek,
                          maxExtent: _full,
                          // Three places, as the web's sheets (#27): the thin bar (home: folded to the home bar), the selection's
                          // own place (home: half), all of it.
                          restExtent: rest,
                          builder: (context, scroll) => Material(
                            color: t.ground,
                            elevation: 8,
                            shadowColor: const Color(0x33000000),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(Ds.rXl),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Stack(
                              children: [
                                // The sheet reaches the screen's foot; its list ends above the navigation bar or home indicator.
                                SafeArea(
                                  top: false,
                                  child: switch (sel) {
                                    StopSel(:final stop) => StopPanel(
                                      key: ObjectKey(stop),
                                      stop: stop,
                                      scroll: scroll,
                                    ),
                                    BusSel(
                                      :final line,
                                      :final vehicleId,
                                      :final stop,
                                    ) =>
                                      VehiclePanel(
                                        key: ValueKey('$line|$vehicleId'),
                                        line: line,
                                        vehicleId: vehicleId,
                                        stop: stop,
                                        scroll: scroll,
                                      ),
                                    LineSel(
                                      :final line,
                                      :final variants,
                                      :final stop,
                                      :final notice,
                                    ) =>
                                      LinePanel(
                                        key: ValueKey(line),
                                        line: line,
                                        variants: variants,
                                        from: stop,
                                        notice: notice,
                                        scroll: scroll,
                                      ),
                                    final PlaceSel p => PlacePanel(
                                      key: ValueKey(
                                        'place|${p.name}|${p.at}',
                                      ), // another place: its own mode filter
                                      place: p,
                                      name: p.name,
                                      at: p.at,
                                      detail: p.detail,
                                      address: p.address,
                                      number: p.number,
                                      requested: p.requested,
                                      me: _me,
                                      ix: _ix,
                                      stations: d.store.city.rail
                                          ? [..._metroSt, ..._railSt]
                                          : const <Station>[],
                                      corridorNames: _corridorNames,
                                      scroll: scroll,
                                    ),
                                    StationSel() => StationPanel(
                                      key: ObjectKey(sel),
                                      sel: sel,
                                      ix: _ix,
                                      scroll: scroll,
                                    ),
                                    MuniSel(:final card) => MuniPanel(
                                      key: ValueKey(card.id),
                                      card: card,
                                      scroll: scroll,
                                    ),
                                    MuniStopSel(:final id, :final stop) =>
                                      MuniStopPanel(
                                        key: ValueKey('ms|$id'),
                                        id: id,
                                        stop: stop,
                                        scroll: scroll,
                                      ),
                                    null => _HomeSheet(
                                      pin: _nearPin,
                                      onPin: _pinNearby,
                                      me: _me,
                                      visible:
                                          !folded &&
                                          trip == null &&
                                          stopFix.value == null,
                                      memo: _near,
                                      located: _located,
                                      ix: _ix,
                                      stations: [..._metroSt, ..._railSt],
                                      scroll: scroll,
                                      onFold: () => homeOpen.value = false,
                                      onLocate: () async {
                                        _clearPin();
                                        final p = await askPosition(
                                          anywhere: true,
                                        );
                                        if (!mounted ||
                                            p == null ||
                                            _nearPin != null)
                                          return;
                                        if (_outside(p)) return;
                                        setState(() {
                                          _me = p;
                                          _away = null;
                                        });
                                        _offerCity(p);
                                        _focus(p.$1, p.$2, 15, _cover());
                                      },
                                    ),
                                  },
                                ),
                                // Over the panel's handle: a tap moves the sheet one place on (sheetTapExtent); a drag passes through
                                // to the sheet, as anywhere on its list.
                                Positioned(
                                  top: 0,
                                  left: 0,
                                  right: 0,
                                  child: Center(
                                    child: ValueListenableBuilder<double>(
                                      valueListenable: _extent,
                                      builder: (context, e, _) {
                                        final to = sheetTapExtent(
                                          e,
                                          collapsed: peek,
                                          rest: rest,
                                        );
                                        return AccessibleHandle(
                                          key: const ValueKey('sheetGrip'),
                                          behavior: HitTestBehavior.translucent,
                                          label: to < e
                                              ? context.l10n.mapSheetCollapse
                                              : context.l10n.mapSheetExpand,
                                          borderRadius: BorderRadius.circular(
                                            Ds.rPill,
                                          ),
                                          onActivate: () => _sheetTo(
                                            sheetTapExtent(
                                              _sheetSize ?? e,
                                              collapsed: peek,
                                              rest: rest,
                                            ),
                                          ),
                                          child: const SizedBox(
                                            width: 120,
                                            height: 28,
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  // The home bar floats over the map and the open home sheet, as iOS Find My.
                  if (pick == null &&
                      showsHomeBar(
                        sel,
                        trip: trip != null,
                        fixing: stopFix.value != null,
                      ))
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: inset.bottom + _tabsGap,
                      child: ExcludeFocus(
                        excluding: searchOpen.value,
                        child: const Center(child: HomeBar()),
                      ),
                    ),
                  // Last, so the search results lie over the map buttons and the sheet.
                  if (pick == null && stopFix.value == null && trip == null)
                    if (searchOpen.value)
                      Positioned.fill(
                        child: ModalBarrier(
                          key: const ValueKey('searchDismissScrim'),
                          color: t.ink.withValues(alpha: .10),
                          dismissible: true,
                          onDismiss: closeSearchIfOpen,
                          semanticsLabel: context.l10n.commonClose,
                        ),
                      ),
                  if (pick == null && stopFix.value == null && trip == null)
                    ValueListenableBuilder<double>(
                      valueListenable: _extent,
                      builder: (context, extent, search) =>
                          extent < .8 ? search! : const SizedBox.shrink(),
                      child: SafeArea(
                        child: Padding(
                          // The Scaffold does not shrink the map for the keyboard (that made the map flash): the results
                          // keep above it here.
                          padding: EdgeInsets.fromLTRB(
                            16,
                            8,
                            16,
                            MediaQuery.viewInsetsOf(context).bottom,
                          ),
                          child: CallbackShortcuts(
                            bindings: {
                              const SingleActivator(
                                LogicalKeyboardKey.escape,
                              ): () {
                                if (closeSearchIfOpen()) {
                                  _searchTriggerFocus.requestFocus();
                                }
                              },
                            },
                            child: FocusScope(
                              node: _searchScope,
                              child: FocusTraversalGroup(
                                child: Focus(
                                  focusNode: _searchTriggerFocus,
                                  skipTraversal: true,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Flexible(
                                        child: SearchField(
                                          ix: _ix,
                                          me: _me,
                                          leading: IconButton(
                                            tooltip: context.l10n.mapMenu,
                                            icon: const Icon(Icons.menu),
                                            onPressed: () =>
                                                Scaffold.of(context)
                                                    .openDrawer(),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (pick != null)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Material(
                        color: t.ground,
                        elevation: 8,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(Ds.rXl),
                        ),
                        child: SafeArea(
                          top: false,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: Ds.gutter,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    pick.from
                                        ? context.l10n.plannerTapOrigin
                                        : context.l10n.plannerTapDestination,
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => finishPlannerMapPick(),
                                  child: Text(context.l10n.commonCancel),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (pick == null && trip != null)
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: Offstage(
                          offstage: sel != null,
                          child: TripFocusOverlay(
                            key: ObjectKey(trip),
                            trip: trip,
                            ix: _ix,
                            onFocusPoint: _focusTripPoint,
                            onFitTrip: () => _fitTripFocus(trip),
                            onStop: stopTripFocus,
                            mapVehicles: (line) =>
                                _vehicles(Deps.of(context).store)
                                    .where((v) => v.line == line),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  void _sheetTo(double to) {
    _sheetKey.currentState?.moveTo(
      to,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  // One «Χάρτης» sheet for everything the map shows: what buses (all, or my lines and which), metro,
  // tram and rail, the colours' strip; the rarer view settings fold under «Για προχωρημένους».
  Future<void> _mapSheet(
    BuildContext context,
    AppStore store,
  ) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => ListenableBuilder(
      listenable: store,
      builder: (c, _) {
        void only(bool v) {
          store.setOnlyMine(v);
          if (v) {
            mapLoadStatus.eligible = false;
          } else {
            _loadTiles(force: true);
          }
        }

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: SectionHeading(
                        context.l10n.mapTitle,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: context.l10n.mapLegend,
                      icon: const Icon(Icons.help_outline),
                      onPressed: () => showMapHelp(c),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                if (store.myLines.isEmpty)
                  Text(
                    context.l10n.mapBusesAllHint,
                    style: TextStyle(fontSize: 13, color: c.tones.muted),
                  )
                else ...[
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<bool>(
                      segments: [
                        ButtonSegment(
                          value: false,
                          label: Text(context.l10n.mapAllBuses),
                        ),
                        ButtonSegment(
                          value: true,
                          label: Text(context.l10n.mapMyLines),
                        ),
                      ],
                      selected: {store.onlyMine},
                      onSelectionChanged: (v) => only(v.first),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final l in store.myLines)
                        FilterChip(
                          label: Text(
                            l,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          selected:
                              store.onlyMine && !store.hiddenLines.contains(l),
                          onSelected: (show) {
                            if (!store.onlyMine)
                              only(
                                true,
                              ); // picking a line means: show only my lines
                            if (store.hiddenLines.contains(l) == show)
                              store.toggleHidden(l);
                          },
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                if (store.city.rail)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilterChip(
                        avatar: const Icon(Icons.subway_outlined, size: 18),
                        label: Text(context.l10n.commonMetro),
                        selected: store.showMetro,
                        onSelected: (v) => store.setRail(metro: v),
                      ),
                      FilterChip(
                        avatar: const Icon(Icons.tram_outlined, size: 18),
                        label: Text(context.l10n.commonTram),
                        selected: store.showTram,
                        onSelected: (v) => store.setRail(tram: v),
                      ),
                      FilterChip(
                        avatar: const Icon(Icons.train_outlined, size: 18),
                        label: Text(context.l10n.commonSuburban),
                        selected: store.showRail,
                        onSelected: (v) => store.setRail(rail: v),
                      ),
                    ],
                  ),
                const SizedBox(height: 12),
                if (store.city.rail)
                  SwitchListTile(
                    key: const ValueKey('mapTracksSwitch'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(context.l10n.mapTracks),
                    subtitle: Text(context.l10n.mapTracksHint),
                    value: store.showTracks,
                    onChanged: (v) => store.setRail(tracks: v),
                  ),
                const LevelLegend(),
                Theme(
                  data: Theme.of(c).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text(
                      context.l10n.mapAdvanced,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(context.l10n.mapOthersWhenSelected),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<Others>(
                          segments: [
                            ButtonSegment(
                              value: Others.normal,
                              label: Text(context.l10n.mapOthersNormal),
                            ),
                            ButtonSegment(
                              value: Others.dim,
                              label: Text(context.l10n.mapOthersDim),
                            ),
                            ButtonSegment(
                              value: Others.hide,
                              label: Text(context.l10n.mapOthersHide),
                            ),
                          ],
                          selected: {store.others},
                          onSelectionChanged: (v) =>
                              store.setMapView(others: v.first),
                        ),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(context.l10n.mapRecentOnly),
                        subtitle: Text(context.l10n.mapRecentOnlyHint),
                        value: store.onlyFresh,
                        onChanged: (v) => store.setMapView(fresh: v),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(context.l10n.mapOnTimeOnly),
                        subtitle: Text(context.l10n.mapOnTimeOnlyHint),
                        value: store.onlyOnTime,
                        onChanged: (v) => store.setMapView(onTime: v),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(context.l10n.mapShowAge),
                        subtitle: Text(context.l10n.mapShowAgeHint),
                        value: store.showAges,
                        onChanged: (v) => store.setMapView(ages: v),
                      ),
                    ],
                  ),
                ),
                Text(
                  context.l10n.mapAttribution,
                  style: TextStyle(fontSize: 12, color: c.tones.muted),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );

  // «Πού είμαι» as in Google Maps: centres on the user above the sheet or the bar, then the compass, then north up.
  Future<void> _locate() async {
    _clearPin();
    if (_compass) {
      setState(() => _compass = _centred = false);
      await _map?.updateMyLocationTrackingMode(MyLocationTrackingMode.none);
      _map?.animateCamera(CameraUpdate.bearingTo(0));
      return;
    }
    if (_centred && _me != null) {
      followBus.value = false; // a followed bus would move the camera and end the compass mode
      setState(() => _compass = true);
      return;
    }
    final p = await myPosition(anywhere: true);
    if (!mounted || p == null || _nearPin != null) return;
    if (_outside(p)) return;
    _offerCity(p);
    followBus.value = false;
    setState(() {
      _me = p;
      _away = null;
      _centred = true;
    });
    _focus(p.$1, p.$2, 15, _cover());
  }
}

/// The map is the page on top (no menu page over it) and the app is in front.
bool mapShown(BuildContext context) =>
    (ModalRoute.of(context)?.isCurrent ?? true) &&
    WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

// Screen 15: no network. The times below are estimates from the last data.
class AreaSearch extends StatefulWidget {
  const AreaSearch({super.key, required this.onPin, this.me});
  final ValueChanged<Pt> onPin;
  final Pt? me; // the user's location, to bias geocoding

  @override
  State<AreaSearch> createState() => _AreaSearchState();
}

class _AreaSearchState extends State<AreaSearch> {
  Timer? _timer;
  final _text = TextEditingController();
  List<Place>? _results;
  var _asked = 0;

  void _search(String value) {
    _timer?.cancel();
    final n = ++_asked;
    setState(() => _results = null);
    final q = value.trim();
    if (q.length < 3) return;
    final api = Deps.of(context).api;
    _timer = Timer(const Duration(milliseconds: 300), () async {
      final places = await api
          .places(q, near: widget.me)
          .catchError((_) => <Place>[]);
      if (mounted && n == _asked && _text.text.trim() == q)
        setState(() => _results = places);
    });
  }

  @override
  void didUpdateWidget(AreaSearch old) {
    super.didUpdateWidget(old);
    if (old.me != widget.me && _text.text.trim().length >= 3) {
      final api = Deps.of(context).api;
      if (api.placeBias(old.me) != api.placeBias(widget.me))
        _search(_text.text);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _text.dispose();
    super.dispose();
  }

  bool _isHome(SavedPlace? home, double lat, double lon) =>
      home != null && distM((home.lat, home.lon), (lat, lon)) < 50;

  @override
  Widget build(BuildContext context) {
    final store = Deps.of(context).store;
    final l = context.l10n;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final home = store.home;
        return Column(
          children: [
            TextField(
              controller: _text,
              onChanged: _search,
              decoration: InputDecoration(
                hintText: l.mapAreaSearch,
                prefixIcon: const Icon(Icons.search),
              ),
            ),
            if (_results?.isEmpty == true) Text(l.mapAreaEmpty),
            for (final p in _results?.take(5) ?? const <Place>[]) ...[
              () {
                final saved = _isHome(home, p.lat, p.lon);
                return ListTile(
                  title: Text(p.name),
                  subtitle: Text(p.detail),
                  trailing: IconButton(
                    key: ValueKey('areaSaveHome-${p.name}'),
                    isSelected: saved,
                    tooltip: saved ? l.savedHomeCurrent : l.saveAsHome,
                    icon: Icon(
                      saved ? Icons.home : Icons.home_outlined,
                      size: 22,
                    ),
                    onPressed: () {
                      store.setHome(
                        SavedPlace(
                          name: homeName,
                          label: p.name,
                          lat: p.lat,
                          lon: p.lon,
                        ),
                      );
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          SnackBar(content: Text(l.savedAsHome(p.name))),
                        );
                    },
                  ),
                  onTap: () {
                    FocusScope.of(context).unfocus();
                    _text.clear();
                    _search('');
                    widget.onPin((p.lat, p.lon));
                  },
                );
              }(),
            ],
          ],
        );
      },
    );
  }
}

// A home tab open: its title, then the smart card and its list. «Κοντά σου»: the nearest bus stop with my lines,
// the nearest rail station, then the rest, each grouped by stop (or, with "only my lines", where those lines are
// now). Without the user's position (no permission, location off, still looking) a way to allow it. Each tab keeps
// its own scroll: a switch comes back to where that list was. The list ends above the home bar.
class _HomeSheet extends StatefulWidget {
  const _HomeSheet({
    required this.me,
    required this.pin,
    required this.onPin,
    required this.visible,
    required this.memo,
    required this.located,
    required this.ix,
    required this.stations,
    required this.scroll,
    required this.onFold,
    required this.onLocate,
  });
  final Pt? me;
  final bool visible;
  final Pt? pin;
  final ValueChanged<Pt> onPin;
  final NearMemo memo;
  final bool located;
  final TripIndex? ix;
  final List<Station> stations;
  final ScrollController scroll;
  final VoidCallback onFold;
  final VoidCallback onLocate;

  @override
  State<_HomeSheet> createState() => _HomeSheetState();
}

class _HomeSheetState extends State<_HomeSheet> {
  final _offsets = [0.0, 0.0]; // each tab's scroll
  int _tab = homeTab.value;

  @override
  void initState() {
    super.initState();
    homeTab.addListener(_onTab);
  }

  @override
  void dispose() {
    homeTab.removeListener(_onTab);
    super.dispose();
  }

  void _onTab() {
    final c = widget.scroll;
    if (c.hasClients) _offsets[_tab] = c.offset;
    setState(() => _tab = homeTab.value);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !c.hasClients) return;
      final target = min(_offsets[_tab], c.position.maxScrollExtent);
      if (c.offset != target) c.jumpTo(target);
    });
  }

  Pt? get me => widget.me;
  TripIndex? get ix => widget.ix;

  @override
  Widget build(BuildContext context) {
    final groups = _groups(context);
    return ListView(
      controller: widget.scroll,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, _tabsGap + _tabsDp + 24),
      children: [
        const SheetHandle(),
        HomeHeader(
          tab: _tab,
          pinned: widget.pin != null,
          onFold: widget.onFold,
        ),
        const SizedBox(height: 8),
        if (_tab == 0)
          AreaSearch(
            key: ValueKey(widget.pin),
            onPin: widget.onPin,
            me: widget.pin ?? me,
          ),
        if (widget.pin case final pin?)
          Builder(
            builder: (context) {
              final store = Deps.of(context).store;
              final l = context.l10n;
              final home = store.home;
              final saved =
                  home != null && distM((home.lat, home.lon), pin) < 50;
              return Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: widget.onLocate,
                        icon: const Icon(Icons.my_location),
                        label: Text(l.mapUseMyLocation),
                      ),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('pinSaveHomeBtn'),
                    isSelected: saved,
                    tooltip: saved ? l.savedHomeCurrent : l.saveAsHome,
                    icon: Icon(saved ? Icons.home : Icons.home_outlined),
                    onPressed: () {
                      final near = ix == null
                          ? null
                          : nearbyStops(
                              ix!,
                              pin,
                              radiusM: 600,
                              max: 1,
                            ).firstOrNull;
                      final label = near == null
                          ? l.mapNearPin
                          : l.plannerNearStop(titleCase(near.name));
                      store.setHome(
                        SavedPlace(
                          name: homeName,
                          label: label,
                          lat: pin.$1,
                          lon: pin.$2,
                        ),
                      );
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          SnackBar(content: Text(l.savedAsHome(label))),
                        );
                    },
                  ),
                ],
              );
            },
          )
        else
          SmartCard(me: me, ix: ix, visible: widget.visible),
        ..._tab == 0 ? _near(context, groups) : _favs(context),
      ],
    );
  }

  // The «Κοντά σου» groups; null with "only my lines" or without the user's position.
  List<NearPlace>? _groups(BuildContext context) {
    final d = Deps.of(context);
    final here = widget.pin ?? me;
    if ((d.store.onlyMine && widget.pin == null) || here == null) return null;
    final shown = [
      for (final s in widget.stations)
        if (d.store.city.rail &&
            (s.railId != null
                ? d.store.showRail
                : s.lines.every((l) => l.startsWith('T'))
                ? d.store.showTram
                : d.store.showMetro))
          s,
    ];
    return homeGroups(widget.memo.places(ix, shown, here), d.store.myLines);
  }

  List<Widget> _near(BuildContext context, List<NearPlace>? groups) {
    final d = Deps.of(context);
    final t = context.tones;
    if (d.store.onlyMine && widget.pin == null) return [_MyLines(ix: ix)];
    if (groups == null) {
      return [
        if (!widget.located)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: LiveStatus(
              label: context.l10n.commonLocating,
              child: Row(
                children: [
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    context.l10n.commonLocating,
                    style: TextStyle(color: t.muted),
                  ),
                ],
              ),
            ),
          )
        else
          // The reason first; the phone's question comes only after the button.
          Container(
            margin: const EdgeInsets.symmetric(vertical: 8),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.mapSeeNearby,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  context.l10n.mapLocationPitch,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.35,
                    color: t.muted,
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: widget.onLocate,
                  icon: const Icon(Icons.my_location),
                  label: Text(context.l10n.mapUseMyLocation),
                ),
                const SizedBox(height: 4),
                Text(
                  context.l10n.mapTapPoint,
                  style: TextStyle(fontSize: 12.5, color: t.muted),
                ),
              ],
            ),
          ),
      ];
    }
    if (groups.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(
            ix == null
                ? context.l10n.mapLoadingStops
                : context.l10n.mapNoStopWithin,
            style: TextStyle(color: t.muted),
          ),
        ),
      ];
    }
    return [
      for (final (i, p) in groups.indexed) ...[
        Enter(
          key: ValueKey('near|${p.kind.name}|${p.name}|${p.lat},${p.lon}'),
          i: i,
          child: _StopGroup(
            place: p,
            ix: ix,
            mine: myLinesHere(p, d.store.myLines),
          ),
        ),
        if (i == 1 && groups.length > 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Center(
              child: Text(
                context.l10n.mapDragForMore,
                style: TextStyle(fontSize: 12.5, color: t.muted),
              ),
            ),
          ),
      ],
    ];
  }

  // The saved stops, each with its lines' next bus, and the saved lines; the full page manages them.
  List<Widget> _favs(BuildContext context) {
    final d = Deps.of(context);
    final t = context.tones;
    final favs = d.store.favsByTime(DateTime.now().toUtc());
    return [
      if (favs.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(
            context.l10n.mapNoSavedStops,
            style: TextStyle(color: t.muted),
          ),
        ),
      for (final (i, f) in favs.indexed)
        Enter(
          key: ValueKey('fav|${f.key}'),
          i: i,
          child: _StopGroup(
            place: NearPlace(
              kind: NearKind.bus,
              name: f.name,
              lat: f.lat,
              lon: f.lon,
              distM: me == null ? -1 : distM(me!, (f.lat, f.lon)),
              lines: f.lines,
              stopId: f.stopId,
            ),
            ix: ix,
            mine: f.lines,
            favourite: true,
          ),
        ),
      if (d.store.widgetStop case final stop? when Platform.isAndroid)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.widgets_outlined, size: 18),
            label: Text(context.l10n.widgetStopPick(titleCase(stop.name))),
            onPressed: () =>
                openPage(context.l10n.menuWidgets, const WidgetsScreen()),
          ),
        ),
      if (d.store.myLines.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 8),
          child: Text(
            context.l10n.mapMyLines,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: t.muted,
            ),
          ),
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [for (final l in d.store.myLines) LineButton(l)],
        ),
      ],
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () =>
              openPage(context.l10n.mapFavorites, const FavsScreen()),
          icon: const Icon(Icons.edit_outlined, size: 18),
          label: Text(context.l10n.mapAllFavorites),
        ),
      ),
    ];
  }
}

/// The open home sheet's top row: the tab's title, when the arrivals last came (or «offline») and a chevron that folds
/// the sheet to the home bar.
class HomeHeader extends StatelessWidget {
  const HomeHeader({
    super.key,
    required this.tab,
    required this.onFold,
    this.pinned = false,
  });
  final bool pinned;
  final int tab;
  final VoidCallback onFold;

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          Expanded(
            child: SectionHeading(
              pinned
                  ? l.mapNearPin
                  : tab == 0
                  ? l.mapNearYou
                  : l.mapFavorites,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Ds.titleLg.copyWith(color: t.ink),
            ),
          ),
          const SizedBox(width: 8),
          const LiveStamp(),
          IconButton(
            key: const ValueKey('homeCollapseBtn'),
            tooltip: l.mapSheetCollapse,
            onPressed: onFold,
            icon: Icon(Icons.keyboard_arrow_down, color: t.muted),
          ),
        ],
      ),
    );
  }
}

/// When the arrivals last came, small enough for the home sheet's top row: «⟳ 14:32», or a red dot and «offline».
/// A screen reader hears the whole note (LiveNote's words).
class LiveStamp extends StatelessWidget {
  const LiveStamp({super.key});

  @override
  Widget build(BuildContext context) {
    final live = Deps.of(context).live;
    final t = context.tones;
    return ListenableBuilder(
      listenable: live,
      builder: (context, _) {
        final l = context.l10n;
        final style = TextStyle(
          fontSize: 12,
          color: t.muted,
          fontFeatures: Ds.tabular,
        );
        if (live.isOffline) {
          final dataAt = live.dataAt;
          final when = dataAt == null
              ? ''
              : ' · ${l.widgetsLastData(dataClock(dataAt, live.nowS))}';
          return Semantics(
            label: '${l.widgetsOffline}$when',
            excludeSemantics: true,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ConnectionGlyph(phase: ConnectionPhase.offline, size: 14),
                const SizedBox(width: 5),
                Text(l.widgetsOffline, style: style),
              ],
            ),
          );
        }
        final at = live.lastOkAt;
        if (at == null) return const SizedBox.shrink();
        final full = clockAt(at);
        return Semantics(
          label: l.widgetsLastUpdate(full),
          excludeSemantics: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.update, size: 14, color: t.muted),
              const SizedBox(width: 3),
              Text(full.substring(0, 5), style: style),
            ],
          ),
        );
      },
    );
  }
}

/// Glass over the map: the map blurred behind (sigma 16) through the surface at 76%, a 1 px ink edge at 20%, and a
/// soft shadow under it. With animations off (Android "Remove animations", iOS Reduce Motion), also the setting for a
/// weak phone, plain: the surface opaque and no blur, so the map pans smoothly. [solid]: more opaque (over a sheet).
class _Glass extends StatelessWidget {
  const _Glass({required this.child, this.solid = false});
  final Widget child;
  final bool solid;

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final plain = motionOff(context);
    const shape = StadiumBorder();
    final fill = DecoratedBox(
      decoration: ShapeDecoration(
        color: plain
            ? t.surface
            : t.surface.withValues(alpha: solid ? .88 : .76),
        shape: shape.copyWith(side: BorderSide(color: t.outline)),
      ),
      child: child,
    );
    return DecoratedBox(
      decoration: const ShapeDecoration(
        shape: shape,
        shadows: [
          BoxShadow(
            color: Color(0x33000000),
            offset: Offset(0, 4),
            blurRadius: 14,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Ds.rPill),
        child: plain
            ? fill
            : BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: fill,
              ),
      ),
    );
  }
}

/// The home map's floating bar, as iOS Find My: «Κοντά σου» and «Αγαπημένα» in one glass capsule over the map, 12 dp
/// over the safe area. Folded (only the bar, with a handle) no tab is picked; a tap opens the sheet on a tab and a tap
/// on the open tab folds it (tapHomeTab). A drag up opens the last tab; a drag down on the open bar folds it.
class HomeBar extends StatefulWidget {
  const HomeBar({super.key, this.connectionPhase});
  final ConnectionPhase? connectionPhase;

  @override
  State<HomeBar> createState() => _HomeBarState();
}

class _HomeBarState extends State<HomeBar> {
  double _drag = 0;
  bool _wasDown = false;
  bool _reconnecting = false;
  Timer? _reconnectTimer;
  ValueNotifier<bool>? _net;
  LiveHub? _live;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final d = Deps.maybeOf(context);
    if (!identical(_net, d?.api.net)) {
      _net?.removeListener(_onNet);
      _net = d?.api.net;
      _net?.addListener(_onNet);
    }
    if (!identical(_live, d?.live)) {
      _live?.removeListener(_onNet);
      _live = d?.live;
      _live?.addListener(_onNet);
    }
    _syncNet(notify: false);
  }

  void _onNet() => _syncNet(notify: true);

  void _syncNet({required bool notify}) {
    if (_net == null || _live == null) return;
    final down = !_net!.value || _live!.isOffline;
    var changed = down != _wasDown;
    if (_wasDown && !down) {
      _reconnecting = true;
      changed = true;
      _reconnectTimer?.cancel();
      _reconnectTimer = Timer(const Duration(seconds: 2), () {
        if (mounted) setState(() => _reconnecting = false);
      });
    } else if (down && _reconnecting) {
      _reconnecting = false;
      changed = true;
    }
    _wasDown = down;
    if (notify && changed && mounted) setState(() {});
  }

  @override
  void dispose() {
    _net?.removeListener(_onNet);
    _live?.removeListener(_onNet);
    _reconnectTimer?.cancel();
    super.dispose();
  }

  void _dragged(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    final up = _drag < -24 || v < -300, down = _drag > 24 || v > 300;
    _drag = 0;
    if (up && !homeOpen.value) {
      homeOpen.value = true; // the last tab, «Κοντά σου» the first time
    } else if (down && homeOpen.value) {
      homeOpen.value = false;
    }
  }

  ConnectionPhase _phase() =>
      widget.connectionPhase ??
      (_net == null || _live == null
          ? ConnectionPhase.online
          : connectionPhaseOf(
              netUp: _net!.value,
              hubOffline: _live!.isOffline,
              backOnline: _reconnecting,
            ));

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    final w = min(_tabsW, MediaQuery.sizeOf(context).width - 2 * Ds.gutter);
    final phase = _phase();
    final showGlyph = phase != ConnectionPhase.online;
    return ListenableBuilder(
      listenable: Listenable.merge([homeOpen, homeTab]),
      builder: (context, _) {
        final open = homeOpen.value;
        Widget tab(int i, String label, IconData off, IconData on) {
          final picked = open && homeTab.value == i;
          final c = picked ? t.accent : t.ink;
          return Expanded(
            child: Material(
              type: MaterialType.transparency,
              child: AccessibleTap(
                key: ValueKey('homeTab|$label'),
                selected: picked,
                excludeSemantics: true,
                label: label,
                onTap: () => tapHomeTab(i),
                customBorder: const StadiumBorder(),
                child: Ink(
                  decoration: ShapeDecoration(
                    shape: const StadiumBorder(),
                    color: picked ? t.accent.withValues(alpha: .13) : null,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(picked ? on : off, size: 24, color: c),
                        const SizedBox(height: 3),
                        Text(
                          label,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          softWrap: true,
                          overflow: TextOverflow.ellipsis,
                          style: Ds.note.copyWith(color: c),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragUpdate: (d) => _drag += d.delta.dy,
          onVerticalDragEnd: _dragged,
          child: ConstrainedBox(
            key: const ValueKey('homeBar'),
            constraints: BoxConstraints(
              minWidth: w,
              maxWidth: w,
              minHeight: open ? _tabsOpenDp : _tabsDp,
            ),
            child: _Glass(
              solid: open,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (!open)
                    Positioned(
                      top: 4,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: AccessibleHandle(
                          key: const ValueKey('homeBarHandle'),
                          label: l.mapSheetExpand,
                          borderRadius: BorderRadius.circular(Ds.rPill),
                          onActivate: () => homeOpen.value = true,
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            child: SheetHandle(
                              width: 36,
                              height: 4,
                              margin: EdgeInsets.zero,
                            ),
                          ),
                        ),
                      ),
                    ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(6, open ? 5 : 15, 6, 5),
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          tab(
                            0,
                            l.mapNearYou,
                            Icons.near_me_outlined,
                            Icons.near_me,
                          ),
                          tab(
                            1,
                            l.mapFavorites,
                            Icons.star_outline,
                            Icons.star,
                          ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    top: open ? 6 : 3,
                    right: open ? 0 : 24,
                    left: open ? 0 : null,
                    child: IgnorePointer(
                      child: Align(
                        alignment: Alignment.center,
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          child: showGlyph
                              ? Padding(
                                  key: ValueKey(phase),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  child: Semantics(
                                    label: phase == ConnectionPhase.reconnecting
                                        ? l.netBack
                                        : l.widgetsOffline,
                                    child: ConnectionGlyph(
                                      key: const ValueKey(
                                        'homeBarConnectionGlyph',
                                      ),
                                      phase: phase,
                                      size: 14,
                                    ),
                                  ),
                                )
                              : const SizedBox.shrink(key: ValueKey('online')),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The map buttons in one glass capsule (as iOS Find My) under the search field: auto-zoom lock, what the map shows
/// (layers; tinted with "only my lines"), and «πού είμαι» (then the compass). North up joins it only while the map is
/// turned and not following the compass.
class MapControls extends StatelessWidget {
  const MapControls({
    super.key,
    required this.autoFrame,
    required this.layersOn,
    required this.compass,
    required this.centred,
    required this.bearing,
    required this.onAutoFrame,
    required this.onLayers,
    required this.onLocate,
    required this.onNorth,
  });
  final bool autoFrame, layersOn, compass, centred;
  final double bearing; // the map's rotation, degrees
  final VoidCallback onAutoFrame, onLayers, onLocate, onNorth;

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    final north = !compass && bearing > 2 && bearing < 358;
    Widget toggleButton(
      String key,
      String tip,
      Widget icon,
      VoidCallback onTap, {
      required bool isToggled,
    }) => Expanded(
      child: SizedBox(
        width: _capW,
        child: AccessibleToggleIconButton(
          key: ValueKey(key),
          isToggled: isToggled,
          tooltip: tip,
          onPressed: onTap,
          icon: icon,
        ),
      ),
    );

    Widget rule() =>
        Container(width: 30, height: 1, color: t.ink.withValues(alpha: .2));
    return SizedBox(
      width: _capW,
      height: _capDp + (north ? _northDp : 0),
      child: _Glass(
        child: Column(
          children: [
            toggleButton(
              'mapAutoFrameBtn',
              autoFrame ? l.mapAutoFrameOn : l.mapAutoFrameOff,
              Icon(
                autoFrame ? Icons.lock_outline : Icons.lock_open,
                color: autoFrame ? t.accent : t.ink,
              ),
              onAutoFrame,
              isToggled: autoFrame,
            ),
            rule(),
            toggleButton(
              'mapLayersBtn',
              layersOn ? l.mapLayersMine : l.mapLayers,
              Icon(
                layersOn ? Icons.layers : Icons.layers_outlined,
                color: layersOn ? t.accent : t.ink,
              ),
              onLayers,
              isToggled: layersOn,
            ),
            rule(),
            toggleButton(
              'mapLocateBtn',
              compass
                  ? l.mapCompassOff
                  : centred
                  ? l.mapCompassOn
                  : l.mapWhereAmI,
              Icon(
                compass ? Icons.explore : Icons.my_location,
                color: t.accent,
              ),
              onLocate,
              isToggled: compass,
            ),
            if (north) ...[
              rule(),
              Expanded(
                child: SizedBox(
                  width: _capW,
                  child: IconButton(
                    key: const ValueKey('mapNorthBtn'),
                    tooltip: l.mapNorthUp,
                    onPressed: onNorth,
                    icon: Transform.rotate(
                      angle: -bearing * pi / 180,
                      child: const Icon(
                        Icons.navigation,
                        color: Color(0xFFD93025),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// One stop or station: its name and kind (and how far), the walk button, then its lines as pills
// (badge + minutes) that wrap. A bus stop: [mine] with their next bus, then, if [others], the other
// lines there; a station, the next departure of each line and direction. A tap opens it, as a tap on
// the map does.
class _StopGroup extends StatelessWidget {
  const _StopGroup({
    required this.place,
    required this.ix,
    required this.mine,
    this.favourite = false,
  });
  final NearPlace place;
  final TripIndex? ix;
  final List<String> mine;
  final bool favourite;

  void _open() {
    final p = place;
    if (p.kind == NearKind.bus) {
      final all = ix == null
          ? const <String>[]
          : linesAt(ix!, p.name, p.lat, p.lon, stopId: p.stopId);
      mapSel.value = StopSel(
        StopRef(
          name: p.name,
          lat: p.lat,
          lon: p.lon,
          lines: all.isEmpty ? p.lines : all,
          stopId: p.stopId,
        ),
      );
    } else {
      mapSel.value = StationSel(
        p.name,
        (p.lat, p.lon),
        lines: p.lines,
        railId: p.railId,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final p = place;
    final body = AccessibleTap(
      onTap: _open,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titleCase(p.name),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Ds.title,
                      ),
                      const SizedBox(height: 2),
                      // Kind, then the way to it: an arrow (north up), the distance and the compass point.
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: kindLabel(p.kind)),
                            if (p.distM >= 0) ...[
                              const TextSpan(text: ' · '),
                              if (p.bearingDeg case final b?) ...[
                                WidgetSpan(
                                  alignment: PlaceholderAlignment.middle,
                                  child: WayArrow(b, size: 14, color: t.muted),
                                ),
                                const TextSpan(text: ' '),
                              ],
                              TextSpan(text: distLabel(p.distM)),
                              if (p.bearingDeg case final b?)
                                TextSpan(
                                  text: ' ${compassLabel(b, context.l10n)}',
                                ),
                            ],
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Ds.meta.copyWith(color: t.muted),
                      ),
                      if (p.kind == NearKind.bus && p.towards.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        TowardsLine(
                          p.towards,
                          style: Ds.meta.copyWith(color: t.muted),
                        ),
                      ],
                    ],
                  ),
                ),
                if (!favourite ||
                    (p.distM >= 0 && p.distM <= favouriteWalkRadiusM)) ...[
                  const SizedBox(width: 8),
                  WalkPill(place: p),
                ],
              ],
            ),
            if (p.kind != NearKind.bus)
              _StationNext(key: ValueKey('${p.kind.name}|${p.name}'), place: p)
            else
              StopArrivalSummary(
                key: ValueKey(
                  '${p.name}|${p.lat}|${p.lon}|${mine.join(',')}|${p.stopId ?? ''}',
                ),
                name: p.name,
                lat: p.lat,
                lon: p.lon,
                lines: mine.isEmpty ? p.lines : mine,
                stopId: p.stopId,
                knownLines: p.lines,
              ),
          ],
        ),
      ),
    );
    // A stop is a card on the sheet's ground, as in the web's «Κοντά σου» (docs/design-unify-2026-11.md there).
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: Ds.card(t),
      clipBehavior: Clip.antiAlias,
      child: Material(type: MaterialType.transparency, child: body),
    );
  }
}

// The way to a place, north up: a navigation arrow turned to [deg] (clockwise from north). The compass
// point next to it says the same in words, so the arrow itself is left out of the semantics.
class WayArrow extends StatelessWidget {
  const WayArrow(this.deg, {super.key, this.size = 14, this.color});
  final double deg, size;
  final Color? color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Transform.rotate(
      angle: deg * pi / 180,
      child: Icon(Icons.navigation_rounded, size: size, color: color),
    ),
  );
}

// Where the buses of a nearby stop go: «→ προς Σύνταγμα · Γλυφάδα» (the web's « · »), one line, cut with an ellipsis.
class TowardsLine extends StatelessWidget {
  const TowardsLine(this.towards, {super.key, required this.style});
  final List<String> towards;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final text = context.l10n.mapStopTowards(
      towards.map(titleCase).join(' · '),
    );
    return Semantics(
      label: text,
      excludeSemantics: true,
      child: Row(
        children: [
          Icon(
            Icons.arrow_forward_rounded,
            size: (style.fontSize ?? 13) + 1,
            color: style.color,
          ),
          const SizedBox(width: 3),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
        ],
      ),
    );
  }
}

// Walking person and minutes: Google Maps walking directions to the stop (the web page without the app).
class WalkPill extends StatelessWidget {
  const WalkPill({super.key, required this.place});
  final NearPlace place;

  Future<void> _go() async {
    final p = place;
    try {
      if (await launchUrl(
        walkUri(p.lat, p.lon),
        mode: LaunchMode.externalApplication,
      ))
        return;
    } catch (_) {
      /* no Google Maps app */
    }
    await launchUrl(
      walkWebUri(p.lat, p.lon),
      mode: LaunchMode.externalApplication,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final m = place.distM >= 0 ? walkMin(place.distM) : null;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48), // the touch target
      child: Center(
        child: Material(
          color: t.ground,
          shape: StadiumBorder(side: BorderSide(color: t.outline, width: 1.5)),
          child: AccessibleTap(
            label: m == null
                ? context.l10n.mapWalkDirections
                : context.l10n.mapWalkDirectionsMin(m),
            excludeSemantics: true,
            customBorder: const StadiumBorder(),
            onTap: _go,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 36),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.directions_walk, size: 20, color: t.accent),
                    if (m != null)
                      Text(
                        '$m′',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: t.accent,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// A line's pill: its badge, then (when known) where it goes and the minutes, largest.
// [live]: the minutes come from a bus's GPS: the compact live chip, amber on the dark plate (EtaChip).
class _Pill extends StatelessWidget {
  const _Pill({
    super.key,
    required this.badge,
    this.towards,
    this.when,
    this.note,
    this.live = false,
  });
  final Widget badge;
  final String? towards, when, note;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    return Container(
      constraints: const BoxConstraints(minHeight: 32), // grows with large text
      padding: EdgeInsets.fromLTRB(4, 0, when == null ? 4 : 10, 0),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          badge,
          if (towards != null)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 130),
              child: Text(
                ' → $towards',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: t.muted),
              ),
            ),
          if (note != null)
            Text(
              ' $note',
              style: TextStyle(
                fontSize: 12,
                color: t.late,
                fontWeight: FontWeight.w600,
              ),
            ),
          if (when != null) ...[
            const SizedBox(width: 8),
            EtaChip(when!, live: live),
          ],
        ],
      ),
    );
  }
}

// A small line badge for a pill: the line's colour from the store, or a given one (metro, tram).
class _PillBadge extends StatelessWidget {
  const _PillBadge({required this.line, this.bg, this.fg});
  final String line;
  final Color? bg, fg;

  // The compact line badge: min 34 × 24, radius 6, 13 / 800.
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: operatorColors,
    builder: (context, _, _) {
      final c = badgeColor(context, line);
      final fill = bg ?? c.bg;
      final ink = fg ?? (bg != null ? contrastForeground(bg!) : c.fg);
      return Container(
        constraints: const BoxConstraints(minWidth: 34, minHeight: 24),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(Ds.rXs),
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            line,
            textAlign: TextAlign.center,
            style: Ds.badge.copyWith(color: ink, fontSize: 13),
          ),
        ),
      );
    },
  );
}

@visibleForTesting
Widget nearStationPillBadgeForTest({
  required String line,
  String? hexColor,
  required Tones tones,
}) => _nearStationPillBadge(line, hexColor, tones);

Widget _nearStationPillBadge(String line, String? hexColor, Tones t) {
  final c = int.tryParse((hexColor ?? '').replaceFirst('#', ''), radix: 16);
  final bg = c == null ? t.ink : Color(0xFF000000 | c);
  return _PillBadge(line: line, bg: bg, fg: contrastForeground(bg));
}

// A near station's next departures, every line (a station has few): metro and tram from the STASY
// timetable on our backend, suburban trains live from railway.gov.gr. Nothing while it loads or when
// there is no data: the row keeps its lines.
class _StationNext extends StatefulWidget {
  const _StationNext({super.key, required this.place});
  final NearPlace place;

  @override
  State<_StationNext> createState() => _StationNextState();
}

class _StationNextState extends State<_StationNext> {
  List<List<Map<String, dynamic>>> _answers = const [];
  int _at = 0; // Unix s of the metro answers
  List<RailDeparture> _trains = const [];
  Suburban? _sub;
  Timer? _timer;
  int _ticks = 0;

  // Its own clock: the minutes count down every 10 s (the live buses may tick nothing), a new list
  // every minute, none while the map is hidden or the app is in the background.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_timer == null) {
      _load();
      _timer = Timer.periodic(const Duration(seconds: 10), (_) {
        if (!mapShown(context)) return;
        if (++_ticks % 6 == 0) _load();
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final api = Deps.of(context).api;
    final p = widget.place;
    try {
      if (p.railId != null) {
        _sub ??= await api.suburban();
        final trains = await api.railDepartures(p.railId!);
        if (mounted) setState(() => _trains = trains);
      } else {
        final names = p.names.isEmpty ? [p.name] : p.names;
        int nowS() => DateTime.now().millisecondsSinceEpoch ~/ 1000;
        // Each answer with the time it came, so a slow one does not age the others; a failed one is null.
        final got = await Future.wait(
          names.map(
            (n) => api
                .stasyDepartures(n)
                .then<(int, Map<String, dynamic>?)?>((j) => (nowS(), j))
                .catchError((Object _) => null),
          ),
        );
        if (got.every((g) => g?.$2 == null))
          return; // offline or not served now (503): the last list stays
        final at = nowS();
        final answers = [
          for (final g in got)
            if (g case (final t, final j?))
              [
                for (final d in j['departures'] as List? ?? const [])
                  {
                    ...d as Map<String, dynamic>,
                    'in_s': ((d['in_s'] as num?) ?? 0).toInt() - (at - t),
                  },
              ],
        ];
        if (mounted) {
          setState(() {
            _answers = answers;
            _at = at;
          });
        }
      }
    } catch (_) {
      /* offline: the last list stays */
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final now = DateTime.now().toUtc();
    final pills = <Widget>[];
    if (widget.place.railId != null) {
      for (final d in nextTrains(_trains, now)) {
        final ends =
            _sub?.towards(widget.place.railId!, d.next) ?? const <String>{};
        final late = (d.delayMin ?? 0) > 0 && !d.cancelled;
        pills.add(
          _Pill(
            key: ValueKey((d.train, d.scheduled)), // the number can be empty
            badge: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4),
              child: Icon(Icons.train_outlined, size: 18),
            ),
            towards: ends.isNotEmpty
                ? ends.map(titleCase).join(' / ')
                : titleCase(d.next),
            when: d.cancelled
                ? context.l10n.mapCancelled
                : mins(d.expected.difference(now).inSeconds),
            note: late ? '+${d.delayMin}′' : null,
            live: !d.cancelled, // railway.gov.gr is live, as a bus's GPS; metro and tram are a timetable
          ),
        );
      }
    } else {
      final elapsed = now.millisecondsSinceEpoch ~/ 1000 - _at;
      for (final d in nextByDirection(
        _answers,
        elapsedS: elapsed,
        here: widget.place.names.isEmpty
            ? [widget.place.name]
            : widget.place.names,
        lines: widget.place.lines,
      )) {
        pills.add(
          _Pill(
            key: ValueKey('${d.line}|${d.towards}'),
            badge: _nearStationPillBadge(d.line, d.color, t),
            towards: titleCase(d.towards),
            when: departureClock(d.inS, d.t) ?? mins(d.inS),
          ),
        );
      }
    }
    // No departures (loading, offline, not served now): the station's lines, as before.
    if (pills.isEmpty) {
      final p = widget.place;
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          p.railId != null
              ? '${context.l10n.commonSuburban} · ${p.lines.join(', ')}'
              : p.lines.join(', '),
          style: TextStyle(fontSize: 13, color: t.muted),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(spacing: 6, runSpacing: 6, children: pills),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              widget.place.railId != null
                  ? context.l10n.mapRailLive
                  : context.l10n.mapMetroSchedule,
              style: TextStyle(fontSize: 11.5, color: t.muted),
            ),
          ),
        ],
      ),
    );
  }
}

// A place or an address from the search: default «Διαδρομή προς εδώ» CTA and the stops and stations around
// it (bus, metro, tram, suburban), nearest first. With two modes or more, chips above the list show one mode.
class PlacePanel extends StatefulWidget {
  const PlacePanel({
    super.key,
    required this.name,
    required this.at,
    required this.me,
    required this.ix,
    required this.stations,
    required this.corridorNames,
    required this.scroll,
    this.detail = '',
    this.address,
    this.number,
    this.requested,
    this.place,
  });
  final String name;
  final Pt at;
  final Pt? me;
  final TripIndex? ix;
  final List<Station> stations;
  final Map<String, String> corridorNames;
  final ScrollController scroll;
  final String detail;
  final AddressCheck? address;
  final String? number, requested;
  final PlaceSel?
  place; // the map's selection: its identity ties the map pin to this card

  @override
  State<PlacePanel> createState() => _PlacePanelState();
}

class _PlacePanelState extends State<PlacePanel> {
  NearKind? _mode; // null: every mode

  @override
  Widget build(BuildContext context) {
    final d = Deps.of(context);
    final t = context.tones;
    final tx = context.l10n;
    final PlacePanel(
      :name,
      :at,
      :me,
      :ix,
      :corridorNames,
      :scroll,
      :detail,
      :address,
      :number,
      :requested,
      :place,
    ) = widget;
    final sel =
        place ??
        PlaceSel(
          name,
          at,
          detail: detail,
          address: address,
          number: number,
          requested: requested,
        );
    final draft = sel.needsPin;
    final warning = placeSelWarning(context, sel);
    final near = draft
        ? const <NearPlace>[]
        : nearbyForPlace(ix, widget.stations, at);
    final modes = [
      for (final k in NearKind.values)
        if (near.any((p) => p.kind == k)) k,
    ];
    final mode = modes.length > 1 && modes.contains(_mode) ? _mode : null;
    final shown = mode == null
        ? near
        : [
            for (final p in near)
              if (p.kind == mode) p,
          ];
    Widget chip(NearKind? k) => Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        key: ValueKey('placeMode|${k?.name ?? 'all'}'),
        label: Text(switch (k) {
          null => tx.mapModeAll,
          NearKind.bus => tx.commonBuses,
          NearKind.metro => tx.commonMetro,
          NearKind.tram => tx.commonTram,
          NearKind.rail => tx.commonSuburban,
        }),
        avatar: k == null ? null : Icon(NearPlaceTile.iconOf(k), size: 16),
        selected: mode == k,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        onSelected: (_) => setState(() => _mode = k),
      ),
    );
    return ValueListenableBuilder<AddressPin?>(
      valueListenable: addressPin,
      builder: (context, pin, _) {
        final chosen = pin != null && identical(pin.place, sel) ? pin : null;
        return ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            const SheetHandle(),
            Row(
              children: [
                const BackSel(),
                Expanded(
                  child: Text(
                    sel.name,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const CloseSel(),
              ],
            ),
            if (warning != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  warning,
                  key: const ValueKey('placeAddressWarning'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: t.late,
                  ),
                ),
              ),
            if (sel.detail.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  sel.detail,
                  key: const ValueKey('placeDetail'),
                  style: TextStyle(
                    fontSize: 13,
                    color: draft ? t.late : t.muted,
                  ),
                ),
              ),
            if (draft) ...[
              const SizedBox(height: 12),
              if (chosen != null) ...[
                Text(
                  tx.addressPinHint,
                  key: const ValueKey('placePinHint'),
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        key: const ValueKey('placeConfirmPin'),
                        onPressed: () {
                          final label = sel.requested?.trim().isNotEmpty == true
                              ? sel.requested!.trim()
                              : sel.name;
                          final confirmed = [
                            if (sel.detail.trim().isNotEmpty) sel.detail.trim(),
                            tx.addressSelectedPoint,
                          ].join(' · ');
                          addressPin.value = null;
                          mapSel.value = PlaceSel(
                            label,
                            chosen.at,
                            detail: confirmed,
                          );
                        },
                        icon: const Icon(Icons.push_pin_outlined, size: 18),
                        label: Text(tx.addressConfirmPin),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      key: const ValueKey('placeCancelPin'),
                      onPressed: () => addressPin.value = null,
                      child: Text(tx.commonCancel),
                    ),
                  ],
                ),
              ] else
                FilledButton.icon(
                  key: const ValueKey('placePickPin'),
                  onPressed: () => addressPin.value = (place: sel, at: sel.at),
                  icon: const Icon(Icons.push_pin_outlined, size: 18),
                  label: Text(tx.addressPickPin),
                ),
            ] else ...[
              if (d.store.city.plan) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        key: const ValueKey('placePlanTo'),
                        onPressed: () => showPlanner(
                          from: me == null
                              ? null
                              : (label: tx.plannerMyLocation, pts: [me]),
                          to: (label: sel.name, pts: [at]),
                        ),
                        icon: const Icon(Icons.directions, size: 18),
                        label: Text(tx.mapPlanToPlace),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      key: const ValueKey('placePlanFrom'),
                      onPressed: () =>
                          showPlanner(from: (label: sel.name, pts: [at])),
                      child: Text(tx.mapPlanFromPlace),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  key: const ValueKey('placeWalkMaps'),
                  onPressed: () => openWalkDirections(at),
                  icon: const Icon(Icons.directions_walk, size: 18),
                  label: Text(tx.mapWalkDirections),
                ),
              ),
              ListenableBuilder(
                listenable: d.store,
                builder: (context, _) {
                  final saved = d.store.places
                      .where((p) => p.lat == at.$1 && p.lon == at.$2)
                      .firstOrNull;
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const ValueKey('placeSave'),
                      icon: Icon(
                        saved == null ? Icons.bookmark_outline : Icons.bookmark,
                      ),
                      label: Text(
                        saved == null
                            ? tx.placeSaveAction
                            : tx.placeSavedAs(
                                saved.name == homeName
                                    ? tx.commonHome
                                    : saved.name == workName
                                    ? tx.commonWork
                                    : saved.name,
                              ),
                      ),
                      onPressed: () => savePlaceAt(
                        context,
                        label: sel.name,
                        lat: at.$1,
                        lon: at.$2,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 14),
              Text(
                tx.mapStopsNear,
                style: TextStyle(
                  fontSize: 13,
                  color: t.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              if (modes.length > 1)
                SingleChildScrollView(
                  key: const ValueKey('placeModes'),
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [chip(null), for (final k in modes) chip(k)],
                  ),
                ),
              if (near.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    tx.mapNoStopWithin600,
                    style: TextStyle(color: t.muted),
                  ),
                ),
              for (final p in shown)
                NearPlaceTile(
                  key: ValueKey(
                    'placeStop|${p.kind.name}|${p.name}|${p.lat},${p.lon}',
                  ),
                  place: p,
                  ix: ix,
                  corridorNames: corridorNames,
                ),
            ],
          ],
        );
      },
    );
  }
}

// One row of «Στάσεις κοντά»: the mode's icon, the name, the way from the place (arrow, distance, compass
// point). A bus stop: its lines as badges (four, then «+N»), then where its buses go. A station: its kind, then its lines (a suburban
// station: its corridors by name). A tap opens the stop, or the station's board.
class NearPlaceTile extends StatelessWidget {
  const NearPlaceTile({
    super.key,
    required this.place,
    required this.ix,
    this.corridorNames = const {},
  });
  final NearPlace place;
  final TripIndex? ix;
  final Map<String, String> corridorNames;

  static IconData iconOf(NearKind k) => switch (k) {
    NearKind.bus => Icons.directions_bus_outlined,
    NearKind.metro => Icons.subway_outlined,
    NearKind.tram => Icons.tram_outlined,
    NearKind.rail => Icons.train_outlined,
  };

  void _open() {
    final p = place;
    if (p.kind == NearKind.bus) {
      final all = ix == null
          ? const <String>[]
          : linesAt(ix!, p.name, p.lat, p.lon, stopId: p.stopId);
      mapSel.value = StopSel(
        StopRef(
          name: p.name,
          lat: p.lat,
          lon: p.lon,
          lines: all.isEmpty ? p.lines : all,
          stopId: p.stopId,
        ),
      );
    } else {
      mapSel.value = StationSel(
        p.name,
        (p.lat, p.lon),
        lines: p.lines,
        railId: p.railId,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final tx = context.l10n;
    final p = place;
    final bus = p.kind == NearKind.bus;
    final lines = [
      for (final l in p.lines)
        p.kind == NearKind.rail ? corridorNames[l] ?? l : l,
    ];
    final meta = TextStyle(fontSize: 13, color: t.muted);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(iconOf(p.kind)),
      title: Text(titleCase(p.name)),
      // The way from the place (arrow, distance, compass point), then the lines; a bus stop's lines on the
      // first row and where its buses go under it, a station's kind on the first row and its lines under it.
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              children: [
                if (p.bearingDeg case final b?) ...[
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: WayArrow(b, size: 15, color: t.accent),
                  ),
                  const TextSpan(text: ' '),
                ],
                TextSpan(text: distLabel(p.distM)),
                if (p.bearingDeg case final b?)
                  TextSpan(text: ' ${compassLabel(b, tx)}'),
                if (!bus) TextSpan(text: ' · ${kindLabel(p.kind)}'),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (bus && lines.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final l in lines.take(4)) _PillBadge(line: l),
                  if (lines.length > 4)
                    Container(
                      constraints: const BoxConstraints(minHeight: 24),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: t.surface,
                        borderRadius: BorderRadius.circular(Ds.rXs),
                      ),
                      child: Center(
                        widthFactor: 1,
                        heightFactor: 1,
                        child: Text(
                          '+${lines.length - 4}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: t.muted,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          if (bus && p.towards.isNotEmpty) TowardsLine(p.towards, style: meta),
          if (!bus && lines.isNotEmpty)
            Text(
              lines.join(', '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: meta,
            ),
        ],
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: _open,
    );
  }
}

// «Κοντά σου» with "only my lines": "Οι γραμμές μου τώρα" — buses on the road, how many are late,
// next at the stop.
class _MyLines extends StatelessWidget {
  const _MyLines({required this.ix});
  final TripIndex? ix;

  // Its own listener: a const widget is not rebuilt with the sheet when the buses move.
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Deps.of(context).live,
    builder: (context, _) => _rows(context),
  );

  Widget _rows(BuildContext context) {
    final d = Deps.of(context);
    final t = context.tones;
    final fav = d.store.favs.isEmpty
        ? null
        : d.store.favsByTime(DateTime.now().toUtc()).first;
    final id = fav == null
        ? null
        : fav.stopId ??
              (ix == null ? null : stopIdAt(ix!, fav.name, fav.lat, fav.lon));
    final rows = <Widget>[];
    for (final l in d.store.myLines.where(
      (l) => !d.store.hiddenLines.contains(l),
    )) {
      final vs = d.live.lives[l]?.vehicles ?? const <Vehicle>[];
      final late = vs.where((v) => (v.delayS ?? 0) > 300).length;
      final next = fav == null
          ? null
          : d.live
                .arrivalsNear(fav.name, fav.lat, fav.lon, only: [l], stopId: id)
                .firstOrNull;
      rows.add(
        AccessibleTap(
          onTap: () => mapSel.value = LineSel(l),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                LineBadge(l),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.l10n.mapBusesOnRoad(vs.length),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        late == 0
                            ? context.l10n.mapAllOnTime
                            : context.l10n.mapLateCount(late),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: late == 0 ? t.onTime : t.late,
                        ),
                      ),
                    ],
                  ),
                ),
                if (next != null && fav != null)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        titleCase(fav.name),
                        style: TextStyle(fontSize: 12, color: t.muted),
                      ),
                      Text(
                        mins(next.etaS),
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.mapMyLinesNow,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        Text(
          context.l10n.mapMyLinesHint,
          style: TextStyle(fontSize: 13, color: t.muted),
        ),
        ...rows,
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              context.l10n.mapNoLineSelected,
              style: TextStyle(color: t.muted),
            ),
          ),
      ],
    );
  }
}
