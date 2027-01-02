// Screen 4 · Αγαπημένα: pinned Home & Work commute routines on top (with next useful option +
// Live/Timetable indicator), evening last-bus guidance every night, saved stops ordered by time
// of day, and saved lines ("οι γραμμές μου").

import 'add_stop_screen.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../core/city.dart';
import '../core/eta.dart';
import '../core/models.dart';
import '../data/live.dart';
import '../data/stop_board.dart';

import '../core/athens_time.dart';
import '../core/last_bus.dart';
import '../core/nearby.dart';
import '../data/store.dart';
import '../l10n/l10n.dart';
import 'active_poll.dart';
import 'alert_sheet.dart' show dayClock, remindLast;
import 'map_sel.dart';
import 'menu.dart' show PlacesScreen;
import 'stop_screen.dart';
import 'stop_arrival_summary.dart';
import 'theme.dart';
import 'widgets.dart';

class FavsScreen extends StatelessWidget {
  const FavsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final d = Deps.of(context);
    final t = context.tones;
    final s = context.l10n;
    return ListenableBuilder(
      listenable: d.store,
      builder: (context, _) {
        final now = DateTime.now().toUtc();
        final favs = d.store.favsByTime(now);
        final morning = athensWall(now).hour < 15;
        final home = d.store.lastBusNudge && lastBusEvening(now)
            ? d.store.favs
                  .where((f) => f.place == Place.home && f.lines.isNotEmpty)
                  .firstOrNull
            : null;
        final homeFav = d.store.favs
            .where((f) => f.place == Place.home)
            .firstOrNull;
        final workFav = d.store.favs
            .where((f) => f.place == Place.work)
            .firstOrNull;
        return Scaffold(
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AddStopScreen()),
            ),
            icon: const Icon(Icons.add),
            label: Text(s.favsAddStop),
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
              children: [
                // Pinned Home & Work commute routines always stay at the top above regular favourites.
                _section(t, s.favsRoutines),
                _RoutineRow(
                  key: const ValueKey('routine-home'),
                  place: Place.home,
                  savedPlace: d.store.home,
                  favStop: homeFav,
                ),
                const SizedBox(height: 8),
                _RoutineRow(
                  key: const ValueKey('routine-work'),
                  place: Place.work,
                  savedPlace: d.store.work,
                  favStop: workFav,
                ),
                // The time-of-day order only matters once a stop is marked «Σπίτι» or «Δουλειά».
                if (d.store.favs.any((f) => f.place != null))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
                    child: Row(
                      children: [
                        Icon(Icons.schedule, size: 15, color: t.onTime),
                        const SizedBox(width: 6),
                        Text(
                          morning ? s.favsMorning : s.favsAfternoon,
                          style: TextStyle(fontSize: 13, color: t.muted),
                        ),
                      ],
                    ),
                  ),
                if (home != null) ...[
                  const SizedBox(height: 10),
                  _LastHome(key: ValueKey('last-${home.key}'), fav: home),
                ],
                _section(t, s.favsStops),
                if (favs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 16,
                    ),
                    child: Text(s.favsEmpty, style: TextStyle(color: t.muted)),
                  ),
                for (final f in favs) _FavCard(key: ValueKey(f.key), fav: f),
                _section(t, s.favsLines),
                if (d.store.myLines.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                    child: Text(
                      s.favsLinesEmpty,
                      style: TextStyle(color: t.muted),
                    ),
                  ),
                for (final l in d.store.myLines) _LineRow(line: l),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _section(Tones t, String s) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
    child: SectionHeading(
      s,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: t.muted,
        letterSpacing: .3,
      ),
    ),
  );
}

/// Pinned Home or Work commute routine row showing the next useful option and an explicit
/// Live / Πρόγραμμα indicator.
class _RoutineRow extends StatelessWidget {
  const _RoutineRow({
    super.key,
    required this.place,
    required this.savedPlace,
    required this.favStop,
  });

