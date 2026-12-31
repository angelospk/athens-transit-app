// #59: the city's street map on the phone, so the map works without a network. MapLibre's offline regions
// (maplibre_gl `downloadOfflineRegion`): the city's urban area (City.mapBox) at zoom 0-14, the vector
// tiles' last zoom (higher zooms draw from them). About 38 MB for Athens (measured 2026-12-01), so the
// whole area, no per-line areas. Both map styles (positron, dark) share the tiles.
//
// When: on Wi-Fi only, once, and again when OpenFreeMap publishes a new tile set (its TileJSON names the
// version in the tile URLs; offline, MapLibre reads the saved TileJSON, so a stale set still draws).
// Settings turns it off (one setting for every city): the regions are deleted. «Διαγραφή όλων» too.

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:http/http.dart' as http;
import 'package:maplibre_gl/maplibre_gl.dart';

import '../core/city.dart';
import '../core/geo.dart';
import 'basemap.dart';
import 'cache.dart';

const tileJsonUrl = 'https://tiles.openfreemap.org/planet';
const mapStyles = [
  'https://tiles.openfreemap.org/styles/positron',
  'https://tiles.openfreemap.org/styles/dark',
];

const _corridorBufferM = 400.0;
const _corridorAreaCap =
    0.08; // degrees², a deliberately small trip-sized region

({double south, double west, double north, double east}) corridorBounds(
  List<Pt> points, {
  double bufferM = _corridorBufferM,
}) {
  if (points.isEmpty)
    throw ArgumentError.value(points, 'points', 'must not be empty');
  final minLat = points.map((p) => p.$1).reduce(min);
  final maxLat = points.map((p) => p.$1).reduce(max);
  final minLon = points.map((p) => p.$2).reduce(min);
  final maxLon = points.map((p) => p.$2).reduce(max);
  final midLat = (minLat + maxLat) / 2;
  final latBuffer = bufferM / 111320;
  final lonBuffer = bufferM / (111320 * cos(midLat * pi / 180).clamp(.2, 1.0));
  return (
    south: minLat - latBuffer,
    west: minLon - lonBuffer,
    north: maxLat + latBuffer,
    east: maxLon + lonBuffer,
  );
}

double corridorArea(
  ({double south, double west, double north, double east}) b,
) => (b.north - b.south) * (b.east - b.west);

final _corridorBusy = <String>{};

/// Cache the streets around an active trip. It uses a small, deduplicated LRU of corridor regions.
Future<void> prefetchCorridor(List<Pt> points, {required bool dark}) async {
  if (points.isEmpty) return;
  final network = await Connectivity().checkConnectivity();
  if (!_wifi(network)) return;
  final b = corridorBounds(points);
  if (corridorArea(b) > _corridorAreaCap) return;
  final key =
      '${dark ? 'dark' : 'light'}:${b.south.toStringAsFixed(4)},${b.west.toStringAsFixed(4)},${b.north.toStringAsFixed(4)},${b.east.toStringAsFixed(4)}';
  if (!_corridorBusy.add(key)) return;
  try {
    final regions = await getListOfRegions();
    final same = regions
        .where((r) => r.metadata['corridorKey'] == key)
        .toList();
    for (final r in same) {
      if (r.metadata['corridor'] == true &&
          (await getOfflineRegionStatus(r.id)).isComplete)
        return;
    }
    final old = regions.where((r) => r.metadata['corridor'] == true).toList()
      ..sort(
        (a, b) => ((b.metadata['at'] as num?)?.toInt() ?? 0).compareTo(
          (a.metadata['at'] as num?)?.toInt() ?? 0,
        ),
      );
    for (final r in old.skip(7)) {
      try {
        await deleteOfflineRegion(r.id);
      } catch (_) {
        /* an old region can already be gone */
      }
    }
    await setOfflineTileCountLimit(100000);
    await _download(
      OfflineRegionDefinition(
        bounds: LatLngBounds(
          southwest: LatLng(b.south, b.west),
          northeast: LatLng(b.north, b.east),
        ),
        mapStyleUrl: dark ? mapStyles[1] : mapStyles[0],
        minZoom: 12,
        maxZoom: 14,
      ),
      {
        'corridor': true,
        'corridorKey': key,
        'at': DateTime.now().millisecondsSinceEpoch,
      },
    );
  } catch (_) {
    // Corridor caching is opportunistic and must never block trip start.
  } finally {
    _corridorBusy.remove(key);
  }
}

