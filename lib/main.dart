import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';

import 'l10n/l10n.dart';

import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'background/disruption_push.dart';
import 'background/service.dart';
import 'background/watch_sync.dart';
import 'background/widget.dart';
import 'core/city.dart';
import 'core/deep_link.dart';
import 'core/directions.dart';
import 'core/geo.dart' show Pt;
import 'core/models.dart' show StopInfo;
import 'core/rules.dart' show Rule;
import 'core/names.dart';
import 'core/nearby.dart';
import 'core/shared_place.dart';
import 'data/api.dart';
import 'data/app_update.dart';
import 'data/basemap.dart';
import 'data/diag.dart';
import 'data/links.dart';
import 'data/live.dart';
import 'data/offline_map.dart';
import 'data/offline_pack.dart';
import 'data/store.dart';
import 'platform/app_update_platform.dart';
import 'ui/connection_indicator.dart';
import 'ui/map_screen.dart';
import 'ui/map_sel.dart';
import 'ui/map_load_status.dart';
import 'ui/menu.dart';
import 'ui/stop_screen.dart';
import 'ui/theme.dart';
import 'ui/update_prompt.dart';
import 'ui/welcome.dart';
import 'ui/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initWidgets();
  recordErrors();
  // Preload dark map style behind startup so MapScreen receives it warm (P1.2).
  unawaited(darkStyle().catchError((_) => null));
  // Load accents (off the UI isolate) and SharedPreferences in parallel to shave cold-start latency.
  final (_, prefs) = await (
    loadAccents(),
    SharedPreferences.getInstance(),
  ).wait;
  final store = AppStore(prefs, city: cityOf(prefs));
  await AlertService.init(
    store,
    onOpen: (o) => openBus(store, o),
    onRule: (r) => openRule(store, r),
    onDisruption: (link) => openDisruption(store, link),
  );
  showWelcome.value = needsWelcome(prefs);
  runApp(CityRoot(store: store, prefs: prefs));
  // #65: a staseis.gr link, at start and while the app runs; a place shared from a map app (share sheet, geo:).
  Links.init(
    (url) => openLink(store, url),
    onShare: (text, subject) => openSharedPlace(store, text, subject: subject),
  ).ignore();
}

// The app's errors go to the feedback's log (diag.dart) too; the handlers before keep working.
void recordErrors() {
  final flutter = FlutterError.onError;
  FlutterError.onError = (d) {
    diag.error(d.exceptionAsString());
    flutter?.call(d);
  };
  final platform = PlatformDispatcher.instance.onError;
  PlatformDispatcher.instance.onError = (e, s) {
    diag.error(e);
    return platform?.call(e, s) ?? false;
  };
}

// One Api per city, kept: a tapped notification may come from a city that is not open.
final _apis = <City, Api>{};
Api apiOf(City c) => _apis[c] ??= Api(city: c);

// One Api and LiveHub per city. A switch builds new ones, closes the pages and the sheet, and the map
// starts again in the new city (TransitApp keys its home by the city).
class CityRoot extends StatefulWidget {
  const CityRoot({
    super.key,
    required this.store,
    required this.prefs,
    this.disruptions,
    this.clockMs,
    this.updates,
  });
  final DisruptionPush? disruptions;
  final AppStore store;
  final SharedPreferences prefs;
  final int Function()? clockMs;
  final AppUpdateService? updates;

  @override
  State<CityRoot> createState() => _CityRootState();
}

class _CityRootState extends State<CityRoot> {
  late final _disruptions =
      widget.disruptions ??
      (Platform.isIOS
          ? DisruptionPush(
              widget.store,
              askPermission: AlertService.askNotifications,
            )
          : null);
  late City _city = widget.store.city;
  late Api _api = apiOf(_city);
  late LiveHub _live = _hub(_api);
  late final bool _ownsUpdates = widget.updates == null;
  late final AppUpdateService _updates =
      widget.updates ??
      AppUpdateService(
        platform: MethodChannelUpdatePlatform(),
        packageInfo: PackageInfo.fromPlatform,
        releases: () => _api.releases(),
        appStoreLookup: _api.appStoreLookup,
      );

