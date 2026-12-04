// Writes the city lists of the watch apps from lib/core/city.dart (the phone's list is the source).
//
//   dart run tool/gen_watch_cities.dart
//
// It replaces the text between the `BEGIN GENERATED` and `END GENERATED` markers in
// android/wear/.../core/Model.kt and ios/StaseisWatch/Shared/City.swift. test/watch_cities_test.dart fails
// when those files differ from this output.
//
// Pure Dart (no Flutter import): it reads city.dart as text.

import 'dart:io';

class CitySpec {
  CitySpec({
    required this.id,
    required this.nameEl,
    required this.nameEn,
    required this.api,
    required this.trips,
    required this.s,
    required this.w,
    required this.n,
    required this.e,
    required this.lat,
    required this.lon,
  });

  final String id, nameEl, nameEn, api, trips;
  final String s, w, n, e, lat, lon; // numbers as written in city.dart: no float noise in the output
}

const citybusApi = 'https://staseis-rt.haroldpoi.dev';

// The watch reads the stop index of Athens from the web host, not from the phone's `tripsUrl`.
const _athensTrips = 'https://staseis.gr/trips.json';

final _num = r'(-?\d+(?:\.\d+)?)';
final _citybusRe = RegExp(
  r"City\.citybus\('(\w+)', '(\w+)', '([^']+)', '([^']+)', '([^']+)', "
  '$_num, $_num, $_num, $_num, $_num, $_num, $_num, Service',
);

/// The cities of [src] (city.dart), in the order of `City.values`: Athens, Thessaloniki, the citybus ones.
List<CitySpec> parseCities(String src) {
  final out = <CitySpec>[];
  for (final id in ['athens', 'thessaloniki']) {
    final m = RegExp('static const $id = City\\((.*?)\\n  \\);', dotAll: true).firstMatch(src);
    if (m == null) throw StateError('city.dart: no block for $id');
    final b = m.group(1)!;
    String field(String name) {
      final f = RegExp("$name: '([^']*)'").firstMatch(b);
      if (f == null) throw StateError('city.dart: $id has no $name');
      return f.group(1)!;
    }

    final box = RegExp('box: \\(s: $_num, w: $_num, n: $_num, e: $_num\\)').firstMatch(b);
    final centre = RegExp('centre: \\($_num, $_num\\)').firstMatch(b);
    if (box == null || centre == null) throw StateError('city.dart: $id has no box or centre');
    final api = id == 'athens'
        ? RegExp("const apiBase = String.fromEnvironment\\('API_BASE', defaultValue: '([^']+)'\\)").firstMatch(src)!.group(1)!
        : field('api');
    out.add(CitySpec(
      id: id,
      nameEl: field('name'),
      nameEn: field('nameEn'),
      api: api,
      trips: id == 'athens' ? _athensTrips : field('trips'),
      s: box.group(1)!,
      w: box.group(2)!,
      n: box.group(3)!,
      e: box.group(4)!,
      lat: centre.group(1)!,
      lon: centre.group(2)!,
    ));
  }
  for (final m in _citybusRe.allMatches(src)) {
    final slug = m.group(1)!, code = m.group(2)!;
    out.add(CitySpec(
      id: slug,
      nameEl: m.group(3)!,
      nameEn: m.group(5)!,
      api: '$citybusApi/$code',
      trips: 'https://staseis.gr/trips-$slug.json',
      lon: m.group(6)!,
      lat: m.group(7)!,
      s: m.group(9)!,
      w: m.group(10)!,
      n: m.group(11)!,
      e: m.group(12)!,
    ));
  }
  final declared = RegExp(r'static const \w+ = City\.citybus\(').allMatches(src).length;
  if (out.length != declared + 2) throw StateError('city.dart: parsed ${out.length - 2} of $declared citybus cities');
  return out;
}

String kotlinBlock(List<CitySpec> cities) => [
      for (final c in cities)
        '    ${c.id.toUpperCase()}("${c.id}", "${c.nameEl}", "${c.nameEn}", "${c.api}", "${c.trips}", '
            '${c.s}, ${c.w}, ${c.n}, ${c.e}, ${c.lat}, ${c.lon}),',
    ].join('\n');

String swiftBlock(List<CitySpec> cities) => [
      '    // Generated cases: the same ids as the phone (lib/core/city.dart).',
      for (final c in cities) '    case ${c.id}',
      '',
      '    /// Generated data per city: api host, stop index, box and centre of the phone\'s `City`.',
      '    private var spec: Spec {',
      '        switch self {',
      for (final c in cities) ...[
        '        case .${c.id}:',
        '            return Spec(nameEl: "${c.nameEl}", nameEn: "${c.nameEn}", api: "${c.api}", index: "${c.trips}",',
        '                        box: GeoBox(south: ${c.s}, west: ${c.w}, north: ${c.n}, east: ${c.e}), lat: ${c.lat}, lon: ${c.lon})',
      ],
      '        }',
      '    }',
    ].join('\n');

const _begin = 'BEGIN GENERATED';
const _end = 'END GENERATED';

/// [text] with the lines between the BEGIN and END markers replaced by [block].
String replaceBlock(String text, String block) {
  final lines = text.split('\n');
  final b = lines.indexWhere((l) => l.contains(_begin));
  final e = lines.indexWhere((l) => l.contains(_end));
  if (b < 0 || e < b) throw StateError('no $_begin / $_end markers');
  return [...lines.sublist(0, b + 1), block, ...lines.sublist(e)].join('\n');
}

const kotlinPath = 'android/wear/src/main/java/gr/staseis/app/wear/core/Model.kt';
const swiftPath = 'ios/StaseisWatch/Shared/City.swift';

void main() {
  final cities = parseCities(File('lib/core/city.dart').readAsStringSync());
  for (final (path, block) in [(kotlinPath, kotlinBlock(cities)), (swiftPath, swiftBlock(cities))]) {
    final f = File(path);
    f.writeAsStringSync(replaceBlock(f.readAsStringSync(), block));
  }
  stdout.writeln('${cities.length} cities written to $kotlinPath and $swiftPath');
}
