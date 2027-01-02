// The backend planner (/v2/plan, CONTRACT §9 in athens-transit-map): the request URL, the defensive
// parse of its JSON, and an itinerary as the route screen's steps. Pure Dart: no fetch, no Flutter.

import 'dart:math';

import 'geo.dart';
import 'models.dart';
import 'rail.dart' show suburbanCorridorName;
import 'route_steps.dart';

const _walkStepM = 40; // a walk under this is the same place: no step, its time joins the next wait
const _railModes = {'metro', 'tram', 'suburban', 'rail'};
const _raptorWalkMps =
    1.2; // RAPTOR walks at ceil(d / 1.2 m/s) (staseis-rt plan.go)
const _motisWalkMps = 1.33; // MOTIS walks at 1.33 m/s (staseis-rt #216)
const _comfortableWalkM = 800;

double _r4(double x) => (x * 1e4).round() / 1e4;

enum PlanMode {
  bus,
  metro,
  tram,
  suburban;

  static const all = {bus, metro, tram, suburban};

  static PlanMode forRide(String? mode) => switch (mode) {
    'metro' => metro,
    'tram' => tram,
    'suburban' || 'rail' => suburban,
    _ => bus,
  };

  static Set<PlanMode> fromSaved(Object? value) {
    if (value is! List) return all;
    final selected = {
      for (final mode in values)
        if (value.contains(mode.name)) mode,
    };
    return selected.isEmpty ? all : selected;
  }
}

String planUrl(
  String base,
  Pt from,
  Pt to, {
  int? afterS,
  bool last = false,
  Set<PlanMode> modes = PlanMode.all,
}) {
  String point(Pt p) => '${_r4(p.$1)},${_r4(p.$2)}';
  final after = afterS == null ? '' : '&after=${(afterS ~/ 60) * 60}';
  final restricted = modes.isEmpty || modes.length == PlanMode.values.length
      ? ''
      : '&modes=${PlanMode.values.where(modes.contains).map((m) => m.name).join(',')}';
  return '$base/v2/plan?from=${point(from)}&to=${point(to)}&n=5$after${last ? '&last=true' : ''}$restricted';
}

class PlanLeg {
  final String kind; // 'walk' or 'ride'
  final String? line, mode, headsign, run;
  final String? source;
  final String? serviceStatus, serviceNoticeUrl, serviceNoticeTitle;
  final bool missed;
  bool get live => source == 'live';
  final List<String>
  altLines; // co-serving alternative line IDs on the same corridor
  final int departAt, arriveAt;
  final int? hops, distanceM;
  final String? fromStop, toStop; // null: the trip's own start or end
  final Pt fromAt, toAt;
  final List<Pt> shape; // lat, lon
  const PlanLeg({
    required this.kind,
    this.line,
    this.mode,
    this.headsign,
    this.run,
    this.source,
    this.serviceStatus,
    this.serviceNoticeUrl,
    this.serviceNoticeTitle,
    this.missed = false,
    this.altLines = const [],
    required this.departAt,
    required this.arriveAt,
    this.hops,
    this.distanceM,
    this.fromStop,
    this.toStop,
    required this.fromAt,
    required this.toAt,
    this.shape = const [],
  });

  PlanLeg _withAltLines(List<String> next) => PlanLeg(
    kind: kind,
    line: line,
    mode: mode,
    headsign: headsign,
    run: run,
    source: source,
    serviceStatus: serviceStatus,
    serviceNoticeUrl: serviceNoticeUrl,
    serviceNoticeTitle: serviceNoticeTitle,
    missed: missed,
    altLines: next,
    departAt: departAt,
    arriveAt: arriveAt,
    hops: hops,
    distanceM: distanceM,
    fromStop: fromStop,
    toStop: toStop,
    fromAt: fromAt,
    toAt: toAt,
    shape: shape,
  );

  PlanLeg retimed(
    int depart,
    int arrive, {
    PlanArrival? boarding,
    String? source,
    bool? missed,
  }) => PlanLeg(
    kind: kind,
    line: boarding?.line ?? line,
    mode: mode,
    headsign: boarding?.headsign?.isNotEmpty == true
        ? boarding!.headsign
        : headsign,
    run: boarding == null ? run : boarding.run,
    source: boarding == null ? source ?? this.source : 'live',
    serviceStatus: serviceStatus,
    serviceNoticeUrl: serviceNoticeUrl,
    serviceNoticeTitle: serviceNoticeTitle,
    missed: missed ?? this.missed,
    altLines: boarding == null || boarding.line == line
        ? altLines
        : [
            if (line != null) line!,
            ...altLines.where((alt) => alt != boarding.line),
          ],
    departAt: depart,
    arriveAt: arrive,
    hops: hops,
    distanceM: distanceM,
    fromStop: fromStop,
    toStop: toStop,
    fromAt: fromAt,
    toAt: toAt,
    shape: shape,
  );
}

typedef PlanArrival = ({String line, String? headsign, int at, String? run});

class Itinerary {
  final int departAt, arriveAt, durationS, transfers, walkM;
  final List<PlanLeg> legs;
  final Itinerary? scheduled;
  Itinerary get original => scheduled ?? this;
  const Itinerary({
    required this.departAt,
    required this.arriveAt,
    this.durationS = 0,
    this.transfers = 0,
    this.walkM = 0,
    required this.legs,
    this.scheduled,
  });

  // Before Follow the rider still has the whole walk ahead, even with an older plan open.
  int platformAt(int nowS) {
    final walkEnd = legs
        .takeWhile((l) => l.kind == 'walk')
        .lastOrNull
        ?.arriveAt;
    return walkEnd == null ? nowS : walkEnd + max(0, nowS - departAt);
  }

