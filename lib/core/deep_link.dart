// #65: a staseis.gr link (a shared card, a QR code at a stop) opens in the app. The web's URLs
// (athens-transit-map src/lib/paths.ts, cards.ts, selection.ts):
//
//   /                                   home; old links put the card in the query: ?city= ?stop= ?line= ?dir= ?vehicle= ?l=
//   /{city}/                            the city's map (also takes the query above, but ?city=)
//   /{city}/stop/{ns}-{id}[.html]       a stop: oasa-60718, stasy-συνταγμα-metro, proastiakos-…, pat-55
//   /{city}/line/{ns}-{id}[.html]       a line: oasa-040, with ?dir=0 or 1
//
// An id's ":" is "-" in a path; a namespace has no "-", so the first "-" is the ":". Every other path (the
// privacy and support pages, /speed/, /{city}/stats/, the JSON files) belongs to the browser: no link.
// The Android manifest claims only these paths too (test/deep_link_test.dart checks it).

import 'city.dart';
import 'geo.dart' show Pt;

/// One end of a shared trip (`?from=lat,lon&fn=name&to=lat,lon&tn=name`, web tripUrl.ts); [label] may be empty.
typedef LinkEnd = ({String label, Pt at});

const linkHost = 'staseis.gr';

/// What a link opens. [city] null: the city open now (the home page, an old link without ?city=).
/// [stop], [line], [vehicle]: /v2 ids ("oasa:60718", "oasa:040"); a vehicle comes with its line.
/// [toHome]: `staseis://plan?to=home` opens the planner to Home from the current location.
class DeepLink {
  const DeepLink({
    this.city,
    this.stop,
    this.line,
    this.dir,
    this.vehicle,
    this.from,
    this.to,
    this.toHome = false,
  });
  final City? city;
  final String? stop, line, vehicle;
  final int?
  dir; // the line's direction (0, 1), as the web's line card numbers them
  final LinkEnd? from, to; // a shared trip: both or neither
  final bool toHome;

  @override
  bool operator ==(Object other) =>
      other is DeepLink &&
      other.city == city &&
      other.stop == stop &&
      other.line == line &&
      other.dir == dir &&
      other.vehicle == vehicle &&
      other.from == from &&
      other.to == to &&
      other.toHome == toHome;

  @override
  int get hashCode =>
      Object.hash(city, stop, line, dir, vehicle, from, to, toHome);

  @override
  String toString() =>
      'DeepLink(${city?.id}, stop: $stop, line: $line, dir: $dir, vehicle: $vehicle, from: $from, to: $to${toHome ? ', toHome' : ''})';
}

/// "oasa-040" -> "oasa:040"; null without a namespace or an id.
String? _unslug(String s) {
  final i = s.indexOf('-');
  return i > 0 && i < s.length - 1
      ? '${s.substring(0, i)}:${s.substring(i + 1)}'
      : null;
}

int? _dir(String? d) => d == '0' || d == '1' ? int.parse(d!) : null;

String? _nonEmpty(String? s) => s == null || s.isEmpty ? null : s;

LinkEnd? _end(Map<String, String> q, String key, String name) {
  final at = (q[key] ?? '').split(',').map(double.tryParse).toList();
  if (at.length != 2) return null;
  final [lat, lon] = at;
  if (lat == null ||
      lon == null ||
      !(lat > 34 && lat < 42 && lon > 19 && lon < 30))
    return null; // Greece
  final label = q[name] ?? '';
  return (
    label: label.length > 80 ? label.substring(0, 80) : label,
    at: (lat, lon),
  );
}

// Latin capitals that look like Greek ones: a line pick is kept in Greek (web selection.ts normalizeLineId).
const _lookalike = {
  'A': 'Α',
  'B': 'Β',
  'E': 'Ε',
  'Z': 'Ζ',
  'H': 'Η',
  'I': 'Ι',
  'K': 'Κ',
  'M': 'Μ',
  'N': 'Ν',
  'O': 'Ο',
  'P': 'Ρ',
  'T': 'Τ',
  'Y': 'Υ',
  'X': 'Χ',
};

/// The card of an old link's query (web cards.ts cardFromQuery); a line pick (?l=040,Α1) opens its first line.
DeepLink _fromQuery(City? city, Map<String, String> q) {
  final from = _end(q, 'from', 'fn'), to = _end(q, 'to', 'tn');
  if (from != null && to != null)
    return DeepLink(city: city, from: from, to: to);
  final vehicle = _nonEmpty(q['vehicle']),
      line = _nonEmpty(q['line']),
      stop = _nonEmpty(q['stop']);
  if (vehicle != null && line != null)
    return DeepLink(city: city, line: line, vehicle: vehicle);
  if (stop != null) return DeepLink(city: city, stop: stop);
  if (line != null)
    return DeepLink(city: city, line: line, dir: _dir(q['dir']));
  final pick = (q['l'] ?? '')
      .split(',')
      .map(
        (p) => p
            .trim()
            .toUpperCase()
            .split('')
            .map((c) => _lookalike[c] ?? c)
            .join(),
      );
  final first = pick.where((p) => p.isNotEmpty).firstOrNull;
  return DeepLink(
    city: city,
    line: first == null ? null : '${city?.ns ?? 'oasa'}:$first',
  );
}

/// The app's part of a staseis.gr link; null for any other link, and for a page that stays in the browser.
DeepLink? parseDeepLink(Uri uri) {
  try {
    if (uri.scheme == 'staseis') {
      if (uri.host.toLowerCase() == 'plan' &&
          uri.queryParameters['to']?.toLowerCase() == 'home') {
        return const DeepLink(toHome: true);
      }
      return null;
    }
    if (uri.scheme != 'https' && uri.scheme != 'http') return null;
    if (uri.host.toLowerCase() != linkHost) return null;
    final parts = uri.pathSegments.where((p) => p.isNotEmpty).toList();
    final q = uri.queryParameters;
    if (parts.isEmpty) return _fromQuery(resolveCity(q['city']), q);
    final city = resolveCity(parts.first);
    if (city == null) return null;
    if (parts.length == 1) return _fromQuery(city, q);
    final kind = parts[1];
    if ((kind != 'stop' && kind != 'line') || parts.length != 3) return null;
    final raw = parts[2];
    final id = _unslug(
      raw.endsWith('.html') ? raw.substring(0, raw.length - 5) : raw,
    );
    if (id == null)
      return DeepLink(city: city); // a broken card: the city's map
    return kind == 'stop'
        ? DeepLink(city: city, stop: id)
        : DeepLink(city: city, line: id, dir: _dir(q['dir']));
  } on FormatException {
    return null; // a broken %-escape
  } on ArgumentError {
    return null;
  }
}
