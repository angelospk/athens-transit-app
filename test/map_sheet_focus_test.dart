// UX v2 on the map: the sheet opens high for what has much to read (a stop, a line, a station, a municipal line) and
// half for a bus, a place and home; a camera fit keeps room for its points; a line opened on picked directions shows
// the others thin and grey under them (2D/2E); trip focus mode shows only the bus to ride, and back leaves it.
import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/muni.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/trip_focus.dart';
import 'package:flutter_test/flutter_test.dart';

const _stop = StopRef(name: 'ΣΧΟΛΗ', lat: 38, lon: 23.7, lines: ['12']);
const Pt _home = (35.3300, 25.1300), _stopA = (35.3310, 25.1310), _stopB = (35.3400, 25.1400), _end = (35.3410, 25.1420);
final PlanEnd _from = (label: 'Σπίτι', pts: const [_home]);
final PlanEnd _to = (label: 'Πλατεία', pts: const [_end]);

// Walk to the stop, the 12, walk to the end.
const _busTrip = [
  RouteStep(kind: StepKind.walk, from: '', to: 'ΑΡΧΗ', toAt: _stopA, min: 4),
  RouteStep(kind: StepKind.bus, line: '12', from: 'ΑΡΧΗ', to: 'ΤΕΛΟΣ', fromAt: _stopA, toAt: _stopB, stops: 6, min: 12, wait: 3),
  RouteStep(kind: StepKind.walk, from: 'ΤΕΛΟΣ', to: '', fromAt: _stopB, min: 3),
];

// Walk to the station, the metro, walk to the end: no bus to show.
const _metroTrip = [
  RouteStep(kind: StepKind.walk, from: '', to: 'ΣΤΑΘΜΟΣ', toAt: _stopA, min: 4),
  RouteStep(kind: StepKind.metro, line: 'M1', from: 'ΣΤΑΘΜΟΣ', to: 'ΑΛΛΟΣ', fromAt: _stopA, toAt: _stopB, min: 10),
  RouteStep(kind: StepKind.walk, from: 'ΑΛΛΟΣ', to: '', fromAt: _stopB, min: 3),
];

Vehicle _bus(String id, String line) => Vehicle(id: id, line: line, lat: 35.33, lon: 25.13, positionAt: 0);

