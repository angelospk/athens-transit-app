// The map's search: lines and stops by name, accents and case ignored, metro, tram and suburban rail
// stations, and places and addresses from OpenStreetMap. What you pick opens in the map's sheet.
// Places come in 0 ms from the app's gazetteer (places_index.dart) and from Tachyon's answers to the earlier
// letters of the query; Tachyon's own answer joins them 150 ms after typing pauses, so the rows never blank out.
// Chips under the field pick the modes (Λεωφορεία, Μετρό, Τραμ, Προαστιακός): they filter the results
// and show or hide that mode on the map. A query whose only hits are in a hidden mode says so.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../data/api.dart';
import '../data/store.dart' show AppStore, SavedPlace, homeName, workName;
import '../core/address_rules.dart';
import '../core/city.dart';
import '../core/geo.dart';
import '../core/map_geo.dart' show isTram;
import '../core/models.dart';
import '../core/muni.dart';
import '../core/nearby.dart';
import '../core/places_index.dart';
import '../l10n/l10n.dart';
import 'map_sel.dart';
import 'muni_panel.dart' show MuniBadge;
import 'rules_screen.dart' show LiveAlertButton;
import 'stop_screen.dart';
import 'theme.dart';
import 'walk_directions.dart';
import 'widgets.dart';

/// The search has the keyboard or results open: the phone's back closes it before it does anything else.
final searchOpen = ValueNotifier<bool>(false);
VoidCallback? _closeSearch;

// A city chosen from a search suggestion reopens the search in the new city (a new SearchField is built).
bool _reopenSearchAfterCity = false;
void openSearchAfterCitySwitch() => _reopenSearchAfterCity = true;
// One-shot: true once for the SearchField that consumes it.
bool takeReopenSearchAfterCity() {
  final v = _reopenSearchAfterCity;
  _reopenSearchAfterCity = false;
  return v;
}

/// Display name for a saved place in the current locale.
String savedPlaceTitle(SavedPlace p, AppLocalizations l) => p.name == homeName
    ? l.commonHome
    : p.name == workName
    ? l.commonWork
    : p.name;

/// Saved places belonging to the store's current city.
List<SavedPlace> savedPlacesInCity(AppStore store) => store.places
    .where((p) => store.city.containsPlace((p.lat, p.lon)))
    .toList();

/// Saved places matching [query] (accent- and case-folded) on custom name, localized name, or address label.
List<SavedPlace> matchSavedPlaces(
  AppStore store,
  String query,
  AppLocalizations l,
) {
  final f = fold(query.trim());
  if (f.isEmpty) return const [];
  return [
    for (final p in savedPlacesInCity(store))
      if (fold(p.name).contains(f) ||
          fold(savedPlaceTitle(p, l)).contains(f) ||
          nameMatches(p.label, query))
        p,
  ];
}

/// Closes the open search (text, results, keyboard). False when none is open: back goes on to its other jobs.
bool closeSearchIfOpen() {
  if (!searchOpen.value) return false;
  _closeSearch?.call();
  return true;
}

