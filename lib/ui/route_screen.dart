// A planned trip step by step (screen 28): walk to the stop, which bus and where to get off, the
// change, the metro, the walk to the end. Leaving now, each bus step shows the next bus live that
// there is time to reach, the first one also «φύγε σε N′»; «Φύγε εγκαίρως», «Πού κατεβαίνω;» and
// «Πες μου πότε να κατέβω» follow the trip from there. A step opens the board of its stop in place
// (its card stays a tap away); a station's step opens the station on the map. A timed trip adds
// «Πες μου πότε να ξεκινήσω», a reminder at its departure, and «Στείλε το στο Telegram».
// UX v2 7A frame 2: a rail down the steps (a ride in its line's colour, a walk dotted, the station's own
// minutes in a pill with stairs), each street walk with its metres and Google Maps, and at the foot
// «Ακολούθησε τη διαδρομή», which follows the trip on the map (trip_focus.dart). The way into or out of a metro
// station names its entrance or exit nearest to where the trip comes from or goes on (core/metro_exits.dart).

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../background/service.dart';
import '../core/athens_time.dart';
import '../core/eta.dart' show Arrival;
import '../core/geo.dart' show Pt;
import '../core/leave.dart';
import '../core/metro_exits.dart';
import '../core/models.dart';
import '../core/near_home.dart' show departureClock;
import '../core/nearby.dart';
import '../core/geo.dart' show distM;
import '../core/plan.dart'
    show
        Itinerary,
        PlanLeg,
        PlanResponse,
        PlanTightReason,
        TripDraw,
        planChangeWait,
        planDraw,
        planSteps,
        planTightness,
        tripLegForStep,
        officialNoticeUri;
import '../core/rail.dart';
import '../core/rail_live.dart';
import '../core/route_steps.dart';
import '../core/trip.dart' show MetroStation;
import '../data/live.dart' show nextArrivalsAt;
import '../l10n/l10n.dart';
import 'active_poll.dart';
import 'alert_sheet.dart';
import 'inline_stop_board.dart';
import 'map_sel.dart';
import 'ride.dart';
import 'stop_screen.dart';
import 'theme.dart';
import 'train_board.dart';
import 'trip_focus.dart';
import 'widgets.dart';

const _pushAlertsUrl = 'https://push.staseis.gr/alerts';
const _tgBotName = 'oasa_bus_bot';
final _tgTripToken = RegExp(r'^t[0-9a-f]{20}$');

/// Opens a shared trip («Στείλε το στο Telegram»). A test replaces it to read the message and launch nothing.
@visibleForTesting
Future<bool> Function(Uri url) tripShareLauncher = (url) =>
    launchUrl(url, mode: LaunchMode.externalApplication);

/// Requests a short-lived bot share token from `https://push.staseis.gr/alerts`.
/// Returns null on network/server failure so the caller falls back to `t.me/share/url`.
@visibleForTesting
Future<String?> Function(Map<String, Object?> trip, String city)
tripTelegramRequester = _requestTripTelegram;

Future<String?> _requestTripTelegram(
  Map<String, Object?> trip,
  String city,
) async {
  try {
    final res = await http
        .post(
          Uri.parse(_pushAlertsUrl),
          headers: const {'content-type': 'application/json'},
          body: jsonEncode({'trip': trip, 'city': city, 'tg': true}),
        )
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 201) return null;
    final body = jsonDecode(res.body);
    final p = body is Map ? body['p'] : null;
    return p is String && _tgTripToken.hasMatch(p) ? p : null;
  } catch (_) {
    return null;
  }
}

/// Builds the trip share payload matching web's `TripShareSpec`.
Map<String, Object?> buildTripShareSpec(
  List<RouteStep> steps,
  PlanEnd from,
  PlanEnd to, {
  required int total,
  ({DateTime depart, DateTime arrive})? timed,
  String city = 'athens',
  Itinerary? itinerary,
}) {
  final rides = steps.where((s) => s.kind != StepKind.walk).toList();
  final planRides = itinerary?.rides ?? const <PlanLeg>[];
  final depart = timed?.depart ?? DateTime.now();
  final arrive = timed?.arrive ?? depart.add(Duration(minutes: total));
  return {
    'from': titleCase(from.label),
    'to': titleCase(to.label),
    'depart': RouteScreen.hm(depart),
    'arrive': RouteScreen.hm(arrive),
    'mins': total,
    'transfers': max(0, rides.length - 1),
    if (from.pts.isNotEmpty && to.pts.isNotEmpty)
      'url': _tripShareUrl(city, from, to),
    'rides': [
      for (var i = 0; i < rides.length; i++)
        {
          'line': rides[i].line ?? '',
          'from': titleCase(rides[i].from),
          'to': titleCase(rides[i].to),
          'headsign': titleCase(rides[i].toward ?? rides[i].to),
          if (_rideDepartAt(
                rides[i],
                i < planRides.length ? planRides[i] : null,
              )
              case final at?)
            'at': RouteScreen.hm(
              DateTime.fromMillisecondsSinceEpoch(at * 1000, isUtc: true),
            ),
        },
    ],
  };
}

int? _rideDepartAt(RouteStep s, PlanLeg? leg) {
  final current = s.departAt;
  if (current != null && current > 0) return current;
  if (leg != null && leg.departAt > 0) {
    final line = leg.line;
    final bare = line == null ? null : line.split(':').last;
    if (bare == null ||
        bare.isEmpty ||
        s.line == null ||
        s.line!.isEmpty ||
        bare == s.line) {
      return leg.departAt;
    }
  }
  return null;
}

/// The trip as a staseis.gr link (web tripUrl.ts / TripPlanner.tripSpec): the city's page with both ends.
String _tripShareUrl(String city, PlanEnd from, PlanEnd to) {
  String coord(double x) => ((x * 1e5).round() / 1e5).toString();
  String point(Pt p) => '${coord(p.$1)},${coord(p.$2)}';
  String label(String s) {
    final t = titleCase(s);
    return t.length > 80 ? t.substring(0, 80) : t;
  }

  return Uri(
    scheme: 'https',
    host: 'staseis.gr',
    path: '/$city',
    queryParameters: {
      'from': point(from.pts.first),
      'fn': label(from.label),
      'to': point(to.pts.first),
      'tn': label(to.label),
    },
  ).toString();
}

void openRoute(
  BuildContext context, {
  required TripIndex ix,
  required List<RouteStep> steps,
  required PlanEnd from,
  required PlanEnd to,
  required bool live,
  List<MetroStation> stations = const [],
  TripDraw? draw,
  ({DateTime depart, DateTime arrive})? timed,
  Itinerary? itinerary,
  PlanResponse? planResponse,
  Itinerary? alternative,
  VoidCallback? onAlternative,
  bool evening = false,
  bool replace = false,
}) {
  final routeDraw = draw ?? _lineTripDraw(context, ix, steps, from, to);
  if (activeTrip.value == null) previewTrip(routeDraw, from, to);
  final navigator = Navigator.of(context);
  final route = MaterialPageRoute<void>(
    settings: RouteSettings(name: context.l10n.plannerTitle),
    builder: (_) => RouteScreen(
      ix: ix,
      steps: steps,
      from: from,
      to: to,
      live: live,
      stations: stations,
      timed: timed,
      draw: routeDraw,
      itinerary: itinerary,
      planResponse: planResponse,
      alternative: alternative,
      onAlternative: onAlternative,
      evening: evening,
    ),
  );
  if (replace) {
    navigator.pushReplacement(route);
  } else {
    navigator.push(route);
  }
}

TripDraw? _lineTripDraw(
  BuildContext context,
  TripIndex ix,
  List<RouteStep> steps,
  PlanEnd from,
  PlanEnd to,
) {
  if (steps.isEmpty || from.pts.isEmpty || to.pts.isEmpty) return null;
  final itinerary = stepItinerary(
    steps,
    from: from,
    to: to,
    startS: 0,
    shapeFor: (step) {
      final stops = ix.l[step.line]?[step.variant];
      final a = step.i, b = step.j;
      if (step.shape.isNotEmpty ||
          stops == null ||
          a == null ||
          b == null ||
          a < 0 ||
          a >= b ||
          b >= stops.length) {
        return step.shape;
      }
      return [
        for (final i in stops.getRange(a, b + 1))
          if (i >= 0 && i < ix.s.length) (ix.s[i].$2, ix.s[i].$3),
      ];
    },
  );
  return planDraw(
    itinerary,
    PlanResponse(
      itineraries: [itinerary],
      lines: {
        for (final step in steps)
          if (step.line case final line? when step.kind != StepKind.walk)
            line: {'color': hex(rideColor(context, step))},
      },
    ),
  );
}