  // The boarding station can predict a direct train. A connection needs a new plan.
  int directShift(int? trainAt) {
    if (trainAt == null) return 0;
    final ride = rides.singleOrNull;
    return ride == null ? 0 : trainAt - ride.departAt;
  }

  /// Use leg times, including time between legs when the next one is a ride.
  /// A direct train prediction shifts the boarding time, with the ride and
  /// subsequent walk retaining their planned lengths.
  ({int walk, int wait, int ride})? timeBreakdown({int shift = 0}) {
    if (legs.isEmpty ||
        legs.first.departAt != departAt ||
        legs.last.arriveAt != arriveAt)
      return null;
    var walk = 0, wait = 0, ride = 0, previous = departAt;
    for (final leg in legs) {
      final gap = leg.departAt - previous;
      final elapsed = leg.arriveAt - leg.departAt;
      if (gap < 0 || elapsed < 0) return null;
      switch (leg.kind) {
        case 'walk' when gap == 0:
          walk += elapsed;
        case 'ride':
          wait += gap;
          ride += elapsed;
        default:
          return null;
      }
      previous = leg.arriveAt;
    }
    wait += shift;
    return wait < 0 ? null : (walk: walk, wait: wait, ride: ride);
  }

  List<PlanLeg> get rides => [
    for (final l in legs)
      if (l.kind == 'ride') l,
  ];
}

class PlanResponse {
  final List<Itinerary> itineraries;
  final Map<String, Map<String, dynamic>> lines,
      stops; // by id, as the response sends them
  final int? walkOnlyS;
  final String? planner;
  final int? after;
  final List<ServiceNotice> serviceNotices;
  const PlanResponse({
    required this.itineraries,
    this.lines = const {},
    this.stops = const {},
    this.walkOnlyS,
    this.planner,
    this.after,
    this.serviceNotices = const [],
  });

  /// The line's label, else its id after the source prefix ("oasa:122" -> "122").
  String lineLabel(String id) {
    final label = lines[id]?['label'];
    return label is String && label.isNotEmpty
        ? label
        : id.substring(id.indexOf(':') + 1);
  }

  /// The line as a rider reads it: its label («M3», «040»), else its name (the planner sends a Προαστιακός
  /// corridor with no label: «Πειραιάς – Αεροδρόμιο»), else a known corridor's name by its code, else the code.
  /// [lineLabel] stays the short id that matching uses (a corridor of assets/suburban.json, the STASY line).
  String lineDisplay(String id) {
    final code = id.substring(id.indexOf(':') + 1);
    return _lineString(id, 'label') ??
        _lineString(id, 'name') ??
        suburbanCorridorName(code) ??
        code;
  }

  String? _lineString(String id, String key) {
    final v = lines[id]?[key];
    return v is String && v.isNotEmpty ? v : null;
  }

  String? lineColor(String id) => _lineString(id, 'color');
  String? lineTextColor(String id) => _lineString(id, 'text_color');
  String? lineMode(String id) => _lineString(id, 'mode');

  /// Older planner servers ignore the query filter, so enforce it on their response too.
  PlanResponse withModes(Set<PlanMode> modes) {
    if (modes.length == PlanMode.values.length || modes.isEmpty) return this;
    return PlanResponse(
      lines: lines,
      stops: stops,
      walkOnlyS: walkOnlyS,
      planner: planner,
      after: after,
      serviceNotices: serviceNotices,
      itineraries: [
        for (final it in itineraries)
          if (it.rides.every(
            (leg) => modes.contains(
              PlanMode.forRide(leg.mode ?? lineMode(leg.line ?? '')),
            ),
          ))
            it,
      ],
    );
  }

  String stopName(String id) {
    final n = stops[id]?['name'];
    return n is String && n.isNotEmpty ? n : id;
  }
}

Uri? officialNoticeUri(String? raw) {
  if (raw == null) return null;
  final uri = Uri.tryParse(raw);
  return uri != null &&
          uri.host.isNotEmpty &&
          (uri.scheme == 'http' || uri.scheme == 'https')
      ? uri
      : null;
}

class ServiceNotice {
  final String id, title, url;
  final int cutoffAt;
  final List<String> modes;
  const ServiceNotice({
    required this.id,
    required this.title,
    required this.url,
    required this.cutoffAt,
    required this.modes,
  });
}

int? _int(Object? v) => v is num && v.isFinite ? v.toInt() : null;
String? _str(Object? v) => v is String ? v : null;

Pt? _point(Object? p) {
  if (p is! Map) return null;
  final lat = p['lat'], lon = p['lon'];
  return lat is num && lon is num && lat.isFinite && lon.isFinite
      ? (lat.toDouble(), lon.toDouble())
      : null;
}