class SearchField extends StatefulWidget {
  const SearchField({
    super.key,
    required this.ix,
    this.me,
    this.leading,
    this.onChangeCity,
  });
  final TripIndex? ix;
  final Pt?
  me; // the user's location, to bias geocoding (the city centre without one)
  final Widget? leading; // inside the field, on the left: the menu button
  final VoidCallback?
  onChangeCity; // «Πόλη: Αθήνα · Αλλαγή πόλης» opens the city picker

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  final _c = TextEditingController();
  final _focus = FocusNode();
  final _resultsFocus = FocusNode(debugLabel: 'searchResults');
  List<LineInfo> _lines = [];
  List<LineInfo> _lineHits = [];
  List<MuniCard> _muni =
      []; // «Δημοτικά»: municipal lines, found by ref, municipality or name
  List<MuniCard> _muniHits = [];
  List<int> _stopHits =
      []; // stop indexes in ix: each side of the road its own row
  List<Place> _placeHits = [];
  List<Place> _remote = []; // Tachyon's places for the query as typed: cached, or still matching from an earlier one
  List<_Station> _stations = [];
  List<_Station> _stationHits = [];
  List<City> _cityHits = [];
  int _hidden = 0; // hits left out because their mode is off
  // Local search filter flags: decoupled from persistent map rail layer visibility.
  bool _buses = true, _metro = true, _tram = true, _rail = true;
  Timer? _wait; // places are asked once typing pauses
  int _asked = 0;
  static const _placeMax = 5;
  // UX v2 (5A): a pick keeps its name in the field and the query behind it; back from its card brings the results
  // back. [_picked]: the field shows the pick, not a query (no results, and back goes to the card first).
  bool _picked = false;
  bool _offline = false;
  bool _placesDone = false;
  String _query = '';
  List<_Recent> _recent = [];
  Api? _api;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final api = Deps.of(context).api;
    if (_api != null && !identical(_api, api)) {
      _wait?.cancel();
      _asked++;
      _lines = [];
      _lineHits = [];
      _muni = [];
      _muniHits = [];
      _stations = [];
      _stationHits = [];
      _stopHits = [];
      _remote = [];
      _placeHits = [];
      _cityHits = [];
      _recent = [];
      _picked = false;
      _hidden = 0;
      _offline = false;
      _placesDone = false;
      _query = '';
      _c.clear();
      _sync();
    }
    _api = api;
    if (placesIndex == null) {
      loadPlacesIndex().then((_) {
        if (mounted && !_picked && _c.text.trim().length >= 2)
          setState(() => _placeHits = _mergedPlaces(_c.text.trim()));
      }).ignore();
    }
    // What loads after the user typed joins the results at once (lines, municipal lines, stations).
    if (_lines.isEmpty) {
      api.lines().then((l) {
        if (!mounted || !identical(_api, api)) return;
        setState(() {
          _lines = l;
          _local();
        });
      }).ignore();
    }
    if (_muni.isEmpty && api.city.muni) {
      api.muni().then((m) {
        if (!mounted || !identical(_api, api) || m == null) return;
        setState(() {
          _muni = m.cards;
          _local();
        });
      }, onError: (_) => null).ignore();
    }
    if (_stations.isEmpty && api.city.rail) {
      Future.wait([
            api.metro().then(
              (j) => [
                for (final st in j['stations'] as List)
                  () {
                    final ls = [
                      for (final l in st['lines'] as List) l as String,
                    ];
                    final name = st['name'] as String;
                    return _Station(
                      name,
                      (st['lat'] as num).toDouble(),
                      (st['lon'] as num).toDouble(),
                      ls,
                      ls.every(isTram) ? _Mode.tram : _Mode.metro,
                      displayName: metroPassengerName(name),
                    );
                  }(),
              ],
            ),
            api.suburban().then(
              (sub) => [
                for (final st in sub.stations.values)
                  _Station(
                    st.name,
                    st.lat,
                    st.lon,
                    st.corridors,
                    _Mode.rail,
                    railId: st.id,
                  ),
              ],
            ),
          ])
          .then((all) {
            if (!mounted || !identical(_api, api)) return;
            setState(() {
              _stations = [for (final l in all) ...l];
              _local();
            });
          })
          .catchError((_) {});
    }
  }

  // The stop index (trips.json) came in while the user had typed: its stops join the results at once.
  @override
  void didUpdateWidget(SearchField old) {
    super.didUpdateWidget(old);
    if (old.ix != widget.ix) {
      _local();
      if (_recent.isNotEmpty || _focus.hasFocus) _recent = _loadRecent();
    }
    if (old.me != widget.me && !_picked && _c.text.trim().length >= 2)
      _search(_c.text);
  }

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
    _resultsFocus.addListener(_onFocus);
    _closeSearch = _clear;
    mapSel.addListener(_onSel);
    if (takeReopenSearchAfterCity()) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  void _onFocus() {
    // A tap on the field while it shows a pick: the query again, to change it.
    if (_focus.hasFocus && _picked) {
      _picked = false;
      _c.text = _query;
      _search(_query);
    }
    if (_focus.hasFocus && _recent.isEmpty) _recent = _loadRecent();
    setState(() {});
    _sync();
  }

  // The card of a pick closed (its ×, or another way): the field lets the pick go.
  void _onSel() {
    if (_picked && mapSel.value == null && mounted) {
      _picked = false;
      _c.clear();
      _sync();
      setState(() {});
    }
  }

  bool get _hasSearchFocus => _focus.hasFocus || _resultsFocus.hasFocus;

  void _sync() =>
      searchOpen.value = _hasSearchFocus || (_c.text.isNotEmpty && !_picked);

  String get _recentKey => 'search.recent.${Deps.of(context).api.city.id}';

  List<_Recent> _loadRecent() =>
      _history().map((r) => r.resolve(widget.ix)).whereType<_Recent>().toList();

  List<_Recent> _history() {
    try {
      final raw = Deps.of(context).store.prefs.getString(_recentKey);
      if (raw == null) return [];
      return [
            for (final j in jsonDecode(raw) as List)
              _Recent.fromJson(j as Map<String, dynamic>),
          ]
          .where(
            (r) =>
                r.kind == 'line' ||
                Deps.of(context).api.city.containsPlace((r.lat, r.lon)),
          )
          .toList();
    } catch (_) {
      return []; // an unreadable list is no list
    }
  }

  void _remember(_Recent r) => _updateRecent(r);

  // Keep unavailable poles in storage: a partial index or a removed stop must not redirect
  // a tap to its twin, nor should an unrelated pick silently erase it before the index returns.
  void _updateRecent(_Recent r, {bool remove = false}) {
    final list = [
      if (!remove) r,
      for (final x in _history())
        if ((x.resolve(widget.ix) ?? x).key != r.key) x,
    ].take(5).toList();
    Deps.of(context).store.prefs
        .setString(_recentKey, jsonEncode([for (final x in list) x.toJson()]))
        .ignore();
    _recent = list
        .map((x) => x.resolve(widget.ix))
        .whereType<_Recent>()
        .toList();
  }

  /// Opens an unconfirmed or ambiguous result on the map for manual pin confirmation. It is not kept in recents
  /// until a point is confirmed; the requested label and number warning travel with the selection.
  void _openDraftPlace(Place p) {
    final api = Deps.of(context).api;
    final query = _c.text.trim();
    final address = p.address == AddressCheck.ambiguous
        ? AddressCheck.ambiguous
        : AddressCheck.unconfirmed;
    _query = _c.text;
    _picked = true;
    _wait?.cancel();
    _c.text = p.name;
    _focus.unfocus();
    _sync();
    setState(() {});
    frameMapSelection(
      PlaceSel(
        p.name,
        (p.lat, p.lon),
        detail: p.detail,
        address: address,
        number: address == AddressCheck.ambiguous
            ? null
            : (p.number ?? api.numberInQuery(query)),
        requested: address == AddressCheck.ambiguous
            ? null
            : (p.requested ?? query),
      ),
    );
    searchReturn = _restore;
  }

  /// Opens [r] on the map: its name stays in the field, the query behind it for back (UX v2, 5A).
  void _pick(_Recent r) {
    _remember(r);
    _query = _c.text;
    _picked = true;
    _wait?.cancel();
    _c.text = r.shown;
    _focus.unfocus();
    _sync();
    setState(() {});
    frameMapSelection(r.sel);
    searchReturn = _restore;
  }

  // Back from the pick's card: the results of the same query, no keyboard (an empty query: the search closes).
  void _restore() {
    if (!mounted) return;
    _picked = false;
    _c.text = _query;
    _search(_query);
    _sync();
  }

  bool _on(_Mode m) => switch (m) {
    _Mode.bus => _buses,
    _Mode.metro => _metro,
    _Mode.tram => _tram,
    _Mode.rail => _rail,
  };

  void _toggle(_Mode m) {
    switch (m) {
      case _Mode.bus:
        _buses = !_buses;
      case _Mode.metro:
        _metro = !_metro;
      case _Mode.tram:
        _tram = !_tram;
      case _Mode.rail:
        _rail = !_rail;
    }
    _search(_c.text);
  }

  // Turn on every mode: a query found only hidden ones.
  void _showAll() {
    _buses = true;
    _metro = true;
    _tram = true;
    _rail = true;
    _search(_c.text);
  }

  @override
  void dispose() {
    mapSel.removeListener(_onSel);
    if (searchReturn == _restore) searchReturn = null;
    if (_closeSearch == _clear) _closeSearch = null;
    if (searchOpen.value)
      Future.microtask(
        () => searchOpen.value = false,
      ); // not while the tree is being torn down
    _wait?.cancel();
    _c.dispose();
    _focus.removeListener(_onFocus);
    _focus.dispose();
    _resultsFocus.removeListener(_onFocus);
    _resultsFocus.dispose();
    super.dispose();
  }

  // The gazetteer's places for [q] and Tachyon's ([_remote]) in one list,
  // tie-breaking exact-name duplicates by distance when user location is known.
  List<Place> _mergedPlaces(String q) {
    final parsed = parseSearchQuery(q);
    final effective = parsed.text.isNotEmpty
        ? parsed.text
        : (parsed.direction ?? q);
    final raw =
        Deps.of(context).api
            .numberedPlaces(effective, near: widget.me)
            ?.take(_placeMax)
            .toList() ??
        mergePlaces(
          searchLocalPlaces(Deps.of(context).api.city.id, effective, max: 20)
              .where(
                (p) => Deps.of(context).api.city.containsPlace((p.lat, p.lon)),
              )
              .toList(),
          _remote
              .where(
                (p) => Deps.of(context).api.city.containsPlace((p.lat, p.lon)),
              )
              .toList(),
          max: _placeMax,
        );
    final me = widget.me;
    if (me == null || raw.length < 2) return raw;
    final fe = fold(effective.trim());
    int matchRank(Place p) {
      final fp = fold(p.name);
      if (fp == fe) return 0;
      if (fp.startsWith(fe)) return 1;
      return 2;
    }

    return List<Place>.of(raw)..sort((a, b) {
      final c = matchRank(a).compareTo(matchRank(b));
      if (c != 0) return c;
      return distM(me, (a.lat, a.lon)).compareTo(distM(me, (b.lat, b.lon)));
    });
  }

  void _search(String q) {
    final f = fold(q.trim());
    _sync();
    _wait?.cancel();
    final n = ++_asked;
    _offline = false;
    _placesDone = false;
    if (f.isEmpty) {
      setState(() {
        _lineHits = [];
        _muniHits = [];
        _stopHits = [];
        _placeHits = [];
        _remote = [];
        _stationHits = [];
        _cityHits = [];
        _hidden = 0;
      });
      return;
    }
    // In 0 ms: the gazetteer, and Tachyon's places of this query or of the letters before it that still match.
    // Never a place of an earlier query that this one does not match.
    final api = Deps.of(context).api, rawQuery = q.trim();
    final parsed = parseSearchQuery(rawQuery);
    final query = parsed.text.isNotEmpty
        ? parsed.text
        : (parsed.direction ?? '');
    _remote = query.isEmpty
        ? []
        : api.cachedPlaces(query, near: widget.me) ??
              [
                for (final p in _remote)
                  if (nameMatches(p.name, query) ||
                      nameMatches(p.detail, query))
                    p,
              ];
    _placeHits = query.isEmpty ? [] : _mergedPlaces(rawQuery);
    if (query.length >= 2) {
      _wait = Timer(const Duration(milliseconds: 150), () async {
        try {
          final ps = await api.places(query, near: widget.me);
          if (mounted && n == _asked && identical(_api, api)) {
            setState(() {
              _offline = false;
              _placesDone = true;
              _remote = ps;
              _placeHits = _mergedPlaces(rawQuery);
            });
          }
        } catch (_) {
          if (mounted && n == _asked && identical(_api, api)) {
            setState(() {
              _offline = true;
              _placesDone = true;
            });
          }
        }
      });
    }
    setState(() => _local(rawQuery));
  }

  // Lines, municipal lines, stations and stops of [query] (the field's text when null): no network, so it
  // runs again whenever one of their lists loads. Nothing while the field shows a pick or no query.
  void _local([String? query]) {
    final raw = query ?? _c.text, ix = widget.ix;
    final f = fold(raw.trim());
    if (_picked || f.isEmpty) return;
    final parsed = parseSearchQuery(raw);
    final q = parsed.text;
    final fq = fold(q);
    final dir = parsed.direction;
    final modeHint = parsed.mode;
    final effective = fq.isNotEmpty ? q : (dir ?? '');
    final fe = fold(effective);
    final cityHits = findCitySuggestions(raw, Deps.of(context).api.city);
    final lines = effective.isEmpty
        ? <LineInfo>[]
        : lineHits(_lines, q, direction: dir).take(5).toList();
    final muni = fe.length > 1
        ? findMuniCards(_muni, effective).take(4).toList()
        : <MuniCard>[];

    List<_Station> stations = [];
    if (fe.length > 1) {
      stations = _stations
          .where((st) => _stationMatches(st, effective))
          .toList();
      if (stations.isEmpty && fe.length >= 4) {
        stations = _stations
            .where(
              (st) =>
                  fuzzyWordMatches(fold(st.name), fe) ||
                  (st.displayName != null &&
                      fuzzyWordMatches(fold(st.displayName!), fe)),
            )
            .toList();
      }
    } else if (fq.isEmpty && modeHint != null && modeHint != 'bus') {
      // Bare mode query like "τραμ" or "μετρό".
      stations = _stations.where((st) => st.mode.name == modeHint).toList();
    }
    if (stations.length > 1) {
      final me = widget.me;
      final hasDir = dir != null && dir.isNotEmpty;
      if (modeHint != null || hasDir || me != null) {
        final ranked =
            [
              for (final st in stations)
                (
                  st: st,
                  mode: modeHint != null && st.mode.name == modeHint ? 0 : 1,
                  dir:
                      hasDir &&
                          (nameMatches(st.name, dir) ||
                              (st.displayName != null &&
                                  nameMatches(st.displayName!, dir)))
                      ? 0
                      : 1,
                  dist: me != null ? distM(me, (st.lat, st.lon)) : 0.0,
                ),
            ]..sort((a, b) {
              if (modeHint != null && a.mode != b.mode) {
                return a.mode.compareTo(b.mode);
              }
              if (hasDir && a.dir != b.dir) return a.dir.compareTo(b.dir);
              if (me != null) return a.dist.compareTo(b.dist);
              return 0;
            });
        stations = [for (final r in ranked) r.st];
      }
    }

    final stops =
        ix != null && (fq.length > 1 || (dir != null && dir.length > 1))
        ? stopHits(ix, q, near: widget.me, direction: dir)
        : <int>[];
    final shownStations = [
      for (final st in stations)
        if (_on(st.mode)) st,
    ];
    _cityHits = cityHits.take(4).toList();
    _lineHits = _buses ? lines : [];
    _muniHits = _buses ? muni : [];
    _stopHits = _buses ? stops : [];
    _stationHits = shownStations.take(5).toList();
    _hidden =
        (_buses ? 0 : lines.length + muni.length + stops.length) +
        stations.length -
        shownStations.length;
  }

  // Tap-to-complete: the field takes [name] and searches it, the keyboard stays.
  void _complete(String name) {
    _c.value = TextEditingValue(
      text: name,
      selection: TextSelection.collapsed(offset: name.length),
    );
    _focus.requestFocus();
    _search(name);
  }

  void _clear() {
    final picked = _picked;
    _picked = false;
    _c.clear();
    _focus.unfocus();
    _resultsFocus.unfocus();
    _search('');
    _sync();
    if (picked) {
      searchReturn = null;
      mapSel.value = null; // × on a pick: the field and its card go together
    }
  }

  // A city suggestion: switch city and reopen the search there (the map rebuilds with the new city).
  void _switchCity(City c) {
    openSearchAfterCitySwitch();
    _clear();
    Deps.of(context).store.setCity(c);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final store = Deps.of(context).store;
    final tx = context.l10n;
    final api = Deps.of(context).api;
    final savedInCity = savedPlacesInCity(store);
    final savedHits = _picked || _c.text.trim().isEmpty
        ? const <SavedPlace>[]
        : matchSavedPlaces(store, _c.text, tx);
    // A heading over each kind of result when more than one kind has hits: stops, lines and places never blend.
    final kinds = [
      savedHits.isNotEmpty,
      _lineHits.isNotEmpty || _muniHits.isNotEmpty,
      _stationHits.isNotEmpty,
      _stopHits.isNotEmpty,
      _placeHits.isNotEmpty,
    ].where((x) => x).length;
    Widget savedRow(SavedPlace p, {bool fromEmpty = false}) {
      final title = savedPlaceTitle(p, tx);
      return ListTile(
        key: ValueKey('savedPlace-${p.name}'),
        leading: ScaledSquareBox(
          minSize: 32,
          referenceFontSize: 20,
          child: Text(p.displayEmoji, style: const TextStyle(fontSize: 20)),
        ),
        title: fromEmpty
            ? Text(title, maxLines: 1, overflow: TextOverflow.ellipsis)
            : PlaceTitle(title, query: _c.text),
        subtitle: p.label.isEmpty
            ? null
            : Text(p.label, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: tx.routeWalkMapsTip,
              icon: Icon(Icons.directions_walk, size: 20, color: t.muted),
              onPressed: () => openWalkDirections((p.lat, p.lon)),
            ),
            if (store.city.plan)
              IconButton(
                tooltip: tx.mapPlanToPlace,
                icon: Icon(
                  Icons.directions,
                  color: Theme.of(context).colorScheme.primary,
                ),
                onPressed: () {
                  _clear();
                  showPlanner(to: (label: title, pts: [(p.lat, p.lon)]));
                },
              ),
          ],
        ),
        onTap: () => _pick(_Recent.place(title, p.lat, p.lon, p.label)),
      );
    }

    Widget head(String x) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
      child: SectionHeading(
        x,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: t.muted,
        ),
      ),
    );
    Widget dragHandle() => AccessibleHandle(
      key: const ValueKey('searchDragHandle'),
      label: context.l10n.commonClose,
      borderRadius: BorderRadius.circular(Ds.rPill),
      onActivate: _clear,
      onVerticalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0).abs() > 160) _clear();
      },
      child: const SheetHandle(
        width: 34,
        height: 3,
        margin: EdgeInsets.symmetric(vertical: 7),
      ),
    );
    Widget placeRow(Place p) {
      final warn = addressWarning(context, api, _c.text, p, near: widget.me);
      final onRowTap = () => warn != null
          ? _openDraftPlace(p)
          : _pick(_Recent.place(p.name, p.lat, p.lon, p.detail));
      final actions = <Widget>[
        // The name into the field, to go on typing from it (an address: the street, then its number).
        IconButton(
          tooltip: context.l10n.searchComplete,
          icon: Icon(Icons.north_west, size: 20, color: t.muted),
          onPressed: () => _complete(p.name),
        ),
        if (warn == null)
          IconButton(
            tooltip: context.l10n.routeWalkMapsTip,
            icon: Icon(Icons.directions_walk, size: 20, color: t.muted),
            onPressed: () => openWalkDirections((p.lat, p.lon)),
          ),
        if (store.city.plan && warn == null)
          IconButton(
            tooltip: context.l10n.mapPlanToPlace,
            icon: Icon(
              Icons.directions,
              color: Theme.of(context).colorScheme.primary,
            ),
            onPressed: () {
              _remember(_Recent.place(p.name, p.lat, p.lon, p.detail));
              _clear();
              showPlanner(to: (label: p.name, pts: [(p.lat, p.lon)]));
            },
          ),
      ];
      final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
      return LayoutBuilder(
        builder: (context, constraints) {
          final stack = textScale > 1.3 || constraints.maxWidth < 360;
          if (!stack) {
            return ListTile(
              leading: const Icon(Icons.place_outlined),
              title: PlaceTitle(p.name, query: _c.text),
              subtitle: warn != null
                  ? Text([warn, if (p.detail.isNotEmpty) p.detail].join('\n'))
                  : p.detail.isEmpty
                  ? null
                  : Text(
                      p.detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: actions),
              onTap: onRowTap,
            );
          }
          final stackedSubtitle = warn != null
              ? Text([warn, if (p.detail.isNotEmpty) p.detail].join('\n'))
              : p.detail.isEmpty
              ? null
              : Text(p.detail, maxLines: 2, overflow: TextOverflow.ellipsis);
          final textTheme = Theme.of(context).textTheme;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                onTap: onRowTap,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(Icons.place_outlined, color: t.muted),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            DefaultTextStyle(
                              style:
                                  textTheme.bodyLarge ??
                                  TextStyle(fontSize: 16, color: t.ink),
                              child: PlaceTitle(
                                p.name,
                                query: _c.text,
                                maxLines: 3,
                              ),
                            ),
                            if (stackedSubtitle != null) ...[
                              const SizedBox(height: 2),
                              DefaultTextStyle(
                                style:
                                    (textTheme.bodyMedium ??
                                            const TextStyle(fontSize: 14))
                                        .copyWith(color: t.muted),
                                child: stackedSubtitle,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(44, 0, 16, 8),
                child: Wrap(spacing: 4, children: actions),
              ),
            ],
          );
        },
      );
    }

    final field = Material(
      key: const ValueKey('searchFieldSurface'),
      color: t.ground,
      elevation: 3,
      shadowColor: const Color(0x33000000),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
        side: _focus.hasFocus
            ? BorderSide(color: t.accent, width: 2)
            : BorderSide.none,
      ),
      child: TextField(
        controller: _c,
        focusNode: _focus,
        onChanged: _search,
        // iOS keeps the keyboard up after a tap elsewhere (the map, the home sheet): drop it. The chips and
        // the results are in the field's tap region below, so a tap on them keeps it.
        onTapOutside: (_) => _focus.unfocus(),
        style: const TextStyle(fontSize: 16),
        decoration: InputDecoration(
          // Searching: the way back (to the map as it was); else the menu button the map gives.
          prefixIcon: _picked
              ? IconButton(
                  tooltip: context.l10n.mapSelBack,
                  icon: const Icon(Icons.arrow_back),
                  onPressed: mapBack,
                ) // as the phone's back
              : searchOpen.value
              ? IconButton(
                  tooltip: context.l10n.mapSelBack,
                  icon: const Icon(Icons.arrow_back),
                  onPressed: _clear,
                )
              : widget.leading ?? const Icon(Icons.search),
          suffixIcon: _c.text.isNotEmpty || _focus.hasFocus
              ? IconButton(
                  tooltip: context.l10n.searchClear,
                  icon: const Icon(Icons.close),
                  onPressed: _clear,
                )
              : const LiveAlertButton(),
          hintText:
              '${context.l10n.searchHint} · ${Deps.of(context).api.city.localName}',
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 13),
        ),
      ),
    );
    return TextFieldTapRegion(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          field,
          const SizedBox(height: 6),
          if (_hasSearchFocus || (_c.text.isNotEmpty && !_picked))
            Flexible(
              child: Focus(
                focusNode: _resultsFocus,
                skipTraversal: true,
                canRequestFocus: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final m in _Mode.values)
                            if (m == _Mode.bus ||
                                Deps.of(context)
                                    .api
                                    .city
                                    .rail) // metro, tram, rail: Athens only
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: FilterChip(
                                  avatar: Icon(m.icon, size: 18),
                                  label: Text(m.label),
                                  selected: _on(m),
                                  showCheckmark: false,
                                  backgroundColor: t.ground,
                                  onSelected: (_) => _toggle(m),
                                ),
                              ),
                        ],
                      ),
                    ),
                    if (widget.onChangeCity != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: ActionChip(
                            key: const ValueKey('searchCityBar'),
                            avatar: const Icon(
                              Icons.location_city_outlined,
                              size: 18,
                            ),
                            label: Text(
                              tx.searchCityBar(
                                Deps.of(context).api.city.localName,
                              ),
                            ),
                            backgroundColor: t.ground,
                            onPressed: widget.onChangeCity,
                          ),
                        ),
                      ),
                    if (_offline && _c.text.isNotEmpty && !_picked)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: LiveStatus(
                          child: Text(
                            context.l10n.searchLocalOffline,
                            style: TextStyle(fontSize: 13, color: t.muted),
                          ),
                        ),
                      ),
                    // Before typing: saved places first, then the last picks (UX v2, 5A).
                    if (_hasSearchFocus &&
                        _c.text.isEmpty &&
                        (savedInCity.isNotEmpty || _recent.isNotEmpty))
                      Flexible(
                        child: Material(
                          color: t.ground,
                          elevation: 3,
                          borderRadius: BorderRadius.circular(20),
                          clipBehavior: Clip.antiAlias,
                          child: ListView(
                            shrinkWrap: true,
                            padding: EdgeInsets.zero,
                            children: [
                              dragHandle(),
                              if (savedInCity.isNotEmpty) ...[
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    12,
                                    16,
                                    2,
                                  ),
                                  child: SectionHeading(
                                    tx.menuPlaces,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: t.muted,
                                    ),
                                  ),
                                ),
                                for (final p in savedInCity)
                                  savedRow(p, fromEmpty: true),
                              ],
                              if (_recent.isNotEmpty) ...[
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    12,
                                    16,
                                    2,
                                  ),
                                  child: SectionHeading(
                                    context.l10n.searchRecent,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: t.muted,
                                    ),
                                  ),
                                ),
                                for (final r in _recent)
                                  ListTile(
                                    leading: r.line != null
                                        ? LineBadge(r.line!)
                                        : Icon(r.icon),
                                    title: Text(
                                      r.shown,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle:
                                        r.toward == null && r.detail.isEmpty
                                        ? null
                                        : Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              if (r.toward case final w?)
                                                TowardRow(w),
                                              if (r.detail.isNotEmpty)
                                                Text(
                                                  r.detail,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                            ],
                                          ),
                                    trailing: IconButton(
                                      tooltip: tx.searchRecentRemove,
                                      icon: Icon(
                                        Icons.close,
                                        size: 18,
                                        color: t.muted,
                                      ),
                                      onPressed: () => setState(
                                        () => _updateRecent(r, remove: true),
                                      ),
                                    ),
                                    onTap: () => _pick(r),
                                  ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    if (!_picked &&
                        _hidden > 0 &&
                        savedHits.isEmpty &&
                        _lineHits.isEmpty &&
                        _muniHits.isEmpty &&
                        _stopHits.isEmpty &&
                        _stationHits.isEmpty)
                      Material(
                        color: t.ground,
                        elevation: 3,
                        borderRadius: BorderRadius.circular(20),
                        child: ListTile(
                          leading: const Icon(Icons.visibility_off_outlined),
                          title: LiveStatus(
                            child: Text(
                              context.l10n.searchHiddenResults(_hidden),
                            ),
                          ),
                          trailing: TextButton(
                            onPressed: _showAll,
                            child: Text(context.l10n.searchShow),
                          ),
                        ),
                      ),
                    if (!_picked &&
                        (_cityHits.isNotEmpty ||
                            savedHits.isNotEmpty ||
                            _lineHits.isNotEmpty ||
                            _muniHits.isNotEmpty ||
                            _stopHits.isNotEmpty ||
                            _placeHits.isNotEmpty ||
                            _stationHits.isNotEmpty))
                      // Above the keyboard, and scrolls when lines, stops and places do not fit: the room left in the
                      // map's body, which the Scaffold already shrinks for the keyboard (viewInsets read 0 here).
                      Flexible(
                        child: Material(
                          color: t.ground,
                          elevation: 3,
                          borderRadius: BorderRadius.circular(20),
                          clipBehavior: Clip.antiAlias,
                          child: ListView(
                            shrinkWrap: true,
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            children: [
                              dragHandle(),
                              for (final c in _cityHits)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    8,
                                    4,
                                    8,
                                    6,
                                  ),
                                  child: Material(
                                    color: t.accentSoft,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                      side: BorderSide(
                                        color: t.accent,
                                        width: 1.5,
                                      ),
                                    ),
                                    child: ListTile(
                                      key: ValueKey('searchCity-${c.id}'),
                                      leading: CircleAvatar(
                                        backgroundColor: t.accent,
                                        foregroundColor: t.onAccent,
                                        child: const Icon(
                                          Icons.location_city,
                                          size: 20,
                                        ),
                                      ),
                                      title: Text(
                                        cityName(c, tx),
                                        style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      subtitle: Text(
                                        tx.searchCityHint,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: t.accent,
                                        ),
                                      ),
                                      trailing: Icon(
                                        Icons.chevron_right,
                                        color: t.accent,
                                      ),
                                      onTap: () => _switchCity(c),
                                    ),
                                  ),
                                ),
                              if (kinds > 1 && savedHits.isNotEmpty)
                                head(tx.menuPlaces),
                              for (final p in savedHits) savedRow(p),
                              if (kinds > 1 &&
                                  (_lineHits.isNotEmpty ||
                                      _muniHits.isNotEmpty))
                                head(tx.searchSectionLines),
                              for (final l in _lineHits)
                                ListTile(
                                  leading: LineBadge(l.id),
                                  title: Text(
                                    titleCase(l.name),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  trailing: IconButton(
                                    isSelected: store.myLines.contains(l.id),
                                    tooltip: store.myLines.contains(l.id)
                                        ? tx.lineRemoveMine
                                        : tx.lineAddMine,
                                    icon: Icon(
                                      store.myLines.contains(l.id)
                                          ? Icons.star
                                          : Icons.star_outline,
                                    ),
                                    onPressed: () {
                                      if (!store.toggleMyLine(l.id)) {
                                        ScaffoldMessenger.maybeOf(context)
                                            ?.showSnackBar(
                                              SnackBar(
                                                content: Text(tx.lineMaxMine),
                                              ),
                                            );
                                      }
                                      setState(() {});
                                    },
                                  ),
                                  onTap: () => _pick(
                                    _Recent.line(l.id, titleCase(l.name)),
                                  ),
                                ),
                              for (final c in _muniHits)
                                ListTile(
                                  leading: MuniBadge(c.ref),
                                  title: Text(
                                    c.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: Text(
                                    context.l10n.searchMunicipal(
                                      c.municipality,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  onTap: () {
                                    _query = _c.text;
                                    _picked = true;
                                    _c.text = c.name;
                                    _focus.unfocus();
                                    _sync();
                                    setState(() {});
                                    frameMapSelection(MuniSel(c));
                                    searchReturn = _restore; // a municipal card is not kept among the recent picks
                                  },
                                ),
                              if (kinds > 1 && _stationHits.isNotEmpty)
                                head(tx.searchSectionStations),
                              for (final st in _stationHits)
                                ListTile(
                                  leading: Icon(st.mode.icon),
                                  title: Text(
                                    st.displayName ?? titleCase(st.name),
                                  ),
                                  subtitle: Text(
                                    '${st.mode.label} · ${st.lines.join(', ')}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  onTap: () => _pick(
                                    _Recent.station(
                                      st.name,
                                      st.lat,
                                      st.lon,
                                      st.lines,
                                      st.railId,
                                      '${st.mode.label} · ${st.lines.join(', ')}',
                                      display: st.displayName,
                                    ),
                                  ),
                                ),
                              if (kinds > 1 && _stopHits.isNotEmpty)
                                head(tx.searchSectionStops),
                              for (final k in _stopHits)
                                if (widget.ix case final ix?
                                    when k < ix.s.length)
                                  ListTile(
                                    leading: const Icon(
                                      Icons.directions_bus_outlined,
                                    ),
                                    title: Text(titleCase(ix.s[k].$1)),
                                    subtitle: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (towardOf(ix, k) case final w?)
                                          TowardRow(w),
                                        Text(
                                          linesOfStop(ix, k).join(', '),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                    onTap: () => _pick(_Recent.stop(ix, k)),
                                  ),
                              if (kinds > 1 && _placeHits.isNotEmpty)
                                head(tx.searchSectionPlaces),
                              for (final p in _placeHits) placeRow(p),
                            ],
                          ),
                        ),
                      ),
                    if (!_picked &&
                        !_offline &&
                        _placesDone &&
                        _c.text.trim().length >= 2 &&
                        _hidden == 0 &&
                        _cityHits.isEmpty &&
                        savedHits.isEmpty &&
                        _lineHits.isEmpty &&
                        _muniHits.isEmpty &&
                        _stopHits.isEmpty &&
                        _placeHits.isEmpty &&
                        _stationHits.isEmpty)
                      Material(
                        color: t.ground,
                        elevation: 3,
                        borderRadius: BorderRadius.circular(20),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          child: LiveStatus(
                            child: Text(
                              context.l10n.searchNoResults(_c.text.trim()),
                              style: TextStyle(fontSize: 13.5, color: t.muted),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A place's name with the letters that complete the typed [query] in bold («Κολω» + **νάκι»), as an
/// autocomplete; the plain name when it does not start with the query.
class PlaceTitle extends StatelessWidget {
  const PlaceTitle(
    this.name, {
    super.key,
    required this.query,
    this.maxLines = 1,
  });
  final String name, query;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final rest = autocompleteSuggestion(query, [name]);
    final overflow = maxLines == null ? null : TextOverflow.ellipsis;
    if (rest == null) {
      return Text(name, maxLines: maxLines, overflow: overflow);
    }
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: name.substring(0, name.length - rest.length)),
          TextSpan(
            text: rest,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      ),
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}

enum _Mode {
  bus(Icons.directions_bus_outlined),
  metro(Icons.subway_outlined),
  tram(Icons.tram_outlined),
  rail(Icons.train_outlined);

  const _Mode(this.icon);
  final IconData icon;

  String get label => switch (this) {
    bus => l10n.commonBuses,
    metro => l10n.commonMetro,
    tram => l10n.commonTram,
    rail => l10n.commonSuburban,
  };
}

class _Station {
  const _Station(
    this.name,
    this.lat,
    this.lon,
    this.lines,
    this.mode, {
    this.railId,
    this.displayName,
  });
  final String name;
  final double lat, lon;
  final List<String> lines;
  final _Mode mode;
  final String? railId;
  final String? displayName;
}

// STASY's feed uses short signs. Search also accepts the names passengers use.
const _metroAliases = <String, String>{
  'Δ. ΠΛΑΚΕΝΤΙΑΣ': 'Δουκίσσης Πλακεντίας',
  'ΕΛ. ΒΕΝΙΖΕΛΟΣ': 'Αεροδρόμιο',
  'Σ. ΛΑΡΙΣΗΣ': 'Σταθμός Λαρίσης',
  'ΑΓ. ΔΗΜΗΤΡΙΟΣ': 'Άγιος Δημήτριος',
  'Ν.ΚΟΣΜΟΣ': 'Νέος Κόσμος',
  'ΚΕΡΑΜΙΚΟΣ': 'Κεραμεικός',
  'ΚΑΝΤΖΑ': 'Παιανία-Κάντζα',
  'ΣΥΝΔΕΣΗ ΠΡΟΑΣΤΙΑΚΟΥ': 'Δουκίσσης Πλακεντίας',
};

bool _stationMatches(_Station station, String query) =>
    stationNameMatches(station.name, station.displayName, query);

/// Passenger-facing STASY aliases are used by both the result label and its matcher.
String? metroPassengerName(String raw) => _metroAliases[raw.toUpperCase()];

bool stationNameMatches(String name, String? displayName, String query) =>
    nameMatches(name, query) ||
    (displayName != null && nameMatches(displayName, query));

/// A pick of the search, kept among «Πρόσφατα» (per city, the last 5) and reopened from there.
class _Recent {
  const _Recent(
    this.kind,
    this.name, {
    this.line,
    this.lat = 0,
    this.lon = 0,
    this.lines = const [],
    this.railId,
    this.detail = '',
    this.display,
    this.stopId,
    this.toward,
  });
  _Recent.line(String id, String name) : this('line', name, line: id);
  factory _Recent.stop(TripIndex ix, int k) {
    final (name, lat, lon) = ix.s[k];
    final lines = linesOfStop(ix, k);
    final id = k < ix.ids.length && ix.ids[k].isNotEmpty ? ix.ids[k] : null;
    return _Recent(
      'stop',
      name,
      lat: lat,
      lon: lon,
      lines: lines,
      detail: lines.join(', '),
      stopId: id,
      toward: towardOf(ix, k),
    );
  }
  _Recent.station(
    String name,
    double lat,
    double lon,
    List<String> lines,
    String? railId,
    String detail, {
    String? display,
  }) : this(
         'station',
         name,
         lat: lat,
         lon: lon,
         lines: lines,
         railId: railId,
         detail: detail,
         display: display,
       );
  _Recent.place(String name, double lat, double lon, String detail)
    : this('place', name, lat: lat, lon: lon, detail: detail);

  final String kind, name, detail;
  final String? line, railId, stopId, display;
  final Toward? toward; // always from the current index, never a saved bearing or translated label
  final double lat, lon;
  final List<String> lines;

  // History is already per city. Never identify a pole by a rounded latitude alone.
  String get key => kind == 'stop'
      ? (stopId == null ? 'stop|point|$name|$lat|$lon' : 'stop|id|$stopId')
      : '$kind|$name|${line ?? ''}|${lat.toStringAsFixed(4)}';

  // Refresh at load time (and when the index changes), not on every rebuild. Old entries
  // have no id: require an exact name and point, not the nearest pole across the street.
  _Recent? resolve(TripIndex? ix) {
    if (kind != 'stop' || ix == null || ix.s.isEmpty) return this;
    final id = stopId;
    final k = id == null ? ix.s.indexOf((name, lat, lon)) : ix.ids.indexOf(id);
    if (k < 0 || k >= ix.s.length) return null;
    // A duplicated id, or a point the coordinate-based card would resolve to another
    // stop, is not a safe match. Never borrow that other stop's direction.
    if (id != null && ix.ids.indexOf(id, k + 1) >= 0) return null;
    final (n, a, o) = ix.s[k];
    if (stopIndexAt(ix, n, a, o) != k) return null;
    return _Recent.stop(ix, k);
  }

  IconData get icon => switch (kind) {
    'stop' => Icons.directions_bus_outlined,
    'station' => Icons.subway_outlined,
    _ => Icons.place_outlined,
  };

  MapSel get sel => switch (kind) {
    'line' => LineSel(line!),
    'stop' => StopSel(
      StopRef(name: name, lat: lat, lon: lon, lines: lines, stopId: stopId),
    ),
    'station' => StationSel(name, (lat, lon), lines: lines, railId: railId),
    _ => PlaceSel(name, (lat, lon), detail: detail),
  };

  // A stop is shown in title case but kept with its own name: the card finds its arrivals by it.
  String get shown =>
      display ?? (kind == 'stop' || kind == 'station' ? titleCase(name) : name);

  Map<String, Object?> toJson() => {
    'k': kind,
    'n': name,
    'd': detail,
    if (display != null) 'display': display,
    if (line != null) 'l': line,
    'a': lat,
    'o': lon,
    'ls': lines,
    if (railId != null) 'r': railId,
    if (stopId != null) 'sid': stopId,
  };

  factory _Recent.fromJson(Map<String, dynamic> j) => _Recent(
    j['k'] as String,
    j['n'] as String,
    detail: (j['d'] as String?) ?? '',
    display: j['display'] as String?,
    line: j['l'] as String?,
    lat: (j['a'] as num?)?.toDouble() ?? 0,
    lon: (j['o'] as num?)?.toDouble() ?? 0,
    lines: [for (final x in (j['ls'] as List?) ?? const []) x as String],
    railId: j['r'] as String?,
    stopId: j['sid'] as String?,
  );
}