  final Place place;
  final SavedPlace? savedPlace;
  final FavStop? favStop;

  @override
  Widget build(BuildContext context) {
    final d = Deps.of(context);
    final t = context.tones;
    final s = context.l10n;
    final isHome = place == Place.home;
    final title = isHome ? s.commonHome : s.commonWork;
    final icon = isHome ? Icons.home_outlined : Icons.work_outline;
    final timetableOnly = d.store.city.service == Service.timetable;
    final lines = favStop?.lines ?? const <String>[];

    return ListenableBuilder(
      listenable: Listenable.merge([
        d.live.listenableForLines(lines),
        d.api.net,
      ]),
      builder: (context, _) {
        // Look for a fresh live arrival if a favourite stop is tagged with this place.
        Arrival? nextLive;
        if (favStop != null && favStop!.lines.isNotEmpty) {
          final board = StopBoard(
            d.live,
            name: favStop!.name,
            lat: favStop!.lat,
            lon: favStop!.lon,
            selected: favStop!.lines,
            stopId: favStop!.stopId,
            knownLines: favStop!.lines,
          );
          nextLive = board.arrivals.firstOrNull;
        }

        final hasFreshLive =
            nextLive != null &&
            !timetableOnly &&
            d.api.net.value &&
            !nextLive.estimate &&
            (nextLive.positionAt == 0 ||
                d.live.nowS - nextLive.positionAt <= freshGpsAgeS);
        final isLive = favStop != null ? hasFreshLive : !timetableOnly;

        final subtitle = favStop != null
            ? (nextLive != null
                  ? '${nextLive.line} → ${towards(nextLive)} · ${titleCase(favStop!.name)}'
                  : titleCase(favStop!.name))
            : (savedPlace != null ? savedPlace!.label : s.favsSetPlace);

        void onTap() {
          if (favStop != null) {
            showOnMap(
              StopSel(
                StopRef(
                  name: favStop!.name,
                  lat: favStop!.lat,
                  lon: favStop!.lon,
                  lines: favStop!.lines,
                  stopId: favStop!.stopId,
                ),
              ),
            );
          } else if (savedPlace != null && d.store.city.plan) {
            showPlanner(
              to: (label: title, pts: [(savedPlace!.lat, savedPlace!.lon)]),
            );
          } else {
            openPage(s.favsPlaces, const PlacesScreen());
          }
        }

        return Material(
          color: t.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Ds.rLg),
            side: BorderSide(color: t.rule),
          ),
          clipBehavior: Clip.antiAlias,
          child: AccessibleTap(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: favStop != null || savedPlace != null
                          ? t.accentSoft
                          : t.surface,
                      borderRadius: BorderRadius.circular(Ds.rMd),
                    ),
                    child: Icon(
                      icon,
                      size: 20,
                      color: favStop != null || savedPlace != null
                          ? t.accent
                          : t.muted,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: Ds.bodyStrong),
                        const SizedBox(height: 1),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Ds.meta.copyWith(
                            color: t.muted,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (favStop != null || savedPlace != null)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (nextLive != null) ...[
                          EtaChip(
                            nextLive.atStop
                                ? s.commonAtStop
                                : mins(nextLive.etaS),
                            tier: hasFreshLive
                                ? EtaTier.live
                                : EtaTier.estimate,
                          ),
                          const SizedBox(height: 3),
                        ],
                        _ConfidenceLabel(live: isLive),
                      ],
                    )
                  else
                    Icon(Icons.chevron_right, color: t.muted),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Clean text/outlined confidence pill without decorative dots.
class _ConfidenceLabel extends StatelessWidget {
  const _ConfidenceLabel({required this.live, this.timetableOnlyText});
  final bool live;
  final String? timetableOnlyText;

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    final label = live
        ? l.favsLiveBadge
        : (timetableOnlyText ?? l.favsTimetableBadge);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: live ? t.plate : t.surface,
        borderRadius: BorderRadius.circular(Ds.rXs),
        border: Border.all(color: live ? t.plateEdge : t.rule),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          height: 1.15,
          color: live ? t.amber : t.muted,
        ),
      ),
    );
  }
}