  LiveHub _hub(Api api) {
    final store = widget.store;
    loadLineColors(api); // line badges in their operator colours, as on the web
    final live = LiveHub(api, clockMs: widget.clockMs)..watch(store.myLines);
    live.addListener(() {
      pushWidget(store, live);
      if (store.widgetPlace == null) {
        clearPlaceWidget();
      } else {
        refreshPlaceWidget(store, live);
      }
    });
    return live;
  }

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_onStore);
    _disruptions?.sync();
    syncWatch(
      widget.store,
      _api.trips,
    ); // the watches get the favourites at every start
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStore);
    if (widget.disruptions == null) _disruptions?.dispose();
    if (_ownsUpdates) _updates.dispose();
    _live.dispose();
    super.dispose();
  }

  void _onStore() {
    final store = widget.store;
    if (store.city != _city) {
      final old = _live;
      _city = store.city;
      _api = apiOf(_city);
      _live = _hub(_api);
      if (activeTrip.value != null) stopTripFocus(); // a followed trip belongs to the city it was planned in
      mapSel.value = null;
      homeTab.value = 0;
      navKey.currentState?.popUntil((r) => r.isFirst);
      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => old.dispose(),
      ); // after the old map let go of it
    } else {
      _live.watch(store.myLines);
    }
    _disruptions?.sync();
    pushWidget(
      store,
      _live,
      force: true,
    ); // a removed or reordered stop shows at once
    if (store.widgetPlace == null ||
        (store.widgetPlaceCity != null &&
            store.widgetPlaceCity != store.city.id)) {
      clearPlaceWidget();
    } else {
      refreshPlaceWidget(store, _live, force: true);
    }
    syncWatch(
      store,
      _api.trips,
    ); // sends only when the favourites or the city changed
  }

  @override
  Widget build(BuildContext context) => Deps(
    store: widget.store,
    live: _live,
    api: _api,
    disruptions: _disruptions,
    child: TransitApp(prefs: widget.prefs, updates: _updates),
  );
}

// A later alert tap replaces any bus or stop lookup still in flight.
int _alertTap = 0;

// A tapped notification: its bus on the map, on the way to the alert's stop (back opens the stop).
// From another city it opens the alert's city first.
Future<void> openBus(AppStore store, OpenBus o) async {
  final tap = ++_alertTap;
  final city = City.byId(o.city);
  if (store.city != city) {
    store.setCity(city);
    // As openDeepLink: no frame on the way (a cold start before the first frame) has no old map to wait for.
    if (WidgetsBinding.instance.hasScheduledFrame)
      await WidgetsBinding.instance.endOfFrame;
  }
  final api = apiOf(city);
  var lines = [o.line];
  try {
    final all = linesAt(
      await api.trips(),
      o.stop,
      o.lat,
      o.lon,
      stopId: o.stopId,
    );
    if (all.isNotEmpty) lines = all;
  } catch (_) {
    /* the stop opens with the alert's line only */
  }
  if (tap != _alertTap || store.city != city) return;
  final at = o.busLat == null || o.busLon == null
      ? null
      : (o.busLat!, o.busLon!);
  showOnMap(
    BusSel(
      o.line,
      o.vehicleId,
      at: at,
      variant: o.variant,
      stop: StopRef(
        name: o.stop,
        lat: o.lat,
        lon: o.lon,
        lines: lines,
        stopId: o.stopId,
      ),
    ),
  );
}

