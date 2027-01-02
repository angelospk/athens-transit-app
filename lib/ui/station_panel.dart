// A tapped station on the map. Suburban rail: the next trains live from railway.gov.gr (time, delay,
// platform, the end of the line from the next stop). Metro and tram: the timetable from our backend
// (STASY GTFS), or a note while the backend does not serve it. A metro station lists its exits (OSM, offline:
// name, lift, Google Maps to it). Below, the bus stops near the station.
// Opened from a step of a planned trip (StationSel.fromTrip): what the trip needs first (its line and way, the
// entrance or exit of the step with Google Maps to it), the rest of the station (every train, every exit, the
// bus stops) one tap away.

import 'dart:async';

import 'package:flutter/material.dart';

import '../background/service.dart';
import '../core/athens_time.dart';
import '../core/metro_exits.dart';
import '../core/near_home.dart' show departureClock;
import '../core/models.dart';
import '../core/nearby.dart';
import '../core/rail.dart';
import '../core/rail_live.dart' show sameRailLine;
import '../l10n/l10n.dart';
import 'active_poll.dart';
import 'map_sel.dart';
import 'stop_screen.dart';
import 'theme.dart';
import 'trip_focus.dart' show openWalk;
import 'widgets.dart';

// Infer the GTFS service day from the nearest occurrence of the scheduled
// clock. A few seconds of network jitter must not move midnight to another day.
String railServiceDay(String clock, DateTime estimate) {
  final parts = clock.split(':');
  final hour = int.tryParse(parts.first);
  final minute = parts.length > 1 ? int.tryParse(parts[1]) : null;
  if (hour == null || minute == null) return athensDay(estimate);
  final wall = athensWall(estimate);
  final scheduled = DateTime.utc(wall.year, wall.month, wall.day, hour, minute);
  final days = (wall.difference(scheduled).inSeconds / Duration.secondsPerDay)
      .round();
  return DateTime.utc(
    wall.year,
    wall.month,
    wall.day + days,
  ).toIso8601String().substring(0, 10);
}

class StationPanel extends StatefulWidget {
  const StationPanel({
    super.key,
    required this.sel,
    required this.ix,
    required this.scroll,
  });
  final StationSel sel;
  final TripIndex? ix;
  final ScrollController scroll;

  @override
  State<StationPanel> createState() => _StationPanelState();
}