PlanLeg? _leg(Object? j) {
  if (j is! Map) return null;
  final kind = j['kind'];
  if (kind != 'walk' && kind != 'ride') return null;
  if (_int(j['depart_at']) == null || _int(j['arrive_at']) == null) return null;
  final from = j['from'], to = j['to'];
  final a = _point(from), b = _point(to);
  if (a == null || b == null) return null;
  final shape = <Pt>[
    for (final e in j['shape'] is List ? j['shape'] as List : const [])
      if (e is List &&
          e.length >= 2 &&
          e[0] is num &&
          e[1] is num &&
          (e[0] as num).isFinite &&
          (e[1] as num).isFinite)
        ((e[0] as num).toDouble(), (e[1] as num).toDouble()),
  ];
  final primaryLine = _str(j['line']);
  final rawAlt = j['alt_lines'];
  final altSeen = <String>{};
  final altLines = <String>[
    if (rawAlt is List)
      for (final e in rawAlt)
        if (e is String && e.isNotEmpty && e != primaryLine && altSeen.add(e))
          e,
  ];
  return PlanLeg(
    kind: kind as String,
    line: primaryLine,
    mode: _str(j['mode']),
    headsign: _str(j['headsign']),
    run: _str(j['run']),
    source: _str(j['source']),
    serviceStatus: _str(j['service_status']),
    serviceNoticeUrl: _str(j['service_notice_url']),
    serviceNoticeTitle: _str(j['service_notice_title']),
    missed: j['missed'] == true,
    altLines: altLines.isEmpty ? const [] : altLines,
    departAt: _int(j['depart_at']) ?? 0,
    arriveAt: _int(j['arrive_at']) ?? 0,
    hops: _int(j['hops']),
    distanceM: _int(j['distance_m']),
    fromStop: _str((from as Map)['stop']),
    toStop: _str((to as Map)['stop']),
    fromAt: a,
    toAt: b,
    shape: shape,
  );
}

Itinerary? _itinerary(Object? j) {
  if (j is! Map) return null;
  final dep = _int(j['depart_at']), arr = _int(j['arrive_at']);
  if (dep == null || arr == null) return null;
  final raw = j['legs'] is List ? j['legs'] as List : const [];
  final legs = <PlanLeg>[for (final l in raw) ?_leg(l)];
  // One broken leg breaks the trip: shown without it, the steps would not join up.
  if (legs.isEmpty || legs.length != raw.length) return null;
  return Itinerary(
    departAt: dep,
    arriveAt: arr,
    durationS: _int(j['duration_s']) ?? 0,
    transfers: _int(j['transfers']) ?? 0,
    walkM: _int(j['walk_m']) ?? 0,
    legs: legs,
  );
}

Map<String, Map<String, dynamic>> _byId(Object? m) => {
  if (m is Map)
    for (final e in m.entries)
      if (e.key is String && e.value is Map)
        e.key as String: Map<String, dynamic>.from(e.value as Map),
};

/// Null unless [body] is a map with a list of itineraries. Broken itineraries (no legs, no times) are
/// dropped; the others are kept.
PlanResponse? parsePlan(Object? body) {
  if (body is! Map || body['itineraries'] is! List) return null;
  return PlanResponse(
    itineraries: [
      for (final it in body['itineraries'] as List) ?_itinerary(it),
    ],
    walkOnlyS: body['walk_only'] is Map
        ? _int(body['walk_only']['duration_s'])
        : null,
    planner: _str(body['planner']),
    after: _int(body['after']),
    lines: _byId(body['lines']),
    stops: _byId(body['stops']),
    serviceNotices: [
      for (final n
          in body['service_notices'] is List
              ? body['service_notices'] as List
              : const [])
        if (n is Map &&
            _str(n['id']) != null &&
            _str(n['title']) != null &&
            _str(n['url']) != null &&
            _int(n['cutoff_at']) != null)
          ServiceNotice(
            id: _str(n['id'])!,
            title: _str(n['title'])!,
            url: _str(n['url'])!,
            cutoffAt: _int(n['cutoff_at'])!,
            modes: [
              for (final mode
                  in n['modes'] is List ? n['modes'] as List : const [])
                if (mode is String) mode,
            ],
          ),
    ],
  );
}

// The stop index of a plan stop id ("oasa:100" -> the stop whose GTFS id is "100").
List<int> _stopIndexes(TripIndex ix, String? planId) {
  if (planId == null) return const [];
  final local = planId.substring(planId.indexOf(':') + 1);
  return [
    for (var k = 0; k < ix.ids.length; k++)
      if (ix.ids[k] == local) k,
  ];
}

// The first variant of the line that runs from the boarding stop to a later get-off stop.
({String variant, int i, int j})? _variant(
  TripIndex ix,
  String label,
  String? fromStop,
  String? toStop,
) {
  final variants = ix.l[label];
  if (variants == null) return null;
  final from = _stopIndexes(ix, fromStop), to = _stopIndexes(ix, toStop);
  if (from.isEmpty || to.isEmpty) return null;
  for (final e in variants.entries) {
    final seq = e.value;
    for (var i = 0; i < seq.length; i++) {
      if (!from.contains(seq[i])) continue;
      for (var j = i + 1; j < seq.length; j++) {
        if (to.contains(seq[j])) return (variant: e.key, i: i, j: j);
      }
    }
  }
  return null;
}

