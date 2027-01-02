// A whole line in the map's sheet: its directions with the buses on the road now, and a star that
// makes it one of "my lines". The map draws every direction with its arrows; a direction chip keeps
// one direction on the map, with its buses and its stops (a stop opens in the sheet), as on the web.
// «Δρομολόγια»: today's timetable by direction, the runs already gone marked as seen or missed.
// A line with two directions (by terminus, core/directions.dart, as the web): «→ X | → Y» side by side, one
// always picked; under it the rider's own stop (core/line_stop.dart) with this line's next buses.
// The header and «Τώρα / Δρομολόγια» stay pinned while the rest scrolls; the stops fold around the
// stop that matters (core/stop_window.dart); line quality and stats sit collapsed below the live list.

import 'dart:async';
import 'dart:math' show max;

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/alerts.dart';
import '../core/athens_time.dart';
import '../core/city.dart';
import '../core/directions.dart';
import '../core/eta.dart';
import '../core/geo.dart';
import '../core/held.dart';
import '../core/line_stop.dart';
import '../core/live_quality.dart';
import '../core/missed_history.dart';
import '../core/models.dart';
import '../core/nearby.dart';
import '../core/rail_live.dart';
import '../core/routes.dart';
import '../core/rules.dart' show hasAlert;
import '../core/stop_window.dart';
import '../data/api.dart';
import '../data/live.dart';
import '../data/locate.dart';
import '../data/stop_board.dart';
import '../l10n/l10n.dart';
import 'active_poll.dart';
import 'alert_sheet.dart';
import 'disruption_rows.dart';
import 'levels.dart';
import 'map_sel.dart';
import 'line_reliability.dart';
import 'quality_pill.dart';
import 'search.dart' show metroPassengerName;
import 'stop_screen.dart';
import 'theme.dart';
import 'widgets.dart';

// A rail platform may have a different id and point from the station on the
// map. Use the same station records as search, including all connecting lines.
Future<StationSel?> _lineStation(
  Api api,
  String line,
  String stopId,
  StopInfo stop,
) async {
  if (!api.city.rail) return null;
  final code = line.split(':').last;
  final kind = line.startsWith('stasy:')
      ? 'stasy'
      : line.startsWith('proastiakos:')
      ? 'suburban'
      : (await api.lines()).where((l) => l.id == line).firstOrNull?.kind;
  final at = (stop.lat, stop.lon);
  if (kind == 'suburban' || kind == 'rail' || kind == 'train') {
    final sub = await api.suburban();
    final byId = sub.stations[stopId.split(':').last];
    final station = byId ?? sub.byName(stop.name);
    // A passing platform near a different station is not a match.
    if (byId == null &&
        station != null &&
        distM(at, (station.lat, station.lon)) > 400) {
      return null;
    }
    if (station == null || !station.corridors.contains(code)) return null;
    return StationSel(
      station.name,
      (station.lat, station.lon),
      lines: station.corridors,
      railId: station.id,
    );
  }
  if (kind != 'metro' && kind != 'tram' && kind != 'stasy') return null;
  StationSel? best;
  var nearest = 400.0;
  final wanted = fold(stop.name.trim());
  for (final s in (await api.metro())['stations'] as List? ?? const []) {
    final lines = (s['lines'] as List).cast<String>();
    if (!lines.any((l) => sameRailLine(l, code))) continue;
    final name = s['name'] as String;
    if (wanted.isEmpty ||
        (fold(name.trim()) != wanted &&
            fold(metroPassengerName(name) ?? '') != wanted)) {
      continue;
    }
    final point = ((s['lat'] as num).toDouble(), (s['lon'] as num).toDouble());
    final distance = distM(at, point);
    if (distance <= nearest) {
      nearest = distance;
      best = StationSel(name, point, lines: lines);
    }
  }
  return best;
}

class LinePanel extends StatefulWidget {
  const LinePanel({
    super.key,
    required this.line,
    this.variants,
    this.from,
    this.notice,
    required this.scroll,
  });
  final Uri? notice;
  final String line;
  final Set<String>? variants; // the direction on the map; null: all
  final StopRef? from; // the stop the card was opened from
  final ScrollController scroll;

  @override
  State<LinePanel> createState() => _LinePanelState();
}