enum MapAction { keep, download, delete }

/// What to do with the city's offline map. [version]: the tile set now (null: unknown); [have]: the
/// regions on the phone.
MapAction mapAction({
  required bool enabled,
  required bool wifi,
  required String? version,
  required Iterable<({String city, String v})> have,
  required String city,
}) {
  final mine = have.where((r) => r.city == city);
  if (!enabled) return mine.isEmpty ? MapAction.keep : MapAction.delete;
  if (version == null || !wifi) return MapAction.keep;
  return mine.any((r) => r.v == version) ? MapAction.keep : MapAction.download;
}

/// Bumped when the saved map changes (downloaded, deleted): Settings shows the new size.
final offlineMapChanged = ValueNotifier<int>(0);

bool _busy = false;
({City city, bool enabled})?
_pending; // a call made while one ran: the latest wins, run after it
void Function()?
_cancel; // stops the download in progress (pauses its region, fails its wait)

/// Brings the offline map of [city] in line with [enabled] (the setting is one for every city: off deletes
/// them all). Never throws: a failure waits for the next start.
Future<void> syncOfflineMap(
  City city, {
  required bool enabled,
  DiskCache? cache,
}) async {
  if (_busy) {
    _pending = (city: city, enabled: enabled);
    if (!enabled)
      _cancel?.call(); // off: stop the download now, the queued call deletes
    return;
  }
  _busy = true;
  try {
    await _sync(city, enabled, cache ?? DiskCache());
  } catch (_) {
    // No plugin (tests), no network, a failed download: the next start tries again.
  } finally {
    _busy = false;
    offlineMapChanged.value++;
    if (_pending case final p?) {
      _pending = null;
      unawaited(syncOfflineMap(p.city, enabled: p.enabled, cache: cache));
    }
  }
}

/// «Διαγραφή όλων» and the setting off: every city's map goes.
Future<void> deleteOfflineMaps({DiskCache? cache}) async {
  final c = cache ?? DiskCache();
  _cancel?.call();
  if (_busy)
    _pending = (
      city: City.athens,
      enabled: false,
    ); // a download in progress: delete again after it
  try {
    for (final r in await getListOfRegions()) {
      if (r.metadata['city'] == null) continue;
      try {
        await deleteOfflineRegion(r.id);
      } catch (_) {
        /* the next one still goes; this one goes next time */
      }
    }
  } catch (_) {
    /* no plugin (tests) */
  }
  for (final city in City.values) {
    await c.remove('offline_map_${city.id}');
  }
  offlineMapChanged.value++;
}

bool _wifi(List<ConnectivityResult> n) =>
    n.contains(ConnectivityResult.wifi) ||
    n.contains(ConnectivityResult.ethernet);

