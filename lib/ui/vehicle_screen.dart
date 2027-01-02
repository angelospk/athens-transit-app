// Screen 12 · Λεωφορείο (UX v2 1A): one bus. Under the header one line on the bus (GPS age, speed against
// the usual, its live level); then its next stops with minutes and clock, your stop marked; the line's day
// (the quality pill); the run and vehicle number; last, by the thumb, «Είμαι μέσα» and «Πότε να φύγω».
// On board (GPS, `onBus`, or a stop set): where you get off and «Άλλαξε στάση». The content of the map's
// sheet; the map draws the bus's route.

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../background/service.dart';
import '../core/eta.dart';
import '../core/live_quality.dart';
import '../core/models.dart';
import '../core/nearby.dart';
import '../core/rules.dart';
import '../data/live.dart';
import '../l10n/l10n.dart';
import 'active_poll.dart';
import 'alert_sheet.dart';
import 'levels.dart';
import 'line_speed.dart';
import 'ride.dart';
import 'map_sel.dart';
import 'quality_pill.dart';
import 'stop_screen.dart';
import 'theme.dart';
import 'widgets.dart';

final _runTimeRe = RegExp(r'^\d{1,2}:\d{2}');

class VehiclePanel extends StatefulWidget {
  const VehiclePanel({
    super.key,
    required this.line,
    required this.vehicleId,
    this.stop,
    required this.scroll,
  });
  final String line, vehicleId;
  final StopRef? stop;
  final ScrollController scroll;

  @override
  State<VehiclePanel> createState() => _VehiclePanelState();
}

