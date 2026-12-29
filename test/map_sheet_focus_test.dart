import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/marker.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/muni.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/trip_focus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _stop = StopRef(name: 'ΣΧΟΛΗ', lat: 38, lon: 23.7, lines: ['12']);
const Pt _home = (35.3300, 25.1300),
    _stopA = (35.3310, 25.1310),
    _stopB = (35.3400, 25.1400),
    _end = (35.3410, 25.1420);
final PlanEnd _from = (label: 'Σπίτι', pts: const [_home]);
final PlanEnd _to = (label: 'Πλατεία', pts: const [_end]);

// Walk to the stop, the 12, walk to the end.
const _busTrip = [
  RouteStep(kind: StepKind.walk, from: '', to: 'ΑΡΧΗ', toAt: _stopA, min: 4),
  RouteStep(
    kind: StepKind.bus,
    line: '12',
    from: 'ΑΡΧΗ',
    to: 'ΤΕΛΟΣ',
    fromAt: _stopA,
    toAt: _stopB,
    stops: 6,
    min: 12,
    wait: 3,
  ),
  RouteStep(kind: StepKind.walk, from: 'ΤΕΛΟΣ', to: '', fromAt: _stopB, min: 3),
];

// Line 12 of Heraklion: three starts (variants a, b, c).
final _line12 = LineStatic(
  id: '12',
  variants: {
    'a': const Variant(
      headsign: 'Α',
      direction: 0,
      shape: [(35.0, 25.0), (35.1, 25.1)],
      stops: [],
    ),
    'b': const Variant(
      headsign: 'Β',
      direction: 0,
      shape: [(35.2, 25.2), (35.3, 25.3)],
      stops: [],
    ),
    'c': const Variant(
      headsign: 'Γ',
      direction: 1,
      shape: [(35.4, 25.4), (35.5, 25.5)],
      stops: [],
    ),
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
    homeOpen.value = false;
  });

  group('sheetExtentFor', () {
    test(
      'stops and stations open at a balanced height keeping the map visible',
      () {
        expect(sheetExtentFor(const StopSel(_stop)), .54);
        expect(
          sheetExtentFor(const StationSel('Σύνταγμα', (37.97, 23.73))),
          .54,
        );
      },
    );

    test('lines, buses and places keep the map in view', () {
      const card = MuniCard(
        id: 'm1',
        ref: '1',
        name: 'Δημοτική',
        municipality: 'Ηράκλειο',
        routes: [],
        table: null,
        lines: [],
      );
      expect(sheetExtentFor(const LineSel('12')), .5);
      expect(sheetExtentFor(const LineSel('12', variants: {'a'})), .5);
      expect(sheetExtentFor(const MuniSel(card)), .5);
      expect(sheetExtentFor(const BusSel('12', 'v1')), .5);
      expect(sheetExtentFor(const PlaceSel('Πλατεία', (35.33, 25.13))), .5);
    });

    test('a home tab opens the sheet half way, as a line', () {
      expect(sheetExtentFor(null), .5);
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
      final f = lineRouteFeatures([
        (line: '12', color: '#E2231A', st: _line12, only: {'b'}),
      ], others: true);
      final props = [
        for (final x in f) x['properties']! as Map<String, Object>,
      ];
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

    test(
      'every direction, or no grey asked: only the line colour, as before',
      () {
        final all = lineRouteFeatures([
          (line: '12', color: '#E2231A', st: _line12, only: null),
        ], others: true);
        expect(all, hasLength(3));
        expect(
          all.every(
            (x) =>
                (x['properties']! as Map)['color'] == '#E2231A' &&
                !(x['properties']! as Map).containsKey('w'),
          ),
          isTrue,
        );
        final bus = lineRouteFeatures([
          (line: '12', color: '#E2231A', st: _line12, only: {'a'}),
        ]);
        expect(
          [for (final x in bus) (x['properties']! as Map)['variant']],
          ['a'],
        );
      },
    );

    test('every direction picked: nothing grey', () {
      final f = lineRouteFeatures([
        (line: '12', color: '#E2231A', st: _line12, only: {'a', 'b', 'c'}),
      ], others: true);
      expect(
        f.any((x) => (x['properties']! as Map).containsKey('muted')),
        isFalse,
      );
    });
  });

  group('map-first: the sheet folds to a thin bar', () {
    test('the bar is its handle and one row, above the navigation bar, far below the home sheet', () {
      expect(collapsedExtent(800, 0), closeTo(76 / 800, 1e-9));
      expect(
        collapsedExtent(800, 48),
        closeTo(124 / 800, 1e-9),
      ); // 3-button bar: still a thin bar
      expect(collapsedExtent(800, 48), lessThan(sheetExtentFor(null) - .2));
      expect(
        collapsedExtent(300, 48),
        closeTo(.33, 1e-9),
      ); // a tiny map: below the home sheet all the same
    });

    test('a tap on the handle: folded → its place, its place → all of it, all of it → folded', () {
      const c = .12;
      expect(sheetTapExtent(c, collapsed: c, rest: .5), .5);
      expect(sheetTapExtent(c + .02, collapsed: c, rest: .78), .78);
      expect(sheetTapExtent(.5, collapsed: c, rest: .5), .92);
      expect(sheetTapExtent(.64, collapsed: c, rest: .5), .92);
      expect(sheetTapExtent(.92, collapsed: c, rest: .5), c);
    });
  });

  group('camera framing in the visible map', () {
    test('a sheet that leaves room is framed above; a high one is framed for the map a swipe down shows', () {
      expect(viewExtent(.5, .12), .5);
      expect(viewExtent(.38, .12), .38);
      expect(viewExtent(.78, .12), .12);
      expect(viewExtent(.92, .12), .12);
    });

    test('a point sits in the middle between the search bar and the sheet', () {
      expect(focusY(800, 100, .5), 250);
      expect(focusY(800, 100, .12), closeTo((100 + 704) / 2, 1e-9));
    });

    test('screen offsets are logical pixels of a 512 px world, whatever the screen density', () {
      // Zoom 0 at the equator: 360° of longitude is 512 logical pixels.
      final o = screenOffset((0, 0), 0, 0, (0, 360 / 512 * 10));
      expect(o.dx, closeTo(10, 1e-6));
      expect(o.dy, closeTo(0, 1e-6));
      // North is up: a point north of the centre is above it.
      expect(screenOffset((38, 23.7), 15, 0, (38.001, 23.7)).dy, lessThan(0));
    });

    test(
      'a turned map: with east up, a point east of the centre is above it',
      () {
        final o = screenOffset((38, 23.7), 15, 90, (38, 23.701));
        expect(o.dx, closeTo(0, 1e-6));
        expect(o.dy, lessThan(-10));
      },
    );

    test('centreFor puts the point where it was asked, at any bearing', () {
      for (final b in [0.0, 37.0, 90.0, 200.0]) {
        const p = (37.9838, 23.7275);
        final c = centreFor(p, 15.5, b, const Offset(12, 180));
        final o = screenOffset(c, 15.5, b, p);
        expect(o.dx, closeTo(12, 1e-6), reason: 'bearing $b');
        expect(o.dy, closeTo(180, 1e-6), reason: 'bearing $b');
      }
    });

    test('a line opened on picked directions frames those directions, not every one', () {
      expect(lineFramePts(_line12, {'b'}), [(35.2, 25.2), (35.3, 25.3)]);
      expect(lineFramePts(_line12, null), hasLength(6));
      expect(
        lineFramePts(_line12, {'zz'}),
        hasLength(6),
      ); // a direction the static no longer has: the whole line
    });
  });

  group('rail layers while a bus or a line is in focus', () {
    test('home and a stop: the user\'s choice', () {
      expect(
        railLayers(null, city: true, metro: true, tram: false, rail: true),
        (true, false, true),
      );
      expect(
        railLayers(
          const StopSel(_stop),
          city: true,
          metro: true,
          tram: true,
          rail: true,
        ),
        (true, true, true),
      );
    });

    test('a bus, a line or a municipal line: station dots stay visible while rail tracks step aside', () {
      const card = MuniCard(
        id: 'm1',
        ref: '1',
        name: 'Δημοτική',
        municipality: 'Ηράκλειο',
        routes: [],
        table: null,
        lines: [],
      );
      for (final sel in <MapSel>[
        const BusSel('12', 'v1'),
        const LineSel('12'),
        const MuniSel(card),
      ]) {
        expect(
          railLayers(sel, city: true, metro: true, tram: true, rail: true),
          (true, true, true),
          reason: '$sel',
        );
        expect(railTracksVisible(sel, tracks: true), isFalse, reason: '$sel');
      }
      expect(railTracksVisible(null, tracks: true), isTrue);
      expect(railTracksVisible(const StopSel(_stop), tracks: true), isTrue);
      expect(railTracksVisible(null, tracks: false), isFalse);
    });

    test('default others setting is Others.dim', () async {
      SharedPreferences.setMockInitialValues({});
      final store = AppStore(await SharedPreferences.getInstance());
      expect(store.others, Others.dim);
      store.dispose();
    });

    test(
      'empty-map tap dismisses open card instead of dropping a nearby pin',
      () {
        mapSel.value = const StopSel(_stop);
        expect(handleEmptyMapTap(), isTrue);
        expect(mapSel.value, isNull);
        expect(handleEmptyMapTap(), isFalse);
      },
    );

    test('a city without rail: never', () {
      expect(
        railLayers(null, city: false, metro: true, tram: true, rail: true),
        (false, false, false),
      );
    });
  });

  group('trip focus mode', () {
    test('the trip\'s places: start, get on, get off, end, each once', () {
      final trip = ActiveTrip(
        from: _from,
        to: _to,
        steps: _busTrip,
        nowS: 1000,
      );
      expect(tripStopPts(trip), [_home, _stopA, _stopB, _end]);
    });

    test('while a trip is followed the map is not home, and back leaves trip focus mode, not the app', () {
      startTripFocus(
        ActiveTrip(from: _from, to: _to, steps: _busTrip, nowS: 1000),
      );
      expect(activeTrip.value, isNotNull);
      expect(mapSel.value, isNull);
      expect(atHome(), isFalse);
      phoneBack(null);
      expect(activeTrip.value, isNull);
      expect(tripDraw.value, isNull);
      expect(atHome(), isTrue);
    });

    test('back closes an inspected card before leaving a followed trip', () {
      startTripFocus(
        ActiveTrip(from: _from, to: _to, steps: _busTrip, nowS: 1000),
      );
      mapSel.value = const StopSel(_stop);
      phoneBack(null);
      expect(mapSel.value, isNull);
      expect(activeTrip.value, isNotNull);
      phoneBack(null);
      expect(activeTrip.value, isNull);
    });

    testWidgets(
      'hardware back during activeTrip shows Undo SnackBar that restores the trip',
      (t) async {
        debugLocale = greek;
        addTearDown(() => debugLocale = null);
        final scaffoldKey = GlobalKey<ScaffoldState>();
        await t.pumpWidget(
          MaterialApp(
            locale: greek,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Scaffold(key: scaffoldKey, body: const SizedBox.shrink()),
          ),
        );
        final trip = ActiveTrip(
          from: _from,
          to: _to,
          steps: _busTrip,
          nowS: 1000,
        );
        startTripFocus(trip);
        phoneBack(scaffoldKey.currentState);
        await t.pumpAndSettle();
        expect(activeTrip.value, isNull);
        expect(find.text('Η διαδρομή σταμάτησε'), findsOneWidget);
        expect(find.text('Αναίρεση'), findsOneWidget);
        await t.tap(find.text('Αναίρεση'));
        await t.pumpAndSettle();
        expect(identical(activeTrip.value, trip), isTrue);
        stopTripFocus();
      },
    );

    test('planning a new trip leaves the followed one', () {
      startTripFocus(
        ActiveTrip(from: _from, to: _to, steps: _busTrip, nowS: 1000),
      );
      showPlanner(to: (label: 'Αλλού', pts: const [_end]));
      expect(activeTrip.value, isNull);
      expect(planRequest.value?.to?.label, 'Αλλού');
    });
  });
}
