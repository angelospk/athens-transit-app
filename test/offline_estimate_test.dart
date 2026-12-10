// No network (UX v2 4A, Harold 2026-12-10): the buses are estimates. They run on along their route for up to 30′
// (online they stand after 3′ without a new fix), and the bar at the bottom says the data's clock.
import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/motion.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

// A long road east, 3 × ~880 m.
final _road = <Pt>[(37.97, 23.70), (37.97, 23.71), (37.97, 23.72), (37.97, 23.73)];

double _metresAt(Pt p) => distM(_road.first, p);

void main() {
  test('online a bus stands 3′ after its fix; offline it runs on along the route', () {
    final on = Motion(), off = Motion();
    on.update('v', path: _road, speed: 6, positionAt: 0, pathSpeeds: null, fix: _road.first, nowS: 0);
    off.update('v', path: _road, speed: 6, positionAt: 0, pathSpeeds: null, fix: _road.first, nowS: 0, horizon: offlineHorizonS);
    double at(Motion mv, double t, {double h = horizonS}) {
      mv.update('v', path: _road, speed: 6, positionAt: 0, pathSpeeds: null, fix: _road.first, nowS: t, horizon: h);
      for (var s = t - 60; s <= t; s += 1) {
        mv.step('v', s);
      }
      return _metresAt(mv.step('v', t));
    }

    final on3 = at(on, 180), on6 = at(on, 360);
    expect(on6, closeTo(on3, 10)); // stood (the last metres of catching up its target)
    final off3 = at(off, 180, h: offlineHorizonS), off6 = at(off, 360, h: offlineHorizonS);
    expect(off6, greaterThan(off3 + 200)); // still going
  });

  test('the bar: the data clock, «πριν» after 2′, «χθες» from the day before, nothing known', () {
    final l = lookupAppLocalizations(greek);
    // 2026-12-10 14:32 Athens = 12:32 UTC.
    final at = DateTime.utc(2026, 12, 10, 12, 32).millisecondsSinceEpoch ~/ 1000;
    expect(netBarText(l, at, at + 60), 'Χωρίς σύνδεση · δεδομένα 14:32');
    expect(netBarText(l, at, at + 15 * 60), 'Χωρίς σύνδεση · δεδομένα 14:32 · πριν 15′');
    expect(netBarText(l, at, at + 24 * 3600), 'Χωρίς σύνδεση · δεδομένα χθες 14:32');
    expect(netBarText(l, null, at), 'Χωρίς δίκτυο · ενημέρωση μόλις επανέλθει');
  });
}