/// A tapped live card that knew no bus yet (`rule:<id>`): a ride's bus on the map, else the alert's stop (back opens
/// it), in the rule's city. The stop's place comes from its line; without it, the line.
Future<void> openRule(AppStore store, Rule r) async {
  final tap = ++_alertTap;
  final city = City.byId(r.city);
  if (store.city != city) {
    store.setCity(city);
    if (WidgetsBinding.instance.hasScheduledFrame)
      await WidgetsBinding.instance.endOfFrame;
  }
  StopInfo? at;
  try {
    at = (await apiOf(city).lineStatic(r.line)).stops[r.stopId];
  } catch (_) {
    /* not saved and no network: the line */
  }
  if (tap != _alertTap || store.city != city) return;
  if (at == null) return showOnMap(LineSel(r.line));
  if (r.vehicle case final v?) {
    return openBus(store, (
      line: r.line,
      vehicleId: v,
      stop: r.stopName,
      lat: at.lat,
      lon: at.lon,
      busLat: null,
      busLon: null,
      variant: r.variant,
      city: r.city,
      stopId: r.stopId,
    ));
  }
  var lines = [r.line];
  try {
    final all = linesAt(
      await apiOf(city).trips(),
      r.stopName,
      at.lat,
      at.lon,
      stopId: r.stopId,
    );
    if (all.isNotEmpty) lines = all;
  } catch (_) {
    /* the stop opens with the alert's line only */
  }
  if (tap != _alertTap || store.city != city) return;
  showOnMap(
    StopSel(
      StopRef(
        name: r.stopName,
        lat: at.lat,
        lon: at.lon,
        lines: lines,
        stopId: r.stopId,
      ),
    ),
  );
}

/// #65: a staseis.gr link opens what the web page shows: its city, and the stop or line on the map. A link the
/// app does not show (another host, a page for the browser) only brings the app up.
/// A map app's link (geo:, Google Maps, ...) opens its place (openSharedPlace).
Future<void> openLink(
  AppStore store,
  String url, {
  Api Function(City) api = apiOf,
}) async {
  final uri = Uri.tryParse(url);
  final link = parseDeepLink(uri ?? Uri());
  if (link != null) return openDeepLink(store, link, api: api);
  if (uri == null || !uri.hasScheme) return;
  final place = parseSharedPlace(url);
  if (place != null && (place.at != null || place.shortUrl != null))
    await openSharedPlace(store, url, api: api);
}

/// A place shared from Google Maps or another map app opens on the map as a searched place does: its pin, the
/// stops near it and «Διαδρομή προς εδώ». A short link is followed for its coordinates, a name or address alone
/// is geocoded. A place in another city switches to that city first. Nothing found: a snack bar, the map as it
/// is. True when the place opened.
Future<bool> openSharedPlace(
  AppStore store,
  String raw, {
  String? subject,
  Api Function(City) api = apiOf,
}) async {
  // A newer share while this one still resolves (a short link, a geocode) wins: this one then opens nothing.
  final gen = ++_shareGen;
  var p = parseSharedPlace(raw, subject: subject);
  if (p == null) {
    // A staseis.gr link shared to the app opens as the link; anything else is no place.
    final link = RegExp(r'https?://\S+')
        .allMatches(raw)
        .map((m) => parseDeepLink(Uri.tryParse(m[0]!) ?? Uri()))
        .nonNulls
        .firstOrNull;
    if (link != null) {
      await openDeepLink(store, link, api: api);
      return true;
    }
    _snack(l10n.shareNoPlace);
    return false;
  }
  if (p.at == null && p.shortUrl != null) {
    final long = await api(store.city).resolveRedirect(p.shortUrl!);
    if (gen != _shareGen) return false;
    final q = long == null ? null : parseSharedPlace(long.toString());
    // The share's own title wins over the link's (Google's /place/ name is the same, a dropped pin has none).
    p = SharedPlace(
      lat: q?.lat,
      lon: q?.lon,
      name: p.name ?? q?.name,
      query: q?.query,
    );
  }
  Pt? at = p.at;
  var name = p.name;
  if (at == null) {
    final q = p.query ?? p.name;
    if (q != null) {
      try {
        final found = await api(store.city).sharedDestination(q);
        if (gen != _shareGen) return false;
        if (found != null) {
          at = (found.lat, found.lon);
          name ??= found.name;
        }
      } catch (_) {
        /* offline: no place */
      }
      if (gen != _shareGen) return false;
    }
  }
  if (at == null) {
    _snack(l10n.shareNoPlace);
    return false;
  }
  final city = cityForPoint(at) ?? store.city;
  if (store.city != city) {
    store.setCity(city);
    if (WidgetsBinding.instance.hasScheduledFrame)
      await WidgetsBinding.instance.endOfFrame; // as openDeepLink
    if (gen != _shareGen) return false;
  }
  showOnMap(PlaceSel(name ?? pointLabel(at), at));
  return true;
}

