// Screen 2 · Στάση: arrivals at one stop, the user's starred lines first, one number (the minutes) a row. It is the
// content of the map's sheet: a bus opens in the same sheet.

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../background/service.dart' show AlertService;
import '../core/alerts.dart';
import '../core/city.dart';
import '../core/eta.dart';
import '../core/geo.dart';
import '../core/models.dart' show LineStatic;
import '../core/names.dart' show displayStopName;
import '../core/nearby.dart';
import '../core/rules.dart';
import '../core/stop_arrivals.dart';
import '../data/api.dart' show ServerStopBoard;
import '../data/stop_board.dart';
import '../data/stopfix_store.dart';
import '../data/store.dart';
import '../l10n/l10n.dart';
import 'active_poll.dart';
import 'alert_sheet.dart';
import 'lines_picker.dart';
import 'theme.dart';
import 'map_sel.dart';
import 'stopfix_bar.dart';
import 'stop_arrival_summary.dart' show StopCode, StopLineLinks;
import 'widgets.dart';

class StopRef {
  const StopRef({
    required this.name,
    required this.lat,
    required this.lon,
    required this.lines,
    this.stopId,
  });
  final String name;
  final double lat, lon;
  final List<String> lines; // every line that stops here
  final String? stopId; // the platform's GTFS id, when known
}

String _stopNameForLocale(BuildContext context, String name) =>
    displayStopName(name, english: context.l10n.localeName == 'en');

class StopPanel extends StatefulWidget {
  const StopPanel({super.key, required this.stop, required this.scroll});
  final StopRef stop;
  final ScrollController scroll;

  @override
  State<StopPanel> createState() => _StopPanelState();
}

/// Trip actions shared by the bus, station and municipal stop cards.
class StopPlannerActions extends StatelessWidget {
  const StopPlannerActions({
    super.key,
    required this.name,
    required this.at,
    required this.lines,
  });

  final String name;
  final Pt at;
  final List<String> lines;

  void _plan({required bool from}) {
    final end = (label: titleCase(name), pts: [at]);
    mapSel.value = null;
    showPlanner(
      from: from ? end : null,
      to: from ? null : end,
      stopLines: {end: lines},
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!Deps.of(context).store.city.plan) return const SizedBox.shrink();
    return Wrap(
      spacing: 8,
      children: [
        TextButton.icon(
          onPressed: () => _plan(from: false),
          icon: const Icon(Icons.directions_outlined, size: 18),
          label: Text(context.l10n.stopPlanTo),
        ),
        TextButton.icon(
          onPressed: () => _plan(from: true),
          icon: const Icon(Icons.trip_origin, size: 18),
          label: Text(context.l10n.stopPlanFrom),
        ),
      ],
    );
  }
}

/// The timetable bell's note (a city whose buses send no position): asks for the notification permission,
/// then sets one note at [utc]. False: no permission. Tests put a fake here (the platform plugins are absent).
@visibleForTesting
Future<bool> Function(
  BuildContext context,
  DateTime utc,
  String title,
  String body,
)
setTimetableNote = _setNote;

Future<bool> _setNote(
  BuildContext context,
  DateTime utc,
  String title,
  String body,
) async {
  if (!await AlertService.ensurePermissions(context)) return false;
  await AlertService.noteAt(utc, title, body);
  return true;
}

/// Planned rows shown before «Περισσότερα»: a busy stop never grows long.
const plannedCap = 4;