// Every evening (20:00–24:00 Athens, including Sundays, holidays & timetable-only cities):
// the last bus of the day for the home stop, with explicit Live vs Μόνο πρόγραμμα confidence
// and an alert 30′ before it passes.
class _LastHome extends StatefulWidget {
  const _LastHome({super.key, required this.fav});
  final FavStop fav;

  @override
  State<_LastHome> createState() => _LastHomeState();
}

class _LastHomeState extends State<_LastHome> {
  late final Future<
    (LineStatic, ({String variant, int i, String t, int atStopS, String from}))?
  >
  _last = _load();
  bool _set = false;

  Future<
    (LineStatic, ({String variant, int i, String t, int atStopS, String from}))?
  >
  _load() async {
    final d = Deps.of(context);
    final f = widget.fav, line = f.lines.first;
    final st = d.live.statics[line] ?? await d.api.lineStatic(line);
    final sched = await d.api.lineSchedule(line);
    final h = sched == null
        ? null
        : homeLast(
            sched,
            st,
            stopIdsNear(st, f.name, f.lat, f.lon, stopId: f.stopId),
          );
    return h == null ? null : (st, h);
  }

  @override
  Widget build(BuildContext context) {
    final d = Deps.of(context);
    final t = context.tones;
    final s = context.l10n;
    final f = widget.fav;
    final line = f.lines.first;
    return ListenableBuilder(
      listenable: d.live.listenableForLines([line]),
      builder: (context, _) {
        final isLive = lastBusIsLive(
          live: d.live.lives[line],
          nowS: d.live.nowS,
          timetableOnly: d.store.city.service == Service.timetable,
        );
        return FutureBuilder(
          future: _last,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(14),
                decoration: Ds.card(t),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonLine(width: 180, height: 15),
                    SizedBox(height: 8),
                    SkeletonLine(height: 12),
                  ],
                ),
              );
            }
            final got = snap.data;
            if (got == null) return const SizedBox.shrink();
            final (st, h) = got;
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
              decoration: BoxDecoration(
                color: t.surface,
                borderRadius: BorderRadius.circular(Ds.rLg),
                border: Border.all(color: t.rule),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.nightlight_outlined, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.favsLastHome(line),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      _ConfidenceLabel(
                        live: isLive,
                        timetableOnlyText: s.favsTimetableOnlyBadge,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    s.favsLastHomeBody(
                      gtfsClock(h.t),
                      titleCase(h.from),
                      dayClock(h.atStopS),
                      titleCase(f.name),
                    ),
                    style: TextStyle(fontSize: 14, color: t.muted),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      icon: Icon(
                        _set
                            ? Icons.check
                            : Icons.notifications_active_outlined,
                        size: 18,
                      ),
                      label: Text(
                        _set ? s.favsWillNotify : s.alertNotifyMinutes(30),
                      ),
                      onPressed: _set
                          ? null
                          : () async {
                              final messenger = ScaffoldMessenger.of(context);
                              final r = await remindLast(
                                context,
                                line: line,
                                st: st,
                                variantId: h.variant,
                                i: h.i,
                                stopName: f.name,
                                beforeMin: 30,
                              );
                              if (mounted) setState(() => _set = r.ok);
                              messenger.showSnackBar(
                                SnackBar(content: Text(r.msg)),
                              );
                            },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

// A saved line: buses on the road and how many are late; a tap opens it on the map.
class _LineRow extends StatelessWidget {
  const _LineRow({required this.line});
  final String line;

  @override
  Widget build(BuildContext context) {
    final d = Deps.of(context);
    final t = context.tones;
    final s = context.l10n;
    return ListenableBuilder(
      listenable: d.live.listenableForLines([line]),
      builder: (context, _) {
        final vs = d.live.lives[line]?.vehicles ?? const <Vehicle>[];
        final late = vs.where((v) => (v.delayS ?? 0) > 300).length;
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          color: t.surface,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          child: AccessibleTap(
            borderRadius: BorderRadius.circular(18),
            onTap: () => showOnMap(LineSel(line)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
              child: Row(
                children: [
                  LineBadge(line, big: true),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FutureBuilder(
                          future: d.api.lines(),
                          builder: (context, snap) => Text(
                            titleCase(
                              snap.data
                                      ?.where((l) => l.id == line)
                                      .firstOrNull
                                      ?.name ??
                                  '',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          vs.isEmpty
                              ? s.favsNoGpsBus
                              : '${s.favsOnRoad(vs.length)} · ${late == 0 ? s.favsAllOnTime : s.favsLate(late)}',
                          style: TextStyle(
                            fontSize: 13,
                            color: late == 0 ? t.muted : t.late,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: t.muted),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FavCard extends StatefulWidget {
  const _FavCard({super.key, required this.fav});
  final FavStop fav;

  @override
  State<_FavCard> createState() => _FavCardState();
}

class _FavCardState extends State<_FavCard>
    with WidgetsBindingObserver, ActivePollMixin {
  List<String> _all = []; // every line at the stop
  Timer? _timer;

  FavStop get fav => widget.fav;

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
    if (_all.isEmpty) _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _startTimer();
    if (_all.isEmpty) _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Toward? _toward; // which way the buses leave this stop

  // The other lines of the stop, from the citywide tiles (they are not watched).
  Future<void> _load() async {
    final d = Deps.of(context);
    try {
      final ix = await d.api.trips();
      if (_toward == null && mounted)
        setState(
          () => _toward = towardAt(
            ix,
            fav.name,
            fav.lat,
            fav.lon,
            stopId: fav.stopId,
          ),
        );
      if (_all.isEmpty)
        _all = linesAt(ix, fav.name, fav.lat, fav.lon, stopId: fav.stopId);
    } catch (_) {
      /* offline: only the saved lines */
    }
  }

  void _open() {
    showOnMap(
      StopSel(
        StopRef(
          name: fav.name,
          lat: fav.lat,
          lon: fav.lon,
          lines: _all.isEmpty ? fav.lines : _all,
          stopId: fav.stopId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = Deps.of(context);
    final t = context.tones;
    final s = context.l10n;
    final place = switch (fav.place) {
      Place.home => s.commonHome,
      Place.work => s.commonWork,
      null => null,
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
      decoration: Ds.card(t),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AccessibleTap(
            onTap: _open,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titleCase(fav.name),
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (place != null)
                        Text(
                          place,
                          style: TextStyle(fontSize: 13, color: t.muted),
                        ),
                      if (_toward case final w?)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: TowardRow(w),
                        ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: s.favsOptions,
                  onSelected: (v) => switch (v) {
                    'home' => d.store.updateFav(
                      fav.copyWith(place: Place.home),
                    ),
                    'work' => d.store.updateFav(
                      fav.copyWith(place: Place.work),
                    ),
                    'none' => d.store.updateFav(fav.copyWith(clearPlace: true)),
                    _ => d.store.removeFav(fav),
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(value: 'home', child: Text(s.favsIsHome)),
                    PopupMenuItem(value: 'work', child: Text(s.favsIsWork)),
                    PopupMenuItem(value: 'none', child: Text(s.favsNeither)),
                    PopupMenuItem(value: 'remove', child: Text(s.favsRemove)),
                  ],
                ),
              ],
            ),
          ),
          StopArrivalSummary(
            key: ValueKey('${fav.key}|${fav.lines.join(',')}'),
            name: fav.name,
            lat: fav.lat,
            lon: fav.lon,
            lines: fav.lines,
            stopId: fav.stopId,
            knownLines: fav.lines,
          ),
          if (_all.length > fav.lines.length)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _open,
                child: Text(s.favsAllLines(_all.length)),
              ),
            ),
        ],
      ),
    );
  }
}