int _shareGen =
    0; // openSharedPlace's calls, counted: only the latest may open its place

void _snack(String text) {
  final c = navKey.currentContext;
  if (c != null)
    ScaffoldMessenger.maybeOf(c)?.showSnackBar(SnackBar(content: Text(text)));
}

Future<void> openDisruption(AppStore store, DisruptionLink link) =>
    openDeepLink(
      store,
      DeepLink(city: City.athens, line: link.line),
      notice: link.notice,
    );

/// Opens [link]: its city first, then its card. A stop or line the city's data does not know leaves the city's
/// map as it is. [api] gives each city's Api (tests fake it).
Future<void> openDeepLink(
  AppStore store,
  DeepLink link, {
  Api Function(City) api = apiOf,
  Uri? notice,
}) async {
  final city = link.city ?? store.city;
  if (store.city != city) {
    store.setCity(city);
    // The new city's map first (CityRoot rebuilds it); the old one must not show the card. Without a frame on
    // the way (no app built: a test) there is no old map to wait for.
    if (WidgetsBinding.instance.hasScheduledFrame)
      await WidgetsBinding.instance.endOfFrame;
  }
  if (link case DeepLink(:final from?, :final to?)) {
    if (!city.plan) return;
    // A cold start: the navigator is there after the first frame.
    if (WidgetsBinding.instance.hasScheduledFrame)
      await WidgetsBinding.instance.endOfFrame;
    if (store.city != city) return;
    PlanEnd end(LinkEnd e) =>
        (label: e.label.isEmpty ? pointLabel(e.at) : e.label, pts: [e.at]);
    showPlanner(from: end(from), to: end(to));
    return;
  }
  if (link.toHome) {
    if (!city.plan) return;
    if (WidgetsBinding.instance.hasScheduledFrame) {
      await WidgetsBinding.instance.endOfFrame;
    }
    if (store.city != city) return;
    final home = store.home;
    if (home != null) {
      showPlanner(
        to: (
          label: home.label.isEmpty ? home.name : home.label,
          pts: [(home.lat, home.lon)],
        ),
      );
    } else if (store.homePt case final pt?) {
      showPlanner(to: (label: homeName, pts: [pt]));
    }
    return;
  }
  final sel = await deepLinkSel(api(city), link);
  if (sel == null || store.city != city)
    return; // the user switched city during the lookup
  showOnMap(
    sel is LineSel && notice != null ? LineSel(sel.line, notice: notice) : sel,
  );
}

