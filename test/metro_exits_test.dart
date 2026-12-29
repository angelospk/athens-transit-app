// Metro station exits (assets/metro_exits.json, OSM): the lookup by a station's name in any spelling, the exit
// nearest to a place, and where the app shows them: the station panel, the route screen's way out, trip focus.
import 'dart:io';

import 'trip_focus_test.dart' show advanceStep, openTripAllSteps;

import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/metro_exits.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/route_screen.dart';
import 'package:athens_transit/ui/station_panel.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/trip_focus.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _exits = MetroExits.parse(
  File('assets/metro_exits.json').readAsStringSync(),
);

const _ix = TripIndex(v: '', s: [], l: {}, ids: []);
const Pt _home = (37.9800, 23.7300),
    _omonia = (37.9841, 23.7280),
    _syntagma = (37.9755, 23.7355);
const Pt _vasSofias = (
  37.9762,
  23.7372,
); // east of Σύνταγμα: the Μεγάλη Βρεταννία side
final PlanEnd _from = (label: 'Σπίτι', pts: const [_home]);
final PlanEnd _to = (label: 'Βασ. Σοφίας', pts: const [_vasSofias]);
const PlanEnd _toSquare = (label: 'Πλατεία', pts: [(37.9752, 23.7350)]);

// Ομόνοια → Σύνταγμα by M2 (a timed trip's way out), then a walk east to Βασ. Σοφίας.
const _trip = [
  RouteStep(
    kind: StepKind.walk,
    from: '',
    to: 'ΟΜΟΝΟΙΑ',
    toAt: _omonia,
    min: 6,
  ),
  RouteStep(
    kind: StepKind.walk,
    from: 'ΟΜΟΝΟΙΑ',
    to: 'ΟΜΟΝΟΙΑ',
    fromAt: _omonia,
    toAt: _omonia,
    min: 1,
    entry: true,
  ),
  RouteStep(
    kind: StepKind.metro,
    line: 'M2',
    from: 'ΟΜΟΝΟΙΑ',
    to: 'ΣΥΝΤΑΓΜΑ',
    fromAt: _omonia,
    toAt: _syntagma,
    min: 3,
    wait: 2,
  ),
  RouteStep(
    kind: StepKind.walk,
    from: 'ΣΥΝΤΑΓΜΑ',
    to: 'ΣΥΝΤΑΓΜΑ',
    fromAt: _syntagma,
    toAt: _syntagma,
    min: 2,
    exit: true,
  ),
  RouteStep(
    kind: StepKind.walk,
    from: 'ΣΥΝΤΑΓΜΑ',
    to: '',
    fromAt: _syntagma,
    min: 3,
  ),
];

Future<Widget> _deps(Widget child) async {
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(await SharedPreferences.getInstance());
  final api = Api(
    client: MockClient((_) async => http.Response('', 404)),
    cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
  );
  return Deps(
    store: store,
    live: LiveHub(api),
    api: api,
    child: MaterialApp(
      theme: buildTheme(Brightness.light),
      locale: greek,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: child,
    ),
  );
}

// The route screen of a tall phone: its switches above the steps and every step of a short trip in view.
void _tall(WidgetTester t) {
  t.view.physicalSize = const Size(1080, 2600);
  t.view.devicePixelRatio = 2.75;
  addTearDown(t.view.reset);
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 10; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await t.pump();
  }
}

