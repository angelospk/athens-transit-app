// The home sheet (docs/DESIGN-home.md): the stops grouped by stop, the kind of each in words, the walk
// button's link, and which smart card shows.

import '../l10n/l10n.dart';
import 'athens_time.dart';
import 'geo.dart';
import 'near_home.dart';

/// The near places in the sheet's order: first the nearest bus stop that serves one of [myLines] (else
/// the nearest bus stop), then the nearest rail station (metro, tram or suburban), then the rest by
/// distance; at most [max]. The nearest metro station, tram stop and suburban station within [keepM] stay
/// even when closer bus stops fill the list. A bus stop and a station never merge, even with one name.
List<NearPlace> homeGroups(List<NearPlace> near, Iterable<String> myLines, {int max = 8, double keepM = 1000}) {
  final mine = myLines.toSet();
  final bus = near.where((p) => p.kind == NearKind.bus);
  final first = bus.where((p) => p.lines.any(mine.contains)).firstOrNull ?? bus.firstOrNull;
  final rail = near.where((p) => p.kind != NearKind.bus).firstOrNull;
  final keep = nearestStationPerKind(near, withinM: keepM)..addAll([?first, ?rail]);
  return takeKeeping([?first, ?rail, for (final p in near) if (!identical(p, first) && !identical(p, rail)) p], keep, max);
}

String kindLabel(NearKind k) => switch (k) {
      NearKind.bus => l10n.coreKindBusStop,
      NearKind.metro => l10n.coreKindMetro,
      NearKind.tram => l10n.coreKindTram,
      NearKind.rail => l10n.coreKindRail,
    };

/// Google Maps walking directions to a point (the app); [walkWebUri] when the app is missing.
Uri walkUri(double lat, double lon) => Uri.parse('google.navigation:q=$lat,$lon&mode=w');
Uri walkWebUri(double lat, double lon) => Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lon&travelmode=walking');

enum Smart { toWork, goHome, eveningHome, askHome, nextFav, none }

/// Saved stops remain visible at any distance, with walking actions within 1.5 km.
const favouriteWalkRadiusM = 1500.0;

const homeNearM = 500.0; // closer than this the user is home

/// The one smart card: a weekday daytime (06:00-16:00) near home (< 500 m) with «Δουλειά» saved suggests
/// work; away from home (including near work) suggests home (or eveningHome between 19:00 and 03:00);
/// otherwise the next bus of a favourite stop. Without «Σπίτι» and favourites the card asks where home is.
Smart pickSmart({required DateTime utc, required Pt? me, required Pt? home, required Pt? work, required bool hasFav}) {
  final rest = hasFav ? Smart.nextFav : Smart.none;
  if (me == null) return rest;
  if (home == null) return hasFav ? Smart.nextFav : Smart.askHome;
  final w = athensWall(utc);
  if (distM(me, home) >= homeNearM) {
    if (w.hour >= 19 || w.hour < 3) return Smart.eveningHome;
    if (work != null && distM(me, work) < homeNearM) return Smart.goHome;
    return Smart.goHome;
  }
  if (work != null && w.weekday <= DateTime.friday && w.hour >= 6 && w.hour < 16) return Smart.toWork;
  return rest;
}
