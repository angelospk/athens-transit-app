// A place shared from Google Maps or another map app (Android's share sheet, a geo: link) opens on the map as a
// destination, as a searched place does (main.dart openSharedPlace). This file only reads the text: it finds the
// coordinates, a name for the sheet, a text to geocode, or a short link to follow (Api.resolveRedirect).
//
//   geo:37.97,23.74   geo:0,0?q=37.97,23.74(Label)   geo:37.97,23.74?q=Label   geo:0,0?q=Some+address
//   https://www.google.com/maps/place/Name/@37.97,23.74,17z/data=...!3d37.9773!4d23.7414   (the pin, not the view)
//   https://maps.google.com/?q=37.97,23.74   ?ll= ?destination= ?query=   /maps/search/?api=1&query=   /maps/dir/
//   https://maps.app.goo.gl/x   https://goo.gl/maps/x   https://g.co/kgs/x   (short: no coordinates in the link)
//   https://maps.apple.com/?ll=37.97,23.74&q=Name   ?coordinate= ?address=
//   https://www.openstreetmap.org/?mlat=37.97&mlon=23.74   #map=17/37.97/23.74
//   https://waze.com/ul?ll=37.97,23.74   ?to=ll.37.97%2C23.74   https://waze.com/ul/h<geohash>
//   HERE (a "lat,lon" in the link), Organic Maps (omaps.app: the name only), plain "37.9773, 23.7414"
//
// Google Maps on Android shares "Name\n[address\n]https://maps.app.goo.gl/x"; a dropped pin shares
// "Dropped pin\nNear X\nhttps://...". A staseis.gr link is never a place: parseDeepLink reads it.

import 'deep_link.dart' show linkHost;
import 'geo.dart';

export 'city.dart' show cityForPoint;

/// What a shared text says about a place. With [lat] and [lon] it can open at once; else [shortUrl] is followed
/// for them, then [query] (or [name]) is geocoded.
class SharedPlace {
  const SharedPlace({this.lat, this.lon, this.name, this.query, this.shortUrl});
  final double? lat, lon;
  final String? name; // a name for the sheet's title (the share's first line, the link's label)
  final String? query; // a text to geocode when there are no coordinates
  final Uri? shortUrl; // a short link whose redirect has the coordinates

  Pt? get at => lat == null || lon == null ? null : (lat!, lon!);

  @override
  bool operator ==(Object other) =>
      other is SharedPlace &&
      other.lat == lat &&
      other.lon == lon &&
      other.name == name &&
      other.query == query &&
      other.shortUrl == shortUrl;

  @override
  int get hashCode => Object.hash(lat, lon, name, query, shortUrl);

  @override
  String toString() => 'SharedPlace($lat, $lon, name: $name, query: $query, shortUrl: $shortUrl)';
}

// A link in the text: http(s) up to the next space; geo: to the end of its line (map apps put raw spaces in
// its label: geo:0,0?q=37.97,23.74(Πλατεία Κολωνακίου)).
final _urlRe = RegExp(r'https?://\S+|geo:[^\r\n]+', caseSensitive: false);
// "37.9773, 23.7414" inside a text: at least 3 decimals each, so a house number or a price does not count.
final _embeddedRe = RegExp(r'(?<![\d.])([-+]?\d{1,2}\.\d{3,})\s*,\s*([-+]?\d{1,3}\.\d{3,})(?![\d.])');
const _num = r'[-+]?\d{1,3}(?:\.\d+)?';
final _pairRe = RegExp('^\\s*($_num)\\s*,\\s*($_num)\\s*\$');
final _labelledRe = RegExp('^\\s*($_num)\\s*,\\s*($_num)\\s*(?:\\((.*)\\))?\\s*\$', dotAll: true);
// A first line that names no place: the share's heading.
final _genericRe = RegExp(
  r'^(dropped pin|shared pin|pinned location|my location|current location|location|google maps|'
  r'κοινοποιημένη καρφίτσα|καρφίτσα|τοποθεσία|η τοποθεσία μου|τρέχουσα τοποθεσία|σημείο|χάρτες google)$',
  caseSensitive: false,
);

