// The favourite stops for the watch apps (Wear OS, Apple Watch). The watches fetch the arrivals
// themselves; the phone only tells them which stops: the stop id (from the stop index), its name and the
// lines chosen there. No places (home/work), no location. Android: the Wearable Data Layer
// (MainActivity.kt); iOS: WatchConnectivity (AppDelegate.swift). Contract: docs/WATCH.md.

import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';

import '../core/city.dart';
import '../core/geo.dart';
import '../core/models.dart';
import '../data/store.dart';

const watchChannel = MethodChannel('gr.staseis.app/watch');
const watchPayloadVersion = 1;
const watchMaxFavs = 20;

// The watches' own checks (docs/WATCH.md): what fails them is left out here, not sent.
final _idRe = RegExp(r'^[A-Za-z0-9_-]{1,16}$');
final _lineRe = RegExp(r'^[A-Za-z0-9Α-Ωα-ωΆ-Ώά-ώ_-]{1,8}$');
final _control = RegExp(r'[\x00-\x1F\x7F]');

/// The stop id of a favourite: the stop of the index with its name within 200 m (the index is what the
/// backend's `/v1/stops/{id}` knows). null when none matches.
String? stopIdOf(FavStop f, TripIndex idx) {
  final explicit = f.stopId;
  if (explicit != null) return idx.ids.contains(explicit) ? explicit : null;
  String? best;
  var bestM = 200.0;
  for (var i = 0; i < idx.s.length && i < idx.ids.length; i++) {
    final (name, lat, lon) = idx.s[i];
    if (name != f.name || idx.ids[i].isEmpty) continue;
    final m = distM((f.lat, f.lon), (lat, lon));
    if (m <= bestM) (best, bestM) = (idx.ids[i], m);
  }
  return best;
}

/// The payload the watches validate (docs/WATCH.md): `{v, city, favs: [{id, name, lines}]}`.
String watchPayload(City city, List<FavStop> favs, TripIndex idx) {
  final out = <Map<String, Object>>[];
  for (final f in favs) {
    final id = stopIdOf(f, idx);
    if (id == null) continue;
    if (!_idRe.hasMatch(id)) continue;
    final name = f.name.replaceAll(_control, '').trim();
    if (name.isEmpty) continue;
    out.add({
      'id': id,
      'name': name.length > 80 ? name.substring(0, 80) : name,
      'lines': f.lines.where(_lineRe.hasMatch).take(12).toList(),
    });
    if (out.length == watchMaxFavs) break;
  }
  return jsonEncode({'v': watchPayloadVersion, 'city': city.id, 'favs': out});
}

String? _sent;
int _generation = 0;
Future<void> _delivery = Future.value();

@visibleForTesting
Future<void> resetWatchSync() async {
  ++_generation;
  await _delivery;
  _sent = null;
}

/// Resolve the latest city only. Serialize native writes so an in-flight A → B → A
/// cannot be mistaken for an unchanged A. Failed writes retry on resume or edit.
Future<void> syncWatch(AppStore store, Future<TripIndex> Function() trips) async {
  final generation = ++_generation;
  final city = store.city;
  try {
    // Removing the final favourite must work even without a cached stop index.
    final idx = store.favs.isEmpty ? const TripIndex(v: '', s: [], l: {}) : await trips();
    if (generation != _generation || city != store.city) return;
    final json = watchPayload(city, store.favs, idx);
    _delivery = _delivery.then((_) async {
      if (generation != _generation || json == _sent) return;
      _sent = null;
      try {
        await watchChannel.invokeMethod<void>('sync', json).timeout(const Duration(seconds: 15));
        _sent = json;
      } catch (_) {
        // Missing channel, unavailable companion service or interrupted transfer.
      }
    });
    await _delivery;
  } catch (_) {
    // No index yet. Keep the existing favourites until the next sync.
  }
}