/// An itinerary as the route screen's steps. A street walk under 40 m is skipped; when there is no station
/// step, its time joins the wait for the next ride. Bus steps get the app's variant and indexes when [ix]
/// knows the line and both stops. The planner counts a station's own minutes into the walks (staseis-rt #207,
/// 120 s a metro end): the part above walking the distance is a step of its own, into a station (UX v2 7A),
/// out of it (#38), and a change inside one from train to train.
List<RouteStep> planSteps(
  Itinerary it,
  PlanResponse r,
  TripIndex? ix, {
  int? trainAt,
  int? startAt,
}) {
  final shift = it.directShift(trainAt);
  final directTrain = trainAt != null && it.rides.length == 1;
  final walkShift = startAt == null ? 0 : max(0, startAt - it.departAt);
  final walkMps = r.planner == 'motis' ? _motisWalkMps : _raptorWalkMps;
  final steps = <RouteStep>[];
  var prevEnd = it.departAt + walkShift; // end of the last leg that made a step
  var afterRail = false; // the last ride was a train: a walk from its station starts with the way out
  bool railRide(PlanLeg? l) =>
      l != null &&
      l.kind == 'ride' &&
      _railModes.contains(l.mode ?? r.lineMode(l.line ?? ''));
  for (var n = 0; n < it.legs.length; n++) {
    final l = it.legs[n];
    if (l.kind == 'walk') {
      final next = n + 1 < it.legs.length ? it.legs[n + 1] : null;
      final from = l.fromStop == null ? '' : r.stopName(l.fromStop!);
      final dur = max(0, l.arriveAt - l.departAt);
      final distance = l.distanceM ?? 0;
      final shortWalk = distance < _walkStepM;
      final extra = l.distanceM == null
          ? 0
          : max(
              0,
              dur - (distance / walkMps).round(),
            ); // the station's seconds in this walk
      final totalMin = dur == 0 ? 0 : max(1, (dur / 60).round());
      // A change from train to train inside one station: its minutes are the station's.
      if (afterRail && railRide(next) && l.fromStop != null && shortWalk) {
        steps.add(
          RouteStep(
            kind: StepKind.walk,
            from: from,
            to: from,
            fromAt: l.fromAt,
            toAt: l.fromAt,
            line: r.lineLabel(next!.line ?? ''),
            lineName: _nameOf(r, next.line),
            min: totalMin,
            change: true,
          ),
        );
        prevEnd = l.arriveAt;
        continue;
      }
      // Before a train: the way in, down to the platform, after the walk to the station.
      final into = !afterRail && railRide(next) && l.toStop != null ? extra : 0;
      if (shortWalk && into >= 60) {
        final to = r.stopName(l.toStop!);
        steps.add(
          RouteStep(
            kind: StepKind.walk,
            from: to,
            to: to,
            fromAt: l.toAt,
            toAt: l.toAt,
            min: (into / 60).round(),
            arriveAt: directTrain ? l.arriveAt + walkShift : null,
            entry: true,
          ),
        );
        prevEnd = l.arriveAt + walkShift;
        continue;
      }
      // After a train the planner counts the station's way out in this walk (staseis-rt #207): the time above
      // walking the distance is its own step, so the minutes on the street are the street's (#38).
      final out = afterRail && l.fromStop != null ? extra : 0;
      final outSec = out >= 60 ? out : 0;
      final outMin = outSec > 0 ? (outSec / 60).round() : 0;
      if (outSec > 0) {
        steps.add(
          RouteStep(
            kind: StepKind.walk,
            from: from,
            to: from,
            fromAt: l.fromAt,
            toAt: l.fromAt,
            min: outMin,
            arriveAt: shortWalk && directTrain ? l.arriveAt + shift : null,
            exit: true,
          ),
        );
        if (shortWalk) prevEnd = l.arriveAt + shift;
      }
      if (shortWalk) continue;
      final inSec = into >= 60 ? into : 0;
      final inMin = inSec > 0 ? (inSec / 60).round() : 0;
      final walkSec = max(0, dur - outSec - inSec);
      final walkMin = walkSec == 0 ? 0 : max(1, (walkSec / 60).round());
      final to = l.toStop == null ? '' : r.stopName(l.toStop!);
      steps.add(
        RouteStep(
          kind: StepKind.walk,
          from: from,
          to: to,
          fromAt: l.fromStop == null ? null : l.fromAt,
          toAt: l.toStop == null ? null : l.toAt,
          distanceM: l.distanceM,
          min: walkMin,
          arriveAt: directTrain
              ? l.arriveAt - inSec + (afterRail ? shift : walkShift)
              : null,
        ),
      );
      if (inMin > 0) {
        steps.add(
          RouteStep(
            kind: StepKind.walk,
            from: to,
            to: to,
            fromAt: l.toAt,
            toAt: l.toAt,
            min: inMin,
            arriveAt: directTrain ? l.arriveAt + walkShift : null,
            entry: true,
          ),
        );
      }
    } else {
      final id = l.line ?? '';
      final label = r.lineLabel(id);
      final altSeen = <String>{};
      final altLabels = <String>[
        for (final alt in l.altLines)
          if (alt.isNotEmpty && alt != id)
            if (r.lineLabel(alt) case final altLabel
                when altLabel.isNotEmpty &&
                    altLabel != label &&
                    altSeen.add(altLabel))
              altLabel,
      ];
      final mode = l.mode ?? r.lineMode(id);
      final rail = _railModes.contains(mode);
      final v = !rail && ix != null
          ? _variant(ix, label, l.fromStop, l.toStop)
          : null;
      steps.add(
        RouteStep(
          kind: rail ? StepKind.metro : StepKind.bus,
          line: label,
          lineName: rail ? _nameOf(r, id) : null,
          altLines: altLabels.isEmpty ? const [] : altLabels,
          variant: v?.variant,
          from: l.fromStop == null ? '' : r.stopName(l.fromStop!),
          to: l.toStop == null ? '' : r.stopName(l.toStop!),
          toward: l.headsign,
          fromAt: l.fromAt,
          toAt: l.toAt,
          shape: l.shape,
          i: v?.i,
          j: v?.j,
          stops: l.hops ?? 0,
          min: ((l.arriveAt - l.departAt) / 60).round(),
          wait: max(0, ((l.departAt + shift - prevEnd) / 60).round()),
          suburban: mode == 'suburban' || mode == 'rail',
          departAt: l.departAt + shift,
          arriveAt: directTrain ? l.arriveAt + shift : null,
          fromStop: l.fromStop,
          toStop: l.toStop,
          run: l.run,
          liveDeparture: l.live,
          missedDeparture: l.missed,
        ),
      );
      afterRail = rail;
    }
    prevEnd = l.arriveAt + (afterRail ? shift : walkShift);
  }
  return steps;
}