class _StationPanelState extends State<StationPanel>
    with WidgetsBindingObserver, ActivePollMixin {
  List<RailDeparture>? _trains;
  Suburban? _sub;
  Map<String, dynamic>?
  _metro; // the backend's answer; null: not loaded or not served
  bool _failed = false, _loaded = false;
  Timer? _timer;
  MetroExits? _exits = cachedMetroExits; // the stations' exits (offline asset); null: not read yet
  bool _allExits = false;
  bool _fullStation = false; // opened from a trip: the whole station shown too

  DateTime _boardAt = DateTime.now().toUtc();
  bool _saving = false;

  Widget _bell(
    String key,
    String label,
    DateTime arrival, {
    bool cancelled = false,
  }) {
    final store = Deps.of(context).store;
    if (!store.city.rail) return const SizedBox.shrink();
    final now = DateTime.now().toUtc();
    final armed = AlertService.railNote(store.prefs, key, now);
    final options = [
      for (final m in [1, 3, 5, 10, 15, 30])
        if (arrival.subtract(Duration(minutes: m)).isAfter(now)) m,
    ];
    if (armed == null && (cancelled || options.isEmpty))
      return const SizedBox.shrink();
    final l = context.l10n;
    final station = widget.sel.name;
    return AccessibleToggleIconButton(
      isToggled: armed != null,
      tooltip: armed == null
          ? l.lineAlertTooltip(label, station)
          : l.stopBellOn(label),
      icon: const Icon(Icons.notifications_none),
      selectedIcon: const Icon(Icons.notifications_active),
      onPressed: _saving
          ? null
          : () async {
              final minutes = await showModalBottomSheet<int>(
                context: context,
                useSafeArea: true,
                showDragHandle: true,
                builder: (c) => SafeArea(
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(16),
                    children: [
                      Text(
                        l.alertTitle(station),
                        style: Theme.of(c).textTheme.titleLarge,
                      ),
                      Text('$label · ${_hm(arrival)}'),
                      const SizedBox(height: 16),
                      if (armed != null)
                        FilledButton(
                          key: const ValueKey('cancelRailAlert'),
                          onPressed: () => Navigator.pop(c, 0),
                          child: Text(l.railCancel),
                        )
                      else ...[
                        Text(l.railSnapshot),
                        const SizedBox(height: 12),
                        Text(l.railBefore),
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final m in options)
                              ActionChip(
                                key: ValueKey('railLead$m'),
                                label: Text('$m′'),
                                onPressed: () => Navigator.pop(c, m),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              );
              if (!mounted || minutes == null || _saving) return;
              setState(() => _saving = true);
              final messenger = ScaffoldMessenger.of(context);
              try {
                if (armed != null) {
                  await AlertService.cancelRail(key, armed);
                } else if (!await AlertService.ensurePermissions(
                  context,
                  rail: true,
                )) {
                  messenger.showSnackBar(
                    SnackBar(content: Text(l.commonNoNotificationPermission)),
                  );
                } else {
                  await AlertService.armRail(
                    key,
                    arrival.subtract(Duration(minutes: minutes)),
                    l.alertTitle(station),
                    '$label · ~${_hm(arrival)}',
                  );
                  if (!await AlertService.exactAllowed())
                    messenger.showSnackBar(
                      SnackBar(content: Text(l.railInexact)),
                    );
                }
              } catch (_) {
                messenger.showSnackBar(SnackBar(content: Text(l.railFailure)));
              } finally {
                if (mounted) setState(() => _saving = false);
              }
            },
    );
  }

  void _startTimer() {
    if (!pollActive) return;
    _timer ??= Timer.periodic(const Duration(seconds: 30), (_) {
      if (pollActive) _load();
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
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _load();
      if (_exits == null && widget.sel.railId == null) {
        loadMetroExits().then((e) {
          if (mounted) setState(() => _exits = e);
        });
      }
    }
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final api = Deps.of(context).api;
    final id = widget.sel.railId;
    var failed = false;
    try {
      if (id != null) {
        _sub ??= await api.suburban();
        _trains = await api.railDepartures(id);
      } else {
        _metro = await api.stasyDepartures(widget.sel.name);
        _boardAt = DateTime.now().toUtc();
      }
    } catch (_) {
      failed = true; // the last good list stays
    }
    if (!mounted) return;
    setState(() {
      _failed = failed && _trains == null && _metro == null;
      _loaded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final sel = widget.sel;
    final rail = sel.railId != null;
    final ix = widget.ix;
    final trip = sel.fromTrip && !_fullStation; // only what the trip needs here
    final stops = ix == null || trip
        ? const <NearbyStop>[]
        : nearbyPlatforms(ix, sel.at, radiusM: 400, max: 4);
    return ListView(
      controller: widget.scroll,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        const SheetHandle(),
        Row(
          children: [
            const BackSel(),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    rail
                        ? context.l10n.stationRail
                        : context.l10n.stationMetroTram,
                    style: TextStyle(
                      fontSize: 13,
                      color: t.muted,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  SectionHeading(
                    titleCase(sel.name),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const CloseSel(),
          ],
        ),
        if (sel.lines.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 8),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final l in sel.lines)
                  Chip(
                    label: Text(rail ? (_sub?.corridors[l]?.name ?? l) : l),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ),
        if (sel.fromTrip) _tripBanner(t),
        if (!trip)
          StopPlannerActions(name: sel.name, at: sel.at, lines: sel.lines),
        if (!_loaded)
          Padding(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: LiveStatus.loading(label: context.l10n.lineLoading),
            ),
          ),
        if (_loaded && _failed) _note(t, context.l10n.stationDeparturesFailed),
        if (_loaded && !_failed)
          ...(rail ? _trainRows(t, trip: trip) : _metroRows(t, trip: trip)),
        if (!rail && !trip) ..._exitRows(t),
        if (stops.isNotEmpty) ...[
          const SizedBox(height: 12),
          SectionHeading(
            context.l10n.stationBusStopsNear,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: t.muted,
            ),
          ),
          for (final s in stops)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: const Icon(Icons.directions_bus_outlined),
              title: Text(titleCase(s.name)),
              subtitle: Text(
                context.l10n.mapStopDistLines(
                  s.distM.round(),
                  s.lines.take(8).join(', '),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => mapSel.value = StopSel(
                StopRef(
                  name: s.name,
                  lat: s.lat,
                  lon: s.lon,
                  lines: linesAt(ix!, s.name, s.lat, s.lon, stopId: s.stopId),
                  stopId: s.stopId,
                ),
              ),
            ),
        ],
      ],
    );
  }

  // From a trip: the trip's line and way here, the entrance or exit of its step (Google Maps walking to it), and
  // the switch to the whole station.
  Widget _tripBanner(Tones t) {
    final sel = widget.sel;
    final l = context.l10n;
    final rail = sel.railId != null;
    final line = sel.focusLine == null
        ? null
        : rail
        ? (_sub?.corridors[sel.focusLine]?.name ?? sel.focusLine!)
        : sel.focusLine!;
    final title = line == null
        ? l.stationTripTitle
        : sel.focusToward == null || sel.focusToward!.isEmpty
        ? l.stationTripLine(line)
        : l.stationTripLineToward(line, titleCase(sel.focusToward!));
    return Container(
      key: const ValueKey('stationTripBanner'),
      margin: const EdgeInsets.only(top: 4, bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 4),
      decoration: BoxDecoration(
        color: t.accentSoft,
        borderRadius: BorderRadius.circular(Ds.rMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.route, size: 18, color: t.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: t.ink,
                  ),
                ),
              ),
            ],
          ),
          if (sel.focusExit case final exit?)
            Row(
              key: const ValueKey('stationTripExit'),
              children: [
                Icon(Icons.exit_to_app, size: 18, color: t.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l.stationTripGate(exit),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, color: t.ink),
                  ),
                ),
                if (sel.focusExitAt case final at?)
                  IconButton(
                    key: const ValueKey('stationTripExitWalk'),
                    tooltip: l.routeWalkMapsTip,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.directions_walk),
                    onPressed: () => openWalk(at),
                  ),
              ],
            )
          else
            const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const ValueKey('stationTripShowAll'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 4),
              ),
              onPressed: () => setState(() => _fullStation = !_fullStation),
              child: Text(
                _fullStation ? l.stationTripShowLess : l.stationTripShowAll,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // The station's named exits: four, «Όλες (N)» for the rest; a lift's icon; Google Maps walking to each.
  List<Widget> _exitRows(Tones t) {
    final sel = widget.sel;
    if (sel.lines.isNotEmpty && sel.lines.every((l) => l.startsWith('T')))
      return const []; // a tram stop
    final all =
        _exits?.namedExitsOf(sel.name, at: sel.at) ?? const <MetroExit>[];
    if (all.isEmpty) return const [];
    final l = context.l10n;
    final shown = _allExits || all.length <= 4 ? all : all.take(4).toList();
    return [
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: SectionHeading(
              l.stationExits,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: t.muted,
              ),
            ),
          ),
          if (all.length > 4)
            TextButton(
              key: const ValueKey('stationExitsAll'),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              onPressed: () => setState(() => _allExits = !_allExits),
              child: Text(
                _allExits ? l.stationExitsFewer : l.stationExitsAll(all.length),
              ),
            ),
        ],
      ),
      for (final e in shown)
        ListTile(
          key: ValueKey('stationExit:${e.name}'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: Icon(Icons.exit_to_app, color: t.muted),
          title: Text(e.name!, maxLines: 2, overflow: TextOverflow.ellipsis),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (e.wheelchair)
                Tooltip(
                  message: l.stationExitElevator,
                  child: Icon(Icons.accessible, size: 20, color: t.muted),
                ),
              IconButton(
                tooltip: l.routeWalkMapsTip,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.directions_walk),
                onPressed: () => openWalk(e.at),
              ),
            ],
          ),
        ),
    ];
  }

  Widget _note(Tones t, String s) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: LiveStatus.text(s, style: TextStyle(color: t.muted)),
  );

  // The next trains: expected time (the timetable's crossed out when late), the end of the line, platform.
  List<Widget> _trainRows(Tones t, {bool trip = false}) {
    final now = DateTime.now().toUtc();
    final all = (_trains ?? const <RailDeparture>[])
        .where(
          (d) =>
              d.status != 'completed' &&
              d.expected.isAfter(now.subtract(const Duration(minutes: 1))),
        )
        .toList();
    if (all.isEmpty) return [_note(t, context.l10n.stationNoTrain)];
    final sub = _sub;
    final list = trip ? _tripTrains(sub, all) : all;
    return [
      for (final d in list)
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: t.rule)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                SizedBox(
                  width: 64,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _hm(d.expected),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: d.cancelled
                              ? t.muted
                              : ((d.delayMin ?? 0) >= 3 ? t.late : null),
                          decoration: d.cancelled
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      if ((d.delayMin ?? 0) > 0 && !d.cancelled)
                        Text(
                          _hm(d.scheduled),
                          style: TextStyle(
                            fontSize: 12,
                            color: t.muted,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _towards(sub, d),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (d.cancelled)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Row(
                            children: [
                              const CancelledChip(),
                              if (d.train.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    context.l10n.stationTrain(d.train),
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: t.muted,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        )
                      else
                        Text(
                          [
                            if (d.train.isNotEmpty)
                              context.l10n.stationTrain(d.train),
                            if ((d.delayMin ?? 0) > 0)
                              context.l10n.stationDelay(d.delayMin!)
                            else
                              context.l10n.commonOnTime,
                          ].join(' · '),
                          style: TextStyle(
                            fontSize: 13,
                            color: (d.delayMin ?? 0) >= 3 ? t.late : t.muted,
                          ),
                        ),
                    ],
                  ),
                ),
                if (d.platform != null && d.platform!.isNotEmpty)
                  Column(
                    children: [
                      Text(
                        context.l10n.stationLine,
                        style: TextStyle(fontSize: 11, color: t.muted),
                      ),
                      Text(
                        d.platform!,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                _bell(
                  '${widget.sel.railId}|${d.train}|${d.scheduled.toIso8601String()}',
                  '${d.train} ${_towards(sub, d)}',
                  d.expected,
                  cancelled: d.cancelled,
                ),
              ],
            ),
          ),
        ),
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          context.l10n.stationRailNote,
          style: TextStyle(fontSize: 12, color: t.muted),
        ),
      ),
    ];
  }

  // From a trip: the trains of its way (their line's end is the ride's), else those of its corridor, else all:
  // never an empty board while trains run.
  List<RailDeparture> _tripTrains(Suburban? sub, List<RailDeparture> all) {
    final sel = widget.sel;
    if (sub == null) return all;
    final id = sel.railId!;
    final toward = sel.focusToward;
    if (toward != null && toward.isNotEmpty) {
      final way = [
        for (final d in all)
          if (sub.towards(id, d.next).any((e) => fold(e) == fold(toward))) d,
      ];
      if (way.isNotEmpty) return way;
    }
    final c = sub.corridors[sel.focusLine];
    if (c != null) {
      final on = [
        for (final d in all)
          if (c.stations.contains(sub.byName(d.next)?.id)) d,
      ];
      if (on.isNotEmpty) return on;
    }
    return all;
  }

  String _towards(Suburban? sub, RailDeparture d) {
    final ends = sub?.towards(widget.sel.railId!, d.next) ?? const <String>{};
    return ends.isNotEmpty
        ? context.l10n.stationToward(ends.map(titleCase).join(' / '))
        : context.l10n.stationNextStop(titleCase(d.next));
  }

  // Metro/tram: the backend's timetable rows (line, headsign, minutes), or why there are none.
  List<Widget> _metroRows(Tones t, {bool trip = false}) {
    final j = _metro;
    if (j == null) return [_note(t, context.l10n.stationNoMetroTimes)];
    final lines = widget.sel.lines;
    final all = [
      for (final d in j['departures'] as List? ?? const [])
        if (d is Map<String, dynamic> &&
            (lines.isEmpty ||
                lines.any((l) => sameRailLine('${d['line'] ?? ''}', l))))
          d,
    ];
    if (all.isEmpty) return [_note(t, context.l10n.stationNoDeparture)];
    final deps = trip ? _tripDepartures(all) : all;
    return [
      for (final d in deps)
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: t.rule)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                _departureBadge(
                  t,
                  '${d['line'] ?? ''}',
                  d['route_color'] as String?,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    context.l10n.stationToward(
                      titleCase('${d['headsign'] ?? ''}'),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15),
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    // An hour or more away (the morning's first train): the clock alone, not 250′ (#7).
                    if (departureClock(
                          ((d['in_s'] as num?) ?? 0).toInt(),
                          d['t'] as String?,
                        )
                        case final far?)
                      Text(
                        far,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    else ...[
                      Text(
                        mins(((d['in_s'] as num?) ?? 0).toInt()),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        gtfsClock('${d['t'] ?? ''}'),
                        style: TextStyle(fontSize: 12, color: t.muted),
                      ),
                    ],
                  ],
                ),
                if (d['in_s'] case final num seconds)
                  _bell(
                    '${widget.sel.name}|${d['line']}|${d['headsign']}|${d['t']}|${railServiceDay('${d['t']}', _boardAt.add(Duration(seconds: seconds.toInt())))}',
                    "${d['line']} ${titleCase('${d['headsign'] ?? ''}')}",
                    _boardAt.add(Duration(seconds: seconds.toInt())),
                  ),
              ],
            ),
          ),
        ),
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          j['indicative'] == true
              ? context.l10n.stationIndicative
              : context.l10n.stationSchedule,
          style: TextStyle(fontSize: 12, color: t.muted),
        ),
      ),
    ];
  }

  // From a trip: the departures of its line and way, else of its line, else all: never empty while trains run.
  List<Map<String, dynamic>> _tripDepartures(List<Map<String, dynamic>> all) {
    final line = widget.sel.focusLine, toward = widget.sel.focusToward;
    if (line == null || line.isEmpty) return all;
    final on = [
      for (final d in all)
        if (sameRailLine('${d['line'] ?? ''}', line)) d,
    ];
    if (on.isEmpty) return all;
    if (toward != null && toward.isNotEmpty) {
      final way = [
        for (final d in on)
          if (fold('${d['headsign'] ?? ''}') == fold(toward)) d,
      ];
      if (way.isNotEmpty) return way;
    }
    return on;
  }

  String _hm(DateTime utc) {
    final w = athensWall(utc);
    return '${w.hour.toString().padLeft(2, '0')}:${w.minute.toString().padLeft(2, '0')}';
  }

  Widget _departureBadge(Tones t, String line, String? routeColor) {
    final bg = _color(routeColor) ?? t.ink;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        line,
        style: TextStyle(
          color: contrastForeground(bg),
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Color? _color(String? hex) {
    if (hex == null || hex.isEmpty) return null;
    final v = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
    return v == null ? null : Color(0xFF000000 | v);
  }
}