// Line 12 of Heraklion: three starts (variants a, b, c).
final _line12 = LineStatic(
  id: '12',
  variants: {
    'a': const Variant(headsign: 'Α', direction: 0, shape: [(35.0, 25.0), (35.1, 25.1)], stops: []),
    'b': const Variant(headsign: 'Β', direction: 0, shape: [(35.2, 25.2), (35.3, 25.3)], stops: []),
    'c': const Variant(headsign: 'Γ', direction: 1, shape: [(35.4, 25.4), (35.5, 25.5)], stops: []),
  },
  stops: const {},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized(); // showOnMap and the planner ask navKey for the pages over the map

  setUp(() {
    activeTrip.value = null;
    tripDraw.value = null;
    mapSel.value = null;
    homeTab.value = 0;
  });

  group('sheetExtentFor', () {
    test('a stop, a line, a station and a municipal line open the sheet high', () {
      const card = MuniCard(id: 'm1', ref: '1', name: 'Δημοτική', municipality: 'Ηράκλειο', routes: [], table: null, lines: []);
      for (final sel in <MapSel>[
        const StopSel(_stop),
        const LineSel('12'),
        const LineSel('12', variants: {'a'}),
        const StationSel('Σύνταγμα', (37.97, 23.73)),
        const MuniSel(card),
      ]) {
        expect(sheetExtentFor(sel), .78, reason: '$sel');
      }
    });

    test('a bus and a place keep the map in view: half', () {
      expect(sheetExtentFor(const BusSel('12', 'v1')), .5);
      expect(sheetExtentFor(const PlaceSel('Πλατεία', (35.33, 25.13))), .5);
    });

    test('the home sheet opens lower: the nearest stop shows, over 60% of the map stays free', () {
      expect(sheetExtentFor(null), .38);
    });
  });

  group('fitPadding', () {
    test('a fit that fits keeps its padding', () {
      final p = fitPadding(1200, 140, 624);
      expect((p.top, p.bottom), (140, 624));
    });

    test('a phone: the top gives way first, the bottom keeps the points above the half sheet', () {
      final p = fitPadding(800, 140, 424); // 564 > 520
      expect(p.bottom, 424);
      expect(p.top, closeTo(96, 1e-9));
    });

    test('a small map: the top at 80, then both shrink to 65% of its height, in proportion', () {
      final p = fitPadding(400, 140, 224); // cap 260
      expect(p.top + p.bottom, closeTo(260, 1e-9));
      expect(p.top / p.bottom, closeTo(80 / 224, 1e-9));
    });

    test('a top under 80 is never raised', () {
      final p = fitPadding(400, 40, 300); // cap 260
      expect(p.top + p.bottom, closeTo(260, 1e-9));
      expect(p.top / p.bottom, closeTo(40 / 300, 1e-9));
    });
  });

  group('lineRouteFeatures (2D/2E)', () {
    test('picked directions: the others first, thin and grey, then the picked ones bold in the line colour', () {
      final f = lineRouteFeatures([(line: '12', color: '#E2231A', st: _line12, only: {'b'})], others: true);
      final props = [for (final x in f) x['properties']! as Map<String, Object>];
      expect([for (final p in props) p['variant']], ['a', 'c', 'b']);
      for (final p in props.take(2)) {
        expect(p['color'], mutedRouteHex);
        expect(p['muted'], isTrue);
        expect(p['w'], 3.5);
        expect(p['op'], .45);
      }
      expect(props.last['color'], '#E2231A');
      expect(props.last.containsKey('muted'), isFalse);
      expect(props.last['w'], 5.5);
      expect(props.last['op'], .9);
      expect((f.last['geometry']! as Map)['coordinates'], [
        [25.2, 35.2],
        [25.3, 35.3],
      ]);
    });

    test('every direction, or no grey asked: only the line colour, as before', () {
      final all = lineRouteFeatures([(line: '12', color: '#E2231A', st: _line12, only: null)], others: true);
      expect(all, hasLength(3));
      expect(all.every((x) => (x['properties']! as Map)['color'] == '#E2231A' && !(x['properties']! as Map).containsKey('w')), isTrue);
      final bus = lineRouteFeatures([(line: '12', color: '#E2231A', st: _line12, only: {'a'})]);
      expect([for (final x in bus) (x['properties']! as Map)['variant']], ['a']);
    });

    test('every direction picked: nothing grey', () {
      final f = lineRouteFeatures([(line: '12', color: '#E2231A', st: _line12, only: {'a', 'b', 'c'})], others: true);
      expect(f.any((x) => (x['properties']! as Map).containsKey('muted')), isFalse);
    });
  });

  group('trip focus mode', () {
    test('only the buses of the line to ride show', () {
      final trip = ActiveTrip(from: _from, to: _to, steps: _busTrip, nowS: 1000);
      expect(trip.activeBusLine, '12');
      expect(vehicleShownInTrip(_bus('1', '12'), trip), isTrue);
      expect(vehicleShownInTrip(_bus('2', '31'), trip), isFalse);
      expect(vehicleShownInTrip(const Vehicle(id: '3', lat: 35.33, lon: 25.13, positionAt: 0), trip), isFalse);
    });

    test('a trip by metro shows no bus', () {
      final trip = ActiveTrip(from: _from, to: _to, steps: _metroTrip, nowS: 1000);
      expect(trip.activeBusLine, isNull);
      expect(vehicleShownInTrip(_bus('1', '12'), trip), isFalse);
      expect(vehicleShownInTrip(_bus('2', 'M1'), trip), isFalse);
    });

    test('the trip\'s places: start, get on, get off, end, each once', () {
      final trip = ActiveTrip(from: _from, to: _to, steps: _busTrip, nowS: 1000);
      expect(tripStopPts(trip), [_home, _stopA, _stopB, _end]);
    });

    test('while a trip is followed the map is not home, and back leaves trip focus mode, not the app', () {
      startTripFocus(ActiveTrip(from: _from, to: _to, steps: _busTrip, nowS: 1000));
      expect(activeTrip.value, isNotNull);
      expect(mapSel.value, isNull);
      expect(atHome(), isFalse);
      phoneBack(null);
      expect(activeTrip.value, isNull);
      expect(tripDraw.value, isNull);
      expect(atHome(), isTrue);
    });

    test('back with a selection open during a trip leaves the trip first', () {
      startTripFocus(ActiveTrip(from: _from, to: _to, steps: _busTrip, nowS: 1000));
      mapSel.value = const StopSel(_stop);
      phoneBack(null);
      expect(activeTrip.value, isNull);
    });

    test('planning a new trip leaves the followed one', () {
      startTripFocus(ActiveTrip(from: _from, to: _to, steps: _busTrip, nowS: 1000));
      showPlanner(to: (label: 'Αλλού', pts: const [_end]));
      expect(activeTrip.value, isNull);
      expect(planRequest.value?.to?.label, 'Αλλού');
    });
  });
}
