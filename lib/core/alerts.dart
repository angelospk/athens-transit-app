// Service alerts and disruptions from `GET /v2/alerts` (staseis-rt CONTRACT rev 13).

import 'athens_time.dart';
import 'nearby.dart' show fold;

/// Short impact classification derived from a notice's source/title/stops.
enum AlertImpact { strike, stopSkipped, diversion, general }

/// A single disruption or operator notice returned by `/v2/alerts`.
class ServiceAlert {
  const ServiceAlert({
    required this.id,
    required this.source,
    required this.title,
    required this.url,
    required this.published,
    this.from,
    this.until,
    this.modes = const [],
    this.lines = const [],
    this.stops = const [],
    this.urgent = false,
  });

  final String id;
  final String source;
  final String title;
  final String url;
  final int published;
  final String? from;
  final String? until;
  final List<String> modes;
  final List<String> lines;
  final List<String> stops;
  final bool urgent;

  /// Bare line IDs without namespace prefix (`oasa:112` → `112`).
  List<String> get bareLines => [for (final l in lines) _stripNs(l)];

  /// Bare stop IDs without namespace prefix (`oasa:40054` → `40054`).
  List<String> get bareStops => [for (final s in stops) _stripNs(s)];

  /// True when the notice has an HTTPS URL that is safe to open externally.
  Uri? get safeUri {
    final u = Uri.tryParse(url);
    if (u == null || u.scheme != 'https' || u.host.isEmpty) return null;
    return u;
  }

  /// Classified impact badge for concise scanning.
  AlertImpact get impact {
    final f = fold(title);
    if (urgent ||
        source == 'athenstransport' ||
        f.contains('απεργ') ||
        f.contains('στασ') && f.contains('εργασ') ||
        f.contains('strike')) {
      return AlertImpact.strike;
    }
    if (f.contains('μη εξυπηρετ') ||
        f.contains('δεν θα εξυπηρετ') ||
        f.contains('δεν σταματ') ||
        f.contains('καταργησ') && f.contains('στασ') ||
        f.contains('μεταφορα στασ') ||
        f.contains('stop skip') ||
        f.contains('suspended stop')) {
      return AlertImpact.stopSkipped;
    }
    if (f.contains('τροποποιησ') ||
        f.contains('εκτροπ') ||
        f.contains('παρακαμψ') ||
        f.contains('αλλαγ') && f.contains('διαδρομ') ||
        f.contains('diver') ||
        f.contains('detour')) {
      return AlertImpact.diversion;
    }
    return AlertImpact.general;
  }

  /// True when this notice is shown at [nowS] (Unix seconds): its Athens date range includes
  /// today, or with no dates for three days after [published] (the web's disruptions.ts).
  bool isActiveAt(int nowS) {
    if (from == null && until == null) {
      // A malformed or old cached notice without a published time is not expired by date.
      return published <= 0 || nowS - published <= 3 * 24 * 60 * 60;
    }
    final today = athensDay(
      DateTime.fromMillisecondsSinceEpoch(nowS * 1000, isUtc: true),
    );
    return (from == null || from!.compareTo(today) <= 0) &&
        (until == null || today.compareTo(until!) <= 0);
  }

  /// True when this notice affects any of the user's favourite lines or stops.
  bool affects({required Set<String> favLines, required Set<String> favStops}) {
    if (favLines.isNotEmpty) {
      final wantLines = {for (final l in favLines) _normLine(l)};
      if (lines.any((l) => wantLines.contains(_normLine(_stripNs(l)))))
        return true;
    }
    if (favStops.isNotEmpty) {
      final wantStops = {for (final s in favStops) _stripNs(s)};
      if (stops.any((s) => wantStops.contains(_stripNs(s)))) return true;
    }
    return false;
  }

  factory ServiceAlert.fromJson(Map<String, dynamic> j) => ServiceAlert(
    id: '${j['id'] ?? ''}',
    source: '${j['source'] ?? ''}',
    title: (j['title'] as String?)?.trim() ?? '',
    url: (j['url'] as String?)?.trim() ?? '',
    published: (j['published'] as num?)?.round() ?? 0,
    from: _nonEmpty(j['from']),
    until: _nonEmpty(j['until']),
    modes: [
      for (final x in j['modes'] as List? ?? const [])
        if (x is String && x.isNotEmpty) x,
    ],
    lines: [
      for (final x in j['lines'] as List? ?? const [])
        if (x is String && x.isNotEmpty) x,
    ],
    stops: [
      for (final x in j['stops'] as List? ?? const [])
        if (x is String && x.isNotEmpty) x,
    ],
    urgent: j['urgent'] == true,
  );
}