class RouteScreen extends StatelessWidget {
  const RouteScreen({
    super.key,
    required this.ix,
    required this.steps,
    required this.from,
    required this.to,
    required this.live,
    this.stations = const [],
    this.timed,
    this.draw,
    this.itinerary,
    this.evening = false,
    this.planResponse,
    this.alternative,
    this.onAlternative,
  });
  final TripDraw? draw; // the trip's legs for the map; null: not drawn
  final bool evening;
  final Itinerary? itinerary; // a timed trip: the planner's itinerary
  final PlanResponse?
  planResponse; // a timed trip: the planner's answer (line colours)
  final Itinerary? alternative; // a tight trip: the suggested alternative
  final VoidCallback? onAlternative;
  final TripIndex ix;
  final List<RouteStep> steps;
  final PlanEnd from, to;
  final bool live; // leaving now: the buses are live
  final List<MetroStation> stations;
  // A timed trip (the backend's planner): its own times from the timetable, not now plus the estimates.
  final ({DateTime depart, DateTime arrive})? timed;

  // The map with the step's stop, station or place open; back from there reopens the planner and this trip.
  // A station's step opens the station for this trip (its line, way, entrance or exit), never a bus stop.
  Future<void> _show(BuildContext context, int k) async {
    if (steps[k].exit) return;
    final ride = stationRide(steps, k);
    Suburban? sub;
    var exits = cachedMetroExits;
    if (ride != null) {
      final api = Deps.of(context).api;
      if (ride.suburban) {
        try {
          sub = await api.suburban();
        } catch (_) {
          /* the station without its board */
        }
      }
      exits ??= await loadMetroExits();
    }
    final sel = routeStepSel(
      steps,
      k,
      ix: ix,
      from: from,
      to: to,
      stations: stations,
      exits: exits,
      sub: sub,
    );
    if (sel != null && context.mounted) {
      if (activeTrip.value != null) previewTrip(draw, from, to);
      showOnMap(sel, frame: false, keepTripPreview: true);
    }
  }

  static String hm(DateTime d) {
    final w = athensWall(d.toUtc());
    return '${w.hour.toString().padLeft(2, '0')}:${w.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final ride = steps.where((s) => s.kind != StepKind.walk).singleOrNull;
    if (live &&
        timed != null &&
        ride != null &&
        ride.suburban &&
        itinerary != null &&
        planResponse != null) {
      return TrainBoard(
        key: ObjectKey(itinerary),
        step: ride,
        itinerary: itinerary,
        reachMin: totalMinutes(
          steps.takeWhile((s) => s.kind == StepKind.walk).toList(),
        ),
        builder: (reading) => _content(context, reading),
      );
    }
    return _content(context, null);
  }