class _VehiclePanelState extends State<VehiclePanel>
    with WidgetsBindingObserver, ActivePollMixin {
  LineLive? live;
  LineStatic? st;
  Object? error;
  bool allStops = false;
  Timer? _timer;
  Set<String> _stopped =
      {}; // alerts that fired or were stopped from the card («Σταμάτα»)

  void _startTimer() {
    if (!pollActive) return;
    // A line the hub does not poll is asked again every 15 s: the bus moves on, and a failed load (no
    // network) recovers by itself.
    _timer ??= Timer.periodic(const Duration(seconds: 15), (_) {
      if (!pollActive) return;
      if (!Deps.of(context).live.lives.containsKey(widget.line) ||
          error != null)
        _load();
      _loadStopped();
      Deps.of(context).live.loadQuality([
        widget.line,
      ]); // this bus's live level (asked at most every 10 s)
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
    _loadStopped();
    Deps.of(context).live.loadQuality([widget.line]);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _startTimer();
    if (st == null) _load();
    _loadStopped();
    Deps.of(context).live.loadQuality([widget.line]);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(VehiclePanel old) {
    super.didUpdateWidget(old);
    if (old.line != widget.line) {
      st = null;
      live = null;
      error = null;
      _load();
    }
  }

  Future<void> _loadStopped() async {
    final s = await AlertService.stoppedNow();
    if (mounted) setState(() => _stopped = s);
  }

  Future<void> _load() async {
    final d = Deps.of(context);
    final line =
        widget.line; // a load for a line the card no longer shows is dropped
    try {
      final s = st ?? d.live.statics[line] ?? await d.api.lineStatic(line);
      d.live.statics[line] ??= s;
      final hub = d.live.lives[line];
      final l = hub ?? await d.api.live(line);
      if (hub == null)
        d.live.markOk(
          dataAt: l.updatedAt,
        ); // the offline note's clock counts this line too
      if (mounted && widget.line == line) {
        setState(() {
          st = s;
          live = l;
          error = null;
        });
      }
    } catch (e) {
      // No network: the line's last saved copy, so its bus is an estimate (UX v2 4A), not an error.
      final s =
          st ??
          await d.api
              .lineStatic(line)
              .then<LineStatic?>((s) => s, onError: (_) => null);
      if (widget.line != line) return;
      final saved = live ?? await d.api.savedLive(line).catchError((_) => null);
      if (!mounted || widget.line != line) return;
      setState(() {
        if (s != null && saved != null) {
          st = s;
          live = saved;
          error = null;
        } else {
          error = e;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final d = Deps.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        d.live,
        d.store,
        onBus,
        d.api.net,
      ]), // the star, a ride alert, GPS on board, the network
      builder: (context, _) {
        final l = d.live.lives[widget.line] ?? live;
        final v = l?.vehicles
            .where((x) => x.id == widget.vehicleId)
            .firstOrNull;
        final s = st;
        if (s == null || v == null) {
          return ListView(
            controller: widget.scroll,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              const SheetHandle(),
              Row(
                children: [
                  const BackSel(),
                  LineButton(widget.line, stop: widget.stop),
                  const Spacer(),
                  const CloseSel(),
                ],
              ),
              if (error == null && (l == null || s == null))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: LiveStatus.loading(label: context.l10n.lineLoading),
                  ),
                )
              else ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: LiveStatus.text(
                    error != null
                        ? context.l10n.vehicleOffline
                        : context.l10n.vehicleGone(widget.vehicleId),
                    style: TextStyle(fontSize: 15, color: t.muted),
                  ),
                ),
                FilledButton.tonal(
                  onPressed: () =>
                      mapSel.value = LineSel(widget.line, stop: widget.stop),
                  child: Text(context.l10n.vehicleSeeLine(widget.line)),
                ),
                // An alert's bus that ended its run (citybus: a new id each run): its stop, one tap away.
                if (widget.stop case final stop?) ...[
                  const SizedBox(height: 8),
                  FilledButton.tonal(
                    key: const ValueKey('vehicleSeeStop'),
                    onPressed: () => mapSel.value = StopSel(stop),
                    child: Text(
                      context.l10n.vehicleSeeStop(titleCase(stop.name)),
                    ),
                  ),
                ],
              ],
            ],
          );
        }
        return _details(context, t, s, v, d.live.nowS);
      },
    );
  }

  Widget _details(
    BuildContext context,
    Tones t,
    LineStatic s,
    Vehicle v,
    int now,
  ) {
    final variant = s.variants[v.variant];
    final stops = variant?.stops ?? const <String>[];
    final nextK = v.nextStopId == null ? -1 : stops.indexOf(v.nextStopId!);
    final myIds = widget.stop == null
        ? <String>{}
        : stopIdsNear(
            s,
            widget.stop!.name,
            widget.stop!.lat,
            widget.stop!.lon,
            stopId: widget.stop!.stopId,
          ).toSet();
    final usual = v.pathSpeeds?.firstWhere(
      (x) => x != null,
      orElse: () => null,
    );
    final age = now - v.positionAt;
    final delay = v.delayS;
    int kmh(double ms) => (ms * 3.6).round();
    final tx = context.l10n;
    final slow = v.speed != null && usual != null && v.speed! < usual * .6;
    final muted = TextStyle(fontSize: 13.5, color: t.muted);
    // The next stops: project the vehicle onto its route shape once and compute ETAs by array lookup.
    final vid = v.variant;
    final offs = vid == null ? const <double>[] : s.offsetsFor(vid);
    final along = nextK < 0 || vid == null ? null : vehicleAlongM(s, v);
    final etas = nextK < 0
        ? const <int?>[]
        : [
            for (var k = nextK; k < stops.length; k++)
              etaSecondsForMetres(
                along == null || k >= offs.length ? null : offs[k] - along,
                v,
                now,
              ),
          ];
    final from = nextK < 0 ? 0 : nextK + firstUpcoming(etas);
    final variants = v.variant == null ? null : {v.variant!};
    // The user's stop, first of its kind still ahead: «Πότε να φύγω» goes straight to it.
    final mineK = nextK < 0
        ? -1
        : [for (var k = from; k < stops.length; k++) k]
              .firstWhere((k) => myIds.contains(stops[k]), orElse: () => -1);
    final dest = headsignTo(variant?.headsign ?? '');
    final run = _runTimeRe
        .firstMatch(v.tripLabel ?? '')
        ?.group(0); // «20:05 ΤΕΡΜΑ → ΟΣΕ»: the header says where
    final back = v.variant == null || nextK < 0
        ? null
        : s.returnsTo(v.variant!, nextK); // a loop past its turn
    final d = Deps.of(context);
    final mine = d.store.myLines.contains(widget.line);
    // On this bus: GPS says so (the map's check), or a stop to get off at is set for it.
    // A ride alert counts while its stop is still ahead of this bus on this run (a loop visits a stop twice:
    // the saved index first).
    int alightK(Rule r) =>
        r.stopIndex >= 0 &&
            r.stopIndex < stops.length &&
            stops[r.stopIndex] == r.stopId
        ? r.stopIndex
        : stops.indexOf(r.stopId);
    final nowUtc = DateTime.now().toUtc();
    final ride = d.store.rules
        .where(
          (r) =>
              r.city == d.store.city.id &&
              r.kind == RuleKind.ride &&
              r.activeAt(nowUtc) &&
              !_stopped.contains(r.id) &&
              r.vehicle == v.id &&
              r.line == widget.line &&
              r.variant == v.variant &&
              (r.untilS ?? 0) >= now &&
              nextK >= 0 &&
              alightK(r) >= nextK,
        )
        .lastOrNull;
    final aboard = ride != null || onBus.value == '${widget.line}|${v.id}';
    final rideK = ride == null ? -1 : alightK(ride);
    final rideEta = rideK < 0 || nextK < 0 || rideK < nextK
        ? null
        : etas[rideK - nextK];
    final big = TextStyle(
      fontSize: 40,
      height: 1,
      fontWeight: FontWeight.w700,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    // The live level of this bus (contract rev 23), in its colour; a city without levels: how late it runs.
    final ph = vehiclePhrase(
      d.live.qualityOf(widget.line)?.value.vehicles[v.id],
      delay,
      tx,
    );
    final level = ph != null && ph.level.live
        ? (ph.text, levelText(context, ph.level))
        : delayNote(context, delay);
    final offline =
        d.live.isOffline || !d.api.net.value || !d.live.isLineLive(widget.line);
    final lagging = offline || age > freshGpsAgeS;
    final shownTo = allStops
        ? stops.length
        : min(stops.length, from + _firstStops);
    final passed = from > 0 && from <= stops.length
        ? titleCase(s.stops[stops[from - 1]]?.name ?? stops[from - 1])
        : null;
    final nextStopName = nextK >= 0 && from < stops.length
        ? titleCase(s.stops[stops[from]]?.name ?? stops[from])
        : null;
    final nextEta =
        nextK >= 0 && from < stops.length && (from - nextK) < etas.length
        ? etas[from - nextK]
        : null;
    final hasDetails =
        !lagging ||
        v.speed != null ||
        run != null ||
        d.store.city.code == null ||
        (delay != null && ph != null && ph.level.live);
    return ListView(
      controller: widget.scroll,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        const SheetHandle(),
        // Single compact header row matching StationPanel: back, line button, destination, star, close.
        Row(
          children: [
            const BackSel(),
            const SizedBox(width: 4),
            LineButton(widget.line, variants: variants, stop: widget.stop),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '→ ${back == null ? titleCase(dest.to) : tx.widgetsReturn(titleCase(back))}'
                    .replaceAll(RegExp(r'\s+'), ' '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            // The star: «my line», first on every stop card.
            IconButton(
              tooltip: mine ? tx.lineRemoveMine : tx.lineAddMine,
              isSelected: mine,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.star_outline),
              selectedIcon: const Icon(Icons.star),
              onPressed: () {
                if (mine)
                  live =
                      d.live.lives[widget.line] ??
                      live; // no longer polled by the hub: the panel polls it
                if (!d.store.toggleMyLine(widget.line)) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text(tx.lineMaxMine)));
                }
              },
            ),
            const CloseSel(),
          ],
        ),
        if (dest.note case final n?)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              titleCase(n),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: t.muted),
            ),
          ),
        // Top surface kept clean: next stop + live ETA, and stale warning ONLY when GPS age > 90s (or offline).
        if (nextStopName != null && nextEta != null) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  tx.lineNextStop(nextStopName),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: t.ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              EtaChip(
                lagging ? '~${mins(nextEta)}' : mins(nextEta),
                tier: lagging ? EtaTier.estimate : EtaTier.live,
              ),
            ],
          ),
        ],
        if (lagging) ...[
          const SizedBox(height: 4),
          Text(
            tx.vehicleEstimate(dataClock(v.positionAt, now)),
            key: const ValueKey('vehicleStaleWarning'),
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: t.muted,
            ),
          ),
        ],
        if (level case (final text, final color)) ...[
          const SizedBox(height: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
        const SizedBox(height: 8),
        if (ride != null) ...[
          // On board, a stop set: where you get off and when; the same as the trip's Live Activity will say.
          Text(tx.vehicleGetOff, style: muted),
          Text(
            titleCase(ride.stopName),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          if (rideEta != null) ...[
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(mins(rideEta), style: big),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tx.vehicleStopsAt(rideK - nextK + 1, clockIn(rideEta)),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
        ] else if (aboard)
          Text(tx.vehicleOnBoard, style: muted),
        // The stops ahead first: where the bus is now, then the next five with their minutes and clock.
        if (nextK >= 0) ...[
          _hereRow(t, passed),
          for (var k = from; k < shownTo; k++)
            _stopRow(
              t,
              s,
              stops,
              k,
              etas[k - nextK],
              myIds.contains(stops[k]) || k == rideK,
            ),
          if (shownTo < stops.length)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() => allStops = true),
                child: Text(tx.vehicleAllNext(stops.length - from)),
              ),
            ),
        ] else
          Text(tx.vehicleUnknownTrip, style: TextStyle(color: t.muted)),
        const SizedBox(height: 8),
        // The line's quality disclosure (collapsed by default; stats tucked inside).
        QualityPill(
          line: widget.line,
          headsign: variant?.headsign,
          onStats: () => showLineSpeed(context, line: widget.line, vehicle: v),
          statsLabel: tx.vehicleLineSpeeds,
        ),
        if (hasDetails)
          Material(
            color: t.surface,
            borderRadius: BorderRadius.circular(Ds.rMd),
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              key: const ValueKey('vehicleDetailsTile'),
              tilePadding: const EdgeInsets.symmetric(horizontal: 12),
              childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              shape: const Border(),
              collapsedShape: const Border(),
              initiallyExpanded: false,
              leading: Icon(Icons.info_outline, size: 18, color: t.muted),
              title: Text(
                tx.vehicleDetails,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: t.ink,
                ),
              ),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 4,
                  children: [
                    if (!lagging)
                      Text(
                        tx.vehicleFixAge(ago(age)),
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: t.onTime,
                        ),
                      ),
                    if (v.speed != null)
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: tx.vehicleSpeed(kmh(v.speed!)),
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: slow ? t.late : t.ink,
                              ),
                            ),
                            if (usual != null)
                              TextSpan(
                                text: ' ${tx.vehicleUsually(kmh(usual))}',
                                style: TextStyle(color: t.muted),
                              ),
                          ],
                        ),
                        style: const TextStyle(fontSize: 13.5),
                      ),
                    if (run != null)
                      Text(
                        v.tripGuess
                            ? tx.vehicleTripGuess(run)
                            : tx.vehicleTrip(run),
                        style: muted,
                      ),
                    // A citybus.gr id identifies a trip slot, not a vehicle.
                    if (d.store.city.code == null)
                      Text(tx.vehicleId(v.id), style: muted),
                    if (delay != null && ph != null && ph.level.live)
                      Text(
                        delayWords(delay),
                        style: TextStyle(
                          fontSize: 13.5,
                          color: delay >= lateDelayThresholdS
                              ? t.late
                              : t.onTime,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        // The buttons last, by the thumb. Waiting: «Είμαι μέσα» (where you get off) beside «Πότε να φύγω» (stop
        // alerts are Athens only: elsewhere it is not there). On board (GPS or a stop set): where you get off.
        if (aboard)
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            icon: const Icon(Icons.flag_outlined),
            label: Text(
              ride == null ? tx.vehiclePickAlight : tx.vehicleChangeAlight,
            ),
            onPressed: nextK < 0
                ? null
                : () => showRide(context, line: widget.line, st: s, vehicle: v),
          )
        else
          Row(
            children: [
              Expanded(
                flex: 11,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  icon: const Icon(Icons.directions_bus_outlined),
                  label: Text(
                    tx.vehicleImIn,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onPressed: nextK < 0
                      ? null
                      : () => showRide(
                          context,
                          line: widget.line,
                          st: s,
                          vehicle: v,
                        ),
                ),
              ),
              if (d.store.city.alerts) ...[
                const SizedBox(width: 10),
                Expanded(
                  flex: 10,
                  child: FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    icon: const Icon(Icons.notifications_outlined),
                    label: Text(
                      tx.vehicleLeaveShort,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onPressed: nextK < 0
                        ? null
                        : () => mineK >= 0
                              ? _alertAt(s, v, stops[mineK], now)
                              : _pickAlert(s, v, stops, from, myIds),
                  ),
                ),
              ],
            ],
          ),
      ],
    );
  }

  static const _firstStops =
      5; // UX v2 1A: the next five stops, the rest one tap away

  // The bus itself above its next stops: «εδώ τώρα · πέρασε Ταμπούρια».
  Widget _hereRow(Tones t, String? passed) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
    child: Row(
      children: [
        Icon(Icons.directions_bus, size: 18, color: t.ink),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            passed == null
                ? context.l10n.vehicleHereStart
                : context.l10n.vehicleHereNow(passed),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 14, color: t.muted),
          ),
        ),
      ],
    ),
  );

  Widget _stopRow(
    Tones t,
    LineStatic s,
    List<String> stops,
    int k,
    int? eta,
    bool mine,
  ) {
    final info = s.stops[stops[k]];
    final name = titleCase(info?.name ?? stops[k]);
    return AccessibleTap(
      selected: mine,
      borderRadius: BorderRadius.circular(12),
      onTap: info == null ? null : () => _openStop(info, stops[k]),
      child: Container(
        key: const ValueKey('busStop'), // a stop row (the tests count them)
        constraints: const BoxConstraints(minHeight: 40),
        margin: const EdgeInsets.symmetric(vertical: 1),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: mine
            ? BoxDecoration(
                color: t.indicator,
                borderRadius: BorderRadius.circular(12),
              )
            : null,
        child: Row(
          children: [
            Icon(
              Icons.circle_outlined,
              size: mine ? 16 : 12,
              color: mine ? t.ink : palette[0].bg,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                mine ? context.l10n.vehicleYourStop(name) : name,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: mine ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ),
            if (eta != null) ...[
              Text(
                mins(eta),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              SizedBox(
                width: 52,
                child: Text(
                  clockIn(eta),
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 13,
                    color: t.muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // «Πες μου πότε να φύγω» from a bus opened without a stop: first where (the bus's next stops), then
  // when to leave (the alert sheet).
  Future<void> _pickAlert(
    LineStatic s,
    Vehicle v,
    List<String> stops,
    int from,
    Set<String> myIds,
  ) async {
    final now = Deps.of(context).live.nowS;
    final t = context.tones;
    final ks = [for (var k = from; k < stops.length; k++) k];
    final mine = ks.where((k) => myIds.contains(stops[k])).toList();
    final order = [...mine, ...ks.where((k) => !mine.contains(k))];
    final k = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .6,
        maxChildSize: .9,
        builder: (c, scroll) => ListView(
          controller: scroll,
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            16 + MediaQuery.paddingOf(c).bottom,
          ),
          children: [
            Text(
              c.l10n.vehicleWhichStop,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
            ),
            Text(
              c.l10n.vehicleWhichStopSub,
              style: TextStyle(fontSize: 13, color: t.muted),
            ),
            const SizedBox(height: 8),
            for (final k in order)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  myIds.contains(stops[k]) ? Icons.star : Icons.circle_outlined,
                  size: 18,
                ),
                title: Text(
                  titleCase(s.stops[stops[k]]?.name ?? stops[k]),
                  style: TextStyle(
                    fontWeight: myIds.contains(stops[k])
                        ? FontWeight.w700
                        : FontWeight.w400,
                  ),
                ),
                trailing: Text(switch (etaSeconds(s, v, k, now)) {
                  final e? => '${mins(e)} · ${clockIn(e)}',
                  null => '',
                }),
                onTap: () => Navigator.pop(c, k),
              ),
          ],
        ),
      ),
    );
    if (k != null && mounted) _alertAt(s, v, stops[k], now);
  }

  // A stop of the bus's way opens in the sheet with every line that stops there.
  Future<void> _openStop(StopInfo info, String stopId) async {
    final from = widget.stop;
    if (from != null &&
        (from.stopId != null
            ? from.stopId == stopId
            : from.name == info.name)) {
      mapSel.value = StopSel(from);
      return;
    }
    final ix = await Deps.of(context).api.trips();
    final all = linesAt(ix, info.name, info.lat, info.lon, stopId: stopId);
    mapSel.value = StopSel(
      StopRef(
        name: info.name,
        lat: info.lat,
        lon: info.lon,
        lines: all.isEmpty ? [widget.line] : all,
        stopId: stopId,
      ),
    );
  }

  // «Φύγε εγκαίρως» for a stop: this bus's arrival there, less the walk.
  void _alertAt(LineStatic s, Vehicle v, String stopId, int now) {
    final info = s.stops[stopId];
    if (info == null) return;
    final arr = arrivalsAt(
      stopId,
      {widget.line: s},
      {
        widget.line: LineLive(
          line: widget.line,
          updatedAt: now,
          nextUpdateAt: now,
          vehicles: [v],
        ),
      },
      now,
    );
    if (arr.isEmpty) return;
    final from = widget
        .stop; // the stop the bus was opened from keeps its full line list
    final same =
        from != null &&
        stopIdsNear(
          s,
          from.name,
          from.lat,
          from.lon,
          stopId: from.stopId,
        ).contains(stopId);
    showAlertSheet(
      context,
      stop: same
          ? from
          : StopRef(
              name: info.name,
              lat: info.lat,
              lon: info.lon,
              lines: [widget.line],
              stopId: stopId,
            ),
      arrival: arr.first,
      leave: true,
    );
  }
}