void main() {
  group('the lookup', () {
    test('a station name in any spelling: case, accents, «Στ.», «(Κέντρο)», a short word', () {
      expect(normStation('Στ. Σύνταγμα'), 'ΣΥΝΤΑΓΜΑ');
      expect(normStation('ΣΤΑΘΜΟΣ Ομόνοια'), 'ΟΜΟΝΟΙΑ');
      expect(normStation('Μετρό Ομόνοια'), 'ΟΜΟΝΟΙΑ');
      expect(normStation('Σύνταγμα (Κέντρο)'), 'ΣΥΝΤΑΓΜΑ');
      expect(normStation('Γήπεδο Καραϊσκάκη'), 'ΓΗΠΕΔΟ ΚΑΡΑΙΣΚΑΚΗ');
      expect(normStation('ΣΤ'), 'ΣΤ'); // the word alone is a name, not a prefix
      for (final n in [
        'ΣΥΝΤΑΓΜΑ',
        'Σύνταγμα',
        'σύνταγμα',
        'Στ. Σύνταγμα',
        'ΣΤ ΣΥΝΤΑΓΜΑ',
      ]) {
        expect(
          _exits.namedExitsOf(n).map((e) => e.name),
          unorderedEquals([
            'Μεγάλη Βρεταννία',
            'Πλατεία Συντάγματος',
            'Αμαλίας / Εθνικός Κήπος',
          ]),
          reason: n,
        );
      }
      expect(
        _exits.namedExitsOf('Νέος Κόσμος').map((e) => e.name),
        unorderedEquals(['Κασομούλη/Ηλία Ηλιού', 'Κασομούλη/Πίσσα']),
      );
      expect(_exits.namedExitsOf('Δουκίσσης Πλακεντίας'), hasLength(3));
    });

    test('every exit of a station, the named ones once each; a lift kept', () {
      expect(
        _exits.exitsOf('ΣΥΝΤΑΓΜΑ'),
        hasLength(5),
      ); // four and «Σύνταγμα (Κέντρο)»'s one
      final named = _exits.namedExitsOf('ΣΥΝΤΑΓΜΑ');
      expect(
        named.firstWhere((e) => e.name == 'Πλατεία Συντάγματος').wheelchair,
        isTrue,
      );
      expect(_exits.namedExitsOf('ΟΜΟΝΟΙΑ'), hasLength(7));
      expect(
        _exits.namedExitsOf('Ομόνοια').first.wheelchair,
        isTrue,
      ); // 3ης Σεπτεμβρίου
      expect(_exits.namedExitsOf('ΠΑΝΟΡΜΟΥ').map((e) => e.name), [
        'Λ. Ριανκούρ',
        'Πανόρμου/Μπέλλου',
        'Πανόρμου/Χατζηκωνσταντή',
      ]);
      expect(_exits.exitsOf('ΚΗΦΙΣΙΑ'), isNotEmpty);
      expect(_exits.namedExitsOf('ΚΗΦΙΣΙΑ'), isEmpty); // OSM names none there
      expect(_exits.exitsOf('Πουθενά'), isEmpty);
    });

    test('a name it does not know, with the station\'s place, takes the station there', () {
      expect(_exits.namedExitsOf('Syntagma', at: _syntagma), hasLength(3));
      expect(_exits.namedExitsOf('Syntagma', at: (38.1, 23.9)), isEmpty);
    });

    test('bestExit: the named exit nearest to where the trip goes', () {
      expect(_exits.bestExit('ΣΥΝΤΑΓΜΑ', _vasSofias)?.name, 'Μεγάλη Βρεταννία');
      expect(
        _exits.bestExit('Σύνταγμα', (37.9735, 23.7357))?.name,
        'Αμαλίας / Εθνικός Κήπος',
      ); // south, the Garden
      expect(
        _exits.bestExit('ΠΑΝΟΡΜΟΥ', (37.9925, 23.7637))?.name,
        'Λ. Ριανκούρ',
      );
      expect(
        _exits.bestExit('ΠΑΝΟΡΜΟΥ', (37.9937, 23.7643))?.name,
        'Πανόρμου/Χατζηκωνσταντή',
      );
      expect(_exits.bestExit('ΚΗΦΙΣΙΑ', (38.07, 23.8)), isNull);
    });

    test('a broken file or none: no exits, never an error', () async {
      expect(MetroExits.parse('{"stations":{}}').isEmpty, isTrue);
      expect(
        MetroExits.parse('{"stations":{"Χ":[{"lat":1}]}}').exitsOf('Χ'),
        isEmpty,
      );
      TestWidgetsFlutterBinding.ensureInitialized();
      setMetroExitsForTest(null);
      final got = await loadMetroExits(); // the bundled asset
      expect(got.namedExitsOf('ΣΥΝΤΑΓΜΑ'), isNotEmpty);
      expect(cachedMetroExits, same(got));
      setMetroExitsForTest(null);
    });

    test('stepExit: the way out names the exit toward the next walk\'s end; the way in, toward where it comes from', () {
      final out = stepExit(_exits, _trip, 3, from: _from, to: _to)!;
      expect((out.exit.name, out.entry), ('Μεγάλη Βρεταννία', false));
      final inn = stepExit(_exits, _trip, 1, from: _from, to: _to)!;
      expect(inn.entry, isTrue);
      expect(inn.exit.name, isNotEmpty);
      expect(
        stepExit(_exits, _trip, 2, from: _from, to: _to),
        isNull,
      ); // the ride
      expect(
        stepExit(_exits, _trip, 4, from: _from, to: _to),
        isNull,
      ); // the street
      // A tram stop has no metro exits.
      const tram = [
        RouteStep(
          kind: StepKind.metro,
          line: 'T6',
          from: 'Χ',
          to: 'ΣΥΝΤΑΓΜΑ',
          fromAt: _home,
          toAt: _syntagma,
          min: 9,
        ),
        RouteStep(
          kind: StepKind.walk,
          from: 'ΣΥΝΤΑΓΜΑ',
          to: 'ΣΥΝΤΑΓΜΑ',
          fromAt: _syntagma,
          toAt: _syntagma,
          min: 1,
          exit: true,
        ),
      ];
      expect(stepExit(_exits, tram, 1, from: _from, to: _to), isNull);
    });

    test('only a metro ride followed directly by a street walk names an exit on the ride', () {
      const street = RouteStep(
        kind: StepKind.walk,
        from: 'ΣΥΝΤΑΓΜΑ',
        to: '',
        fromAt: _syntagma,
        min: 2,
      );
      ({MetroExit exit, bool entry})? exitOnRide(List<RouteStep> steps) =>
          stepExit(_exits, steps, 0, from: _from, to: _toSquare);

      final metro = _trip[2];
      final named = exitOnRide([metro, street])!;
      expect(
        (named.exit.name, named.exit.wheelchair, named.entry),
        ('Πλατεία Συντάγματος', true, false),
      );

      expect(exitOnRide([metro]), isNull);
      expect(
        exitOnRide([metro, _trip[3], street]),
        isNull,
      ); // a separate exit step
      expect(
        exitOnRide([
          metro,
          const RouteStep(
            kind: StepKind.walk,
            from: 'ΣΥΝΤΑΓΜΑ',
            to: 'ΣΥΝΤΑΓΜΑ',
            min: 2,
            change: true,
          ),
        ]),
        isNull,
      );
      expect(
        exitOnRide(const [
          RouteStep(
            kind: StepKind.metro,
            line: 'T6',
            from: 'Χ',
            to: 'ΣΥΝΤΑΓΜΑ',
            toAt: _syntagma,
            min: 9,
          ),
          street,
        ]),
        isNull,
      );
      expect(
        exitOnRide(const [
          RouteStep(
            kind: StepKind.metro,
            line: 'PIRAIR',
            from: 'Χ',
            to: 'ΣΥΝΤΑΓΜΑ',
            toAt: _syntagma,
            min: 9,
            suburban: true,
          ),
          street,
        ]),
        isNull,
      );
    });
  });

  group('on screen', () {
    setUp(() {
      debugLocale = greek;
      setMetroExitsForTest(_exits);
    });
    tearDown(() {
      debugLocale = null;
      setMetroExitsForTest(null);
      stopTripFocus();
    });

    testWidgets(
      'the station panel lists four exits, «Όλες (7)» the rest, a lift, Google Maps to each',
      (t) async {
        await t.pumpWidget(
          await _deps(
            Scaffold(
              body: StationPanel(
                sel: const StationSel('Ομόνοια', _omonia, lines: ['M1', 'M2']),
                ix: null,
                scroll: ScrollController(),
              ),
            ),
          ),
        );
        await _settle(t);
        expect(find.text('Έξοδοι σταθμού'), findsOneWidget);
        expect(find.byIcon(Icons.exit_to_app), findsNWidgets(4));
        expect(find.text('3ης Σεπτεμβρίου'), findsOneWidget);
        expect(find.byIcon(Icons.accessible), findsOneWidget);
        expect(find.byTooltip('Ανελκυστήρας'), findsOneWidget);
        expect(
          find.byTooltip('Οδηγίες με τα πόδια στο Google Maps'),
          findsNWidgets(4),
        );
        await t.ensureVisible(find.byKey(const ValueKey('stationExitsAll')));
        await t.tap(find.text('Όλες (7)'));
        await t.pump();
        expect(find.byIcon(Icons.exit_to_app), findsNWidgets(7));
        expect(find.text('Λιγότερες'), findsOneWidget);
      },
    );

    testWidgets(
      'a station OSM names no exits for, a tram stop, and a suburban station: no exits section',
      (t) async {
        for (final sel in const [
          StationSel('ΚΗΦΙΣΙΑ', (38.0737, 23.8083), lines: ['M1']),
          StationSel('ΣΥΝΤΑΓΜΑ', _syntagma, lines: ['T6', 'T7']),
          StationSel('Αθήνα', (38.0, 23.72), lines: ['PIRAIR'], railId: 'x'),
        ]) {
          await t.pumpWidget(
            await _deps(
              Scaffold(
                body: StationPanel(
                  key: ObjectKey(sel),
                  sel: sel,
                  ix: null,
                  scroll: ScrollController(),
                ),
              ),
            ),
          );
          await _settle(t);
          expect(find.text('Έξοδοι σταθμού'), findsNothing, reason: sel.name);
        }
      },
    );

    testWidgets(
      'the route screen names the way out: «Έξοδος: Μεγάλη Βρεταννία»',
      (t) async {
        _tall(t);
        await t.pumpWidget(
          await _deps(
            RouteScreen(
              ix: _ix,
              steps: _trip,
              from: _from,
              to: _to,
              live: false,
            ),
          ),
        );
        await t.pump();
        expect(find.text('Έξοδος: Μεγάλη Βρεταννία'), findsOneWidget);
        expect(find.byKey(const ValueKey('routeStepExit3')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('routeStepExit1')),
            matching: find.textContaining('Είσοδος: '),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets('a lift shows on the way out when the exit has one', (t) async {
      _tall(t);
      await t.pumpWidget(
        await _deps(
          RouteScreen(
            ix: _ix,
            steps: _trip,
            from: _from,
            to: _toSquare,
            live: false,
          ),
        ),
      );
      await t.pump();
      expect(find.text('Έξοδος: Πλατεία Συντάγματος'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('routeStepExit3')),
          matching: find.byIcon(Icons.accessible),
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      'a ride directly before the street walk shows the exit and lift once',
      (t) async {
        final steps = [_trip[2], _trip[4]];
        await t.pumpWidget(
          await _deps(
            RouteScreen(
              ix: _ix,
              steps: steps,
              from: _from,
              to: _toSquare,
              live: false,
            ),
          ),
        );
        await t.pump();
        final rideExit = find.byKey(const ValueKey('routeStepExit0'));
        final label = find.text('Έξοδος: Πλατεία Συντάγματος');
        expect(label, findsOneWidget);
        expect(find.descendant(of: rideExit, matching: label), findsOneWidget);
        expect(
          find.descendant(
            of: rideExit,
            matching: find.byTooltip('Ανελκυστήρας'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'trip focus names the exit on the train before it, on the way out, and in «Όλα τα βήματα»',
      (t) async {
        final trip = ActiveTrip(
          from: _from,
          to: _to,
          steps: _trip,
          nowS: 100000,
        );
        await t.pumpWidget(
          await _deps(
            Scaffold(
              body: Stack(
                children: [
                  Positioned.fill(
                    child: TripFocusOverlay(
                      trip: trip,
                      onFocusPoint: (_) {},
                      onFitTrip: () {},
                      onStop: () {},
                      locate: () async => null,
                      nowS: () => 100000,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await t.pump();
        expect(
          find.byKey(const ValueKey('tripFocusExit')),
          findsNothing,
        ); // the walk to the station
        for (var k = 0; k < 2; k++) {
          await advanceStep(t);
          await t.pump();
        }
        expect(trip.activeStep?.kind, StepKind.metro);
        final card = find.byKey(const ValueKey('tripFocusExit'));
        expect(
          find.descendant(
            of: card,
            matching: find.text('Έξοδος: Μεγάλη Βρεταννία'),
          ),
          findsOneWidget,
        );
        // On to the ride itself, then the way out: still named.
        while (!(trip.activeStep?.exit ?? true)) {
          await advanceStep(t);
          await t.pump();
        }
        expect(
          find.descendant(
            of: card,
            matching: find.text('Έξοδος: Μεγάλη Βρεταννία'),
          ),
          findsOneWidget,
        );
        await advanceStep(t);
        await t.pump();
        expect(
          find.byKey(const ValueKey('tripFocusExit')),
          findsNothing,
        ); // in the street

        await openTripAllSteps(t);
        await t.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('tripStep3')),
            matching: find.text('Έξοδος: Μεγάλη Βρεταννία'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('tripStep1')),
            matching: find.textContaining('Είσοδος: '),
          ),
          findsOneWidget,
        );
      },
    );
  });
}
