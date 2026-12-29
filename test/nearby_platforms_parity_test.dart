// Parity with web c74acc0: «Κοντά σου» lists one row per GTFS platform, each with its own stop id, lines,
// direction and distance, not one merged same-name row.
import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/near_home.dart';
import 'package:athens_transit/core/nearby.dart';
import 'package:flutter_test/flutter_test.dart';

const lat0 = 37.98, lon0 = 23.73;
const me = (lat0, lon0);
// About [n] m north and [e] m east of `me`.
Pt at(double n, double e) => (lat0 + n / 111195, lon0 + e / (111195 * 0.78801));

TripIndex ix(
  List<(String, Pt)> stops,
  Map<String, List<List<int>>> lines, {
  List<String> ids = const [],
}) => TripIndex(
  v: 't',
  s: [for (final (name, p) in stops) (name, p.$1, p.$2)],
  l: {
    for (final e in lines.entries)
      e.key: {for (final (i, seq) in e.value.indexed) '$i': seq},
  },
  ids: ids,
);

void main() {
  test('nearby places split same-side bays into one row per GTFS platform', () {
    final x = ix(
      [('ΑΓΟΡΑ', at(40, 0)), ('ΑΓΟΡΑ', at(40, 35)), ('ΣΥΝΤΑΓΜΑ', at(0, 3000))],
      {
        '040': [
          [0, 2],
        ],
        '550': [
          [1, 2],
        ],
      },
      ids: ['100', '101', '900'],
    );
    final got = nearPlaces(x, const [], me);
    expect(got.map((p) => p.kind), [NearKind.bus, NearKind.bus]);
    expect(got.map((p) => p.name), ['ΑΓΟΡΑ', 'ΑΓΟΡΑ']);
    expect(got.map((p) => p.stopId), ['100', '101']);
    expect(got.map((p) => p.lines), [
      ['040'],
      ['550'],
    ]);
    expect(got.map((p) => p.towards), [
      ['ΣΥΝΤΑΓΜΑ'],
      ['ΣΥΝΤΑΓΜΑ'],
    ]);
    expect(got[0].distM, closeTo(40, 1));
    expect(got[1].distM, greaterThan(got[0].distM));
    // Name grouping stays for the map/search index (`nearbyStops`), as the existing tests require.
    expect(nearbyStops(x, me).single.stopId, isNull);
  });

  test(
    'a searched place lists each same-name platform with only its own lines',
    () {
      final x = ix(
        [
          ('ΙΠΠΟΚΡΑΤΟΥΣ', at(0, 0)),
          ('ΙΠΠΟΚΡΑΤΟΥΣ', at(112, 0)),
          ('ΙΠΠΟΚΡΑΤΟΥΣ', at(59, 64)),
        ],
        {
          '025': [
            [0],
          ],
          'Α7': [
            [1],
            [2],
          ],
          '230': [
            [2],
          ],
        },
        ids: ['10179', '60617', '60071'],
      );
      final got = nearbyForPlace(x, const [], me);
      expect(got.map((p) => p.kind), [
        NearKind.bus,
        NearKind.bus,
        NearKind.bus,
      ]);
      expect(got.map((p) => p.stopId), ['10179', '60071', '60617']);
      expect(got.map((p) => p.lines), [
        ['025'],
        ['230', 'Α7'],
        ['Α7'],
      ]);
      for (var i = 1; i < got.length; i++) {
        expect(got[i].distM, greaterThanOrEqualTo(got[i - 1].distM));
      }
    },
  );

  test('nearbyPlatforms limits the platform rows after splitting a group', () {
    final x = ix(
      [('ΑΓΟΡΑ', at(20, 0)), ('ΑΓΟΡΑ', at(20, 20)), ('ΑΓΟΡΑ', at(20, 40))],
      {
        '040': [
          [0],
        ],
        '550': [
          [1],
        ],
        '230': [
          [2],
        ],
      },
      ids: ['100', '101', '102'],
    );
    final got = nearbyPlatforms(x, me, max: 2);
    expect(got.map((p) => p.stopId), ['100', '101']);
  });

  test('without GTFS ids (old index) nearby places keep every stop row', () {
    final x = ix(
      [('Α', at(300, 0)), ('Β', at(100, 0)), ('Γ', at(500, 0))],
      {
        '040': [
          [0, 1],
        ],
        '550': [
          [2],
        ],
      },
    );
    final got = nearPlaces(x, const [], me);
    expect(got.map((p) => p.name), ['Β', 'Α', 'Γ']);
    expect(got.every((p) => p.stopId == null), isTrue);
  });
}
