// Curated rules for street names that OSM spells in more than one way (web src/lib/addressRules.ts).
// Only deterministic normalization and reviewed full-street pairs live here. Do not add phonetic
// substitutions, token removal or fuzzy matching: a wrong exact match sends a rider to the wrong building.
// Evidence and verification dates are part of each rule.

import 'nearby.dart' show fold, greeklish;

enum AddressCheck { matched, ambiguous, unconfirmed }

class AddressRule {
  const AddressRule({
    required this.id,
    required this.city,
    required this.accepted,
    required this.canonical,
    required this.municipality,
    required this.municipalities,
    required this.segment,
    required this.evidence,
    required this.verified,
    this.retryAlways = false,
  });
  final String id, city, canonical, municipality, segment, evidence, verified;
  // Accepted street spellings for the query side, as written on official pages or maps.
  final List<String> accepted;
  // Place names the geocoder may return for this municipality.
  final List<String> municipalities;
  // True when the alias must be checked even if the literal query matched, so a bare query can show every
  // municipality as a choice instead of one literal street.
  final bool retryAlways;
}

const _athens = ['Αθήνα', 'Δήμος Αθηναίων', 'Δημοτική Ενότητα Αθηνών', '1η Κοινότητα Αθηνών'];
const _thessaloniki = [
  'Θεσσαλονίκη', 'Δήμος Θεσσαλονίκης', 'Δημοτική Ενότητα Θεσσαλονίκης',
  'Δημοτική Ενότητα Θεσαλονίκης', // Tachyon's spelling for the city district
  '1η Κοινότητα Θεσσαλονίκης', '2η Κοινότητα Θεσσαλονίκης',
];
const _cityLocalities = {'athens': _athens, 'thessaloniki': _thessaloniki};

const addressRules = <AddressRule>[
  AddressRule(
    id: 'athens-28is-oktovriou',
    city: 'athens',
    accepted: ['28ης Οκτωβρίου'],
    canonical: 'Πατησίων',
    municipality: 'Δήμος Αθηναίων',
    municipalities: _athens,
    segment: 'Οδός Πατησίων εντός Δήμου Αθηναίων',
    evidence: 'https://www.namuseum.gr/epikoinonia/',
    verified: '2026-12-18',
    retryAlways: true,
  ),
  AddressRule(
    id: 'thessaloniki-manoli-andronikou',
    city: 'thessaloniki',
    accepted: ['Μανόλη Ανδρόνικου'],
    canonical: 'Μανώλη Ανδρόνικου',
    municipality: 'Θεσσαλονίκη',
    municipalities: _thessaloniki,
    segment: 'Οδός Μανώλη Ανδρόνικου, Θεσσαλονίκη',
    evidence: 'https://www.openstreetmap.org/way/425163714',
    verified: '2026-12-18',
  ),
  AddressRule(
    id: 'thessaloniki-tsimiski',
    city: 'thessaloniki',
    accepted: ['Τσιμισκή'],
    canonical: 'Ιωάννη Τσιμισκή',
    municipality: 'Θεσσαλονίκη',
    municipalities: _thessaloniki,
    segment: 'Οδός Ιωάννη Τσιμισκή, Θεσσαλονίκη',
    evidence: 'https://www.openstreetmap.org/way/176665188',
    verified: '2026-12-18',
  ),
  AddressRule(
    id: 'thessaloniki-vasileos-georgiou-a',
    city: 'thessaloniki',
    accepted: ['Βασιλέως Γεωργίου Α’', 'Βασιλέως Γεωργίου Α\''],
    canonical: 'Βασιλέως Γεωργίου',
    municipality: 'Θεσσαλονίκη',
    municipalities: _thessaloniki,
    segment: 'Οδός Βασιλέως Γεωργίου, Θεσσαλονίκη (όχι η οδός Βασιλέως Γεωργίου Β\')',
    evidence: 'https://www.openstreetmap.org/way/265497603',
    verified: '2026-12-18',
  ),
];

final _apostrophes = RegExp('[’‘`´ʼ′ʹ᾽᾿]');
final _greekRe = RegExp('[α-ω]'), _latinRe = RegExp('[a-z]');

// Fold case, accents, final sigma, apostrophe variants and repeated spaces.
String normStreet(Object? s) => s is String
    ? fold(s).replaceAll(_apostrophes, "'").replaceAll(RegExp(r'\s+'), ' ').trim()
    : '';

bool _textMatches(String a, String b) =>
    a.isNotEmpty &&
    b.isNotEmpty &&
    (a == b || ((_greekRe.hasMatch(a) && _latinRe.hasMatch(b) || _latinRe.hasMatch(a) && _greekRe.hasMatch(b)) && greeklish(a) == greeklish(b)));