// The rider's name of a train's line when it is not its label (a Προαστιακός corridor): null otherwise.
String? _nameOf(PlanResponse r, String? id) {
  final shown = r.lineDisplay(id ?? '');
  return shown == r.lineLabel(id ?? '') ? null : shown;
}

/// The minutes of the walk at each end of [it] (0: it starts or ends with a ride), station minutes included.
({int first, int last}) planWalkEnds(Itinerary it) {
  int m(PlanLeg? l) => l == null || l.kind != 'walk'
      ? 0
      : max(0, (l.arriveAt - l.departAt + 59) ~/ 60);
  return (
    first: m(it.legs.firstOrNull),
    last: m(it.legs.length > 1 ? it.legs.last : null),
  );
}

/// The seconds to spare at each change of [it]: a ride's departure less the end of the leg before it (the walk
/// to it, the station's minutes in it, or the ride before).
List<int> planChangeSlacks(Itinerary it) => [
  for (var n = 1; n < it.legs.length; n++)
    if (it.legs[n].kind == 'ride' &&
        it.legs.take(n).any((l) => l.kind == 'ride'))
      it.legs[n].departAt - it.legs[n - 1].arriveAt,
];

/// A change with less than 3′ to spare is tight («οριακά»): one late bus or a slow stair and it is gone.
bool changeTight(int slackS) => slackS < 180;

/// Why a trip is tight, kept separate from UI/localization so list and detail can share the same decision.
enum PlanTightReason {
  missed,
  leaveNow,
  leaveInOne,
  changeNow,
  changeInOne,
  changeInTwo,
}

class PlanTightness {
  final PlanTightReason reason;
  final int minutes;
  const PlanTightness(this.reason, this.minutes);

  @override
  bool operator ==(Object other) =>
      other is PlanTightness &&
      other.reason == reason &&
      other.minutes == minutes;

  @override
  int get hashCode => Object.hash(reason, minutes);
}

/// The shortest wait at a change, in seconds. Null means the itinerary has no change.
int? planChangeWait(Itinerary it) {
  var previousEnd = it.departAt;
  var rode = false;
  int? shortest;
  for (final leg in it.legs) {
    if (leg.kind == 'ride') {
      if (rode) {
        final wait = max(0, leg.departAt - previousEnd);
        shortest = shortest == null ? wait : min(shortest, wait);
      }
      rode = true;
    }
    previousEnd = leg.arriveAt;
  }
  return shortest;
}

/// Returns the shared trip-level tightness decision, or null for a comfortable trip.
/// [nowS] uses the same Unix-second clock as itinerary timestamps.
PlanTightness? planTightness(Itinerary it, {required int nowS}) {
  if (it.legs.any((leg) => leg.missed)) {
    return const PlanTightness(PlanTightReason.missed, 0);
  }
  final leaveIn = max(0, (it.departAt - nowS) ~/ 60);
  if (leaveIn <= 1) {
    return PlanTightness(
      leaveIn == 0 ? PlanTightReason.leaveNow : PlanTightReason.leaveInOne,
      leaveIn,
    );
  }
  final waitS = planChangeWait(it);
  if (waitS == null) return null;
  final wait = (waitS / 60).round();
  if (wait > 2) return null;
  return PlanTightness(switch (wait) {
    0 => PlanTightReason.changeNow,
    1 => PlanTightReason.changeInOne,
    _ => PlanTightReason.changeInTwo,
  }, wait);
}

/// Picks the closest comfortable alternative, falling back to the closest duration.
/// The callbacks keep this core helper independent of Flutter row widgets.
T? planAlternative<T>(
  Iterable<T> rows, {
  required String currentAt,
  required int currentMins,
  required String Function(T) at,
  required int Function(T) mins,
  required bool Function(T) tight,
}) {
  final others = rows.where((row) => at(row) != currentAt).toList();
  if (others.isEmpty) return null;
  int rank(T row) => (tight(row) ? 1000 : 0) + (mins(row) - currentMins).abs();
  return others.reduce((a, b) => rank(a) <= rank(b) ? a : b);
}

const planTransferPenaltyMin = 8.0;
const planShortFirstLegPenaltyMin = 10.0;
const planMinTransferSavingMin = 8.0;
const planMinTransferSavingS =
    480; // planMinTransferSavingMin, in integer seconds

int _planTransfers(Itinerary it) =>
    max(it.transfers, max(0, it.rides.length - 1));

const planCorridorDurationTolS = 300;
const planCorridorStopDistM = 100.0;

int _planDurationS(Itinerary it) =>
    it.durationS > 0 ? it.durationS : max(0, it.arriveAt - it.departAt);

double _planDurationMin(Itinerary it) => _planDurationS(it) / 60.0;

bool _isShortNonRailFirstLeg(Itinerary it, PlanResponse? response) {
  final first = it.rides.firstOrNull;
  if (first == null) return false;
  final mode = first.mode ?? response?.lineMode(first.line ?? '');
  if (_railModes.contains(mode)) return false;
  final hops = first.hops;
  return hops != null && hops > 0 && hops <= 2;
}