/// The map's selection for [link] in [api]'s city; null when there is no card or the data does not know it.
Future<MapSel?> deepLinkSel(Api api, DeepLink link) async {
  final city = api.city;
  (String, String) split(String id) {
    final i = id.indexOf(':');
    return i < 0 ? (city.ns, id) : (id.substring(0, i), id.substring(i + 1));
  }

  if (link.stop case final stop?) {
    final (ns, id) = split(stop);
    try {
      if (city.isBusNs(ns)) {
        final ix = await api.trips();
        final k = ix.ids.indexOf(id);
        if (k < 0 || k >= ix.s.length) return null;
        final s = ix.s[k];
        return StopSel(
          StopRef(
            name: s.$1,
            lat: s.$2,
            lon: s.$3,
            lines: linesAt(ix, s.$1, s.$2, s.$3, stopId: id),
            stopId: id,
          ),
        );
      }
      if (ns == 'stasy' && city.rail) {
        // The web's STASY id: the station's folded words joined by '-' and its mode (web legacy.ts stasyKey).
        final metro = id.endsWith('-metro'), tram = id.endsWith('-tram');
        final mode = metro
            ? 'metro'
            : tram
            ? 'tram'
            : null;
        final name = mode == null
            ? id
            : id.substring(0, id.length - mode.length - 1);
        String key(String n, [String? suffix]) {
          final words = fold(n)
              .split(RegExp(r'[\s/-]+'))
              .where((x) => x.isNotEmpty)
              .join('-');
          return suffix == null ? words : '$words-$suffix';
        }

        final wanted = key(name, mode);
        final all = [
          for (final s in (await api.metro())['stations'] as List? ?? const [])
            s as Map<String, dynamic>,
        ];
        bool isMetro(Map<String, dynamic> s) =>
            (s['lines'] as List? ?? const []).any((l) => '$l'.startsWith('M'));
        final st =
            all
                .where(
                  (s) =>
                      key(s['name'] as String, isMetro(s) ? 'metro' : 'tram') ==
                      wanted,
                )
                .firstOrNull ??
            all.where((s) => key(s['name'] as String) == key(name)).firstOrNull;
        if (st == null) return null;
        return StationSel(
          st['name'] as String,
          ((st['lat'] as num).toDouble(), (st['lon'] as num).toDouble()),
          lines: [for (final l in st['lines'] as List? ?? const []) '$l'],
        );
      }
      if (ns == 'proastiakos' && city.rail) {
        final st = (await api.suburban()).stations[id];
        return st == null
            ? null
            : StationSel(
                st.name,
                (st.lat, st.lon),
                lines: st.corridors,
                railId: st.id,
              );
      }
    } catch (_) {
      return null; // no data (offline, no cache): the city's map
    }
    return null;
  }

  final line = link.line;
  if (line == null) return null;
  final (ns, id) = split(line);
  if (!city.isBusNs(ns))
    return null; // a metro or suburban line: no card for it in the app
  try {
    if (!(await api.lines()).any((l) => l.id == id)) return null;
  } catch (_) {
    /* no line list: the card says itself what it can load */
  }
  if (link.vehicle case final v?) return BusSel(id, split(v).$2);
  Set<String>? variants;
  if (link.dir case final dir?) {
    try {
      final groups = directionGroups(await api.lineStatic(id));
      if (groups.length == 2)
        variants =
            groups[dir].variants; // the web's two directions, in its order
    } catch (_) {
      /* all directions */
    }
  }
  return LineSel(id, variants: variants);
}

// The app rebuilds only for what it shows: the theme, the language and the city. Any other store change (a
// starred line, a filter) is for the screens that listen to the store themselves.
class TransitApp extends StatefulWidget {
  const TransitApp({super.key, required this.prefs, this.updates});
  final SharedPreferences prefs;
  final AppUpdateService? updates;

  @override
  State<TransitApp> createState() => _TransitAppState();
}

class _TransitAppState extends State<TransitApp> {
  AppStore? _store;
  (ThemeMode, Locale?, City)? _shown;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = Deps.of(context).store;
    if (!identical(store, _store)) {
      _store?.removeListener(_onStore);
      _store = store..addListener(_onStore);
    }
  }

  @override
  void dispose() {
    _store?.removeListener(_onStore);
    super.dispose();
  }

  void _onStore() {
    final s = _store!;
    if ((s.theme, s.locale, s.city) != _shown) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final store = Deps.of(context).store;
    _shown = (store.theme, store.locale, store.city);
    return MaterialApp(
      onGenerateTitle: (c) => c.l10n.appName,
      navigatorKey: navKey,
      navigatorObservers: [pageLog],
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: store.theme,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: store.locale, // the user's choice in the app; null: the device's
      // The user's choice; else the device's (debugLocale in tests); else Greek.
      localeListResolutionCallback: (locales, _) =>
          store.locale ?? debugLocale ?? resolveLocale(locales),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (context, child) => NetBar(child: child!),
      home: widget.updates == null
          ? _Start(widget.prefs, key: ValueKey(store.city))
          : UpdateGate(
              updates: widget.updates!,
              child: _Start(widget.prefs, key: ValueKey(store.city)),
            ), // a new city: a new map
    );
  }
}