Pt? _valid(double lat, double lon) => lat.abs() <= 90 && lon.abs() <= 180 && !(lat == 0 && lon == 0) ? (lat, lon) : null;

/// "37.97,23.74" (spaces allowed); null for anything else, out of range, or 0,0.
Pt? _pair(String? s) {
  final m = s == null ? null : _pairRe.firstMatch(s);
  return m == null ? null : _valid(double.parse(m[1]!), double.parse(m[2]!));
}

Pt? _embedded(String s) {
  for (final m in _embeddedRe.allMatches(s)) {
    if (_valid(double.parse(m[1]!), double.parse(m[2]!)) case final p?) return p;
  }
  return null;
}

String _decode(String s) {
  try {
    return Uri.decodeQueryComponent(s);
  } catch (_) {
    return s.replaceAll('+', ' '); // a broken %-escape
  }
}

/// A query string's parameters, decoded, keys in lower case; the first of a repeated key. Never throws.
Map<String, String> _params(String q) {
  final out = <String, String>{};
  for (final part in q.split('&')) {
    if (part.isEmpty) continue;
    final i = part.indexOf('=');
    out.putIfAbsent(_decode(i < 0 ? part : part.substring(0, i)).toLowerCase(), () => i < 0 ? '' : _decode(part.substring(i + 1)));
  }
  return out;
}

/// One line of text, trimmed, its spaces collapsed, its quotes off; null when empty.
String? _clean(String? s) {
  if (s == null) return null;
  var t = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.length >= 2 && '"«“\''.contains(t[0]) && '"»”\''.contains(t[t.length - 1])) t = t.substring(1, t.length - 1).trim();
  if (t.length > 120) t = t.substring(0, 120).trim();
  return t.isEmpty ? null : t;
}

bool _names(String s) => !_genericRe.hasMatch(s) && !s.endsWith(':') && RegExp(r'\p{L}', unicode: true).hasMatch(s);

SharedPlace? _place(Pt? at, {String? name, String? query, Uri? shortUrl}) {
  if (at == null && name == null && query == null && shortUrl == null) return null;
  return SharedPlace(lat: at?.$1, lon: at?.$2, name: name, query: query, shortUrl: shortUrl);
}

// geo:lat,lon[;u=..][?q=...]: parsed by hand, as map apps put raw spaces and Greek in the label.
SharedPlace? _geo(String s) {
  final body = s.substring(4);
  final qi = body.indexOf('?');
  // lat,lon[,altitude][;crs=..;u=..]: the altitude and the parameters say nothing about where.
  final at = _pair(_decode((qi < 0 ? body : body.substring(0, qi)).split(';').first).split(',').take(2).join(','));
  final q = _clean(qi < 0 ? null : _params(body.substring(qi + 1))['q']);
  if (q != null) {
    final m = _labelledRe.firstMatch(q);
    if (m != null) {
      final p = _valid(double.parse(m[1]!), double.parse(m[2]!));
      if (p != null) return _place(p, name: _clean(m[3]));
    }
    return at != null ? _place(at, name: q) : _place(null, query: q);
  }
  return _place(at);
}

final _googleHost = RegExp(r'^(?:www\.|maps\.)?google\.(?:com|[a-z]{2}|co\.[a-z]{2}|com\.[a-z]{2})$');