/// Rider Score (lower is better): duration in minutes plus transfer penalty (+8′ each)
/// and, when a direct option exists, a short (1-2 stop) non-rail first-leg penalty (+10′)
/// and a small-saving penalty (+8′) for transfers arriving at most 8′ before the best
/// working direct option (including its later departure wait, as web plan.ts).
double planRiderScore(
  Itinerary it, {
  required bool hasDirect,
  int? bestDirectDurationS,
  int? bestDirectDepartAt,
  PlanResponse? response,
}) {
  final transfers = _planTransfers(it);
  var score =
      _planDurationMin(it) +
      transfers * planTransferPenaltyMin +
      max(0, it.walkM - _comfortableWalkM) / 60.0;
  if (hasDirect && transfers > 0) {
    if (_isShortNonRailFirstLeg(it, response)) {
      score += planShortFirstLegPenaltyMin;
    }
    if (bestDirectDurationS != null && bestDirectDepartAt != null) {
      final directEffectiveS =
          bestDirectDurationS + (bestDirectDepartAt - it.departAt);
      if (directEffectiveS - _planDurationS(it) <= planMinTransferSavingS) {
        score += planMinTransferSavingMin;
      }
    }
  }
  return score;
}

bool _sameCorridorStop(PlanLeg a, PlanLeg b, {required bool board}) {
  final aStop = board ? a.fromStop : a.toStop;
  final bStop = board ? b.fromStop : b.toStop;
  return aStop != null && bStop != null && aStop == bStop;
}

bool _sameCorridor(Itinerary a, Itinerary b, PlanResponse? response) {
  if (_planTransfers(a) != _planTransfers(b)) return false;
  if ((a.departAt - b.departAt).abs() > 900) return false;
  if ((_planDurationS(a) - _planDurationS(b)).abs() >
      planCorridorDurationTolS) {
    return false;
  }
  final aRides = a.rides;
  final bRides = b.rides;
  if (aRides.isEmpty || aRides.length != bRides.length) return false;
  var hasDiffLine = false;
  for (var k = 0; k < aRides.length; k++) {
    final ra = aRides[k];
    final rb = bRides[k];
    final ma = ra.mode ?? response?.lineMode(ra.line ?? '');
    final mb = rb.mode ?? response?.lineMode(rb.line ?? '');
    if (ma != mb) return false;
    if (!_sameCorridorStop(ra, rb, board: true) ||
        !_sameCorridorStop(ra, rb, board: false)) {
      return false;
    }
    if (ra.line != null && ra.line == rb.line && ra.departAt != rb.departAt) {
      return false;
    }
    if (ra.line != rb.line || rb.altLines.any((l) => l != ra.line)) {
      hasDiffLine = true;
    }
  }
  return hasDiffLine;
}

Itinerary _mergeCorridorGroup(List<Itinerary> group) {
  final primary = group.first;
  if (group.length == 1) return primary;
  final pRides = primary.rides;
  final mergedByRide = <List<String>>[
    for (final l in pRides)
      [
        for (final alt in l.altLines)
          if (alt.isNotEmpty && alt != l.line) alt,
      ],
  ];
  final seenByRide = <Set<String>>[
    for (final alts in mergedByRide) {...alts},
  ];
  for (final other in group.skip(1)) {
    final oRides = other.rides;
    for (var k = 0; k < pRides.length; k++) {
      final primaryLine = pRides[k].line;
      final ol = oRides[k];
      final candidates = [if (ol.line != null) ol.line!, ...ol.altLines];
      for (final id in candidates) {
        if (id.isNotEmpty && id != primaryLine && seenByRide[k].add(id)) {
          mergedByRide[k].add(id);
        }
      }
    }
  }
  var changed = false;
  for (var k = 0; k < pRides.length; k++) {
    if (mergedByRide[k].length != pRides[k].altLines.length) {
      changed = true;
      break;
    }
    for (var i = 0; i < mergedByRide[k].length; i++) {
      if (mergedByRide[k][i] != pRides[k].altLines[i]) {
        changed = true;
        break;
      }
    }
    if (changed) break;
  }
  if (!changed) return primary;
  var rideIdx = 0;
  final legs = <PlanLeg>[
    for (final l in primary.legs)
      if (l.kind == 'ride')
        () {
          final alts = mergedByRide[rideIdx++];
          return l._withAltLines(alts.isEmpty ? const [] : alts);
        }()
      else
        l,
  ];
  return Itinerary(
    departAt: primary.departAt,
    arriveAt: primary.arriveAt,
    durationS: primary.durationS,
    transfers: primary.transfers,
    walkM: primary.walkM,
    legs: legs,
    scheduled: primary.original,
  );
}