class _StopPanelState extends State<StopPanel>
    with WidgetsBindingObserver, ActivePollMixin {
  bool all = false;
  bool _allPlanned = false;
  Timer? _timer;
  Timer? _tickTimer;
  StopBoard? _board;
  StopBoard? _loadingBoard;
  ({String name, double lat, double lon, int m, String? stopId})? _across;
  Timer? _boardTimer;
  int _boardQuick = 0;
  bool _loadError = false;
  List<ServiceAlert> _alerts = const [];
  String? _alertsCity;

  StopRef get s => widget.stop;

  void _startTimer() {
    if (!pollActive) return;
    _timer ??= Timer.periodic(const Duration(seconds: 30), (_) {
      if (pollActive) _load();
    });
    _tickTimer ??= Timer.periodic(const Duration(seconds: 15), (_) {
      final board = _board;
      if (mounted &&
          pollActive &&
          board != null &&
          (board.offline || board.server?.fromCache == true)) {
        setState(() {});
      }
    });
  }

  @override
  void onPollPause() {
    _timer?.cancel();
    _timer = null;
    _tickTimer?.cancel();
    _tickTimer = null;
    _boardTimer?.cancel();
    _boardTimer = null;
  }

  @override
  void onPollResume() {
    _startTimer();
    if (_board != null) _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!identical(_board?.hub, Deps.of(context).live)) _syncBoard();
    _startTimer();
  }

  void _syncBoard() {
    final d = Deps.of(context);
    final hub = d.live;
    _across = null;
    _boardTimer?.cancel();
    _boardTimer = null;
    _boardQuick = 0;
    _board = StopBoard(
      hub,
      name: s.name,
      lat: s.lat,
      lon: s.lon,
      selected: s.lines,
      stopId: s.stopId,
      knownLines: s.lines,
    );
    _loadAlerts(d);
    _load();
  }

  // Service updates at this stop: Athens only (the rail cities), and never a screen error.
  Future<void> _loadAlerts(Deps d) async {
    if (!d.store.city.rail) {
      _alerts = const [];
      _alertsCity = null;
      return;
    }
    final city = d.store.city.id;
    _alertsCity = city;
    try {
      final data = await d.api.alerts();
      if (!mounted || _alertsCity != city) return;
      setState(() => _alerts = data.alerts);
    } catch (_) {
      /* no service updates: the stop board still works */
    }
  }

  // The backend's stop board: every 20 s, or again in 2 s while warming/refreshing, at most 3 quick retries
  // in a row. The local arrivals stay the fallback when the board is unavailable.
  void _armBoardPoll(StopBoard board, ServerStopBoard? b) {
    if (_boardTimer != null ||
        !mounted ||
        !pollActive ||
        !identical(_board, board))
      return;
    final int wait;
    if (b?.pending == true && _boardQuick < 3) {
      _boardQuick++;
      wait = 2;
    } else {
      _boardQuick = 0;
      wait = 20;
    }
    _boardTimer = Timer(Duration(seconds: wait), () {
      _boardTimer = null;
      _pollBoard(board);
    });
  }

  Future<void> _pollBoard(StopBoard board) async {
    if (!mounted || !identical(_board, board)) return;
    final id = board.resolvedStopId ?? board.stopId;
    if (id == null) return;
    final d = Deps.of(context);
    final b = await d.api.stopBoard(id);
    if (!mounted || !identical(_board, board)) return;
    if (board.server != b) setState(() => board.server = b);
    _armBoardPoll(board, b);
  }

  Future<void> _load() async {
    final board = _board!;
    if (identical(_loadingBoard, board)) return;
    _loadingBoard = board;
    if (_loadError && mounted) setState(() => _loadError = false);
    var hadIndex = board.index != null;
    try {
      await board.load(
        onUpdate: () {
          if (!mounted || !identical(_board, board)) return;
          setState(() {
            if (board.index case final ix? when !hadIndex) {
              _across = acrossStop(
                ix,
                board.name,
                board.lat,
                board.lon,
                stopId: board.stopId,
              );
              hadIndex = true;
            }
          });
        },
      );
      if (mounted && identical(_board, board)) {
        final bool failed;
        if (!board.offline) {
          failed = false;
        } else {
          final arrivals = board.displayArrivals;
          failed = arrivals.isEmpty && board.plannedAfter(arrivals).isEmpty;
        }
        if (failed != _loadError) setState(() => _loadError = failed);
      }
    } catch (_) {
      if (mounted && identical(_board, board))
        setState(() => _loadError = true);
    } finally {
      if (identical(_loadingBoard, board)) _loadingBoard = null;
    }
    _armBoardPoll(board, board.server);
  }

  // The timetable bell (a city whose buses send no position): a note 5′ before the run is due here, from the
  // timetable, never live. Under 6′ away, a minute from now; a run about to pass needs none.
  Future<void> _remindPlanned(_Planned p) async {
    final tx = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final eta = p.etas.first;
    if (eta <= 60) {
      messenger.showSnackBar(
        SnackBar(content: Text(tx.stopPlannedNoteNow(p.line))),
      );
      return;
    }
    final now = DateTime.now().toUtc();
    final fireIn = eta - 300 >= 60 ? eta - 300 : 60;
    final at = clockIn(eta);
    final ok = await setTimetableNote(
      context,
      now.add(Duration(seconds: fireIn)),
      tx.stopPlannedNoteTitle(p.line, titleCase(p.head)),
      tx.stopPlannedNoteBody(
        titleCase(s.name),
        ((eta - fireIn) / 60).round(),
        at,
      ),
    );
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? tx.stopPlannedNoteSet(clockIn(fireIn), p.line, at)
              : tx.commonNoNotificationPermission,
        ),
      ),
    );
  }

  @override
  void didUpdateWidget(StopPanel old) {
    super.didUpdateWidget(old);
    if (old.stop != s) {
      all = false;
      _allPlanned = false;
      _syncBoard();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _tickTimer?.cancel();
    _boardTimer?.cancel();
    super.dispose();
  }

  // The row's bell: outlined with no alert for its line at this stop, filled with one. It opens the alert sheet
  // of this arrival (as the line card's stop box does).
  Widget _bell(BuildContext context, StopRef s, Arrival a) {
    final d = Deps.of(context);
    final on = hasAlert(
      d.store.rules,
      a.line,
      s.name,
      d.live.nowS,
      city: d.store.city.id,
    );
    return IconButton(
      isSelected: on,
      tooltip: on
          ? context.l10n.stopBellOn(a.line)
          : context.l10n.stopBellOff(a.line),
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      icon: Icon(
        on ? Icons.notifications_active : Icons.notifications_outlined,
        size: 22,
        color: on ? context.tones.ink : context.tones.muted,
      ),
      onPressed: () => showAlertSheet(context, stop: s, arrival: a),
    );
  }

  // A planned or quiet line: same bell, but the sheet watches for the next run (no live arrival yet).
  Widget _lineBell(BuildContext context, StopRef s, String line) {
    final d = Deps.of(context);
    final tx = context.l10n;
    final on = hasAlert(
      d.store.rules,
      line,
      s.name,
      d.live.nowS,
      city: d.store.city.id,
    );
    return IconButton(
      key: ValueKey('stop-line-bell-$line'),
      isSelected: on,
      tooltip: on ? tx.stopBellOn(line) : tx.stopBellOff(line),
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      icon: Icon(
        on ? Icons.notifications_active : Icons.notifications_none,
        size: 22,
        color: on ? context.tones.ink : context.tones.muted,
      ),
      onPressed: () => showLineAlertSheet(context, stop: s, line: line),
    );
  }

  // The stop's own bell in the header: choose any line here and watch for its next run.
  Widget _stopBell(BuildContext context, StopRef s, List<String> lines) {
    final d = Deps.of(context);
    final on = lines.any(
      (line) => hasAlert(
        d.store.rules,
        line,
        s.name,
        d.live.nowS,
        city: d.store.city.id,
      ),
    );
    return IconButton(
      key: const ValueKey('stop-header-bell'),
      tooltip: context.l10n.localeName == 'en'
          ? 'Alert for a line here'
          : 'Ειδοποίηση για γραμμή εδώ',
      isSelected: on,
      visualDensity: VisualDensity.compact,
      icon: Icon(
        on ? Icons.notifications : Icons.notifications_none,
        size: 22,
        color: on ? context.tones.ink : context.tones.muted,
      ),
      onPressed: () => _openStopAlert(context, s, lines),
    );
  }

  Future<void> _openStopAlert(
    BuildContext context,
    StopRef stop,
    List<String> lines,
  ) async {
    final list = lines.where((l) => l.trim().isNotEmpty).toList();
    if (list.isEmpty) return;
    var line = list.first;
    if (list.length > 1) {
      final picked = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (c) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final l in list)
                ListTile(
                  leading: const Icon(Icons.notifications_none),
                  title: Text(
                    l,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  onTap: () => Navigator.pop(c, l),
                ),
            ],
          ),
        ),
      );
      if (picked == null) return;
      line = picked;
    }
    if (!context.mounted) return;
    await showLineAlertSheet(context, stop: stop, line: line);
  }

  Widget _alertTag(BuildContext context, AlertImpact impact) {
    final t = context.tones;
    final l = context.l10n;
    final (label, bg, fg) = switch (impact) {
      AlertImpact.strike => (l.alertsImpactStrike, t.problemBg, t.problemFg),
      AlertImpact.stopSkipped => (l.alertsImpactStopSkipped, t.surface, t.late),
      AlertImpact.diversion => (l.alertsImpactDiversion, t.surface, t.late),
      AlertImpact.general => (l.alertsImpactGeneral, t.surface, t.muted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Ds.rPill),
        border: Border.all(color: fg),
      ),
      child: Text(label, style: Ds.note.copyWith(color: fg, fontSize: 11)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = Deps.of(context);
    final t = context.tones;
    final tx = context.l10n;
    final board = _board!;
    return ListenableBuilder(
      listenable: Listenable.merge([
        d.store,
        d.live.listenableForLines(board.lines),
        d.api.net,
      ]),
      builder: (context, _) {
        final ix = board.index, id = board.resolvedStopId;
        final stop = StopRef(
          name: s.name,
          lat: s.lat,
          lon: s.lon,
          lines: board.lines,
          stopId: id,
        );
        final fav = d.store.favNear(s.name, s.lat, s.lon, stopId: id);
        final k = ix == null
            ? null
            : stopIndexAt(ix, s.name, s.lat, s.lon, stopId: id);
        final toward = k == null ? null : towardOf(ix!, k);
        final fix =
            k == null ||
                d.store.city != City.athens ||
                k >= ix!.ids.length ||
                ix.ids[k].isEmpty
            ? null
            : StopFix(
                id: ix.ids[k],
                name: s.name,
                from: (ix.s[k].$2, ix.s[k].$3),
                at: (ix.s[k].$2, ix.s[k].$3),
              );
        final arrivals = board.displayArrivals;
        final groups = groupArrivals(arrivals);
        final rows = stopRows(groups, d.store.myLines.toSet(), all: all);
        final missed = <MissedStop>[];
        final planned = board.plannedAfter(arrivals, missed: missed);
        final quiet = board.lines
            .where(
              (line) =>
                  !groups.any((g) => g.$1.line == line) &&
                  !planned.any((p) => p.line == line),
            )
            .toList();
        final timetable = d.store.city.service == Service.timetable;
        final shownPlanned = _allPlanned
            ? planned
            : planned.take(plannedCap).toList();
        final nowS = d.live.nowS;
        final boardState = stopBoardState(
          offline: !d.api.net.value || board.offline,
          failed: _loadError,
          loading:
              board.server?.warming == true ||
              (board.server?.refreshing == true && groups.isEmpty) ||
              (!board.loaded && groups.isEmpty && planned.isEmpty),
          first: [for (final g in groups) g.$1],
          scheduled: planned.isNotEmpty || timetable,
          gps: !d.store.city.citybus,
          cached: board.server?.fromCache == true,
          nowS: nowS,
        );
        final stopAlerts = alertsForStop(_alerts, id, board.lines, nowS);
        bool isStale(Arrival a) =>
            a.estimate ||
            !d.api.net.value ||
            // The server's range is already wider for an older fix.
            (a.lowS == null &&
                a.positionAt > 0 &&
                nowS - a.positionAt > freshGpsAgeS);
        Widget row((Arrival, List<Arrival>) g) => DecoratedBox(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: t.rule)),
          ),
          child: ArrivalRow(
            first: g.$1,
            then: g.$2,
            estimate: isStale(g.$1),
            range: true,
            minutesOnly: true, // one time per row; delay, stops away and the next buses are on the bus card
            gpsAgeS: (!d.store.city.citybus && g.$1.positionAt > 0)
                ? max(0, nowS - g.$1.positionAt)
                : null,
            onTap: () =>
                mapSel.value = BusSel(g.$1.line, g.$1.vehicleId, stop: stop),
            trailing: d.store.city.alerts
                ? _bell(context, s, g.$1)
                : null, // stop alerts: every city with live buses
          ),
        );
        Widget head(String x) => Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 2),
          child: SectionHeading(
            x,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: t.muted,
            ),
          ),
        );
        final dataAt = board.dataAt;
        final freshLabel = switch (boardState) {
          StopBoardState.live => tx.stopBoardLive,
          StopBoardState.estimate => tx.stopBoardEstimate,
          StopBoardState.timetable => tx.stopBoardTimetable,
          StopBoardState.offline => tx.stopBoardOffline,
          StopBoardState.failed => tx.stopBoardFailed,
          StopBoardState.loading => tx.stopBoardLoading,
          StopBoardState.empty => tx.stopBoardEmpty,
        };
        final freshTime = dataAt == null
            ? null
            : boardState == StopBoardState.live
            ? clockAt(dataAt)
            : tx.stopBoardFrom(dataClock(dataAt, nowS));
        Widget fresh() => Padding(
          key: const ValueKey('stopBoardFresh'),
          padding: const EdgeInsets.only(top: 8, bottom: 2),
          child: LiveStatus(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    freshLabel,
                    style: Ds.meta.copyWith(
                      fontWeight: FontWeight.w700,
                      color: boardState == StopBoardState.live
                          ? t.onTime
                          : boardState == StopBoardState.offline ||
                                boardState == StopBoardState.failed
                          ? t.late
                          : t.ink,
                    ),
                  ),
                ),
                if (freshTime != null)
                  Expanded(
                    child: Text(
                      ' · $freshTime',
                      overflow: TextOverflow.ellipsis,
                      style: Ds.meta.copyWith(color: t.muted),
                    ),
                  ),
              ],
            ),
          ),
        );
        return ListView(
          controller: widget.scroll,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            const SheetHandle(),
            // Single compact header row matching StationPanel: back, name, star, close.
            Row(
              children: [
                const BackSel(),
                const SizedBox(width: 4),
                Expanded(
                  child: SectionHeading(
                    _stopNameForLocale(context, s.name),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                if (d.store.city.alerts && board.lines.isNotEmpty)
                  _stopBell(context, stop, board.lines),
                IconButton.filledTonal(
                  tooltip: fav == null ? tx.stopSave : tx.stopSaved,
                  isSelected: fav != null,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.star_outline),
                  selectedIcon: const Icon(Icons.star),
                  onPressed: () => fav == null
                      ? _save(context, stop)
                      : d.store.removeFav(fav),
                ),
                const CloseSel(),
              ],
            ),
            StopPlannerActions(
              name: stop.name,
              at: (stop.lat, stop.lon),
              lines: stop.lines,
            ),
            for (final a in stopAlerts)
              Padding(
                key: ValueKey('stop-alert-${a.id}'),
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _alertTag(context, a.impact),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        a.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Ds.meta.copyWith(
                          color: t.ink,
                          fontSize: 13,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            // Home/work and which way the buses leave here (as the web); no line count (UX v2, 3A).
            if ([
                  if (fav?.place == Place.home) tx.commonHome,
                  if (fav?.place == Place.work) tx.commonWork,
                ]
                case final words when words.isNotEmpty || toward != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(
                  children: [
                    if (words.isNotEmpty)
                      Text(
                        words.join(' · ') + (toward != null ? ' · ' : ''),
                        style: TextStyle(fontSize: 13, color: t.muted),
                      ),
                    if (toward != null)
                      Flexible(child: TowardRow(toward, maxLines: 2)),
                  ],
                ),
              ),
            // The stop across the road: a quiet link of its own row, so it never squeezes the name or «προς …»
            // (UX v2, 3A).
            if (_across case final a?)
              Align(
                alignment: Alignment.centerLeft,
                child: AccessibleTap(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => mapSel.value = StopSel(
                    StopRef(
                      name: a.name,
                      lat: a.lat,
                      lon: a.lon,
                      lines: linesAt(
                        ix!,
                        a.name,
                        a.lat,
                        a.lon,
                        stopId: a.stopId,
                      ),
                      stopId: a.stopId,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.swap_horiz,
                          size: 16,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            tx.stopAcross(a.m),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            // A citybus.gr city whose buses send few or no positions (app#61): said before the times, so a
            // timetable row is never read as a live bus.
            if (serviceNote(d.store.city, tx) case final note?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline, size: 16, color: t.muted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        note,
                        style: TextStyle(fontSize: 12.5, color: t.muted),
                      ),
                    ),
                  ],
                ),
              ),
            fresh(),
            const SizedBox(height: 4),
            // After a backend restart a line has no poll yet: its buses may still come.
            if (groups.isEmpty &&
                board.server?.warming == true &&
                d.api.net.value &&
                !d.live.isOffline)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tx.stopArrivalsLoading,
                      style: TextStyle(fontSize: 13, color: t.muted),
                    ),
                    const SizedBox(height: 8),
                    SkeletonBoard(rows: 3, label: tx.stopArrivalsLoading),
                  ],
                ),
              )
            // Initial load: smooth skeleton matching arrival board rows.
            else if (groups.isEmpty &&
                planned.isEmpty &&
                !timetable &&
                !board.loaded &&
                !_loadError)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: SkeletonBoard(rows: 3, label: tx.stopArrivalsLoading),
              )
            // Load failure or offline with no cached rows: explicit Retry action.
            else if (groups.isEmpty &&
                planned.isEmpty &&
                !timetable &&
                (_loadError || (board.offline && !d.api.net.value)))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      d.api.net.value
                          ? tx.stopLoadError
                          : tx.stopArrivalsUnknown,
                      style: TextStyle(color: t.muted),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      key: const ValueKey('stop-retry'),
                      onPressed: _load,
                      icon: const Icon(Icons.refresh, size: 18),
                      label: Text(tx.commonRetry),
                    ),
                  ],
                ),
              )
            // A city whose buses send no position (app#61): no «no GPS bus» lines, the service note says it.
            else if (groups.isEmpty && planned.isEmpty && !timetable)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  board.hasLiveCoverage ? tx.stopNoBus : tx.stopArrivalsUnknown,
                  style: TextStyle(color: t.muted),
                ),
              ),
            if (rows.mine.isNotEmpty) ...[
              head(tx.stopYourLines),
              for (final g in rows.mine) row(g),
              if (rows.others.isNotEmpty) head(tx.stopAlsoHere),
            ],
            for (final g in rows.others) row(g),
            if (rows.hidden > 0)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setState(() => all = true),
                  child: Text(tx.stopAllLines(rows.hidden)),
                ),
              ),
            if (missed.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 4),
                child: SectionHeading(
                  tx.stopMissed,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: t.late,
                  ),
                ),
              ),
              for (final m in missed)
                Row(
                  children: [
                    LineBadge(m.line),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        tx.stopMissedRun(
                          titleCase(headsignTo(m.headsign).to),
                          m.t,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, color: t.muted),
                      ),
                    ),
                    if (d.store.city.plan)
                      TextButton(
                        onPressed: () => showPlanner(
                          from: (label: s.name, pts: [(s.lat, s.lon)]),
                          to: m.end,
                        ),
                        child: Text(tx.stopOtherOption),
                      ),
                  ],
                ),
            ],
            if (planned.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 4),
                child: SectionHeading(
                  (timetable || !board.hasLiveCoverage)
                      ? tx.stopPlannedTimetable
                      : tx.stopPlanned,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: t.muted,
                  ),
                ),
              ),
              // One row per line and place: the next run's minutes and clock, the ones after it muted under it.
              for (final p in shownPlanned)
                AccessibleTap(
                  onTap: () => mapSel.value = LineSel(p.line, stop: stop),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        LineBadge(p.line),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            '→ ${titleCase(p.head)}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 14, color: t.muted),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                EtaChip(
                                  '~${mins(p.etas.first)}',
                                  tier: EtaTier.estimate,
                                ),
                                const SizedBox(width: 6),
                                EtaChip(
                                  clockIn(p.etas.first),
                                  tier: EtaTier.scheduled,
                                ),
                              ],
                            ),
                            if (p.etas.length > 1)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  tx.widgetsThen(
                                    p.etas
                                        .skip(1)
                                        .take(2)
                                        .map((e) => '~${mins(e)}')
                                        .join(', '),
                                  ),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: t.muted,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (d.store.city.alerts)
                          _lineBell(context, stop, p.line)
                        else if (timetable)
                          IconButton(
                            tooltip: tx.stopPlannedBell(p.line),
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 44,
                              minHeight: 44,
                            ),
                            icon: Icon(
                              Icons.notifications_outlined,
                              size: 22,
                              color: t.muted,
                            ),
                            onPressed: () => _remindPlanned(p),
                          ),
                      ],
                    ),
                  ),
                ),
              if (planned.length > shownPlanned.length)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => setState(() => _allPlanned = true),
                    child: Text(
                      tx.stopPlannedMore(planned.length - shownPlanned.length),
                    ),
                  ),
                ),
              Text(
                tx.stopPlannedNote,
                style: TextStyle(fontSize: 12, color: t.muted),
              ),
            ],
            if (quiet.isNotEmpty)
              d.store.city.alerts
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          for (final line in quiet)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                LineButton(
                                  line,
                                  stop: stop,
                                  variants: _variantsAtStop(
                                    d.live.statics[line],
                                    stop.stopId,
                                  ),
                                ),
                                _lineBell(context, stop, line),
                              ],
                            ),
                        ],
                      ),
                    )
                  : StopLineLinks(stop: stop, lines: quiet),
            // Compact footer: «Λάθος θέση;», live update time, and sign code in one wrapping row.
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (fix != null)
                  reported(d.store.prefs, fix.id)
                      ? Text(
                          tx.stopFixSent,
                          style: TextStyle(fontSize: 12, color: t.muted),
                        )
                      : TextButton.icon(
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 4,
                            ),
                            minimumSize: const Size(0, 32),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: const Icon(Icons.place_outlined, size: 16),
                          label: Text(
                            tx.stopWrongPlace,
                            style: const TextStyle(fontSize: 12.5),
                          ),
                          onPressed: () => stopFix.value = fix,
                        ),
                LiveNote(dataAt: board.dataAt),
                if (board.code case final code? when code.trim().isNotEmpty)
                  StopCode(code),
              ],
            ),
          ],
        );
      },
    );
  }

  Future<void> _save(BuildContext context, StopRef stop) async {
    final d = Deps.of(context);
    final picked = await pickLines(
      context,
      stop.lines,
      stop.lines.where(d.store.myLines.contains).toSet(),
    );
    if (picked == null) return;
    d.store.addFav(
      FavStop(
        name: s.name,
        lat: s.lat,
        lon: s.lon,
        lines: picked.toList(),
        stopId: stop.stopId,
      ),
    );
  }
}

typedef _Planned = PlannedStop;

Set<String>? _variantsAtStop(LineStatic? st, String? id) {
  if (st == null || id == null) return null;
  final variants = {
    for (final e in st.variants.entries)
      if (e.value.stops.contains(id)) e.key,
  };
  return variants.isEmpty ? null : variants;
}