// Mixed Greek/Latin spellings match by their existing Greeklish key (app parity).
bool sameAddressText(Object? a, Object? b) => _textMatches(normStreet(a), normStreet(b));

// Explicit city text may name the municipality or municipal unit that Tachyon returns.
bool sameLocality(String cityId, Object? a, Object? b) {
  if (sameAddressText(a, b)) return true;
  final names = _cityLocalities[cityId];
  if (names == null) return false;
  String? key(Object? value) => names.any((name) => sameAddressText(name, value)) ? names.first : null;
  final ka = key(a), kb = key(b);
  return ka != null && kb != null && ka == kb;
}

const _descriptors = {'οδοσ': 'road', 'οδ': 'road', 'λεωφοροσ': 'avenue', 'λεωφ': 'avenue'};
String _descriptorToken(String token) => token.replaceFirst(RegExp(r'\.+$'), '');

// Remove one leading Οδός/Λεωφόρος (or abbreviation) token. The caller still compares the
// whole remaining street name and keeps conflicting explicit classes apart.
({String? kind, String rest}) _parseDescriptor(String normalized) {
  final parts = normalized.split(' ');
  final kind = parts.length >= 2 ? _descriptors[_descriptorToken(parts[0])] : null;
  return kind == null ? (kind: null, rest: normalized) : (kind: kind, rest: parts.sublist(1).join(' '));
}

String stripStreetDescriptor(String normalized) => _parseDescriptor(normalized).rest;

// Same street for canonical checks: allow a one-sided descriptor but never conflict road/avenue.
bool sameStreetName(Object? a, Object? b) {
  final na = normStreet(a), nb = normStreet(b);
  if (na.isEmpty || nb.isEmpty) return false;
  if (na == nb) return true;
  final da = _parseDescriptor(na), db = _parseDescriptor(nb);
  if (da.kind != null && db.kind != null && da.kind != db.kind) return false;
  return (da.rest != na || db.rest != nb) && da.rest == db.rest;
}

List<String> _formKeys(List<String> forms) => {
      for (final form in forms) ...[
        if (normStreet(form).isNotEmpty) normStreet(form),
        if (stripStreetDescriptor(normStreet(form)).isNotEmpty) stripStreetDescriptor(normStreet(form)),
      ],
    }.toList();

List<String> _rulePlaces(AddressRule rule) => _formKeys(rule.municipalities);

bool _placeMatches(AddressRule rule, List<String> places) {
  final keys = _rulePlaces(rule);
  return places.any((place) {
    final n = normStreet(place);
    return n.isNotEmpty && keys.any((key) => _textMatches(n, key));
  });
}

typedef StreetMatch = ({String via, AddressRule? rule});

StreetMatch? matchStreet(Object? queryStreet, Object? candidateStreet,
    {String? locality, required List<String> candidatePlaces, required String city}) {
  final q = normStreet(queryStreet), c = normStreet(candidateStreet);
  if (q.isEmpty || c.isEmpty) return null;
  if (_textMatches(q, c)) return (via: 'exact', rule: null);
  final qd = _parseDescriptor(q), cd = _parseDescriptor(c);
  final qs = qd.rest, cs = cd.rest;
  if ((qs != q || cs != c) && _textMatches(qs, cs) && (qd.kind == null || cd.kind == null || qd.kind == cd.kind)) {
    return (via: 'descriptor', rule: null);
  }
  if (qd.kind != null && cd.kind != null && qd.kind != cd.kind) return null;
  for (final rule in addressRules) {
    if (rule.city != city) continue;
    if (locality != null && locality.isNotEmpty && !_placeMatches(rule, [locality])) continue;
    if (!_placeMatches(rule, candidatePlaces)) continue;
    final accepted = _formKeys(rule.accepted);
    final canonical = normStreet(rule.canonical);
    if (!accepted.any((key) => _textMatches(q, key) || _textMatches(qs, key))) continue;
    if (![c, cs].any((key) => _textMatches(key, canonical))) continue;
    return (via: 'rule', rule: rule);
  }
  return null;
}

// The single permitted retry: replace a curated accepted street with its canonical name,
// keeping the literal number and the explicit locality.
({String query, AddressRule rule})? retryForQuery(String street, String number, String? locality, String city) {
  final q = normStreet(street), qs = stripStreetDescriptor(q);
  for (final rule in addressRules) {
    if (rule.city != city) continue;
    if (locality != null && locality.isNotEmpty && !_placeMatches(rule, [locality])) continue;
    final accepted = _formKeys(rule.accepted);
    if (!accepted.any((key) => _textMatches(q, key) || _textMatches(qs, key))) continue;
    final cleanNumber = number.replaceAll(RegExp(r'\s+'), '');
    return (query: '${rule.canonical} $cleanNumber${locality != null && locality.isNotEmpty ? ', $locality' : ''}', rule: rule);
  }
  return null;
}