typedef AlertsData = ({List<ServiceAlert> alerts, int? updatedAt});

String _stripNs(String id) {
  final i = id.indexOf(':');
  return i >= 0 && i < id.length - 1 ? id.substring(i + 1) : id;
}

String _normLine(String id) =>
    fold(id.trim()).replaceFirst(RegExp(r'^0+(?=.)'), '');

String? _nonEmpty(Object? v) =>
    v is String && v.trim().isNotEmpty ? v.trim() : null;

/// The active notices that affect [stopId], a stop's [lines], or both: those naming the stop
/// (bare or namespaced id) or any of its lines, in the order of [alerts].
List<ServiceAlert> alertsForStop(
  List<ServiceAlert> alerts,
  String? stopId,
  Iterable<String> lines,
  int nowS,
) {
  final stop = stopId == null || stopId.trim().isEmpty
      ? null
      : _stripNs(stopId.trim());
  final wantLines = {
    for (final line in lines)
      if (line.trim().isNotEmpty) _normLine(_stripNs(line.trim())),
  };
  return [
    for (final alert in alerts)
      if (alert.isActiveAt(nowS) &&
          ((stop != null && alert.bareStops.contains(stop)) ||
              alert.bareLines.any(
                (line) => wantLines.contains(_normLine(line)),
              )))
        alert,
  ];
}

/// The active notices for [line], as the web's `forLine` (disruptions.ts): the alert's lines
/// match with or without a namespace and leading zeros (`oasa:040` == `040`).
List<ServiceAlert> alertsForLine(
  List<ServiceAlert> alerts,
  String line,
  int nowS,
) {
  final want = _normLine(_stripNs(line.trim()));
  if (want.isEmpty) return const [];
  return [
    for (final alert in alerts)
      if (alert.isActiveAt(nowS) &&
          alert.bareLines.any((l) => _normLine(l) == want))
        alert,
  ];
}

/// The alert's bare line IDs that refer to any of [lines], in the alert's order (the web
/// DisruptionRows `which`): for a stop card's rows, naming the lines the notice applies to.
List<String> alertLinesIn(ServiceAlert alert, Iterable<String> lines) {
  final want = {for (final line in lines) _normLine(_stripNs(line.trim()))}
    ..remove('');
  if (want.isEmpty) return const [];
  final seen = <String>{};
  return [
    for (final line in alert.bareLines)
      if (want.contains(_normLine(line)) && seen.add(_normLine(line))) line,
  ];
}

/// Parses a `/v2/alerts` JSON body, skipping malformed entries.
AlertsData parseAlerts(Object? json) {
  if (json is! Map) return (alerts: const [], updatedAt: null);
  final raw = json['alerts'];
  final alerts = <ServiceAlert>[];
  if (raw is List) {
    for (final item in raw) {
      if (item is! Map) continue;
      final a = ServiceAlert.fromJson(Map<String, dynamic>.from(item));
      if (a.title.isEmpty) continue;
      alerts.add(a);
    }
  }
  final updated = (json['updated_at'] as num?)?.round();
  return (alerts: alerts, updatedAt: updated);
}

/// Orders notices so those affecting the user's favourite lines/stops come first,
/// followed by strikes/urgent notices, then newest published timestamp first.
List<ServiceAlert> sortAlertsForUser(
  List<ServiceAlert> alerts, {
  required Set<String> favLines,
  required Set<String> favStops,
}) {
  final out = List<ServiceAlert>.of(alerts);
  out.sort((a, b) {
    final aFav = a.affects(favLines: favLines, favStops: favStops);
    final bFav = b.affects(favLines: favLines, favStops: favStops);
    if (aFav != bFav) return aFav ? -1 : 1;
    final aStrike = a.impact == AlertImpact.strike;
    final bStrike = b.impact == AlertImpact.strike;
    if (aStrike != bStrike) return aStrike ? -1 : 1;
    return b.published.compareTo(a.published);
  });
  return out;
}