List<({Itinerary it, int idx, double score, int transfers, int demotion})>
_scorePlans(
  List<Itinerary> plans, {
  PlanResponse? response,
  double Function(Itinerary)? extraMinutes,
}) {
  final directs = [
    for (final it in plans)
      if (_planTransfers(it) == 0 && !it.legs.any((leg) => leg.missed)) it,
  ];
  // The clock starts at the earliest departure: waiting for a later option is cost too.
  final firstDepartAt = plans.isEmpty
      ? 0
      : plans.map((it) => it.departAt).reduce(min);
  int effectiveS(Itinerary it) =>
      _planDurationS(it) + it.departAt - firstDepartAt;
  // The best working direct option is the one arriving earliest (including its wait).
  final direct = directs.isEmpty
      ? null
      : directs.reduce((a, b) {
          final ae = effectiveS(a), be = effectiveS(b);
          if (ae != be) return ae < be ? a : b;
          if (a.arriveAt != b.arriveAt) return a.arriveAt < b.arriveAt ? a : b;
          return a;
        });
  final directEffectiveS = direct == null ? null : effectiveS(direct);
  final ranked =
      <({Itinerary it, int idx, double score, int transfers, int demotion})>[];
  for (final (idx, it) in plans.indexed) {
    final transfers = _planTransfers(it);
    final effective = effectiveS(it);
    final smallSaving =
        directEffectiveS != null &&
        transfers > 0 &&
        directEffectiveS - effective <= planMinTransferSavingS;
    // With a working direct anchor, a missed direct option is below working options,
    // including small-saving transfers: give it a separate, lower demotion tier.
    final missedDirect =
        directEffectiveS != null &&
        transfers == 0 &&
        it.legs.any((leg) => leg.missed);
    final demotion = missedDirect ? 2 : (smallSaving ? 1 : 0);
    ranked.add((
      it: it,
      idx: idx,
      score:
          planRiderScore(
            it,
            hasDirect: direct != null,
            bestDirectDurationS: direct == null ? null : _planDurationS(direct),
            bestDirectDepartAt: direct?.departAt,
            response: response,
          ) +
          (it.departAt - firstDepartAt) / 60.0 +
          (extraMinutes?.call(it) ?? 0),
      transfers: transfers,
      demotion: demotion,
    ));
  }
  ranked.sort((a, b) {
    final dm = a.demotion.compareTo(b.demotion);
    if (dm != 0) return dm;
    final sc = a.score.compareTo(b.score);
    if (sc != 0) return sc;
    final arr = a.it.arriveAt.compareTo(b.it.arriveAt);
    if (arr != 0) return arr;
    final tr = a.transfers.compareTo(b.transfers);
    if (tr != 0) return tr;
    return a.idx.compareTo(b.idx);
  });
  return ranked;
}

/// Groups itineraries that share the same corridor (same transfers, same number of ride legs,
/// same mode per ride leg, identical boarding/alighting stop IDs or < 100 m apart, duration
/// within ±5 min, and at least one differing ride leg line ID).
/// Keeps the best-scoring itinerary as primary and merges differing line IDs into [PlanLeg.altLines]
/// (deduplicated, excluding primary `leg.line`). Preserves any backend-provided `alt_lines`.
List<Itinerary> groupCorridorPlans(
  List<Itinerary> plans, {
  PlanResponse? response,
  double Function(Itinerary)? extraMinutes,
}) {
  if (plans.length <= 1) return List<Itinerary>.of(plans);
  final scored = _scorePlans(
    plans,
    response: response,
    extraMinutes: extraMinutes,
  );
  final groups = <({int firstIdx, List<Itinerary> members})>[];
  for (final entry in scored) {
    ({int firstIdx, List<Itinerary> members})? target;
    for (final g in groups) {
      if (_sameCorridor(g.members.first, entry.it, response)) {
        target = g;
        break;
      }
    }
    if (target != null) {
      target.members.add(entry.it);
    } else {
      groups.add((firstIdx: entry.idx, members: [entry.it]));
    }
  }
  groups.sort((a, b) => a.firstIdx.compareTo(b.firstIdx));
  return [for (final g in groups) _mergeCorridorGroup(g.members)];
}

/// Ranks itineraries by Rider Score:
/// - +8′ equivalent per transfer
/// - +10′ equivalent for a 1-2 stop non-rail first leg when a direct option exists
/// - + the wait from the earliest departure when an option leaves later
/// - +8′ equivalent for a transfer arriving at most 8′ before the best working (not missed)
///   direct option, including its departure wait, and a hard demotion tier below that direct
/// - sorts by the demotion tier, then Rider Score ascending, then arrival time, then transfers
/// - groups co-serving corridor lines via [groupCorridorPlans].
List<Itinerary> rankPlans(
  List<Itinerary> plans, {
  PlanResponse? response,
  double Function(Itinerary)? extraMinutes,
}) {
  if (plans.length <= 1) return List<Itinerary>.of(plans);
  final ranked = _scorePlans(
    plans,
    response: response,
    extraMinutes: extraMinutes,
  );
  return groupCorridorPlans(
    [for (final r in ranked) r.it],
    response: response,
    extraMinutes: extraMinutes,
  );
}

const planWalkColor = '#5F6368';
const planRideFallback = '#1A73E8';

typedef PlanVehicle = ({
  String? id,
  String line,
  String? mode,
  String? stop,
  String? run,
});

/// Metadata linking a [TripDraw] GeoJSON LineString back to its originating leg for step-to-map highlight.
typedef TripLegMeta = ({
  int featureIndex,
  String kind,
  String? line,
  Pt fromAt,
  Pt toAt,
});

/// A planned trip ready for the map: GeoJSON (lon, lat) of its legs and pins, and every point to frame.
class TripDraw {
  final Map<String, Object> geo;
  final List<Pt> points;
  final PlanVehicle? firstVehicle;
  final List<TripLegMeta> legs;
  const TripDraw(
    this.geo,
    this.points, {
    this.firstVehicle,
    this.legs = const [],
  });
}