class _LinePanelState extends State<LinePanel>
    with WidgetsBindingObserver, ActivePollMixin {
  LineStatic? st;
  LineLive? live;
  String name = '';
  Timer? _timer;
  bool _timetable = false;
  bool _allStops = false; // the folded stops opened
  bool _loadError = false;
  Future<Map<String, dynamic>?>? _sched;
  Future<List<MissedDeparture>>? _history;
  Object? _historyFor;
  Object? _historyApi;
  Pt? _me; // the user, when location is already allowed: the nearest stop and the walk
  ServerStopBoard?
  _riderBoard; // the rider stop's server board (range, waiting), else lineLive
  String? _riderBoardStop;
  List<ServiceAlert> _alerts = const [];
  String? _alertsCity;
  bool _alertsLoaded = false;
  bool _alertsLoading = false;

  void _startTimer() {
    if (!pollActive) return;
    _timer ??= Timer.periodic(const Duration(seconds: 30), (_) {
      if (!pollActive) return;
      if (_timetable && _history != null) setState(() {});
      _loadLive();
    });
  }

  @override
  void onPollPause() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void onPollResume() {
    _startTimer();
    _loadLive();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final api = Deps.of(context).api;
    if (!identical(_historyApi, api)) {
      _historyApi = api;
      _history = null;
      _historyFor = null;
    }
    _startTimer();
    if (st == null) _load();
    if (_me == null) {
      knownPosition().then((p) {
        if (mounted && p != null) setState(() => _me = p);
      });
    }
  }

  @override
  void didUpdateWidget(LinePanel old) {
    super.didUpdateWidget(old);
    if (old.line != widget.line || old.variants != widget.variants)
      _allStops = false;
    if (old.line != widget.line) {
      st = null;
      live = null;
      name = '';
      _loadError = false;
      _riderBoard = null;
      _riderBoardStop = null;
      _sched = _timetable
          ? Deps.of(context).api.lineSchedule(widget.line)
          : null;
      _history = null;
      _historyFor = null;
      _load();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  // A line's active service notices: Athens only (the rail city), and never a screen error.
  Future<void> _loadAlerts(Deps d, {bool retry = false}) async {
    final city = d.store.city;
    if (!city.rail) {
      _alerts = const [];
      _alertsCity = null;
      _alertsLoaded = false;
      return;
    }
    if (_alertsLoading) return;
    if (_alertsCity == city.id && (_alertsLoaded || !retry)) return;
    if (_alertsCity != city.id) {
      _alertsCity = city.id;
      _alerts = const [];
      _alertsLoaded = false;
    }
    _alertsLoading = true;
    try {
      final data = await d.api.alerts();
      if (!mounted || _alertsCity != city.id) return;
      setState(() {
        _alerts = data.alerts;
        _alertsLoaded = true;
      });
    } catch (_) {
      /* no service updates: the line card still works; refresh/resume retries */
    } finally {
      _alertsLoading = false;
    }
  }

  Future<void> _load() async {
    final api = Deps.of(context).api;
    final line = widget.line;
    if (_loadError && mounted) setState(() => _loadError = false);
    try {
      final s = await api.lineStatic(line);
      if (!mounted || line != widget.line) return;
      setState(() {
        st = s;
        _loadError = false;
      });
      final info = (await api.lines()).where((l) => l.id == line).firstOrNull;
      if (mounted && line == widget.line)
        setState(() => name = info?.name ?? '');
    } catch (_) {
      if (mounted && line == widget.line) setState(() => _loadError = true);
    }
    if (mounted) await _loadLive();
  }

  Future<void> _loadLive() async {
    final d = Deps.of(context);
    final line = widget.line;
    // Notices load once; after a failure the 30 s refresh or resume retries.
    if (!_alertsLoaded) unawaited(_loadAlerts(d, retry: true));
    d.live.loadQuality([
      line,
    ]); // the levels of its buses (the hub asks a line at most every 10 s)
    if (_riderBoardStop case final id?) unawaited(_loadRiderBoard(id));
    if (d.store.myLines.contains(line))
      return; // one of my lines: the hub polls it
    try {
      final l = await d.api.live(line);
      d.live.markOk(dataAt: l.updatedAt);
      if (mounted && line == widget.line) setState(() => live = l);
    } catch (_) {
      /* kept until the next poll */
    }
  }

  // The rider stop's board from /v1/stops/{id}: its measured range and waiting state, as the stop card
  // uses them. Fetched when _rail picks the stop, on each live refresh and when the stop changes; a
  // cached, warming, empty or failed board clears old rows and leaves the line's own live arrivals as the
  // fallback.
  void _syncRiderBoard(String? id) {
    if (_riderBoardStop == id) return;
    _riderBoardStop = id;
    _riderBoard = null;
    if (id == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _riderBoardStop == id) unawaited(_loadRiderBoard(id));
    });
  }

  Future<void> _loadRiderBoard(String id) async {
    final api = Deps.of(context).api;
    final line = widget.line;
    try {
      final board = await api.stopBoard(id);
      if (!mounted || id != _riderBoardStop || line != widget.line) return;
      if (board == null ||
          board.fromCache ||
          board.pending ||
          board.arrivals.isEmpty) {
        if (_riderBoard != null) setState(() => _riderBoard = null);
        return;
      }
      if (!identical(_riderBoard, board)) setState(() => _riderBoard = board);
    } catch (_) {
      if (mounted &&
          id == _riderBoardStop &&
          line == widget.line &&
          _riderBoard != null) {
        setState(() => _riderBoard = null);
      }
    }
  }

  Future<List<MissedDeparture>> _loadMissedHistory(
    Map<String, dynamic> schedule,
  ) async {
    final api = Deps.of(context).api;
    if (!api.city.stats ||
        schedule['source'] != 'oasa-daily' ||
        schedule['expired'] == true)
      return const [];
    final line = widget.line;
    final now = DateTime.fromMillisecondsSinceEpoch(
      Deps.of(context).live.nowMs,
      isUtc: true,
    );
    final wall = athensWall(now);
    if (wall.weekday > DateTime.friday) return const [];
    final dates = <String>[];
    for (var days = 1; dates.length < 10; days++) {
      final date = DateTime.utc(wall.year, wall.month, wall.day - days);
      if (date.weekday <= DateTime.friday)
        dates.add(
          '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
        );
    }
    Future<Map<String, dynamic>?> fetch(String date) async {
      try {
        return await api.qualityDayOn(date);
      } catch (_) {
        return null;
      }
    }

    final first = [
      for (final day in await Future.wait(dates.take(5).map(fetch))) ?day,
    ];
    var result = missedHistory(
      dayFiles: first,
      line: line,
      schedule: schedule,
      now: now,
    );
    if (usableMissedHistoryDays(dayFiles: first, line: line, now: now) < 5) {
      final older = [
        for (final day in await Future.wait(dates.skip(5).map(fetch))) ?day,
      ];
      result = missedHistory(
        dayFiles: [...first, ...older],
        line: line,
        schedule: schedule,
        now: now,
      );
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final d = Deps.of(context);
    final t = context.tones;
    return ListenableBuilder(
      listenable: Listenable.merge([d.store, d.live]),
      builder: (context, _) {
        _loadAlerts(d);
        final lineAlerts = alertsForLine(_alerts, widget.line, d.live.nowS);
        final mine = d.store.myLines.contains(widget.line);
        final vs =
            (mine ? d.live.lives[widget.line] ?? live : live)?.vehicles ??
            const <Vehicle>[];
        final s = st;
        final head = ColoredBox(
          color: t.ground,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SheetHandle(),
                // Single compact header row matching StationPanel: back, badge, name, star, close.
                Row(
                  children: [
                    const BackSel(),
                    const SizedBox(width: 2),
                    LineBadge(widget.line),
                    const SizedBox(width: 6),
                    Expanded(
                      child: SectionHeading(
                        titleCase(name),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton.filledTonal(
                      tooltip: mine
                          ? context.l10n.lineRemoveMine
                          : context.l10n.lineAddMine,
                      isSelected: mine,
                      constraints: const BoxConstraints(
                        minWidth: 40,
                        minHeight: 40,
                      ),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.star_outline),
                      selectedIcon: const Icon(Icons.star),
                      onPressed: () {
                        if (mine) live = d.live.lives[widget.line]; // no longer polled by the hub: the panel polls it
                        if (!d.store.toggleMyLine(widget.line)) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(context.l10n.lineMaxMine)),
                          );
                        }
                      },
                    ),
                    const CloseSel(),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: SegmentedButton<bool>(
                        segments: [
                          ButtonSegment(
                            value: false,
                            label: Text(context.l10n.lineNow),
                            icon: const Icon(Icons.directions_bus_outlined),
                          ),
                          ButtonSegment(
                            value: true,
                            label: Text(context.l10n.lineTimetable),
                            icon: const Icon(Icons.schedule),
                          ),
                        ],
                        selected: {_timetable},
                        showSelectedIcon: false,
                        onSelectionChanged: (v) => setState(() {
                          _timetable = v.first;
                          if (_timetable)
                            _sched ??= d.api.lineSchedule(widget.line);
                        }),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
        // The header stays while the stops scroll under it: the way back, the star and the timetable are
        // always one tap away, however far down the list goes.
        return CustomScrollView(
          controller: widget.scroll,
          slivers: [
            PinnedHeaderSliver(child: head),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              sliver: SliverList.list(
                children: [
                  if (widget.notice case final url?)
                    TextButton.icon(
                      onPressed: () async {
                        try {
                          if (await launchUrl(
                            url,
                            mode: LaunchMode.externalApplication,
                          ))
                            return;
                        } catch (_) {
                          /* no browser */
                        }
                        if (context.mounted)
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(context.l10n.noticeOpenFailed),
                            ),
                          );
                      },
                      icon: const Icon(Icons.open_in_new),
                      label: Text(context.l10n.noticeOpenOasa),
                    ),
                  if (lineAlerts.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: DisruptionRows(alerts: lineAlerts),
                    ),
                  if (_timetable) _schedule(t),
                  if (!_timetable && s == null)
                    _loadError
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                LiveStatus(
                                  child: Text(
                                    context.l10n.lineLoadError,
                                    style: TextStyle(color: t.muted),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                OutlinedButton.icon(
                                  key: const ValueKey('line-retry'),
                                  onPressed: _load,
                                  icon: const Icon(Icons.refresh, size: 18),
                                  label: Text(context.l10n.commonRetry),
                                ),
                              ],
                            ),
                          )
                        : const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: SkeletonBoard(rows: 4),
                          ),
                  if (!_timetable && s != null)
                    ..._directions(
                      t,
                      s,
                      vs,
                      mine ? d.live.lives[widget.line] ?? live : live,
                    ),
                  const SizedBox(height: 16),
                  const LiveNote(),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  // Directions by terminus, as the web (core/directions.dart): a line may run several variants, and
  // OASA's alternative routes their own headsigns, to one end. All of them: each with its buses. One
  // picked: its stops with its buses among them (UX v2 2C). A direction of several routes from several starts
  // (Heraklion 12, 31): a drawing of routes that join, to pick one (2E); more routes than fit: a list (2D).
  List<Widget> _directions(
    Tones t,
    LineStatic s,
    List<Vehicle> vs,
    LineLive? lineLive,
  ) {
    final groups = directionGroups(s);
    final picked = widget.variants;
    void pick(Set<String>? v) => mapSel.value = LineSel(
      widget.line,
      variants: v,
      stop: widget.from,
      notice: widget.notice,
    );
    // UX v2 2D: many routes to many ends (Heraklion 50, the school runs): one list of routes instead of the
    // direction chips; a picked route lists its stops.
    if (groups.length > 2) {
      final every = lineRoutes(s, s.variants.keys);
      if (every.length > _drawMax) {
        final r = picked == null
            ? null
            : every.where((r) => setEquals(r.variants, picked)).firstOrNull;
        return [
          ..._routeList(t, s, every, r, vs, all: null, ends: true, pick: pick),
          if (r != null)
            ..._rail(t, s, r.stops, r.variants, vs, lineLive)
          else
            ..._buses(t, s, vs),
          const SizedBox(height: 12),
          LineReliability(line: widget.line),
          QualityPill(
            line: widget.line,
            headsign: r == null ? null : s.variants[r.variants.first]!.headsign,
          ),
        ];
      }
    }
    var on = picked == null
        ? null
        : groups.where((g) => g.variants.any(picked.contains)).firstOrNull;
    final two = groups.length == 2;
    if (groups.length == 1) on = groups.first; // one terminus: always «picked»
    if (two && on == null) {
      // Two directions: one is always picked. The one through the stop the card came from, else the first;
      // the map follows after this frame (another direction of one line replaces the step back).
      final from = widget.from;
      final at = from == null
          ? const <String>{}
          : stopIdsNear(
              s,
              from.name,
              from.lat,
              from.lon,
              stopId: from.stopId,
            ).toSet();
      on =
          groups
              .where(
                (g) => g.variants.any(
                  (v) => s.variants[v]!.stops.any(at.contains),
                ),
              )
              .firstOrNull ??
          groups.first;
      final v = on.variants;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.variants == null && mapSel.value is LineSel)
          pick(v);
      });
    }
    final shown = on;
    final Widget chips;
    if (groups.length == 1) {
      chips = SectionHeading(
        '→ ${titleCase(groups.first.to)}',
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      );
    } else if (two) {
      // As the web's card: the two termini side by side, the picked one filled.
      chips = SizedBox(
        width: double.infinity,
        child: SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [
            for (var k = 0; k < 2; k++)
              ButtonSegment(
                value: k,
                tooltip: '→ ${titleCase(groups[k].to)}',
                label: Text(
                  '→ ${titleCase(groups[k].to)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          selected: {groups.indexOf(shown!)},
          onSelectionChanged: (k) => pick(groups[k.first].variants),
        ),
      );
    } else {
      chips = Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          ChoiceChip(
            label: Text(context.l10n.lineAll),
            selected: shown == null,
            onSelected: (_) => pick(null),
          ),
          for (final g in groups)
            ChoiceChip(
              label: Text('→ ${titleCase(g.to)}'),
              selected: shown == g,
              onSelected: (_) => pick(g.variants),
            ),
        ],
      );
    }
    if (shown == null) {
      return [
        chips,
        for (final g in groups) ...[
          AccessibleTap(
            onTap: () => pick(g.variants),
            child: Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 4),
              child: Row(
                children: [
                  Expanded(
                    child: SectionHeading(
                      '→ ${titleCase(g.to)}',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    context.l10n.lineStopsLink,
                    style: TextStyle(fontSize: 13, color: t.muted),
                  ),
                  Icon(Icons.chevron_right, size: 18, color: t.muted),
                ],
              ),
            ),
          ),
          ..._buses(
            t,
            s,
            vs.where((v) => g.variants.contains(v.variant)).toList(),
          ),
        ],
        const SizedBox(height: 12),
        LineReliability(line: widget.line),
        QualityPill(line: widget.line),
      ];
    }
    final routes = lineRoutes(s, shown.variants, terminus: shown.to);
    final starts = manyStarts(s, routes);
    final route = starts && picked != null
        ? routes.where((r) => setEquals(r.variants, picked)).firstOrNull
        : null;
    // The longest variant of the direction lists its stops when no route is picked.
    final main = shown.variants.reduce(
      (a, b) =>
          s.variants[a]!.stops.length >= s.variants[b]!.stops.length ? a : b,
    );
    final order = route?.stops ?? s.variants[main]!.stops;
    final dir = route?.variants ?? shown.variants;
    String name(LineRoute r) => r.via == null
        ? titleCase(r.label)
        : context.l10n.lineVia(titleCase(r.label), titleCase(r.via!));
    return [
      chips,
      if (starts && routes.length <= _drawMax) ...[
        const SizedBox(height: 12),
        SectionHeading(
          context.l10n.lineStarts(routes.length),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: t.muted,
          ),
        ),
        JoinShape(
          names: [for (final r in routes) name(r)],
          picked: route == null ? null : routes.indexOf(route),
          join: titleCase(s.stops[joinStop(routes)]?.name ?? ''),
          end: titleCase(shown.to),
          color: t.accent, // a line's own colour can be grey (Heraklion 31): the accent always stands out
          onPick: (i) =>
              pick(routes[i] == route ? shown.variants : routes[i].variants),
        ),
        if (route != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.lineFromRoute(name(route)),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  context.l10n.lineRouteStops(route.stops.length),
                  style: TextStyle(fontSize: 13, color: t.muted),
                ),
              ],
            ),
          ),
      ] else if (starts)
        ..._routeList(
          t,
          s,
          routes,
          route,
          vs,
          all: shown.variants,
          ends: false,
          pick: pick,
        ),
      ..._rail(t, s, order, dir, vs, lineLive),
      const SizedBox(height: 12),
      LineReliability(line: widget.line),
      QualityPill(
        line: widget.line,
        headsign: route == null
            ? shown.headsign
            : s.variants[route.variants.first]!.headsign,
      ),
    ];
  }

  static const _drawMax = 5; // UX v2: up to five routes fit the drawing (2E); more take the list (2D)

  // «Διάλεξε διαδρομή (N)» (UX v2 2D): «Όλες οι διαδρομές», then each route with its stops and its buses now.
  // [all]: the variants of «all» (null: the whole line); [ends]: routes to different ends name theirs.
  List<Widget> _routeList(
    Tones t,
    LineStatic s,
    List<LineRoute> rs,
    LineRoute? on,
    List<Vehicle> vs, {
    required Set<String>? all,
    required bool ends,
    required void Function(Set<String>?) pick,
  }) {
    final tx = context.l10n;
    Widget row({
      required bool sel,
      required String title,
      String? sub,
      required int buses,
      required VoidCallback onTap,
    }) => AccessibleTap(
      selected: sel,
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: sel
            ? BoxDecoration(
                color: t.indicator,
                borderRadius: BorderRadius.circular(12),
              )
            : null,
        child: Row(
          children: [
            Icon(
              sel ? Icons.radio_button_checked : Icons.radio_button_unchecked,
              size: 20,
              color: sel ? t.ink : t.muted,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  if (sub != null)
                    Text(sub, style: TextStyle(fontSize: 13, color: t.muted)),
                ],
              ),
            ),
            // The buses on it now: a small live pill at the row's end, one place for the eye in every row (2D).
            if (buses > 0)
              Container(
                padding: const EdgeInsets.fromLTRB(6, 3, 8, 3),
                decoration: BoxDecoration(
                  color: sel ? t.ground : t.surface,
                  borderRadius: BorderRadius.circular(Ds.rPill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.directions_bus, size: 14, color: t.accent),
                    const SizedBox(width: 4),
                    Text(
                      tx.lineBusesOn(buses),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: t.ink,
                        fontFeatures: Ds.tabular,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
    return [
      Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: SectionHeading(
          tx.linePickRoute(rs.length),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: t.muted,
          ),
        ),
      ),
      row(
        sel: on == null,
        title: tx.lineAllRoutes,
        buses: vs.where((v) => all == null || all.contains(v.variant)).length,
        onTap: () => pick(all),
      ),
      for (final r in rs)
        row(
          sel: r == on,
          title: r.via == null
              ? titleCase(r.label)
              : tx.lineVia(titleCase(r.label), titleCase(r.via!)),
          sub: [
            tx.lineRouteStops(r.stops.length),
            if (ends) '→ ${titleCase(s.stops[r.stops.last]?.name ?? '')}',
          ].join(' · '),
          buses: vs.where((v) => r.variants.contains(v.variant)).length,
          onTap: () => pick(r.variants),
        ),
    ];
  }

  // UX v2 2C: one part, «Στάσεις και λεωφορεία τώρα». The stops of [order], folded around the rider's stop
  // (else the front bus), and each bus between the stop it passed and the one it goes to, with the minutes
  // behind the bus ahead and, before the rider's stop, the minutes to it. The rider's stop has its next buses
  // and a bell.
  List<Widget> _rail(
    Tones t,
    LineStatic s,
    List<String> order,
    Set<String> dir,
    List<Vehicle> vs,
    LineLive? lineLive,
  ) {
    final d = Deps.of(context);
    final tx = context.l10n;
    final now = d.live.nowS;
    int at(Vehicle v) =>
        v.nextStopId == null ? -1 : order.indexOf(v.nextStopId!);
    final onRail = vs
        .where((v) => dir.contains(v.variant) && at(v) >= 0)
        .toList();
    // Buses of the direction going to a stop this list does not hold (another start's branch, before the join):
    // listed apart. A bus with no next stop stays off the list, as before.
    final offRail = vs
        .where(
          (v) => dir.contains(v.variant) && v.nextStopId != null && at(v) < 0,
        )
        .toList();
    // The rider's stop: the one the card came from, else the nearest (core/line_stop.dart).
    final f = widget.from;
    final fromIds = f == null
        ? const <String>{}
        : stopIdsNear(s, f.name, f.lat, f.lon, stopId: f.stopId).toSet();
    final me = lineStopFor(s, dir, fromIds: fromIds, pos: _me);
    final meStop = me == null ? null : s.stops[me.id];
    final markIds = me == null || meStop == null
        ? const <String>{}
        : stopIdsNear(
            s,
            meStop.name,
            meStop.lat,
            meStop.lon,
            stopId: me.id,
          ).toSet();
    final mark = order.indexWhere(markIds.contains);
    _syncRiderBoard(mark >= 0 && me != null ? me.id : null);
    final yours = me != null && fromIds.contains(me.id);
    final focus = mark >= 0 ? mark : (onRail.isEmpty ? null : at(onRail.first));
    final keep = {
      for (final v in onRail) ...[at(v) - 1, at(v)],
    };
    final rows = _allStops
        ? stopWindow(order.length, all: order.length)
        : stopWindow(order.length, focus: focus, keep: keep);
    final folded = rows.any((r) => r.stop == null);
    // A bus's time to a stop of its own variant (a loop passes a stop twice: the next pass).
    int? etaTo(Vehicle v, String id) {
      final st = s.variants[v.variant]?.stops;
      if (st == null) return null;
      final k0 = v.nextStopId == null ? 0 : st.indexOf(v.nextStopId!);
      final k = st.indexOf(id, k0 < 0 ? 0 : k0);
      return k < 0 ? null : etaSeconds(s, v, k, now);
    }

    // The front bus first; two going to the same stop: the nearer to it first.
    onRail.sort((a, b) {
      final c = at(b).compareTo(at(a));
      return c != 0
          ? c
          : (etaTo(a, a.nextStopId!) ?? 0).compareTo(
              etaTo(b, b.nextStopId!) ?? 0,
            );
    });

    final held = d.live.qualityOf(widget.line);
    final note = heldNote(held, DateTime.now().millisecondsSinceEpoch, tx);
    final rail = _railColor(t);
    // The rider's stop: this line's next buses there (as the stop card counts them), for the plates and the bell.
    final localArrivals = lineLive == null || mark < 0
        ? <Arrival>[]
        : ([
            for (final id in markIds)
              ...arrivalsAt(id, {widget.line: s}, {widget.line: lineLive}, now),
          ].where((a) => dir.contains(a.variant)).toList()..sort(
            (a, b) => a.etaS.compareTo(b.etaS),
          ));
    final board = mark < 0 ? null : _riderBoard;
    final serverArrivals =
        board == null
              ? <Arrival>[]
              : [
                  for (final row in board.arrivals)
                    if (row.line == widget.line &&
                        (row.variant.isEmpty || dir.contains(row.variant)))
                      ?row.toArrival(now, estimate: board.fromCache),
                ]
          ..sort((a, b) => a.etaS.compareTo(b.etaS));
    final arrivals = mark < 0
        ? <Arrival>[]
        : mergeArrivals(serverArrivals, localArrivals);
    final seen = <String>{};
    arrivals.retainWhere((a) => seen.add(a.vehicleId));
    final athens = d.store.city.id == 'athens';
    final ref = me == null || meStop == null
        ? null
        : (f != null && yours
              ? StopRef(
                  name: f.name,
                  lat: f.lat,
                  lon: f.lon,
                  lines: f.lines,
                  stopId: f.stopId ?? me.id,
                )
              : StopRef(
                  name: meStop.name,
                  lat: meStop.lat,
                  lon: meStop.lon,
                  lines: [widget.line],
                  stopId: me.id,
                ));

    final mine = d.store.myLines.contains(widget.line);
    bool isVehicleFresh(Vehicle v) {
      if (!d.api.net.value || d.live.offline.contains(widget.line))
        return false;
      if (mine && !d.live.isLineLive(widget.line)) return false;
      return now - v.positionAt <= freshGpsAgeS;
    }

    bool isArrivalFresh(Arrival a) {
      if (a.estimate ||
          !d.api.net.value ||
          d.live.offline.contains(widget.line))
        return false;
      if (mine && !d.live.isLineLive(widget.line)) return false;
      return now - a.positionAt <= freshGpsAgeS;
    }

    Widget bus(int i) {
      final v = onRail[i];
      final q = held?.value.vehicles[v.id];
      final k = at(v);
      // What the row says: on a frequent line the minutes behind the bus ahead (measured, else estimated);
      // on a sparse one its schedule level («στην ώρα», «+7′»); without levels how late it runs; else where it goes.
      final ph = vehiclePhrase(q, v.delayS, tx);
      final live = q != null && q.level.live;
      int? est;
      if (i > 0) {
        final ahead = onRail[i - 1];
        est = switch ((
          etaTo(v, ahead.nextStopId!),
          etaTo(ahead, ahead.nextStopId!),
        )) {
          (final b?, final a?) => b - a < 0 ? 0 : b - a,
          _ => null,
        };
      }
      int m(int s) => (s / 60).round() < 1 ? 1 : (s / 60).round();
      final late = delayNote(context, v.delayS);
      // Two together: amber at least, also when the level itself is normal.
      final amber =
          q != null &&
              (q.level == QualityLevel.normal ||
                  q.level == QualityLevel.unknown)
          ? QualityLevel.worse
          : q?.level;
      final (String text, Color? color, bool loud) = switch (q) {
        VehicleQuality(bunched: true) => (
          tx.lineBunchedNext,
          levelText(context, amber!),
          true,
        ),
        VehicleQuality(basis: 'headway', gapS: final g?) when live && i > 0 =>
          q.level == QualityLevel.muchWorse
              ? (tx.lineGapBig(m(g)), levelText(context, q.level), true)
              : (tx.lineBehind(m(g)), levelText(context, q.level), false),
        _ when live && ph != null => (
          ph.text,
          levelText(context, q.level),
          false,
        ),
        // No levels, but the bus ahead left 15′ or more before it: the gap is the news.
        _ when est != null && est >= _bigGapS => (
          tx.lineGapBig(m(est)),
          t.late,
          true,
        ),
        _ when est != null => (tx.lineBehind(m(est)), null, false),
        _ when late != null => (late.$1, late.$2, false),
        _ => (
          tx.lineNextStop(titleCase(s.stops[v.nextStopId]?.name ?? '')),
          null,
          false,
        ),
      };
      final passed = mark >= 0 && k > mark;
      final toMe = mark >= 0 && !passed ? etaTo(v, order[mark]) : null;
      return AccessibleTap(
        key: ValueKey('bus-${v.id}'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => mapSel.value = BusSel(
          widget.line,
          v.id,
          at: (v.lat, v.lon),
          variant: v.variant,
        ),
        // On the rail between the stop it passed and the next (2C's .bm): its live level's fill, a ring of the
        // ground, a small shadow. A bus still at the first stop's side of the line sits off the rail's ends.
        child: _railed(
          t,
          rail,
          top: k > 0,
          bottom: k > 0,
          lead: Container(
            key: ValueKey('bus-mark-${v.id}'),
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: live
                  ? levelFill(q.level)
                  : levelFill(QualityLevel.unknown),
              shape: BoxShape.circle,
              border: Border.all(color: t.ground, width: 2.5),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x4D000000),
                  blurRadius: 3,
                  offset: Offset(0, 1),
                ),
              ],
            ),
            child: const Icon(
              Icons.directions_bus,
              size: 14,
              color: Colors.white,
            ),
          ),
          body: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    text,
                    maxLines: loud ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: loud ? FontWeight.w800 : FontWeight.w600,
                      color: passed && !loud ? t.muted : color ?? t.ink,
                    ),
                  ),
                ),
                if (toMe != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: () {
                      final fresh = isVehicleFresh(v);
                      return EtaChip(
                        fresh ? mins(toMe) : '~${mins(toMe)}',
                        tier: fresh ? EtaTier.live : EtaTier.estimate,
                      );
                    }(),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    final byStop = <int, List<int>>{};
    for (var i = 0; i < onRail.length; i++) {
      (byStop[at(onRail[i])] ??= []).add(i);
    }
    return [
      Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 2),
        child: Row(
          children: [
            Expanded(
              child: Text(
                tx.lineStopsAndBuses,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: t.muted,
                ),
              ),
            ),
            if (_allStops || folded)
              TextButton(
                onPressed: () => setState(() => _allStops = !_allStops),
                child: Text(_allStops ? tx.lineStopsFewer : tx.lineStopsAll),
              ),
          ],
        ),
      ),
      // The live levels are the last good answer; while a refresh fails or warms up, a note says how old (web v0.2.38).
      if (note != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(note, style: TextStyle(fontSize: 12, color: t.muted)),
        ),
      if (onRail.isEmpty && offRail.isEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            tx.lineNoGps,
            style: TextStyle(fontSize: 13, color: t.muted),
          ),
        ),
      for (final r in rows)
        if (r.stop case final k?) ...[
          for (final i in byStop[k] ?? const <int>[]) bus(i),
          if (s.stops[order[k]] case final st?)
            _stopRow(
              t,
              rail,
              st,
              stopId: order[k],
              first: k == 0,
              last: k == order.length - 1,
              mark: k == mark
                  ? (yours ? tx.lineYourStop : tx.lineNearYou)
                  : null,
              trailing: k != mark
                  ? null
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final a in arrivals.take(2))
                          Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: () {
                              final fresh = isArrivalFresh(a);
                              final range = athens && fresh
                                  ? etaRange(a)
                                  : (lowMin: null, highMin: null, about: null);
                              final spoken = range.about != null
                                  ? tx.etaAboutSpoken(range.about!)
                                  : range.lowMin != null &&
                                        range.highMin != null &&
                                        range.lowMin! < range.highMin!
                                  ? tx.etaRangeSpoken(
                                      range.lowMin!,
                                      range.highMin!,
                                    )
                                  : null;
                              return EtaChip(
                                range.about != null
                                    ? '~${tx.minutesShort(range.about!)}'
                                    : fresh
                                    ? mins(a.etaS)
                                    : '~${mins(a.etaS)}',
                                tier: fresh ? EtaTier.live : EtaTier.estimate,
                                lowMin: range.lowMin,
                                highMin: range.highMin,
                                spoken: spoken,
                              );
                            }(),
                          ),
                        if (athens &&
                            arrivals.isNotEmpty &&
                            isArrivalFresh(arrivals.first) &&
                            !arrivals.first.atStop &&
                            arrivals.first.waiting &&
                            arrivals.first.etaS >= 45)
                          Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: Text(
                              tx.widgetsAtStart,
                              style: TextStyle(fontSize: 12, color: t.muted),
                            ),
                          ),
                        if (d.store.city.alerts &&
                            arrivals.isNotEmpty &&
                            ref != null)
                          () {
                            final alertOn = hasAlert(
                              d.store.rules,
                              widget.line,
                              ref.name,
                              now,
                              city: d.store.city.id,
                            );
                            return IconButton(
                              visualDensity: VisualDensity.compact,
                              isSelected: alertOn,
                              tooltip: tx.lineAlertTooltip(
                                widget.line,
                                titleCase(ref.name),
                              ),
                              icon: Icon(
                                alertOn
                                    ? Icons.notifications_active
                                    : Icons.notifications_outlined,
                                size: 20,
                              ),
                              onPressed: () => showAlertSheet(
                                context,
                                stop: ref,
                                arrival: arrivals.first,
                              ),
                            );
                          }(),
                      ],
                    ),
            ),
        ] else ...[
          for (var k = r.from; k <= r.to; k++)
            for (final i in byStop[k] ?? const <int>[]) bus(i),
          _foldRow(t, rail, r.to - r.from + 1),
        ],
      if (offRail.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 2),
          child: Text(
            tx.lineOtherStart,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: t.muted,
            ),
          ),
        ),
        ..._buses(t, s, offRail),
      ],
    ];
  }

  static const _bigGapS =
      15 * 60; // a gap behind the bus ahead this long is said loudly

  // The rail's colour: the line's own, unless it is grey or washed out (a neutral line, Heraklion 31's grey):
  // then the accent, which always stands out on the ground.
  Color _railColor(Tones t) {
    final c = badgeColor(context, widget.line).bg;
    final hsl = HSLColor.fromColor(c);
    return hsl.saturation < .25 || hsl.lightness > .88 || hsl.lightness < .12
        ? t.accent
        : c;
  }

  // A row on the stop rail (UX v2 2C): the line's rail runs down a 30 px column behind every row (stops, buses,
  // folds), so it reads as one line; [top]/[bottom] false: the rail starts or ends at the row's middle.
  Widget _railed(
    Tones t,
    Color rail, {
    required Widget lead,
    required Widget body,
    bool top = true,
    bool bottom = true,
    bool dots = false,
  }) => Stack(
    children: [
      Positioned.fill(
        child: CustomPaint(
          painter: StopRailPainter(
            color: rail,
            ground: t.ground,
            top: top,
            bottom: bottom,
            dots: dots,
          ),
        ),
      ),
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 42),
        child: Row(
          children: [
            SizedBox(
              width: StopRailPainter.column,
              child: Center(child: lead),
            ),
            const SizedBox(width: 8),
            Expanded(child: body),
          ],
        ),
      ),
    ],
  );

  // A stop on the line's rail: a dot, the name («· αφετηρία», «· τέρμα», «· η στάση σου»), the way in.
  // The rider's stop: a bigger ink ring in a highlighted box.
  Widget _stopRow(
    Tones t,
    Color rail,
    StopInfo st, {
    required String stopId,
    bool first = false,
    bool last = false,
    String Function(String)? mark,
    Widget? trailing,
  }) {
    final tx = context.l10n;
    final name = titleCase(st.name);
    final here = mark != null;
    return AccessibleTap(
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final d = Deps.of(context);
        final before = mapSel.value;
        final line = widget.line;
        StationSel? station;
        try {
          station = await _lineStation(d.api, line, stopId, st);
        } catch (_) {
          // A missing station index still leaves the ordinary stop usable.
        }
        if (!mounted || mapSel.value != before || widget.line != line) return;
        if (station != null) {
          mapSel.value = station;
          return;
        }
        var all = const <String>[];
        try {
          all = linesAt(
            await d.api.trips(),
            st.name,
            st.lat,
            st.lon,
            stopId: stopId,
          );
        } catch (_) {
          /* no index (offline): the stop opens with this line */
        }
        if (!mounted || mapSel.value != before || widget.line != line)
          return; // the user picked something else meanwhile (#38)
        mapSel.value = StopSel(
          StopRef(
            name: st.name,
            lat: st.lat,
            lon: st.lon,
            lines: all.isEmpty ? [widget.line] : all,
            stopId: stopId,
          ),
        );
      },
      child: Container(
        decoration: here
            ? BoxDecoration(
                color: t.indicator,
                borderRadius: BorderRadius.circular(12),
              )
            : null,
        child: _railed(
          t,
          rail,
          top: !first,
          bottom: !last,
          lead: Container(
            width: here ? 20 : 14,
            height: here ? 20 : 14,
            decoration: BoxDecoration(
              color: t.ground,
              shape: BoxShape.circle,
              border: Border.all(
                color: here ? t.ink : rail,
                width: here ? 4 : 3,
              ),
            ),
          ),
          body: Padding(
            padding: EdgeInsets.only(
              top: here ? 4 : 7,
              bottom: here ? 4 : 7,
              right: here ? 6 : 0,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    here
                        ? mark(name)
                        : first
                        ? tx.lineFirstStop(name)
                        : last
                        ? tx.lineLastStop(name)
                        : name,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: here
                          ? FontWeight.w700
                          : first || last
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }

  // «⋯ 14 στάσεις   άνοιξε»: the stops folded away, the rail running through with three dots; a tap opens the whole list.
  Widget _foldRow(Tones t, Color rail, int n) => AccessibleTap(
    expanded: false,
    onTap: () => setState(() => _allStops = true),
    child: _railed(
      t,
      rail,
      dots: true,
      lead: const SizedBox.shrink(),
      body: Row(
        children: [
          Expanded(
            child: Text(
              context.l10n.lineStopsFolded(n),
              style: TextStyle(fontSize: 13, color: t.muted),
            ),
          ),
          Text(
            context.l10n.lineFoldOpen,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: t.accent,
            ),
          ),
        ],
      ),
    ),
  );

  // Today's runs by direction: the next ones bold, those gone muted, a missed one (no bus seen) struck.
  Widget _schedule(Tones t) => FutureBuilder<Map<String, dynamic>?>(
    future: _sched,
    builder: (context, snap) {
      if (snap.connectionState != ConnectionState.done) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: SkeletonBoard(rows: 3),
        );
      }
      final j = snap.data;
      if (snap.hasError || j == null) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LiveStatus(
                child: Text(
                  snap.hasError
                      ? context.l10n.lineScheduleError
                      : context.l10n.lineScheduleMissing,
                  style: TextStyle(color: t.muted),
                ),
              ),
              if (snap.hasError) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  key: const ValueKey('schedule-retry'),
                  onPressed: () => setState(
                    () =>
                        _sched = Deps.of(context).api.lineSchedule(widget.line),
                  ),
                  icon: const Icon(Icons.refresh, size: 18),
                  label: Text(context.l10n.commonRetry),
                ),
              ],
            ],
          ),
        );
      }
      if (!identical(_historyFor, j)) {
        _historyFor = j;
        _history = _loadMissedHistory(j);
      }
      int minOf(String hm) {
        final p = hm.split(':');
        return p.length < 2
            ? 0
            : (int.tryParse(p[0]) ?? 0) * 60 + (int.tryParse(p[1]) ?? 0);
      }

      final dirs = [
        for (final x in j['directions'] as List? ?? const [])
          x as Map<String, dynamic>,
      ];
      if (dirs.isEmpty)
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: LiveStatus(
            child: Text(
              context.l10n.lineNoRunsToday,
              style: TextStyle(color: t.muted),
            ),
          ),
        );
      final agency = cityAgency(Deps.of(context).store.city, context.l10n);
      return FutureBuilder<List<MissedDeparture>>(
        future: _history,
        builder: (context, historySnap) {
          final now = DateTime.fromMillisecondsSinceEpoch(
            Deps.of(context).live.nowMs,
            isUtc: true,
          );
          final wall = athensWall(now);
          final nowMin = wall.hour * 60 + wall.minute;
          final history =
              j['date'] == athensDay(now) &&
                  historySnap.connectionState == ConnectionState.done
              ? historySnap.data
                        ?.where((flag) => minOf(flag.time) > nowMin)
                        .toList() ??
                    const <MissedDeparture>[]
              : const <MissedDeparture>[];
          // When clocks roll back, a confirmed run can look future by wall time.
          bool isPast(Map<String, dynamic> run) =>
              run['seen'] == true || minOf(run['t'] as String? ?? '') < nowMin;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (j['expired'] == true)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    context.l10n.lineExpired(agency),
                    style: TextStyle(fontSize: 13, color: t.late),
                  ),
                ),
              for (final dir in dirs)
                ...() {
                  final deps = [
                    for (final x in dir['departures'] as List? ?? const [])
                      x as Map<String, dynamic>,
                  ];
                  final flags = history
                      .where((x) => x.direction == dir['direction'])
                      .toList();
                  final gone = deps.where(isPast).toList();
                  final seen = gone.where((x) => x['seen'] == true).length,
                      known = gone.where((x) => x['seen'] != null).length;
                  return [
                    Padding(
                      padding: const EdgeInsets.only(top: 12, bottom: 2),
                      child: SectionHeading(
                        '→ ${titleCase(dir['headsign'] as String? ?? '')}',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      [
                        context.l10n.lineRunsToday(deps.length),
                        if (known > 0) context.l10n.lineRanSoFar(seen, known),
                      ].join(' · '),
                      style: TextStyle(
                        fontSize: 13,
                        color: known > 0 && seen < known ? t.late : t.muted,
                      ),
                    ),
                    if (flags.isNotEmpty) _oftenMissedNote(t, flags),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      children: [
                        for (final x in deps)
                          () {
                            final hm = x['t'] as String? ?? '';
                            final past = isPast(x);
                            final missed = past && x['seen'] == false;
                            final flagged =
                                x['seen'] == null &&
                                minOf(hm) < 1440 &&
                                flags.any((flag) => flag.time == gtfsClock(hm));
                            final shown = gtfsClock(hm);
                            return Text(
                              shown,
                              style: TextStyle(
                                fontSize: 15,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                                fontWeight: past
                                    ? FontWeight.w400
                                    : FontWeight.w600,
                                color: flagged || missed
                                    ? t.late
                                    : (past ? t.muted : null),
                                decoration: missed
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            );
                          }(),
                      ],
                    ),
                  ];
                }(),
              const SizedBox(height: 10),
              Text(
                j['source'] == 'oasa-daily'
                    ? context.l10n.lineSourceDaily(
                        agency,
                      ) // no seen flags: daily runs are not matched
                    : context.l10n.lineSource(agency),
                style: TextStyle(fontSize: 12, color: t.muted),
              ),
            ],
          );
        },
      );
    },
  );

  Widget _oftenMissedNote(Tones t, List<MissedDeparture> flags) {
    final shown = flags.take(3).map((x) => x.time).join(', ');
    final more = flags.length - 3;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            more > 0
                ? '${context.l10n.lineOftenMissed(shown)} · ${context.l10n.lineOftenMissedMore(more)}'
                : context.l10n.lineOftenMissed(shown),
            style: TextStyle(
              fontSize: 13,
              color: t.late,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            context.l10n.lineOftenMissedDetail,
            style: TextStyle(fontSize: 12, color: t.muted),
          ),
        ],
      ),
    );
  }

  List<Widget> _buses(Tones t, LineStatic s, List<Vehicle> vs) {
    if (vs.isEmpty)
      return [
        LiveStatus(
          child: Text(
            context.l10n.lineNoGps,
            style: TextStyle(fontSize: 13, color: t.muted),
          ),
        ),
      ];
    final held = Deps.of(context).live.qualityOf(widget.line);
    final note = heldNote(
      held,
      DateTime.now().millisecondsSinceEpoch,
      context.l10n,
    );
    return [
      // The live levels are the last good answer; while a refresh fails or warms up, a note says how old (web v0.2.38).
      if (note != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(note, style: TextStyle(fontSize: 12, color: t.muted)),
        ),
      for (final v in vs)
        AccessibleTap(
          onTap: () => mapSel.value = BusSel(
            widget.line,
            v.id,
            at: (v.lat, v.lon),
            variant: v.variant,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Icon(Icons.directions_bus, size: 18, color: t.muted),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    v.nextStopId == null
                        ? context.l10n.lineEnRoute
                        : context.l10n.lineNextStop(
                            titleCase(s.stops[v.nextStopId]?.name ?? ''),
                          ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                // The words of the live level in its colour («12′ μετά», «κολλητά», «+7′», «νωρίτερα 2′», «—»); without a
                // level object (an older backend) the delay as before.
                if (vehiclePhrase(
                      held?.value.vehicles[v.id],
                      v.delayS,
                      context.l10n,
                    )
                    case final ph?)
                  Text(
                    ph.text,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: ph.level.live
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: levelText(context, ph.level),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  )
                else if (delayNote(context, v.delayS) case final n?)
                  Text(
                    n.$1,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: n.$2,
                    ),
                  ),
                Icon(Icons.chevron_right, color: t.muted),
              ],
            ),
          ),
        ),
    ];
  }
}