SharedPlace? _google(Uri u, Map<String, String> q) {
  final segs = [for (final s in u.pathSegments) _decode(s)];
  final full = _decode(u.toString());
  // The pin (!3d lat !4d lon in data=) is where the place is; @lat,lon is only the map's view.
  final pins = RegExp(r'!3d([-\d.]+)!4d([-\d.]+)').allMatches(full).toList();
  Pt? at = pins.isEmpty ? null : _valid(double.tryParse(pins.last[1]!) ?? 0, double.tryParse(pins.last[2]!) ?? 0);
  String? name, query;
  String? after(String key) {
    final i = segs.indexOf(key);
    return i >= 0 && i + 1 < segs.length && !segs[i + 1].startsWith('@') && !segs[i + 1].startsWith('data=') ? segs[i + 1] : null;
  }

  if (after('place') case final p?) {
    final pt = _pair(p);
    if (pt != null) {
      at ??= pt;
    } else {
      name = _clean(p);
    }
  }
  final i = segs.indexOf('dir');
  final dest = i < 0 ? null : segs.sublist(i + 1).where((s) => s.isNotEmpty && !s.startsWith('@') && !s.startsWith('data=')).lastOrNull;
  for (final text in [q['q'], q['query'], q['destination'], q['daddr'], after('search'), dest]) {
    final c = _clean(text);
    if (c == null) continue;
    final pt = _pair(c);
    if (pt != null) {
      at ??= pt;
    } else {
      query ??= c;
    }
  }
  at ??= _pair(q['ll']) ?? _pair(q['center']);
  // Directions to a named place: @lat,lon is where the map looks (often the start or the whole route), not the
  // destination. Its name is geocoded instead.
  final namedDest = dest != null && _pair(_clean(dest)) == null && _clean(dest) != null;
  if (at == null && !namedDest) {
    final view = RegExp(r'@([-\d.]+),([-\d.]+)').firstMatch(full);
    if (view != null) at = _valid(double.tryParse(view[1]!) ?? 0, double.tryParse(view[2]!) ?? 0);
  }
  return _place(at, name: name ?? (at != null ? query : null), query: at == null ? query ?? name : null);
}

SharedPlace? _apple(Map<String, String> q) {
  final at = _pair(q['coordinate']) ?? _pair(q['ll']) ?? _pair(q['daddr']) ?? _pair(q['q']);
  String? text(String k) => _pair(q[k]) == null ? _clean(q[k]) : null;
  final name = text('name') ?? text('q');
  final address = text('address') ?? text('daddr');
  return _place(at, name: name, query: at == null ? address ?? name : null);
}

SharedPlace? _osm(Uri u, Map<String, String> q) {
  Pt? at;
  final lat = double.tryParse(q['mlat'] ?? ''), lon = double.tryParse(q['mlon'] ?? '');
  if (lat != null && lon != null) at = _valid(lat, lon);
  final m = RegExp(r'map=\d+(?:\.\d+)?/([-\d.]+)/([-\d.]+)').firstMatch(u.fragment);
  if (at == null && m != null) at = _valid(double.tryParse(m[1]!) ?? 0, double.tryParse(m[2]!) ?? 0);
  return _place(at, query: at == null ? _clean(q['query']) : null);
}

const _geohash = '0123456789bcdefghjkmnpqrstuvwxyz';

/// The centre of a geohash cell; null for a character outside the alphabet.
Pt? _ungeohash(String h) {
  var lat = (-90.0, 90.0), lon = (-180.0, 180.0);
  var even = true;
  for (final ch in h.toLowerCase().split('')) {
    final v = _geohash.indexOf(ch);
    if (v < 0) return null;
    for (var b = 4; b >= 0; b--) {
      final bit = (v >> b) & 1;
      if (even) {
        final mid = (lon.$1 + lon.$2) / 2;
        lon = bit == 1 ? (mid, lon.$2) : (lon.$1, mid);
      } else {
        final mid = (lat.$1 + lat.$2) / 2;
        lat = bit == 1 ? (mid, lat.$2) : (lat.$1, mid);
      }
      even = !even;
    }
  }
  return _valid((lat.$1 + lat.$2) / 2, (lon.$1 + lon.$2) / 2);
}

SharedPlace? _waze(Uri u, Map<String, String> q) {
  var to = q['to'];
  if (to != null && to.startsWith('ll.')) to = to.substring(3);
  var at = _pair(q['ll']) ?? _pair(to);
  final segs = u.pathSegments.where((s) => s.isNotEmpty).toList();
  if (at == null && segs.length == 2 && segs[0] == 'ul' && segs[1].length >= 5 && segs[1].startsWith('h')) {
    at = _ungeohash(segs[1].substring(1));
  }
  final text = _pair(q['q']) == null ? _clean(q['q']) : null;
  return _place(at, name: at != null ? text : null, query: at == null ? text : null);
}

