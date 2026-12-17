import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/nearby.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/map_screen.dart' show routeStopRef;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Public stop coordinates and memberships from staseis.gr/trips.json, checked 2026-12-15.
const stops = [
  ('ΙΠΠΟΚΡΑΤΟΥΣ', 37.98832, 23.74753),
  ('ΙΠΠΟΚΡΑΤΟΥΣ', 37.98932, 23.74744),
  ('ΙΠΠΟΚΡΑΤΟΥΣ', 37.98885, 23.74825),
];
const ix = TripIndex(v: 'feedback', s: stops, ids: ['10179', '60617', '60071'], l: {
  '025': {'a': [0]},
  'Α7': {'a': [1], 'b': [2]},
  '230': {'a': [2]},
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('saving one Ippokratous platform does not star the other two', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = AppStore(prefs);
    const saved = FavStop(name: 'ΙΠΠΟΚΡΑΤΟΥΣ', lat: 37.98832, lon: 23.74753, lines: ['025']);
    store.addFav(saved);
    expect(store.favNear(saved.name, saved.lat, saved.lon)?.key, saved.key);
    for (final s in stops.skip(1)) {
      expect(store.isFav(s.$1, s.$2, s.$3), isFalse);
      expect(store.favNear(s.$1, s.$2, s.$3), isNull);
    }
    final other = FavStop(name: stops[1].$1, lat: stops[1].$2, lon: stops[1].$3, lines: ['Α7']);
    store.addFav(other);
    expect(store.favs, hasLength(2));
    final restored = AppStore(prefs);
    expect(restored.favNear(other.name, other.lat, other.lon)?.key, other.key);
    restored.removeFav(other);
    expect(restored.favs.single.key, saved.key);
  });

  test('two platforms at the same rounded point keep separate favourites', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = AppStore(prefs);
    const a = FavStop(name: 'ΙΠΠΟΚΡΑΤΟΥΣ', lat: 37.98832, lon: 23.74753, lines: ['025'], stopId: '10179');
    const b = FavStop(name: 'ΙΠΠΟΚΡΑΤΟΥΣ', lat: 37.98832, lon: 23.74753, lines: ['Α7'], stopId: '60617');
    store.addFav(a);
    store.addFav(b);
    expect(store.favs, hasLength(2));
    expect(store.favNear(a.name, a.lat, a.lon, stopId: a.stopId)?.key, a.key);
    expect(store.favNear(b.name, b.lat, b.lon, stopId: b.stopId)?.key, b.key);
    expect(store.isFav(a.name, a.lat, a.lon, stopId: '60071'), isFalse);
    const legacy = FavStop(name: 'ΠΑΛΙΑ', lat: 37.9, lon: 23.7);
    store.addFav(legacy);
    expect(store.favNear('ΠΑΛΙΑ', 37.9, 23.7, stopId: 'old')?.key, legacy.key);
    store.removeFav(a);
    expect(store.favs.map((f) => f.key), [b.key, legacy.key]);
  });

  test('025 belongs only to platform 10179, not its same-name neighbours', () {
    expect(linesAt(ix, stops[0].$1, stops[0].$2, stops[0].$3), ['025']);
    expect(linesAt(ix, stops[1].$1, stops[1].$2, stops[1].$3), ['Α7']);
    expect(linesAt(ix, stops[2].$1, stops[2].$2, stops[2].$3), ['230', 'Α7']);
  });
  test('a known stop id never matches an opposite platform on the same line', () {
    final st = LineStatic(id: 'Α7', variants: {}, stops: {
      for (final (i, s) in stops.indexed)
        ix.ids[i]: StopInfo(name: s.$1, lat: s.$2, lon: s.$3),
    });
    expect(stopIdsNear(st, stops[1].$1, stops[1].$2, stops[1].$3, stopId: '60617'), ['60617']);
    expect(stopIdsNear(st, stops[1].$1, stops[1].$2, stops[1].$3, stopId: 'absent'), isEmpty);
  });

  test('an explicit stop id pins the platform and an unknown one gives nothing', () {
    expect(linesAt(ix, stops[0].$1, stops[0].$2, stops[0].$3, stopId: '60617'), ['Α7']);
    expect(linesAt(ix, stops[0].$1, stops[0].$2, stops[0].$3, stopId: 'absent'), isEmpty);
    expect(stopIndexAt(ix, stops[0].$1, stops[0].$2, stops[0].$3, stopId: '60617'), 1);
    expect(stopIndexAt(ix, stops[0].$1, stops[0].$2, stops[0].$3, stopId: 'absent'), isNull);
    expect(stopIdAt(ix, stops[0].$1, stops[0].$2, stops[0].$3, stopId: '60617'), '60617');
    expect(stopIdAt(ix, stops[0].$1, stops[0].$2, stops[0].$3, stopId: 'absent'), isNull);
  });

  test('a favourite keeps its stop id in JSON and copyWith', () {
    const f = FavStop(name: 'ΙΠΠΟΚΡΑΤΟΥΣ', lat: 37.98932, lon: 23.74744, lines: ['Α7'], stopId: '60617');
    final restored = FavStop.fromJson(f.toJson());
    expect(restored.stopId, '60617');
    expect(f.copyWith(lines: ['230']).stopId, '60617');
  });

  test('nearby groups carry a stop id only when they are one platform', () {
    final one = nearbyStops(ix, (stops[0].$2, stops[0].$3), radiusM: 60).single;
    expect(one.stopIndexes, [0]);
    expect(one.stopId, '10179');
    final merged = nearbyStops(ix, (stops[0].$2, stops[0].$3), radiusM: 600).single;
    expect(merged.stopIndexes, hasLength(3));
    expect(merged.stopId, isNull);
  });

  test('a route stop tap keeps its stop id without a trips index', () {
    final st = LineStatic(id: 'Α7', variants: const {}, stops: {
      '60617': StopInfo(name: 'ΙΠΠΟΚΡΑΤΟΥΣ', lat: stops[1].$2, lon: stops[1].$3),
    });
    final noIndex = routeStopRef(st, '60617', null);
    expect(noIndex.stopId, '60617');
    expect(noIndex.lines, ['Α7']);
    final withIndex = routeStopRef(st, '60617', ix);
    expect(withIndex.stopId, '60617');
    expect(withIndex.lines, ['Α7']);
    final stale = routeStopRef(st, '60617', const TripIndex(v: 'stale', s: [], l: {}));
    expect(stale.stopId, '60617');
    expect(stale.lines, ['Α7']);
  });

  test('live arrivals at one platform exclude the opposite direction', () {
    const now = 10000;
    final hub = LiveHub(Api(), clockMs: () => now * 1000);
    addTearDown(hub.dispose);
    hub.statics['Α7'] = LineStatic(id: 'Α7', variants: {
      for (final k in [1, 2])
        'v$k': Variant(headsign: 'END $k', direction: k - 1,
          shape: [(stops[k].$2, stops[k].$3), (38.01, 23.75)], stops: [ix.ids[k], 'end']),
    }, stops: {
      for (final k in [1, 2]) ix.ids[k]: StopInfo(name: stops[k].$1, lat: stops[k].$2, lon: stops[k].$3),
      'end': const StopInfo(name: 'END', lat: 38.01, lon: 23.75),
    });
    hub.lives['Α7'] = LineLive(line: 'Α7', updatedAt: now, nextUpdateAt: now + 30, vehicles: [
      for (final k in [1, 2]) Vehicle(id: 'bus$k', lat: stops[k].$2, lon: stops[k].$3,
        positionAt: now, variant: 'v$k', nextStopId: ix.ids[k], alongM: 0),
    ]);
    final selected = stops[1];
    expect(hub.arrivalsNear(selected.$1, selected.$2, selected.$3, only: ['Α7']).map((a) => a.vehicleId), containsAll(['bus1', 'bus2']));
    expect(hub.arrivalsNear(selected.$1, selected.$2, selected.$3, only: ['Α7'], stopId: '60617').map((a) => a.vehicleId), ['bus1']);
    expect(hub.arrivalsNear(selected.$1, selected.$2, selected.$3, only: ['Α7'], stopId: '10179'), isEmpty);
  });
}
