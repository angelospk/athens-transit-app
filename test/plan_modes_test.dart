import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/data/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _a = (37.97, 23.73);
const _b = (37.98, 23.74);

Itinerary _trip(List<PlanLeg> legs) =>
    Itinerary(departAt: 300, arriveAt: 900, legs: legs);

PlanLeg _ride(String line, [String? mode]) => PlanLeg(
  kind: 'ride',
  line: line,
  mode: mode,
  departAt: 300,
  arriveAt: 900,
  fromAt: _a,
  toAt: _b,
);

void main() {
  test(
    'default modes preserve the URL and subsets are sent in canonical order',
    () {
      expect(
        planUrl('https://example.test', _a, _b),
        isNot(contains('modes=')),
      );
      final uri = Uri.parse(
        planUrl(
          'https://example.test',
          _a,
          _b,
          afterS: 501,
          modes: {PlanMode.suburban, PlanMode.bus},
        ),
      );
      expect(uri.queryParameters['modes'], 'bus,suburban');
      expect(uri.queryParameters['after'], '480');
    },
  );

  test(
    'filters every ride in a mixed trip and uses line metadata when needed',
    () {
      final trolley = _trip([_ride('trolley', 'trolley')]);
      final tram = _trip([_ride('tram')]);
      final metro = _trip([_ride('metro', 'metro')]);
      final rail = _trip([_ride('rail', 'rail')]);
      final mixed = _trip([_ride('trolley', 'trolley'), _ride('rail', 'rail')]);
      final plan = PlanResponse(
        itineraries: [trolley, tram, metro, rail, mixed],
        lines: {
          'tram': {'mode': 'tram'},
        },
        walkOnlyS: 1000,
      );

      expect(plan.withModes(PlanMode.all), same(plan));
      final subset = plan.withModes({PlanMode.bus, PlanMode.tram});
      expect(subset.itineraries, [trolley, tram]);
      expect(subset.walkOnlyS, 1000);
      expect(plan.withModes({PlanMode.suburban}).itineraries, [rail]);
    },
  );

  test(
    'mode picks survive a store reload and the last mode stays selected',
    () async {
      SharedPreferences.setMockInitialValues({
        stateKey: '{"planModes":["unknown"]}',
      });
      final prefs = await SharedPreferences.getInstance();
      final store = AppStore(prefs);
      expect(store.planModes, PlanMode.all);
      for (final mode in [
        PlanMode.bus,
        PlanMode.tram,
        PlanMode.suburban,
        PlanMode.metro,
      ]) {
        store.togglePlanMode(mode);
      }
      expect(store.planModes, {PlanMode.metro});
      expect(AppStore(prefs).planModes, {PlanMode.metro});
    },
  );
}
