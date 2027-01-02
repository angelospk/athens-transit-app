// Screen 17 · Πού κατεβαίνω;: on a bus, pick where you get off; the phone vibrates one stop before
// ("Κατέβα στην επόμενη"). A one-off rule for this bus only, watched by the background service as any
// alert, so it works with the screen off and without a network for a while (offline estimate).

import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../background/service.dart';
import '../core/board.dart' show predictAt;
import '../core/eta.dart';
import '../core/geo.dart';
import '../core/models.dart';
import '../core/motion.dart' show offlineHorizonS;
import '../core/nearby.dart' show fold;
import '../core/rules.dart';
import '../data/locate.dart';
import '../l10n/l10n.dart';
import 'map_sel.dart';
import 'theme.dart';
import 'widgets.dart';

/// «Πού κατεβαίνω;» on a planned trip: a ride alert for the stop to get off at ([alight], by name). The bus
/// is the one of this direction nearest the phone now (the one counted on has usually left the stop
/// by then); none or two of them: the line on the map, to pick it there.
Future<void> rideFromHere(
  BuildContext context, {
  required String line,
  required String variant,
  required String alight,
}) async {
  final d = Deps.of(context);
  final me = await myPosition(fresh: true);
  Vehicle? bus;
  if (me != null) {
    LineLive? live;
    try {
      // The line's own feed: tile vehicles have no next stop, which the ride alert needs.
      live = await d.api.live(line);
      d.live.statics[line] ??= await d.api.lineStatic(line);
    } catch (_) {
      // Offline or transient failure: reuse cached hub/disk copy so bus-following does not fail prematurely.
      live =
          d.live.lives[line] ??
          await d.api.savedLive(line).catchError((_) => null);
      if (d.live.statics[line] == null) {
        final s = await d.api
            .lineStatic(line)
            .then<LineStatic?>((s) => s, onError: (_) => null);
        if (s != null) d.live.statics[line] = s;
      }
    }
    if (live != null) {
      final now = d.live.nowS;
      // Prefer fresh fixes within 250 m; if GPS lags, accept an estimated recent fix within offlineHorizonS.
      final fresh = [
        for (final v in live.vehicles)
          if (v.variant == variant &&
              v.nextStopId != null &&
              now - v.positionAt <= maxFixAgeS &&
              distM(me, (v.lat, v.lon)) <= 250)
            v,
      ];
      if (fresh.length == 1) {
        bus = fresh.single;
      } else if (fresh.isEmpty) {
        final est = [
          for (final v in live.vehicles)
            if (v.variant == variant &&
                v.nextStopId != null &&
                now - v.positionAt <= offlineHorizonS &&
                distM(me, predictAt(v, now)) <= 250)
              v,
        ];
        if (est.length == 1) bus = est.single;
      }
    }
  }
  final st = d.live.statics[line];
  if (!context.mounted) return;
  if (st == null || bus == null) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.l10n.rideNoBus)));
    showOnMap(LineSel(line, variants: {variant}));
    return;
  }
  await showRide(context, line: line, st: st, vehicle: bus, alight: alight);
}