Future<void> _sync(City city, bool enabled, DiskCache c) async {
  if (!enabled) {
    await deleteOfflineMaps(cache: c);
    return;
  }
  final regions = await getListOfRegions();
  // Done means: our record of a finished download, and its regions (one a style) still on the phone.
  final rec = await c.read('offline_map_${city.id}');
  final recV = rec is Map ? rec['v'] as String? : null;
  var whole = recV != null;
  for (final style in mapStyles) {
    if (!whole) break;
    final r = regions
        .where(
          (r) =>
              r.metadata['city'] == city.id &&
              r.metadata['v'] == recV &&
              r.metadata['style'] == style,
        )
        .firstOrNull;
    whole =
        r != null &&
        (await getOfflineRegionStatus(r.id))
            .isComplete; // a repair cut short is not whole
  }
  final wifi = _wifi(await Connectivity().checkConnectivity());
  if (wifi) await prefetchMapStyles(cache: c);
  final version = wifi ? await _version() : null;
  final act = mapAction(
    enabled: true,
    wifi: wifi,
    version: version,
    have: [if (whole && recV != null) (city: city.id, v: recV)],
    city: city.id,
  );
  if (act != MapAction.download) return;
  await setOfflineTileCountLimit(100000);
  final b = city.mapBox;
  var bytes = 0; // the styles share the tiles: the larger region is the size on disk, near enough
  for (final style in mapStyles) {
    bytes = max(
      bytes,
      await _download(
        OfflineRegionDefinition(
          bounds: LatLngBounds(
            southwest: LatLng(b.s, b.w),
            northeast: LatLng(b.n, b.e),
          ),
          mapStyleUrl: style,
          minZoom: 0,
          maxZoom: 14,
        ),
        {'city': city.id, 'v': version, 'style': style},
      ),
    );
  }
  // The new set is in: the old ones go (listed again: the download may have replaced regions).
  for (final r in await getListOfRegions()) {
    if (r.metadata['city'] == city.id && r.metadata['v'] != version)
      await deleteOfflineRegion(r.id);
  }
  await c.write('offline_map_${city.id}', {
    'v': version,
    'bytes': bytes,
    'at': DateTime.now().millisecondsSinceEpoch ~/ 1000,
  });
}

/// The saved map's size in bytes, or null when there is none.
Future<int?> offlineMapBytes(City city, {DiskCache? cache}) async {
  final j = await (cache ?? DiskCache()).read('offline_map_${city.id}');
  return j is Map ? (j['bytes'] as num?)?.toInt() : null;
}

Future<String?> _version() async {
  try {
    final r = await http
        .get(Uri.parse(tileJsonUrl))
        .timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) return null;
    final tiles = (jsonDecode(r.body) as Map)['tiles'] as List?;
    final url = tiles == null || tiles.isEmpty ? null : tiles.first as String;
    return url == null ? null : RegExp(r'/planet/([^/]+)/').firstMatch(url)?[1];
  } catch (_) {
    return null;
  }
}

// One region; completes with its size in bytes once complete, throws on an error or when Wi-Fi goes
// (the download pauses: MapLibre would go on over mobile data).
Future<int> _download(
  OfflineRegionDefinition def,
  Map<String, dynamic> meta,
) async {
  final done = Completer<void>();
  done.future
      .ignore(); // an error before the await below is not an unhandled one
  int? id;
  void stop(Object why) {
    if (done.isCompleted) return;
    if (id case final i?) pauseOfflineRegionDownload(i).ignore();
    done.completeError(why);
  }

  _cancel = () => stop(StateError('cancelled'));
  final sub = Connectivity().onConnectivityChanged.listen((n) {
    if (!_wifi(n)) stop(StateError('Wi-Fi lost'));
  });
  try {
    final region = await downloadOfflineRegion(
      def,
      metadata: meta,
      onEvent: (e) {
        if (e is Success && !done.isCompleted) done.complete();
        if (e is Error && !done.isCompleted) done.completeError(e.cause);
      },
    );
    id = region.id;
    // Stopped before the id came (Wi-Fi lost, the setting off): pause it now.
    if (done.isCompleted) {
      try {
        await done.future;
      } catch (_) {
        await pauseOfflineRegionDownload(region.id);
        rethrow;
      }
    }
    await done.future;
    final st = await getOfflineRegionStatus(
      region.id,
    ); // Success carries no byte count
    if (!st.isComplete) throw StateError('incomplete');
    return st.completedResourceSize;
  } finally {
    _cancel = null;
    await sub.cancel();
  }
}
