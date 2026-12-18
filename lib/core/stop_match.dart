import 'dart:math';

import 'models.dart';

// Stops with the same name within 200 m, else the nearest within 60 m.
List<String> stopIdsNear(LineStatic st, String name, double lat, double lon, {String? stopId}) {
  // The trip index identifies a physical platform. Do not fall back to its neighbour.
  if (stopId != null) return st.stops.containsKey(stopId) ? [stopId] : [];
  final n = name.trim();
  final same = <String>[];
  String? nearest;
  var best = 60.0;
  st.stops.forEach((id, s) {
    final d = _dist(lat, lon, s.lat, s.lon);
    if (s.name.trim() == n && d < 200) same.add(id);
    if (d < best) {
      best = d;
      nearest = id;
    }
  });
  return same.isNotEmpty ? same : [?nearest];
}

/// A board represents one physical platform. Legacy saved stops without an id use the
/// closest route stop within 40 m, and suppress times when the side cannot be resolved.
List<String> platformStopIds(LineStatic st, String name, double lat, double lon, {String? stopId}) {
  final ids = stopIdsNear(st, name, lat, lon, stopId: stopId);
  if (stopId != null) return ids;
  final close = [
    for (final id in ids)
      (id, _dist(lat, lon, st.stops[id]!.lat, st.stops[id]!.lon)),
  ].where((p) => p.$2 <= 40).toList()..sort((a, b) => a.$2.compareTo(b.$2));
  if (close.isEmpty || (close.length > 1 && close[1].$2 - close.first.$2 < 1)) return const [];
  return [close.first.$1];
}

double _dist(double a, double b, double c, double d) {
  final dy = (a - c) * 111195, dx = (b - d) * 111195 * cos(a * pi / 180);
  return sqrt(dx * dx + dy * dy);
}