// [alight]: the stop to get off at, by name (the planner knows it): no picker then.
Future<void> showRide(
  BuildContext context, {
  required String line,
  required LineStatic st,
  required Vehicle vehicle,
  String? alight,
}) async {
  final stops = st.variants[vehicle.variant]?.stops;
  final next = vehicle.nextStopId == null || stops == null
      ? -1
      : stops.indexOf(vehicle.nextStopId!);
  if (stops == null || next < 0) return;
  final d = Deps.of(context);
  final now = d.live.nowS;
  final etas = [
    for (var k = next; k < stops.length; k++) etaSeconds(st, vehicle, k, now),
  ];
  final from =
      next + firstAlight(etas); // the stop it is at is too late to get off at
  if (from >= stops.length) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.l10n.rideAtTerminus)));
    return;
  }
  final t = context.tones;
  final known = alight == null
      ? -1
      : stops.indexWhere(
          (id) => fold(st.stops[id]?.name ?? '') == fold(alight),
        );
  final k = known >= from
      ? known
      : await showModalBottomSheet<int>(
          context: context,
          showDragHandle: true,
          isScrollControlled: true,
          builder: (c) => DraggableScrollableSheet(
            expand: false,
            initialChildSize: .7,
            maxChildSize: .92,
            builder: (c, scroll) => ListView(
              controller: scroll,
              padding: EdgeInsets.fromLTRB(
                16,
                0,
                16,
                16 + MediaQuery.paddingOf(c).bottom,
              ),
              children: [
                Row(
                  children: [
                    LineBadge(line),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SectionHeading(
                        c.l10n.rideWhere,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  c.l10n.rideVibrate,
                  style: TextStyle(fontSize: 13, color: t.muted),
                ),
                const SizedBox(height: 8),
                for (var k = from; k < stops.length; k++)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Text(
                      '${k - next + 1}',
                      style: TextStyle(
                        fontSize: 13,
                        color: t.muted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    minLeadingWidth: 24,
                    title: Text(
                      titleCase(st.stops[stops[k]]?.name ?? stops[k]),
                    ),
                    trailing: Text(switch (etaSeconds(st, vehicle, k, now)) {
                      final e? => '${mins(e)} · ${clockIn(e)}',
                      null => '',
                    }),
                    onTap: () => Navigator.pop(c, k),
                  ),
              ],
            ),
          ),
        );
  if (k == null || !context.mounted) return;
  // iPhone: the ride keeps running with the phone locked only with the location allowed (trip_location.dart).
  // Refused: the alert still runs while the app is open, as before.
  if (Platform.isIOS &&
      await Geolocator.checkPermission() == LocationPermission.denied) {
    await Geolocator.requestPermission();
  }
  if (!context.mounted) return;
  final ok = await AlertService.ensurePermissions(context, weekly: false);
  if (!context.mounted) return;
  final nowUtc = DateTime.now().toUtc();
  final name = st.stops[stops[k]]?.name ?? '';
  // «Άλλαξε στάση»: one stop to get off at per bus, the new one replaces the old.
  for (final r
      in d.store.rules
          .where(
            (r) =>
                r.city == d.store.city.id &&
                r.kind == RuleKind.ride &&
                r.vehicle == vehicle.id,
          )
          .toList()) {
    d.store.removeRule(r.id);
  }
  d.store.putRule(
    Rule(
      id: 'ride${nowUtc.microsecondsSinceEpoch}',
      line: line,
      variant: vehicle.variant!,
      stopIndex: k,
      stopId: stops[k],
      stopName: name,
      mode: AlertMode.stops,
      n: 1,
      days: 0,
      startMin: 0,
      endMin: 0,
      untilS: nowUtc.millisecondsSinceEpoch ~/ 1000 + 3 * 3600,
      live: true,
      kind: RuleKind.ride,
      vehicle: vehicle.id,
      city: d.store.city.id,
    ),
  );
  await AlertService.sync(d.store);
  if (!context.mounted) return;
  final eta = etaSeconds(st, vehicle, k, d.live.nowS);
  final left = k - next + 1;
  await showRideConfirmationSheet(
    context,
    line: line,
    stopName: name,
    stopsLeft: left,
    etaS: eta,
    hasPermission: ok,
  );
}

@visibleForTesting
Future<void> showRideConfirmationSheet(
  BuildContext context, {
  required String line,
  required String stopName,
  required int stopsLeft,
  required int? etaS,
  required bool hasPermission,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (c) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                LineBadge(line),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    hasPermission
                        ? c.l10n.rideOnBoard
                        : c.l10n.rideNoPermission,
                    style: TextStyle(fontSize: 14, color: c.tones.muted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              c.l10n.rideGetOffAt,
              style: TextStyle(fontSize: 14, color: c.tones.muted),
            ),
            SectionHeading(
              titleCase(stopName),
              style: const TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w700,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 4),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: c.l10n.stopsCount(stopsLeft),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (etaS != null)
                    TextSpan(
                      text:
                          ' · ${c.l10n.rideAbout(mins(etaS))} · ${clockIn(etaS)}',
                    ),
                ],
              ),
              style: const TextStyle(fontSize: 15),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: c.tones.surface,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  const Icon(Icons.vibration),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      c.l10n.rideVibrateAlerts,
                      style: const TextStyle(fontSize: 14, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              style: fullWidthButtonStyle(minHeight: 48),
              onPressed: () => Navigator.pop(c),
              child: Text(c.l10n.commonOk),
            ),
          ],
        ),
      ),
    ),
  );
}