// The welcome, then the map (showWelcome). The map starts only after it, so it finds the location
// just allowed. «Διαγραφή όλων» brings the welcome back.
class _Start extends StatelessWidget {
  const _Start(this.prefs, {super.key});
  final SharedPreferences prefs;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: showWelcome,
    builder: (context, welcome, _) => welcome
        ? WelcomeScreen(
            onDone: () {
              markWelcomed(prefs);
              showWelcome.value = false;
            },
          )
        : const Shell(),
  );
}

// One screen (docs/DESIGN-home.md): the map with its sheet, and the menu from the left. No bottom bar.
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  Api? _api;
  AppStore? _store;
  bool _down = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final d = Deps.of(context);
    if (!identical(_api, d.api)) {
      _api?.net.removeListener(_onNet);
      _api?.stopStatusPolling();
      _api = d.api..net.addListener(_onNet);
      _api!.startStatusPolling(); // /v1/status for the GTFS expiry notice, polled every 60 s
      _store ??= d.store
        ..addListener(
          _pack,
        ); // a new starred line or saved stop: saved the same day
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _pack();
        _map();
      });
    }
  }

  // The network is back: refresh what is kept for offline (the live data polls again by itself).
  // At most once in 5 minutes: the pack's own requests can flip the network sign (a timeout, then an answer).
  int _lastNetPack = 0;
  void _onNet() {
    final up = _api!.net.value;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (up && _down) Deps.of(context).disruptions?.sync();
    if (up && _down) _api?.refreshStatus().ignore();
    if (up && _down && now - _lastNetPack > 300) {
      _lastNetPack = now;
      _pack();
    }
    _down = !up;
  }

  void _pack() {
    if (!mounted) return;
    final d = Deps.of(context);
    if (d.store.city != d.api.city)
      return; // a city switch: the new Shell does it with the new Api
    prefetchOffline(
      d.api,
      offlineLines(d.store),
      cityId: d.api.city.id,
    ).ignore();
  }

  // The city's map: at start and on resume (a store change does not touch it; the setting calls it itself).
  void _map() {
    if (!mounted) return;
    final s = Deps.of(context).store;
    syncOfflineMap(s.city, enabled: s.offlineMap);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _api?.net.removeListener(_onNet);
    _api?.stopStatusPolling();
    _store?.removeListener(_pack);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    final d = Deps.of(context);
    d.live.pause(s != AppLifecycleState.resumed);
    if (s == AppLifecycleState.resumed) {
      _api?.startStatusPolling();
    } else {
      _api?.stopStatusPolling();
    }
    if (s == AppLifecycleState.resumed) {
      _pack(); // a new day: the next 8 days of timetables
      _map(); // on Wi-Fi now, or a new tile set
      AlertService.sync(d.store);
      AlertService.syncNudge(
        d.store,
      ); // iOS sets the evening alarms ahead: renew them
      d.disruptions?.sync(refreshToken: true);
      AlertService.resumeOpen();
    }
    if (s == AppLifecycleState.paused) pushWidget(d.store, d.live, force: true);
  }

  @override
  Widget build(BuildContext context) {
    // Watch store.myLines via a listener in _CityRootState instead of rebuilding Shell's Scaffold on every store tick.
    return const Scaffold(
      drawer: AppMenu(),
      resizeToAvoidBottomInset: false,
      body: MapScreen(),
    );
  }
}

/// #59: without a network, one line at the very bottom of every screen; nothing else says so. It says the data's
/// clock (UX v2, 4A: «Χωρίς σύνδεση · δεδομένα 14:32 · πριν 15′»), and when the network is back «Συνδέθηκε ·
/// ενημέρωση…» for 2″, then goes (the live data polls again on its own).
class NetBar extends StatefulWidget {
  const NetBar({super.key, required this.child});
  final Widget child;

  @override
  State<NetBar> createState() => _NetBarState();
}

class _NetBarState extends State<NetBar> {
  bool _wasDown = false;
  bool _back = false;
  Timer? _backTimer;
  ValueNotifier<bool>? _net;
  LiveHub? _live;
  int? _lastDataAt;
  int _lastMinute = 0;
  bool _accessibleNavigation = false;