// UX v2 2E: routes that join, drawn, not mapped: each start on the left, its line running right and bending
// into the stop where all of them join, then one line to the terminus. A start is a button: its route alone
// on the map and in the stops below; the picked one in the line's colour, the others grey.
class JoinShape extends StatelessWidget {
  const JoinShape({
    super.key,
    required this.names,
    required this.picked,
    required this.join,
    required this.end,
    required this.color,
    required this.onPick,
  });
  final List<String> names;
  final int? picked; // null: all
  final String join, end;
  final Color color;
  final void Function(int) onPick;

  static const _row = 46.0;

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final scaler = MediaQuery.textScalerOf(context);
    final rowH = max(_row, scaler.scale(13.5) * 2.5 + 16);
    final extraH = max(18.0, scaler.scale(12.5) * 2.6 + 10);
    final h = rowH * names.length + 18;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final mid = h / 2 - 9;
        return SizedBox(
          height: h + extraH,
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _JoinPainter(
                    n: names.length,
                    rowH: rowH,
                    picked: picked,
                    color: color,
                    grey: t.grabber,
                    ground: t.ground,
                    ink: t.ink,
                  ),
                ),
              ),
              for (var i = 0; i < names.length; i++)
                Positioned(
                  left: 0,
                  top: rowH * i + 2,
                  width: w * .62,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: rowH - 6),
                    child: AccessibleTap(
                      key: ValueKey('start-$i'),
                      selected: picked == i,
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => onPick(i),
                      child: Padding(
                        padding: const EdgeInsets.only(
                          left: 30,
                          top: 2,
                          bottom: 2,
                        ),
                        child: Text(
                          names[i],
                          maxLines: 2,
                          softWrap: true,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: picked == i
                                ? FontWeight.w800
                                : FontWeight.w500,
                            color: picked == null || picked == i
                                ? t.ink
                                : t.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: w * .48,
                width: w * .34,
                top: mid + 20,
                child: Text(
                  join,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: t.muted),
                ),
              ),
              Positioned(
                right: 0,
                width: w * .22,
                top: mid + 20,
                child: Text(
                  end,
                  maxLines: 2,
                  textAlign: TextAlign.right,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: t.ink,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _JoinPainter extends CustomPainter {
  _JoinPainter({
    required this.n,
    required this.rowH,
    required this.picked,
    required this.color,
    required this.grey,
    required this.ground,
    required this.ink,
  });
  final int n;
  final double rowH;
  final int? picked;
  final Color color, grey, ground, ink;

  @override
  void paint(Canvas c, Size size) {
    final w = size.width;
    final mid = (rowH * n + 18) / 2 - 9;
    final jx = w * .68, ex = w - 12, sx = 12.0;
    double y(int i) => rowH * i + rowH * 0.74;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    // The grey ones first, so the picked line runs on top.
    final order = [
      for (var i = 0; i < n; i++)
        if (picked != null && i != picked) i,
      for (var i = 0; i < n; i++)
        if (picked == null || i == picked) i,
    ];
    for (final i in order) {
      final on = picked == null || i == picked;
      final p = Path()
        ..moveTo(sx, y(i))
        ..lineTo(w * .42, y(i))
        ..cubicTo(w * .56, y(i), w * .56, mid, jx, mid);
      c.drawPath(p, line..color = on ? color : grey);
    }
    c.drawLine(Offset(jx, mid), Offset(ex, mid), line..color = color);
    final dot = Paint()..style = PaintingStyle.fill;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    for (var i = 0; i < n; i++) {
      final on = picked == null || i == picked;
      c.drawCircle(Offset(sx, y(i)), 6.5, dot..color = ground);
      c.drawCircle(Offset(sx, y(i)), 6.5, ring..color = on ? color : grey);
    }
    c.drawCircle(Offset(jx, mid), 5.5, dot..color = ground);
    c.drawCircle(Offset(jx, mid), 5.5, ring..color = color);
    c.drawCircle(Offset(ex, mid), 9, dot..color = ink);
    c.drawCircle(Offset(ex, mid), 3.5, dot..color = ground);
  }

  @override
  bool shouldRepaint(_JoinPainter o) =>
      o.n != n ||
      o.rowH != rowH ||
      o.picked != picked ||
      o.color != color ||
      o.grey != grey;
}

/// The line card's stop rail (UX v2 2C): a 6 px bar in the line's colour down the middle of a row's first
/// [column] px; it starts ([top] false) or ends ([bottom] false) at the row's middle; [dots]: three gaps of the
/// ground on it, for folded stops.
class StopRailPainter extends CustomPainter {
  const StopRailPainter({
    required this.color,
    required this.ground,
    this.top = true,
    this.bottom = true,
    this.dots = false,
  });
  final Color color, ground;
  final bool top, bottom, dots;

  static const column = 30.0, width = 6.0;

  @override
  void paint(Canvas c, Size size) {
    if (!top && !bottom) return;
    final mid = size.height / 2, cx = column / 2;
    c.drawRect(
      Rect.fromLTRB(
        cx - width / 2,
        top ? 0 : mid,
        cx + width / 2,
        bottom ? size.height : mid,
      ),
      Paint()..color = color,
    );
    if (dots) {
      final p = Paint()..color = ground;
      for (final dy in const [-6.0, 0.0, 6.0]) {
        c.drawCircle(Offset(cx, mid + dy), 1.6, p);
      }
    }
  }

  @override
  bool shouldRepaint(StopRailPainter o) =>
      o.color != color ||
      o.ground != ground ||
      o.top != top ||
      o.bottom != bottom ||
      o.dots != dots;
}