  Widget _content(BuildContext context, TrainReading? reading) {
    final train = reading?.train;
    final unavailable = reading?.unavailable ?? false;
    int startAt() => max(itinerary!.departAt, Deps.of(context).live.nowS);
    List<RouteStep> trainSteps(int start) => planSteps(
      itinerary!,
      planResponse!,
      ix,
      trainAt: reading?.expectedAt ?? itinerary!.rides.single.departAt,
      startAt: start,
    );
    final start = reading == null ? null : startAt();
    final steps = start == null ? this.steps : trainSteps(start);
    final times = start == null
        ? null
        : stepItinerary(steps, from: from, to: to, startS: start);
    final t = context.tones;
    final l = context.l10n;
    final uncertainRides =
        itinerary?.rides
            .where((ride) => ride.serviceStatus == 'unconfirmed')
            .toList() ??
        const <PlanLeg>[];
    final noticeUri = uncertainRides
        .map((ride) => officialNoticeUri(ride.serviceNoticeUrl))
        .whereType<Uri>()
        .firstOrNull;
    final tight = itinerary == null
        ? null
        : planTightness(itinerary!, nowS: Deps.of(context).live.nowS);
    final changeWaitS = itinerary == null ? null : planChangeWait(itinerary!);
    final tightReason = tight == null
        ? null
        : switch (tight.reason) {
            PlanTightReason.missed => l.plannerTightMissed,
            PlanTightReason.leaveNow => l.plannerTightLeaveNow,
            PlanTightReason.leaveInOne => l.plannerTightLeaveIn(tight.minutes),
            PlanTightReason.changeNow => l.plannerTightChangeNow,
            PlanTightReason.changeInOne => l.plannerTightChangeIn(
              tight.minutes,
            ),
            PlanTightReason.changeInTwo => l.plannerTightChangeIn(
              tight.minutes,
            ),
          };
    final alt = alternative;
    String? altLine;
    if (tight != null && alt != null && itinerary != null) {
      final altMins = (alt.durationS / 60).round();
      final diff = altMins - (itinerary!.durationS / 60).round();
      final depart = hm(
        DateTime.fromMillisecondsSinceEpoch(alt.departAt * 1000, isUtc: true),
      );
      final arrive = hm(
        DateTime.fromMillisecondsSinceEpoch(alt.arriveAt * 1000, isUtc: true),
      );
      altLine =
          '${l.plannerAlternative(depart, arrive, altMins)}${diff == 0 ? ' · ${l.plannerAlternativeSame}' : ' (${diff > 0 ? '+' : ''}$diff′)'}';
    }
    final tm = times == null
        ? timed
        : (
            depart: DateTime.fromMillisecondsSinceEpoch(times.departAt * 1000),
            arrive: DateTime.fromMillisecondsSinceEpoch(times.arriveAt * 1000),
          );
    final total = tm == null
        ? totalMinutes(steps)
        : (tm.arrive.difference(tm.depart).inSeconds / 60).round();
    final firstBus = steps.indexWhere((s) => s.kind == StepKind.bus);
    final firstRide = steps.indexWhere((s) => s.kind != StepKind.walk);
    var before = 0; // minutes from now to the start of each step
    final tiles = <Widget>[];
    for (var k = 0; k < steps.length; k++) {
      final s = steps[k];
      final prev = k > 0 ? steps[k - 1] : null;
      final hideBoardStop =
          s.kind != StepKind.walk &&
          prev != null &&
          prev.kind == StepKind.walk &&
          !prev.entry &&
          !prev.exit &&
          !prev.change &&
          _sameStop(prev.to, prev.toAt, s.from, s.fromAt);
      tiles.add(
        _StepTile(
          ix: ix,
          index: k,
          step: s,
          from: from,
          to: to,
          color: s.kind == StepKind.walk
              ? null
              : rideColor(context, s, plan: planResponse),
          // The rail under a step: a ride's colour; the way into a station or a change, the train's; a walk dotted.
          railColor: switch (s) {
            RouteStep(kind: StepKind.bus || StepKind.metro) => rideColor(
              context,
              s,
              plan: planResponse,
            ),
            RouteStep(entry: true) || RouteStep(change: true)
                when k + 1 < steps.length &&
                    steps[k + 1].kind != StepKind.walk =>
              rideColor(context, steps[k + 1], plan: planResponse),
            _ => null,
          },
          last: k == steps.length - 1,
          live: live,
          timed: tm != null,
          change: k > firstRide,
          reachMin: before, // at the stop: the wait for this bus starts there
          first: k == firstBus,
          firstRide: k == firstRide,
          hideBoardStop: hideBoardStop,
          legIndex: tripLegForStep(draw, s),
          reading: reading,
          toStation: walkToStation(steps, k),
          onMap: s.exit ? null : () => _show(context, k),
          board: boardOfStep(ix, steps, k),
          below:
              s.entry ||
                  s.exit ||
                  (s.kind == StepKind.metro &&
                      k + 1 < steps.length &&
                      outdoorWalk(steps[k + 1]))
              ? StepExitLine(
                  key: ValueKey('routeStepExit$k'),
                  steps: steps,
                  index: k,
                  from: from,
                  to: to,
                  directions: s.exit,
                )
              : null,
          clock: unavailable
              ? null
              : times != null
              ? hm(
                  DateTime.fromMillisecondsSinceEpoch(
                    times.legs[k].departAt * 1000,
                  ),
                )
              : tm == null
              ? null
              : hm(
                  s.departAt != null
                      ? DateTime.fromMillisecondsSinceEpoch(s.departAt! * 1000)
                      : tm.depart.add(Duration(minutes: before + s.wait)),
                ),
        ),
      );
      before += s.min + s.wait;
    }
    final arrive = athensWall(
      (tm?.arrive ?? DateTime.now().add(Duration(minutes: total))).toUtc(),
    ); // as the planner's cards
    final bus = firstBus < 0 ? null : steps[firstBus];
    // Back leaves the followed trip on the map. A jump to the map keeps the preview.
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) leftTripPage();
      },
      child: Scaffold(
        appBar: AppBar(
          scrolledUnderElevation: 0,
          title: Text(
            '${titleCase(from.label)} → ${titleCase(to.label)}',
            maxLines: 2,
            style: const TextStyle(fontSize: 17),
          ),
        ),
        // Unified bottom action bar: follow/start CTA + optional start reminder toggle + Telegram bot share icon.
        bottomNavigationBar: Material(
          color: t.card,
          elevation: 8,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: TripRouteActions(
                enabled: !unavailable && reading?.asked != false,
                steps: steps,
                from: from,
                to: to,
                timed: tm,
                itinerary: itinerary,
                total: total,
                live: live,
                onStart: (background) {
                  if (reading != null && !reading.canStart()) return;
                  final when = reading == null ? null : startAt();
                  startTripFocus(
                    ActiveTrip(
                      from: from,
                      to: to,
                      steps: when == null ? steps : trainSteps(when),
                      draw: draw,
                      planResponse: planResponse,
                      nowS:
                          when ??
                          (tm == null
                              ? null
                              : tm.depart.millisecondsSinceEpoch ~/ 1000),
                      live: live,
                      background: background,
                      evening: evening,
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!unavailable)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final head = Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              '~$total′',
                              style: const TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w700,
                                fontFeatures: Ds.tabular,
                              ),
                            ),
                            const SizedBox(width: 10),
                            if (live || tm != null)
                              Flexible(
                                child: Text(
                                  context.l10n.routeArrive(
                                    '${arrive.hour}:${arrive.minute.toString().padLeft(2, '0')}',
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 15,
                                    color: t.muted,
                                    fontFeatures: Ds.tabular,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (train == null) ...[
                          const SizedBox(height: 2),
                          Text(
                            tm != null
                                ? context.l10n.routeTimedNote
                                : bus == null
                                ? context.l10n.routeEstimateMetro(metroWaitMin)
                                : live
                                ? context.l10n.routeEstimateLive
                                : context.l10n.routeEstimateLater,
                            style: TextStyle(fontSize: 12, color: t.muted),
                          ),
                        ],
                        if (itinerary != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            tight != null
                                ? l.plannerTight
                                : changeWaitS == null
                                ? l.plannerOnTime
                                : l.plannerOnTimeChange(
                                    (changeWaitS / 60).round(),
                                  ),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: tight != null ? t.late : t.onTime,
                            ),
                          ),
                        ],
                      ],
                    );
                    final buttons = [
                      if (draw != null && to.pts.isNotEmpty)
                        OutlinedButton.icon(
                          onPressed: () {
                            if (activeTrip.value != null)
                              previewTrip(draw, from, to);
                            showTripOnMap(
                              draw!,
                              PlaceSel(titleCase(to.label), to.pts.first),
                            );
                          },
                          icon: const Icon(Icons.map_outlined, size: 18),
                          label: Text(context.l10n.routeShowOnMap),
                        ),
                    ];
                    // On a wide screen the buttons sit beside the summary (same height as before they had labels); on a phone
                    // they go under it.
                    if (box.maxWidth >= 600) {
                      return Row(
                        children: [
                          head,
                          const SizedBox(width: 12),
                          Expanded(
                            child: Wrap(
                              alignment: WrapAlignment.end,
                              spacing: 8,
                              runSpacing: 8,
                              children: buttons,
                            ),
                          ),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        head,
                        const SizedBox(height: 8),
                        Wrap(spacing: 8, runSpacing: 8, children: buttons),
                      ],
                    );
                  },
                ),
              ),
            Divider(height: 1, color: t.rule),
            if (uncertainRides.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                child: Material(
                  color: t.late.withValues(alpha: .10),
                  borderRadius: BorderRadius.circular(Ds.rSm),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
                    child: Row(
                      children: [
                        Icon(
                          Icons.warning_amber_outlined,
                          size: 19,
                          color: t.late,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            context.l10n.plannerServiceUnconfirmed,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: t.late,
                            ),
                          ),
                        ),
                        if (noticeUri case final url?)
                          TextButton(
                            onPressed: () => launchUrl(
                              url,
                              mode: LaunchMode.externalApplication,
                            ),
                            child: Text(context.l10n.plannerServiceNotice),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            if (tight != null)
              Padding(
                key: const ValueKey('plannerTightBox'),
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                child: Material(
                  color: t.late.withValues(alpha: .10),
                  borderRadius: BorderRadius.circular(Ds.rSm),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
                    child: Row(
                      children: [
                        Icon(
                          Icons.warning_amber_outlined,
                          size: 19,
                          color: t.late,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tightReason!,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: t.late,
                                ),
                              ),
                              if (altLine != null) ...[
                                const SizedBox(height: 2),
                                Text(
                                  altLine,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: t.muted,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (onAlternative != null)
                          TextButton(
                            onPressed: onAlternative,
                            child: Text(l.plannerSeeAlternative),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  ...tiles,
                  if (evening)
                    TextButton.icon(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.alt_route),
                      label: Text(context.l10n.eveningOptions),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Single compact bottom action bar for a planned trip:
/// primary «Ξεκίνα στις {time} · Ακολούθησε» (or «Ακολούθησε τη διαδρομή»), compact reminder toggle
/// (timed trips), and compact Telegram bot share icon button.
class TripRouteActions extends StatefulWidget {
  const TripRouteActions({
    super.key,
    this.enabled = true,
    required this.steps,
    required this.from,
    required this.to,
    required this.timed,
    required this.total,
    this.live = true,
    this.onStart,
    this.itinerary,
  });

  final bool enabled;
  final List<RouteStep> steps;
  final PlanEnd from, to;
  final ({DateTime depart, DateTime arrive})? timed;
  final Itinerary? itinerary;
  final int total;
  final bool live;
  final ValueChanged<bool>? onStart;

  @override
  State<TripRouteActions> createState() => _TripRouteActionsState();
}

class _TripRouteActionsState extends State<TripRouteActions> {
  bool _remindOn = false, _busy = false;

  int get _now =>
      Deps.maybeOf(context)?.live.nowS ??
      DateTime.now().millisecondsSinceEpoch ~/ 1000;

  int? get _atS {
    final d = widget.timed?.depart;
    return d == null ? null : d.millisecondsSinceEpoch ~/ 1000;
  }

  String? get _time =>
      widget.timed == null ? null : RouteScreen.hm(widget.timed!.depart);

  String? get _key {
    final at = _atS;
    return at == null ? null : '${widget.from.label}→${widget.to.label}@$at';
  }

  @override
  void initState() {
    super.initState();
    unawaited(_sync());
  }

  @override
  void didUpdateWidget(TripRouteActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.timed?.depart != widget.timed?.depart ||
        oldWidget.from.label != widget.from.label ||
        oldWidget.to.label != widget.to.label) {
      _remindOn = false;
      unawaited(_sync());
    }
  }

  Future<void> _sync() async {
    StartReminder? armed;
    try {
      armed = await AlertService.startReminder();
    } catch (_) {
      /* nothing saved */
    }
    if (!mounted) return;
    setState(
      () => _remindOn = armed != null && armed.key == _key && armed.at > _now,
    );
  }

  Future<void> _toggleRemind(bool on) async {
    final l = context.l10n, key = _key, at = _atS, time = _time;
    if (_busy || key == null || at == null || time == null) return;
    setState(() => _busy = true);
    try {
      if (on) {
        if (!await AlertService.ensurePermissions(context)) return;
        await AlertService.setStartReminder(
          key,
          at,
          l.routeStartReminderNow,
          l.routeStartReminderBody(
            titleCase(widget.from.label),
            titleCase(widget.to.label),
            time,
          ),
        );
      } else {
        await AlertService.cancelStartReminder();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.routeStartReminderFailed)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await _sync();
  }

  Future<void> _share() async {
    if (_busy) return;
    final l = context.l10n, key = _key;
    final city = Deps.maybeOf(context)?.store.city.id ?? 'athens';
    final spec = buildTripShareSpec(
      widget.steps,
      widget.from,
      widget.to,
      total: widget.total,
      timed: widget.timed,
      city: city,
      itinerary: widget.itinerary,
    );
    final text = routeShareText(
      l,
      widget.steps,
      widget.from,
      widget.to,
      total: widget.total,
      timed: widget.timed,
      spec: spec,
    );
    setState(() => _busy = true);
    var opened = false;
    var usedBot = false;
    try {
      final token = await tripTelegramRequester(spec, city);
      usedBot = token != null && _tgTripToken.hasMatch(token);
      final url = spec['url'];
      final uri = usedBot
          ? Uri.https('t.me', '/$_tgBotName', {'start': token})
          : Uri.https('t.me', '/share/url', {
              if (url is String && url.isNotEmpty) 'url': url,
              'text': text,
            });
      opened = await tripShareLauncher(uri);
    } catch (_) {
      /* no Telegram on this device */
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (!opened) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.routeTelegramFailed)));
    } else if (usedBot && key == _key) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.routeTelegramBotOpened)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final now = _now;
    final at = _atS, time = _time;
    final past = at != null && at <= now;
    final armed = _remindOn && at != null && !past;
    final mins = at == null ? 0 : (at - now) ~/ 60;
    final background = Deps.maybeOf(context)?.store.liveDefault ?? true;
    final primaryLabel =
        time != null && (!widget.live || (at != null && at > now + 60))
        ? l.routeStartAtFollow(time)
        : l.routeFollowTrip;
    final reminderTip = at != null && time != null
        ? armed
              ? mins > 0
                    ? l.routeStartReminderSoon(time, mins)
                    : l.routeStartReminderArmed(time)
              : l.routeStartReminder
        : l.routeStartReminder;
    final start = widget.onStart;
    if (start == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (at != null && time != null)
            SwitchListTile(
              key: const ValueKey('routeStartReminder'),
              title: Text(l.routeStartReminder),
              subtitle: armed ? Text(reminderTip) : null,
              value: armed,
              onChanged: _busy || past ? null : _toggleRemind,
            ),
          ListTile(
            key: const ValueKey('routeShareTelegram'),
            leading: const Icon(Icons.send_outlined),
            title: Text(l.routeShareTelegram),
            onTap: _busy ? null : _share,
          ),
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            key: const ValueKey('routeFollowTripBtn'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: widget.enabled ? () => start(background) : null,
            icon: const Icon(Icons.navigation, size: 20),
            label: Text(
              primaryLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        if (at != null && time != null) ...[
          const SizedBox(width: 8),
          IconButton.filledTonal(
            key: const ValueKey('routeStartReminder'),
            isSelected: armed,
            tooltip: reminderTip,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(Icons.notifications_outlined),
            selectedIcon: const Icon(Icons.notifications_active),
            onPressed: _busy || past ? null : () => _toggleRemind(!armed),
          ),
        ],
        const SizedBox(width: 8),
        IconButton.filledTonal(
          key: const ValueKey('routeShareTelegram'),
          tooltip: l.routeShareTelegram,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: const Icon(Icons.send_outlined),
          onPressed: _busy ? null : _share,
        ),
      ],
    );
  }
}

bool _sameStop(String aName, Pt? aAt, String bName, Pt? bAt) {
  if (aName.isNotEmpty && bName.isNotEmpty && fold(aName) == fold(bName))
    return true;
  if (aAt != null && bAt != null && distM(aAt, bAt) <= 30) return true;
  return false;
}

/// A step's title: «Περπάτα ως Σύνταγμα», «Ανέβα στο 040 προς Χ», «Μετρό M1: Α → Β», «Προαστιακός Πειραιάς –
/// Αεροδρόμιο: Α → Β» (a corridor by its name, never its code), the station's own steps.
/// [toStation]: the walk ends at a metro or tram station.
/// [compact]: omit the line number on bus steps where [LineBadge] already shows it.
String routeStepTitle(
  BuildContext context,
  RouteStep s, {
  bool toStation = false,
  bool compact = false,
}) {
  final l = context.l10n;
  return switch (s.kind) {
    StepKind.walk =>
      s.entry
          ? l.routeStationEntry(titleCase(s.from))
          : s.change
          ? l.routeStationChange(stepLineName(s), titleCase(s.from))
          : s.exit
          ? l.routeStationExit(titleCase(s.from))
          : s.to.isEmpty
          ? l.routeWalkToDest
          : s.from.isEmpty
          ? (toStation
                ? l.routeWalkToStation(titleCase(s.to))
                : l.routeWalkToStop(titleCase(s.to)))
          : l.routeWalkTo(titleCase(s.to)),
    StepKind.bus =>
      compact
          ? (s.toward != null && s.toward!.isNotEmpty
                ? l.routeToward(titleCase(s.toward!))
                : titleCase(s.from))
          : (s.toward == null
                ? l.routeBoard('${s.line}')
                : l.routeBoardToward('${s.line}', titleCase(s.toward!))),
    StepKind.metro =>
      '${s.suburban
          ? l.commonSuburban
          : (s.line ?? '').startsWith('T')
          ? l.commonTram
          : l.commonMetro} ${stepLineName(s)}: ${titleCase(s.from)} → ${titleCase(s.to)}',
  };
}

/// The trip as a message to share (Telegram): ends, time and changes, and each ride's line, direction and stops;
/// [spec] adds each ride's departure time when the trip has one.
String routeShareText(
  AppLocalizations l,
  List<RouteStep> steps,
  PlanEnd from,
  PlanEnd to, {
  int? total,
  ({DateTime depart, DateTime arrive})? timed,
  Map<String, Object?>? spec,
}) {
  final rides = steps.where((s) => s.kind != StepKind.walk).toList();
  final specRides =
      (spec?['rides'] as List?)
          ?.whereType<Map>()
          .cast<Map<String, Object?>>()
          .toList() ??
      const <Map<String, Object?>>[];
  final changes = max(0, rides.length - 1);
  final parts = <String>[
    l.routeShareHeader(titleCase(from.label), titleCase(to.label)),
    if (timed != null) l.routeShareStart(RouteScreen.hm(timed.depart)),
    [
      if (timed != null)
        '${RouteScreen.hm(timed.depart)} → ${RouteScreen.hm(timed.arrive)}',
      '~${total ?? totalMinutes(steps)}′',
      l.plannerChanges(changes),
    ].join(' · '),
  ];
  for (var i = 0; i < rides.length; i++) {
    final s = rides[i];
    final line = s.kind == StepKind.metro
        ? '${s.suburban
              ? l.commonSuburban
              : (s.line ?? '').startsWith('T')
              ? l.commonTram
              : l.commonMetro} ${stepLineName(s)}'
        : '${s.line}';
    final at = i < specRides.length && specRides[i]['line'] == (s.line ?? '')
        ? specRides[i]['at'] as String?
        : null;
    parts.add(
      '${at == null ? '' : '$at '}${l.routeShareRide(line, titleCase(s.toward ?? s.to), titleCase(s.from), titleCase(s.to))}',
    );
  }
  return parts.join('\n');
}

/// A line inside a trip sentence («Περιμένεις το …», «μετά το … στις 10:10»): a Προαστιακός corridor as «Προαστιακό
/// Πειραιάς – Αεροδρόμιο» (its name from step [s] when it rides that line, else by its code), else [line] itself.
String tripLine(AppLocalizations l, String line, [RouteStep? s]) {
  final name =
      (s != null && s.line == line ? s.lineName : null) ??
      suburbanCorridorName(line);
  return name == null ? line : l.tripSuburbanLine(name);
}

/// The walk at [k] ends at a metro, tram or suburban station: the train or the way into its station is next.
bool walkToStation(List<RouteStep> steps, int k) =>
    k + 1 < steps.length &&
    steps[k].kind == StepKind.walk &&
    (steps[k + 1].kind == StepKind.metro || steps[k + 1].entry);

/// The train a station's step belongs to: the step itself, the train after the way in, a change or the street
/// walk to the station. Null for bus, exit and ordinary walking steps.
RouteStep? stationRide(List<RouteStep> steps, int k) {
  if (k < 0 || k >= steps.length) return null;
  final s = steps[k];
  RouteStep? train(RouteStep? x) => x?.kind == StepKind.metro ? x : null;
  if (s.kind == StepKind.metro) return s;
  if (s.kind == StepKind.bus) return null;
  if (s.exit) return null;
  if (s.entry || s.change || walkToStation(steps, k))
    return train(
      steps.skip(k + 1).where((x) => x.kind != StepKind.walk).firstOrNull,
    );
  return null;
}

/// What a step's map action opens. A station's step (a train, the way in, a change, the
/// street walk to it) opens that station for the trip ([StationSel.fromTrip]): its line and way, the entrance or
/// exit of the step; a Προαστιακός station by its railway.gov.gr id ([sub]) for its live board. A bus step opens
/// its stop, a walk to a bus its stop, and the walk to the trip's end the place itself. Null: nothing to show.
MapSel? routeStepSel(
  List<RouteStep> steps,
  int k, {
  required TripIndex ix,
  required PlanEnd from,
  required PlanEnd to,
  List<MetroStation> stations = const [],
  MetroExits? exits,
  Suburban? sub,
}) {
  if (k < 0 || k >= steps.length) return null;
  final s = steps[k];
  if (s.exit) return null;
  final ride = stationRide(steps, k);
  if (ride != null) {
    final atStation =
        s.kind == StepKind.walk &&
        !s.entry &&
        !s.change &&
        !s.exit; // the street walk to it
    final name = atStation
        ? s.to
        : s.kind == StepKind.metro
        ? s.from
        : s.from.isNotEmpty
        ? s.from
        : ride.from;
    final at = (atStation ? s.toAt : s.fromAt) ?? ride.fromAt;
    if (at == null) return null;
    // The step that names an entrance or exit: this one, or the way in after the walk, or before the train.
    final exitStep = s.entry
        ? k
        : atStation && k + 1 < steps.length && steps[k + 1].entry
        ? k + 1
        : s.kind == StepKind.metro && k > 0 && steps[k - 1].entry
        ? k - 1
        : null;
    final e = exitStep == null
        ? null
        : stepExit(exits, steps, exitStep, from: from, to: to)?.exit;
    final toward = ride.toward;
    if (ride.suburban && sub != null) {
      final st = railStationFor(sub, stopId: ride.fromStop, name: name, at: at);
      if (st != null) {
        final other = railStationFor(
          sub,
          stopId: ride.toStop,
          name: ride.to,
          at: ride.toAt,
        );
        return StationSel(
          st.name,
          (st.lat, st.lon),
          lines: st.corridors.toSet().toList(),
          railId: st.id,
          focusLine: railCorridorOf(sub, st, other),
          focusToward: toward,
          focusExit: e?.name,
          focusExitAt: e?.at,
          fromTrip: true,
        );
      }
    }
    final known = stations
        .where(
          (x) => fold(x.name) == fold(name) && distM((x.lat, x.lon), at) <= 250,
        )
        .fold<MetroStation?>(
          null,
          (best, x) =>
              best == null ||
                  distM((x.lat, x.lon), at) < distM((best.lat, best.lon), at)
              ? x
              : best,
        );
    return StationSel(
      name,
      at,
      lines:
          known?.lines ?? [if (ride.line case final l? when !ride.suburban) l],
      focusLine: ride.line,
      focusToward: toward,
      focusExit: e?.name,
      focusExitAt: e?.at,
      fromTrip: true,
    );
  }
  StopSel stop(String name, Pt at, {String? stopId}) => StopSel(
    StopRef(
      name: name,
      lat: at.$1,
      lon: at.$2,
      lines: linesAt(ix, name, at.$1, at.$2, stopId: stopId),
      stopId: stopId,
    ),
  );
  if (s.kind == StepKind.bus) {
    final at = s.fromAt ?? s.toAt;
    return at == null
        ? null
        : stop(
            s.fromAt != null ? s.from : s.to,
            at,
            stopId: stopIdOfStep(ix, s, board: s.fromAt != null),
          );
  }
  // A street walk: to the stop of the bus after it, else to where it ends (the trip's end, a place).
  if (k + 1 < steps.length &&
      steps[k + 1].kind == StepKind.bus &&
      s.toAt != null &&
      s.to.isNotEmpty) {
    return stop(s.to, s.toAt!, stopId: stopIdOfStep(ix, steps[k + 1]));
  }
  final target = walkTarget(s, to);
  if (s.to.isEmpty || s.toAt == null)
    return target == null
        ? null
        : PlaceSel(titleCase(s.to.isEmpty ? to.label : s.to), target);
  return stop(
    s.to,
    s.toAt!,
    stopId: stopIdAt(ix, s.to, s.toAt!.$1, s.toAt!.$2),
  );
}

/// The board step [k] opens in place: a bus ride's boarding stop, or a walk step whose next step is NOT
/// a ride boarding at that same stop (one dropdown per stop). Null for stations and the walk to the trip's end.
StepBoard? boardOfStep(TripIndex ix, List<RouteStep> steps, int k) {
  if (k < 0 || k >= steps.length) return null;
  // Stations have their own card. The way out has no board.
  if (stationRide(steps, k) != null) return null;
  final s = steps[k];
  if (s.exit) return null;
  final walk = s.kind == StepKind.walk;
  // Avoid double stop dropdowns: only the ride step owns the dropdown when the walk ends at its boarding stop.
  if (walk && k + 1 < steps.length) {
    final next = steps[k + 1];
    if (next.kind == StepKind.bus &&
        _sameStop(s.to, s.toAt, next.from, next.fromAt))
      return null;
  }
  final ride = s.kind == StepKind.bus
      ? s
      : walk
      ? steps.skip(k + 1).where((x) => x.kind != StepKind.walk).firstOrNull
      : null;
  if (ride == null || ride.kind != StepKind.bus) return null;
  // A walk names the stop it ends at; a ride names the stop it boards at.
  final name = walk
      ? (s.to.isNotEmpty ? s.to : ride.from)
      : (s.fromAt != null ? s.from : s.to);
  final at = walk ? (s.toAt ?? ride.fromAt) : (s.fromAt ?? ride.toAt);
  if (name.isEmpty || at == null) return null;
  final stopId = stopIdOfStep(ix, ride);
  final lines = linesAt(ix, name, at.$1, at.$2, stopId: stopId);
  // A preview without the stop index: the ride's own line, so the board still asks its stop.
  return (
    name: name,
    at: at,
    lines: lines.isEmpty ? [if (ride.line != null) ride.line!] : lines,
    stopId: stopId,
  );
}

/// The suburban corridor a ride from [st] to [other] runs on: the one through both; without [other], the
/// station's only one. Null when that is not known.
String? railCorridorOf(Suburban sub, RailStation st, RailStation? other) {
  if (other == null)
    return st.corridors.toSet().length == 1 ? st.corridors.first : null;
  for (final e in sub.corridors.entries) {
    if (e.value.stations.contains(st.id) && e.value.stations.contains(other.id))
      return e.key;
  }
  return null;
}

/// The named entrance or exit nearest to where the trip comes from or goes on. A metro ride can name its
/// exit directly when a street walk follows it. A tram stop has no named metro exits.
({MetroExit exit, bool entry})? stepExit(
  MetroExits? exits,
  List<RouteStep> steps,
  int index, {
  required PlanEnd from,
  required PlanEnd to,
}) {
  if (exits == null || index < 0 || index >= steps.length) return null;
  final s = steps[index];
  if (s.kind == StepKind.metro) {
    // Timed results can go directly from a ride to a street walk, without an exit leg.
    if (stepSuburban(s) ||
        (s.line ?? '').startsWith('T') ||
        index + 1 >= steps.length)
      return null;
    final next = steps[index + 1];
    if (!outdoorWalk(next))
      return null; // no named exit for an internal transfer
    final p = walkTarget(next, to);
    if (p == null || s.to.isEmpty) return null;
    final e = exits.bestExit(s.to, p, at: s.toAt);
    return e == null ? null : (exit: e, entry: false);
  }
  if (s.kind != StepKind.walk || !(s.entry || s.exit)) return null;
  // The train it leaves or boards: a tram stop has no exits.
  final ride = s.exit
      ? steps.take(index).where((x) => x.kind != StepKind.walk).lastOrNull
      : steps.skip(index + 1).where((x) => x.kind != StepKind.walk).firstOrNull;
  if ((ride?.line ?? '').startsWith('T')) return null;
  Pt? p;
  if (s.exit) {
    final next = index + 1 < steps.length ? steps[index + 1] : null;
    p = next == null
        ? null
        : next.kind == StepKind.walk
        ? walkTarget(next, to) ?? next.toAt
        : next.fromAt;
    p ??= to.pts.firstOrNull;
  } else {
    final prev = index > 0 ? steps[index - 1] : null;
    p = prev == null
        ? null
        : prev.kind == StepKind.walk
        ? walkStart(prev, from) ?? prev.fromAt
        : prev.toAt;
    p ??= from.pts.firstOrNull;
  }
  if (p == null) return null;
  final e = exits.bestExit(s.from, p, at: s.fromAt);
  return e == null ? null : (exit: e, entry: s.entry);
}

/// «Έξοδος: Πλατεία Συντάγματος» (or «Είσοδος: …») under a station step or metro ride, with a lift icon
/// when available. Reads the exits once from the bundled asset.
class StepExitLine extends StatefulWidget {
  const StepExitLine({
    super.key,
    required this.steps,
    required this.index,
    required this.from,
    required this.to,
    this.color,
    this.top = 4,
    this.directions = false,
  });
  final List<RouteStep> steps;
  final int index;
  final PlanEnd from, to;
  final Color? color; // the text's; the theme's muted when null
  final double top;
  final bool directions;

  @override
  State<StepExitLine> createState() => _StepExitLineState();
}

class _StepExitLineState extends State<StepExitLine> {
  MetroExits? _exits = cachedMetroExits;

  @override
  void initState() {
    super.initState();
    if (_exits == null) {
      loadMetroExits().then((e) {
        if (mounted) setState(() => _exits = e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final got = stepExit(
      _exits,
      widget.steps,
      widget.index,
      from: widget.from,
      to: widget.to,
    );
    if (got == null) {
      if (!widget.directions) return const SizedBox.shrink();
      final step = widget.steps[widget.index];
      final point = step.toAt ?? step.fromAt;
      return point != null
          ? TextButton.icon(
              onPressed: () => openWalk(point),
              icon: const Icon(Icons.open_in_new, size: 16),
              label: Text(context.l10n.routeWalkMaps),
            )
          : const SizedBox.shrink();
    }
    final c = widget.color ?? context.tones.muted;
    final l = context.l10n;
    final name = got.exit.name!;
    return Padding(
      padding: EdgeInsets.only(top: widget.top),
      child: Row(
        children: [
          Icon(Icons.exit_to_app, size: 16, color: c),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              got.entry ? l.routeEntryVia(name) : l.routeExitVia(name),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: c,
              ),
            ),
          ),
          if (got.exit.wheelchair) ...[
            const SizedBox(width: 6),
            Tooltip(
              message: l.stationExitElevator,
              child: Icon(Icons.accessible, size: 16, color: c),
            ),
          ],
          if (widget.directions)
            IconButton(
              tooltip: l.routeWalkMapsTip,
              onPressed: () => openWalk(got.exit.at),
              icon: const Icon(Icons.open_in_new, size: 18),
            ),
        ],
      ),
    );
  }
}

/// What a step opens in place: the board of the stop the rider boards at (a ride's step, or the walk that
/// ends at it). [stopId] is that stop's id on the server, when the stop index knows it.
typedef StepBoard = ({String name, Pt at, List<String> lines, String? stopId});

class _StepTile extends StatefulWidget {
  const _StepTile({
    required this.ix,
    required this.index,
    required this.step,
    required this.from,
    required this.to,
    required this.color,
    required this.railColor,
    required this.last,
    required this.live,
    this.timed = false,
    this.change = true,
    required this.reachMin,
    required this.first,
    this.firstRide = false,
    this.hideBoardStop = false,
    this.legIndex,
    this.reading,
    required this.toStation,
    required this.onMap,
    this.clock,
    this.below,
    this.board,
  });
  final String? clock; // a timed trip: when this step starts («08:07»)
  final Widget? below; // under the title: a station's entrance or exit
  final TripIndex ix;
  final int index;
  final RouteStep step;
  final PlanEnd from, to; // the trip's ends: the first and last walk's places
  final Color? color; // a ride's line colour
  final Color?
  railColor; // the rail under the step in a colour, 5 px; null: a dotted walk
  final bool last, live, first;
  final TrainReading? reading;
  final bool
  firstRide; // the trip's first ride of any kind: «φύγε σε N′» for a train too
  final bool hideBoardStop; // preceding walk ended at this exact boarding stop
  final int? legIndex; // feature index in tripDraw.geo for map highlight
  final bool change; // a ride after another: its wait is a change; the first ride's is a wait at the stop
  final bool timed; // the backend's times: a change waits a known time, not «a train every few minutes»
  final bool toStation; // the walk ends at a metro or tram station
  final int reachMin;
  final VoidCallback? onMap;
  final StepBoard? board; // the stop whose board this step opens in place; null: the step opens on the map

  @override
  State<_StepTile> createState() => _StepTileState();
}

class _StepTileState extends State<_StepTile> {
  bool _open = false; // the step's board, under its head

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final s = widget.step;
    final board = widget.board;
    final station =
        s.entry ||
        s.exit ||
        s.change; // the station's own minutes: stairs, not a walk
    final street = outdoorWalk(s);
    final Widget node = switch (s.kind) {
      StepKind.walk when station => Container(
        width: 12,
        height: 12,
        margin: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: t.card,
          border: Border.all(color: widget.railColor ?? t.muted, width: 2.5),
        ),
      ),
      StepKind.walk => Icon(Icons.directions_walk, color: t.muted),
      _ => Container(
        width: 18,
        height: 18,
        margin: const EdgeInsets.symmetric(vertical: 3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: t.card,
          border: Border.all(color: widget.color ?? t.ink, width: 3.5),
        ),
      ),
    };
    final title = routeStepTitle(
      context,
      s,
      toStation: widget.toStation,
      compact: true,
    );
    final List<String> lines = switch (s.kind) {
      StepKind.walk => const [],
      StepKind.bus => [
        if (!widget.hideBoardStop && s.from.isNotEmpty)
          context.l10n.routeStop(titleCase(s.from)),
        '${context.l10n.routeGetOff(titleCase(s.to))} · ${context.l10n.stopsCount(s.stops)}',
        if (s.wait > 0)
          widget.change
              ? context.l10n.routeChangeWait(s.wait)
              : context.l10n.routeStopWait(s.wait),
        if (widget.timed)
          s.missedDeparture
              ? context.l10n.plannerMissedDeparture
              : s.liveDeparture
              ? context.l10n.plannerLiveDeparture
              : context.l10n.plannerScheduled,
      ],
      StepKind.metro => [
        if (s.to.isNotEmpty) context.l10n.routeGetOff(titleCase(s.to)),
        if (!widget.timed) context.l10n.routeTrainEvery(s.wait),
        if (widget.timed && s.stops > 0) context.l10n.stopsCount(s.stops),
        if (s.missedDeparture) context.l10n.plannerMissedDeparture,
        if (widget.timed && widget.reading?.train == null && s.wait > 0)
          widget.change
              ? context.l10n.routeChangeWait(s.wait)
              : context.l10n.routeStopWait(s.wait),
      ],
    };
    // A street walk: its routed metres when the planner gives them, else straight line, and Google Maps to where it ends.
    final a = street ? walkStart(s, widget.from) : null,
        b = street ? walkTarget(s, widget.to) : null;
    final rawMetres = street && s.distanceM != null && s.distanceM! > 0
        ? roundWalkM(s.distanceM!.toDouble())
        : (a != null && b != null ? roundWalkM(distM(a, b)) : null);
    final metres = rawMetres != null && rawMetres >= 20 ? rawMetres : null;
    final mins = Text(
      '${s.min}′',
      style: TextStyle(fontSize: 15, color: t.muted),
    );
    // The board's caret, where the step can open one; a station's step opens on the map instead.
    final caret = board == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(left: 2),
            child: Icon(
              _open ? Icons.expand_less : Icons.expand_more,
              size: 20,
              color: t.muted,
            ),
          );
    final Widget head = switch (s.kind) {
      StepKind.walk when station => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: BorderRadius.circular(Ds.rMd),
        ),
        child: Row(
          children: [
            Icon(Icons.stairs_outlined, size: 18, color: t.muted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 6),
            mins,
          ],
        ),
      ),
      _ =>
        s.kind != StepKind.walk && s.altLines.isNotEmpty
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (s.kind == StepKind.bus)
                              LineBadge(s.line!)
                            else ...[
                              Icon(railIcon(s), color: widget.color),
                              LineBadge(stepLineName(s)),
                            ],
                            for (final alt in s.altLines.take(2))
                              LineBadge(alt),
                            if (s.altLines.length > 2)
                              Text(
                                '+${s.altLines.length - 2}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: t.muted,
                                  fontFeatures: Ds.tabular,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      mins,
                      ?caret,
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    context.l10n.plannerFirstToArrive,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: t.muted,
                    ),
                  ),
                ],
              )
            : Row(
                children: [
                  if (s.kind == StepKind.bus) ...[
                    LineBadge(s.line!),
                    const SizedBox(width: 8),
                  ],
                  if (s.kind == StepKind.metro) ...[
                    Icon(railIcon(s), color: widget.color),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  mins,
                  ?caret,
                ],
              ),
    };
    void selectLeg({required bool toggle}) {
      final idx = widget.legIndex;
      if (idx == null) return;
      tripPreviewLeg.value = toggle && tripPreviewLeg.value == idx ? null : idx;
    }

    final VoidCallback? onTap = board != null
        ? () {
            final opening = !_open;
            setState(() => _open = opening);
            if (widget.legIndex != null) {
              tripPreviewLeg.value = opening
                  ? widget.legIndex
                  : (tripPreviewLeg.value == widget.legIndex
                        ? null
                        : tripPreviewLeg.value);
            }
          }
        : widget.legIndex == null
        ? null
        : () => selectLeg(toggle: true);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 44,
            child: Column(
              children: [
                const SizedBox(height: 10),
                if (widget.clock case final c?)
                  Text(
                    c,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: t.muted,
                      fontFeatures: Ds.tabular,
                    ),
                  ),
                node,
                if (!widget.last)
                  Expanded(
                    child: Center(
                      child: widget.railColor != null
                          ? Container(
                              width: 5,
                              decoration: BoxDecoration(
                                color: widget.railColor,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            )
                          : CustomPaint(
                              size: const Size(3, double.infinity),
                              painter: _Dots(t.muted),
                            ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ValueListenableBuilder<int?>(
                  valueListenable: tripPreviewLeg,
                  builder: (context, selectedLeg, _) {
                    final focused =
                        widget.legIndex != null &&
                        selectedLeg == widget.legIndex;
                    return Material(
                      color: focused ? t.indicator : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      child: AccessibleTap(
                        key: ValueKey('routeStepTap${widget.index}'),
                        selected: focused,
                        borderRadius: BorderRadius.circular(12),
                        onTap: onTap,
                        onHover: (hover) {
                          if (widget.legIndex == null || _open) return;
                          if (hover ||
                              tripPreviewLeg.value == widget.legIndex) {
                            tripPreviewLeg.value = hover
                                ? widget.legIndex
                                : null;
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(6, 10, 6, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (board == null && widget.onMap != null)
                                Row(
                                  children: [
                                    Expanded(child: head),
                                    IconButton(
                                      key: ValueKey(
                                        'routeStepMap${widget.index}',
                                      ),
                                      tooltip: context.l10n.routeStepOnMap,
                                      onPressed: widget.onMap,
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(
                                        Icons.map_outlined,
                                        size: 18,
                                      ),
                                    ),
                                  ],
                                )
                              else
                                head,
                              ?widget.below,
                              for (final l in lines)
                                Text(
                                  l,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: t.muted,
                                  ),
                                ),
                              if (street && (metres != null || b != null))
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: metres == null
                                            ? const SizedBox()
                                            : Text(
                                                context.l10n.routeWalkDist(
                                                  metres,
                                                ),
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  color: t.muted,
                                                ),
                                              ),
                                      ),
                                      if (b != null)
                                        Flexible(
                                          flex: 2,
                                          child: Tooltip(
                                            message:
                                                context.l10n.routeWalkMapsTip,
                                            child: OutlinedButton(
                                              key: ValueKey(
                                                'routeWalkMaps${widget.index}',
                                              ),
                                              style: OutlinedButton.styleFrom(
                                                shape: const StadiumBorder(),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 12,
                                                    ),
                                                minimumSize: const Size(0, 40),
                                                visualDensity:
                                                    VisualDensity.compact,
                                              ),
                                              onPressed: () => openWalk(b),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(
                                                    Icons.directions_walk,
                                                    size: 18,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Flexible(
                                                    child: Text(
                                                      context
                                                          .l10n
                                                          .routeWalkMaps,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  const Icon(
                                                    Icons.open_in_new,
                                                    size: 14,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              // Show live vs scheduled status on every bus leg (including transfer legs).
                              if (s.kind == StepKind.bus &&
                                  widget.live &&
                                  s.variant != null)
                                _NextBus(
                                  ix: widget.ix,
                                  step: s,
                                  reachMin: widget.reachMin,
                                  first: widget.first,
                                )
                              else if (s.kind == StepKind.bus)
                                const Padding(
                                  padding: EdgeInsets.only(top: 4),
                                  child: _StatusChip(live: false),
                                ),
                              if (s.kind == StepKind.metro &&
                                  widget.live &&
                                  s.suburban)
                                if (widget.reading case final result?)
                                  _TrainLine(
                                    s,
                                    widget.reachMin,
                                    widget.firstRide,
                                    result,
                                  )
                                else
                                  TrainBoard(
                                    key: ObjectKey(s),
                                    step: s,
                                    reachMin: widget.reachMin,
                                    builder: (result) => _TrainLine(
                                      s,
                                      widget.reachMin,
                                      widget.firstRide,
                                      result,
                                    ),
                                  )
                              else if (s.kind == StepKind.metro &&
                                  widget.live &&
                                  !s.suburban)
                                _NextStasy(
                                  key: ValueKey('routeStasy${widget.index}'),
                                  step: s,
                                  reachMin: widget.reachMin,
                                  first: widget.firstRide,
                                )
                              else if (s.kind == StepKind.metro)
                                const Padding(
                                  padding: EdgeInsets.only(top: 4),
                                  child: _StatusChip(live: false),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
                // Under the step's head, not on another screen: the lines and their next minutes, and the way
                // to the stop's own card. Its taps are its own (outside the step's tap target).
                if (_open && board != null)
                  InlineStopBoard(
                    name: board.name,
                    lat: board.at.$1,
                    lon: board.at.$2,
                    lines: board.lines,
                    stopId: board.stopId,
                    onCard: widget.onMap!,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact native status tag («Live» vs «Πρόγρ.») — no decorative dot inside the chip.
class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.live});
  final bool live;

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: live ? t.onTime.withValues(alpha: .12) : t.surface,
        border: Border.all(
          color: live ? t.onTime.withValues(alpha: .45) : t.rule,
        ),
        borderRadius: BorderRadius.circular(Ds.rSm),
      ),
      child: Text(
        live ? l.routeLiveShort : l.routeScheduledShort,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: live ? t.onTime : t.muted,
          fontFeatures: Ds.tabular,
        ),
      ),
    );
  }
}

// A walk's rail: round dots down the middle.
class _Dots extends CustomPainter {
  const _Dots(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    for (var y = 3.0; y < size.height; y += 8) {
      canvas.drawCircle(Offset(size.width / 2, y), 1.6, p);
    }
  }

  @override
  bool shouldRepaint(_Dots old) => old.color != color;
}

// The next bus of the step's direction that there is time to reach the stop for, live, every 30 s.
class _NextBus extends StatefulWidget {
  const _NextBus({
    required this.ix,
    required this.step,
    required this.reachMin,
    required this.first,
  });
  final TripIndex ix;
  final RouteStep step;
  final int reachMin; // minutes until the user is at the stop
  final bool first; // the first bus: «φύγε σε N′» and «Φύγε εγκαίρως»

  @override
  State<_NextBus> createState() => _NextBusState();
}

class _NextBusState extends State<_NextBus>
    with WidgetsBindingObserver, ActivePollMixin {
  List<Arrival> _arrivals = [];
  int _at = 0;
  bool _asked = false;
  Timer? _timer;

  void _start() {
    if (!pollActive || _timer != null) return;
    _load();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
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
    _start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _start();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  (String, double, double) get _stop =>
      (widget.step.from, widget.step.fromAt!.$1, widget.step.fromAt!.$2);
  String? get _stopId => stopIdOfStep(widget.ix, widget.step);

  Future<void> _load() async {
    final live = Deps.of(context).live;
    try {
      final got = await nextArrivalsAt(
        live,
        widget.step.line!,
        widget.step.variant!,
        _stop,
        stopId: _stopId,
      );
      if (mounted) {
        setState(() {
          _arrivals = got;
          _at = live.nowS;
          _asked = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _asked = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final s = widget.step;
    final now = Deps.of(context).live.nowS;
    final age = _arrivals.isEmpty ? 0 : max(0, now - _at);
    // A timed trip follows its planned run (#38); else the first bus there is time to reach.
    final planned = s.departAt == null ? null : s.departAt! - now;
    final readings = [for (final a in _arrivals) (a: a, eta: a.etaS - age)];
    final next = pickRun(
      readings,
      reachS: widget.reachMin * 60,
      plannedInS: planned,
    );
    final missed = justMissedRun(readings, reachS: widget.reachMin * 60);
    final leaveAt = next?.eta ?? planned;
    final leave = leaveAt == null || !widget.first
        ? null
        : leaveInMinutes(leaveAt, widget.reachMin, 1);
    final (name, lat, lon) = _stop;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 6),
        if (missed != null)
          Text(
            context.l10n.routeJustMissed(mins(missed.eta), widget.reachMin),
            style: TextStyle(
              fontSize: 13,
              color: t.late,
              fontWeight: FontWeight.w600,
            ),
          ),
        if (next == null &&
            planned != null &&
            planned > -60 &&
            _asked) // the planned run, not live (yet)
          Row(
            children: [
              const _StatusChip(live: false),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${context.l10n.routePlannedNotLive(clockIn(planned))}${leave == null
                      ? ''
                      : leave <= 0
                      ? ' · ${context.l10n.routeLeaveNow}'
                      : ' · ${context.l10n.routeLeaveIn(leave)}'}',
                  style: TextStyle(fontSize: 13, color: t.muted),
                ),
              ),
            ],
          )
        else if (next == null)
          Row(
            children: [
              if (_asked) ...[
                const _StatusChip(live: false),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  _asked
                      ? (_arrivals.isEmpty
                            ? context.l10n.routeNoBusNear
                            : context.l10n.routeCantCatch)
                      : context.l10n.routeSearchingNext,
                  style: TextStyle(fontSize: 13, color: t.muted),
                ),
              ),
            ],
          )
        else
          () {
            final isFresh =
                !next.a.estimate &&
                (next.a.positionAt <= 0 ||
                    now - next.a.positionAt <= freshGpsAgeS);
            return Row(
              children: [
                EtaChip(
                  isFresh ? mins(next.eta) : '~${mins(next.eta)}',
                  tier: isFresh ? EtaTier.live : EtaTier.estimate,
                ),
                const SizedBox(width: 6),
                _StatusChip(live: isFresh),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${planned != null ? context.l10n.routePlannedBus(mins(next.eta), clockIn(next.eta)) : context.l10n.routeNextCatch(mins(next.eta), clockIn(next.eta))}${leave == null
                        ? ''
                        : leave <= 0
                        ? ' · ${context.l10n.routeLeaveNow}'
                        : ' · ${context.l10n.routeLeaveIn(leave)}'}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: leave != null && leave <= 0 ? t.late : null,
                    ),
                  ),
                ),
              ],
            );
          }(),
        Wrap(
          spacing: 4,
          children: [
            if (widget.first && next != null)
              TextButton.icon(
                icon: const Icon(Icons.notifications_active_outlined, size: 18),
                label: Text(context.l10n.routeLeaveInTime),
                onPressed: () => showAlertSheet(
                  context,
                  stop: StopRef(
                    name: name,
                    lat: lat,
                    lon: lon,
                    lines: linesAt(widget.ix, name, lat, lon, stopId: _stopId),
                    stopId: _stopId,
                  ),
                  arrival: next.a,
                  leave: true,
                ),
              ),
            TextButton.icon(
              icon: const Icon(Icons.flag_outlined, size: 18),
              label: Text(context.l10n.routeWhereGetOff),
              onPressed: () => rideFromHere(
                context,
                line: s.line!,
                variant: s.variant!,
                alight: s.to,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// «φύγε σε N′» for a train [etaS] away that is [reachMin] from here, or «φύγε τώρα»; null when not the first ride.
String _leaveWords(BuildContext context, int etaS, int reachMin, bool first) {
  if (!first) return '';
  final leave = leaveInMinutes(etaS, reachMin, 1);
  return leave <= 0
      ? ' · ${context.l10n.routeLeaveNow}'
      : ' · ${context.l10n.routeLeaveIn(leave)}';
}

class _TrainLine extends StatelessWidget {
  const _TrainLine(this.step, this.reachMin, this.first, this.reading);
  final RouteStep step;
  final int reachMin;
  final bool first;
  final TrainReading reading;

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final l = context.l10n;
    final s = step;
    if (reading.noStation && !reading.tooEarly) return const SizedBox.shrink();
    final nowS = Deps.of(context).live.nowS;
    final d = reading.train;
    final Widget line;
    if (!reading.asked) {
      line = Text(
        l.routeSearchingTrain,
        style: TextStyle(fontSize: 13, color: t.muted),
      );
    } else if (reading.tooEarly &&
        (d != null || reading.failed || reading.noStation)) {
      line = Text(
        l.routeTrainTooEarly,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      );
    } else if (d == null) {
      line = Row(
        children: [
          const _StatusChip(live: false),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              reading.failed
                  ? l.stationDeparturesFailed
                  : s.departAt != null
                  ? l.routeTrainNotOnBoard(_clock(s.departAt!))
                  : l.stationNoTrain,
              style: TextStyle(fontSize: 13, color: t.muted),
            ),
          ),
        ],
      );
    } else if (d.cancelled) {
      // The error pill and the train's time struck through: not the orange of a delay.
      final clock = _clock(d.scheduled.millisecondsSinceEpoch ~/ 1000);
      line = Semantics(
        label: l.routeTrainCancelled(clock),
        excludeSemantics: true,
        child: Row(
          key: const ValueKey('routeTrainCancelled'),
          children: [
            const CancelledChip(),
            const SizedBox(width: 8),
            Text(
              clock,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: t.muted,
                decoration: TextDecoration.lineThrough,
                fontFeatures: Ds.tabular,
              ),
            ),
          ],
        ),
      );
    } else {
      final eta = max(0, d.expected.millisecondsSinceEpoch ~/ 1000 - nowS);
      final late = railDelayMin(d);
      final leave = _leaveWords(context, eta, reachMin, first);
      line = Row(
        children: [
          const _StatusChip(live: true),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '${l.routeTrainLive(mins(eta), _clock(d.expected.millisecondsSinceEpoch ~/ 1000))} · ${late > 0 ? l.stationDelay(late) : l.commonOnTime}$leave',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: leave.isNotEmpty && leaveInMinutes(eta, reachMin, 1) <= 0
                    ? t.late
                    : null,
              ),
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 6),
        line,
        if (d != null)
          Text(l.mapRailLive, style: TextStyle(fontSize: 12, color: t.muted)),
      ],
    );
  }

  static String _clock(int s) => RouteScreen.hm(
    DateTime.fromMillisecondsSinceEpoch(s * 1000, isUtc: true),
  );
}

// A metro or tram step, leaving now: the next departure of its line and way by the STASY timetable (an estimate,
// «~4′», never live): the planned one, or with no plan time the first there is time to reach.
class _NextStasy extends StatefulWidget {
  const _NextStasy({
    super.key,
    required this.step,
    required this.reachMin,
    required this.first,
  });
  final RouteStep step;
  final int reachMin;
  final bool first;

  @override
  State<_NextStasy> createState() => _NextStasyState();
}

class _NextStasyState extends State<_NextStasy> {
  StasyPick? _pick;
  int _at = 0;
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_timer == null && Deps.of(context).api.city.rail) {
      _load();
      _timer = Timer.periodic(const Duration(minutes: 2), (_) => _load());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final api = Deps.of(context).api;
    final live = Deps.of(context).live;
    final s = widget.step;
    try {
      final body = await api.stasyDepartures(s.from);
      final now = live.nowS;
      final pick = pickStasy(
        body,
        line: s.line ?? '',
        headsign: s.toward,
        plannedInS: s.departAt == null ? null : s.departAt! - now,
        reachS: widget.reachMin * 60,
      );
      if (mounted) {
        setState(() {
          _pick = pick;
          _at = now;
        });
      }
    } catch (_) {
      /* the plan's time stays */
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _pick;
    if (p == null) return const SizedBox.shrink();
    final t = context.tones;
    final l = context.l10n;
    final eta = p.inS - (Deps.of(context).live.nowS - _at);
    if (eta < -30) return const SizedBox.shrink();
    final clock = departureClock(eta, p.t) ?? clockIn(max(0, eta));
    final leave = _leaveWords(
      context,
      max(0, eta),
      widget.reachMin,
      widget.first,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 6),
        // A timetable time: the dashed capsule, never the live plate.
        Wrap(
          spacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            EstimateChip(
              l.routeStasyNext(mins(max(0, eta)), clock),
              key: const ValueKey('routeStasyEstimate'),
              size: 14,
            ),
            if (leave.isNotEmpty)
              Text(
                leave.substring(3),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: t.ink,
                ),
              ),
          ],
        ),
        Text(
          l.mapMetroSchedule,
          style: TextStyle(fontSize: 12, color: t.muted),
        ),
      ],
    );
  }
}