  @override
  void initState() {
    super.initState();
    mapLoadStatus.addListener(_onLoad);
  }

  void _onLoad() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _accessibleNavigation = MediaQuery.accessibleNavigationOf(context);
    final d = Deps.of(context);
    if (!identical(_net, d.api.net)) {
      _net?.removeListener(_onNet);
      _net = d.api.net..addListener(_onNet);
    }
    if (!identical(_live, d.live)) {
      _live?.removeListener(_onNet);
      _live = d.live..addListener(_onNet);
    }
    _syncState(notify: false);
  }

  void _onNet() => _syncState(notify: true);

  void _syncState({required bool notify}) {
    final net = _net, live = _live;
    if (net == null || live == null) return;
    final down = !net.value || live.isOffline;
    var changed = down != _wasDown;
    if (_wasDown && !down) {
      _back = true;
      changed = true;
      _backTimer?.cancel();
      _backTimer = Timer(
        _accessibleNavigation
            ? const Duration(milliseconds: 3500)
            : const Duration(seconds: 2),
        () {
          if (mounted) setState(() => _back = false);
        },
      );
    } else if (down && _back) {
      _back = false;
      changed = true;
    }
    _wasDown = down;
    // While online and not showing the 2s "back online" banner, ignore LiveHub's 10s ticks completely.
    if (down) {
      final minBucket = live.nowS ~/ 60;
      if (live.dataAt != _lastDataAt || minBucket != _lastMinute) {
        _lastDataAt = live.dataAt;
        _lastMinute = minBucket;
        changed = true;
      }
    }
    if (notify && changed && mounted) setState(() {});
  }

  @override
  void dispose() {
    mapLoadStatus.removeListener(_onLoad);
    _net?.removeListener(_onNet);
    _live?.removeListener(_onNet);
    _backTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = Deps.of(context);
    final down = _wasDown;
    final t = context.tones;
    final l = context.l10n;
    final failed = !down && !_back && mapLoadStatus.showFailed;
    final loading = !down && !_back && !failed && mapLoadStatus.showLoading;
    final shown = down || _back || failed || loading;
    final phase = connectionPhaseOf(
      netUp: !down,
      hubOffline: false,
      backOnline: _back,
    );
    // One shape with or without the line, so the app under it keeps its state.
    return Column(
      children: [
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeBottom: shown,
            child: widget.child,
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.bottomCenter,
          child: shown
              // A Material: above the Navigator there is no text style, and the line read in a raw monospace.
              ? Material(
                  color: _back ? t.accent : t.ink,
                  child: SafeArea(
                    top: false,
                    child: SizedBox(
                      width: double.infinity,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!failed && !loading) ...[
                              ConnectionGlyph(
                                phase: phase,
                                size: 15,
                                color: t.ground,
                              ),
                              const SizedBox(width: 8),
                            ],
                            if (failed) ...[
                              Flexible(
                                child: LiveStatus(
                                  child: Text(
                                    l.mapLoadFailed,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: t.ground,
                                      decoration: TextDecoration.none,
                                    ),
                                  ),
                                ),
                              ),
                              TextButton(
                                key: const ValueKey('mapLoadRetry'),
                                onPressed: mapLoadStatus.retry,
                                style: TextButton.styleFrom(
                                  foregroundColor: t.ground,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  minimumSize: const Size(44, 32),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: Text(
                                  l.mapLoadRetry,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                              ),
                            ] else
                              Flexible(
                                child: LiveStatus(
                                  label: down
                                      ? netBarText(
                                          l,
                                          d.live.dataAt,
                                          d.live.nowS,
                                          includeAgo: false,
                                        )
                                      : null,
                                  child: Text(
                                    loading
                                        ? l.mapLoadingVehicles
                                        : _back
                                        ? l.netBack
                                        : netBarText(
                                            l,
                                            d.live.dataAt,
                                            d.live.nowS,
                                          ),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: t.ground,
                                      decoration: TextDecoration.none,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}