enum _Link { ours, map, other }

/// What a link in the text is: a staseis.gr link (never a place), a map link (with what it says), or another.
(_Link, SharedPlace?) _link(String s) {
  if (s.toLowerCase().startsWith('geo:')) return (_Link.map, _geo(s));
  final u = Uri.tryParse(s);
  if (u == null || !u.hasAuthority) return (_Link.other, null);
  final host = u.host.toLowerCase();
  if (host == linkHost || host.endsWith('.$linkHost')) return (_Link.ours, null);
  final path = u.path.toLowerCase();
  final q = _params(u.query);
  if (host == 'maps.app.goo.gl' || (host == 'goo.gl' && path.startsWith('/maps')) || (host == 'g.co' && path.startsWith('/kgs'))) {
    return (_Link.map, _place(null, shortUrl: u));
  }
  if (_googleHost.hasMatch(host) && (host.startsWith('maps.') || path.startsWith('/maps'))) return (_Link.map, _google(u, q));
  if (host == 'maps.apple.com' || host == 'maps.apple') return (_Link.map, _apple(q));
  if (RegExp(r'^(?:www\.)?(?:openstreetmap\.org|osm\.org)$').hasMatch(host)) return (_Link.map, _osm(u, q));
  if (RegExp(r'^(?:www\.|ul\.)?waze\.com$').hasMatch(host)) return (_Link.map, _waze(u, q));
  if (host == 'here.com' || host.endsWith('.here.com')) return (_Link.map, _place(_embedded(_decode(u.toString()))));
  if (host == 'omaps.app' || host == 'ge0.me') {
    // Organic Maps: the coordinates are packed in the first segment; the second is the place's name.
    final segs = u.pathSegments.where((s) => s.isNotEmpty).toList();
    final name = segs.length >= 2 ? _clean(_decode(segs[1]).replaceAll('_', ' ')) : null;
    return (_Link.map, _place(null, query: name));
  }
  return (_Link.other, null);
}

/// The place in a shared text ([raw]: Android's EXTRA_TEXT or a geo: link; [subject]: EXTRA_SUBJECT); null when
/// it names none: a staseis.gr link, a link to another site, an empty text.
SharedPlace? parseSharedPlace(String raw, {String? subject}) {
  final text = raw.trim();
  // A sentence's full stop or bracket after a web link is not the link's.
  final urls = [
    for (final m in _urlRe.allMatches(text))
      m[0]!.toLowerCase().startsWith('geo:') ? m[0]!.trim() : m[0]!.replaceFirst(RegExp(r'[).,;!?»"]+$'), ''),
  ];
  SharedPlace? found;
  var other = false;
  for (final s in urls) {
    final (kind, p) = _link(s);
    if (kind == _Link.ours) return null; // a staseis.gr link: parseDeepLink's
    if (kind == _Link.other) other = true;
    if (p != null && (found == null || (found.at == null && p.at != null))) found = p;
  }
  final rest = text.replaceAll(_urlRe, '\n');
  final coords = found == null && !other ? _embedded(rest) : null;
  final lines = [
    for (final l in (coords == null ? rest : rest.replaceFirst(_embeddedRe, '')).split(RegExp(r'[\r\n]+')))
      ?_clean(l),
  ];
  final title = [...lines, ?_clean(subject)].where(_names).firstOrNull;
  if (found != null) {
    return SharedPlace(lat: found.lat, lon: found.lon, name: title ?? found.name, query: found.query, shortUrl: found.shortUrl);
  }
  if (other) return null; // a link to another site: not a place
  if (coords != null) return _place(coords, name: title);
  // Plain text: an address or a place's name, geocoded. A short note, not a whole message.
  final named = lines.where(_names).toList();
  if (named.isEmpty || named.length > 4) return null;
  final query = named.join(', ');
  return query.length > 200 ? null : _place(null, query: query);
}

/// "37.97730, 23.74140": the title of a place known only by its coordinates.
String pointLabel(Pt p) => '${p.$1.toStringAsFixed(5)}, ${p.$2.toStringAsFixed(5)}';