/// Finds the [TripDraw.geo] feature index corresponding to a route [step], or null when none matches.
int? tripLegForStep(TripDraw? draw, RouteStep step) {
  if (draw == null || draw.legs.isEmpty) return null;
  if (step.fromAt case final at? when step.exit) {
    final arrival = draw.legs.reversed
        .where((leg) => leg.kind == 'ride' && distM(leg.toAt, at) < 40)
        .firstOrNull;
    if (arrival != null) return arrival.featureIndex;
  }
  final wantKind = step.kind == StepKind.walk ? 'walk' : 'ride';
  int? best;
  var bestScore = double.infinity;
  for (final leg in draw.legs) {
    if (leg.kind != wantKind) continue;
    if (wantKind == 'ride') {
      final lineOk =
          step.line != null &&
          leg.line != null &&
          (leg.line == step.line || leg.line!.endsWith(':${step.line}'));
      var dist = 0.0;
      if (step.fromAt != null) dist += distM(step.fromAt!, leg.fromAt);
      if (step.toAt != null) dist += distM(step.toAt!, leg.toAt);
      final score = (lineOk ? 0.0 : 5000.0) + dist;
      if (score < bestScore && (lineOk || dist < 300)) {
        bestScore = score;
        best = leg.featureIndex;
      }
    } else {
      var hits = 0;
      var dist = 0.0;
      if (step.fromAt != null) {
        final d = distM(step.fromAt!, leg.fromAt);
        if (d < 200) {
          hits++;
          dist += d;
        }
      }
      if (step.toAt != null) {
        final d = distM(step.toAt!, leg.toAt);
        if (d < 200) {
          hits++;
          dist += d;
        }
      }
      if (hits > 0) {
        final score = (2 - hits) * 1000.0 + dist;
        if (score < bestScore) {
          bestScore = score;
          best = leg.featureIndex;
        }
      }
    }
  }
  return best;
}

/// Returns [geo] unchanged when [activeFeatureIndex] is null, or a copy where the active LineString
/// is emphasized and non-selected LineStrings are dimmed.
Map<String, Object> applyPreviewLegHighlight(
  Map<String, Object> geo,
  int? activeFeatureIndex,
) {
  if (activeFeatureIndex == null) return geo;
  final raw = geo['features'];
  if (raw is! List) return geo;
  final out = <Map<String, Object>>[];
  for (var i = 0; i < raw.length; i++) {
    final item = raw[i];
    if (item is! Map) continue;
    final props = item['properties'] is Map
        ? Map<String, Object?>.from(item['properties'] as Map)
        : <String, Object?>{};
    final geom = item['geometry'];
    final isLine = geom is Map && geom['type'] == 'LineString';
    if (isLine) {
      final isRide = props['kind'] == 'ride';
      final active = i == activeFeatureIndex;
      props['active'] = active;
      props['op'] = active ? 1.0 : 0.22;
      props['w'] = isRide ? (active ? 7.0 : 3.5) : (active ? 6.0 : 3.0);
      props['cw'] = isRide ? (active ? 11.0 : 5.5) : (active ? 8.0 : 4.5);
    }
    out.add({
      for (final e in item.entries)
        if (e.key is String && e.key != 'properties')
          e.key as String: e.value as Object,
      'properties': props,
    });
  }
  return {'type': 'FeatureCollection', 'features': out};
}

String _rideColor(String? s) =>
    s != null && RegExp(r'^#?[0-9a-fA-F]{6}$').hasMatch(s)
    ? '#${s.replaceFirst('#', '').toUpperCase()}'
    : planRideFallback;

/// An itinerary as map features: each leg a LineString (`kind` walk or ride, `color`), drawn through all its
/// shape points (straight from end to end when it has none); a walk of 0 m is left out. Then a Point (`kind`
/// pin) at each stop to get on, change at or get off (a change at one stop is one pin).
TripDraw planDraw(
  Itinerary it,
  PlanResponse r, {
  String? firstVehicle,
  bool trackFirst = false,
}) {
  final features = <Map<String, Object>>[];
  final points = <Pt>[];
  final meta = <TripLegMeta>[];
  List<double> lonLat(Pt p) => [p.$2, p.$1];
  for (final l in it.legs) {
    if (l.kind == 'walk' && l.distanceM == 0) continue;
    final shape = l.shape.length >= 2 ? l.shape : [l.fromAt, l.toAt];
    points.addAll(shape);
    meta.add((
      featureIndex: features.length,
      kind: l.kind,
      line: l.line,
      fromAt: l.fromAt,
      toAt: l.toAt,
    ));
    features.add({
      'type': 'Feature',
      'id': 'trip-leg|${meta.last.featureIndex}',
      'properties': {
        'kind': l.kind,
        'color': l.kind == 'ride'
            ? _rideColor(r.lineColor(l.line ?? ''))
            : planWalkColor,
      },
      'geometry': {
        'type': 'LineString',
        'coordinates': [for (final p in shape) lonLat(p)],
      },
    });
  }
  String? prev;
  for (final l in it.legs) {
    if (l.kind != 'ride') continue;
    for (final (id, at) in [(l.fromStop, l.fromAt), (l.toStop, l.toAt)]) {
      if (id == null || id == prev) continue;
      points.add(at);
      features.add({
        'type': 'Feature',
        'properties': {
          'kind': 'pin',
          'color': _rideColor(r.lineColor(l.line ?? '')),
        },
        'geometry': {'type': 'Point', 'coordinates': lonLat(at)},
      });
      prev = id;
    }
  }
  final first = it.rides.firstOrNull;
  final line = first?.line;
  return TripDraw(
    {'type': 'FeatureCollection', 'features': features},
    points,
    legs: meta,
    firstVehicle: line == null || (!trackFirst && firstVehicle == null)
        ? null
        : (
            id: firstVehicle,
            line: line,
            mode: first?.mode ?? r.lineMode(line),
            stop: first?.fromStop,
            run: first?.run,
          ),
  );
}
