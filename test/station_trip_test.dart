// A station opened from a step of a planned trip (StationSel.fromTrip): the trip's entrance or exit first with
// Google Maps to it, the departures of its line and way, and the rest of the station (every train, every exit,
// the bus stops near) behind «Εμφάνιση όλου του σταθμού».
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/metro_exits.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/station_panel.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _exits = MetroExits.parse(File('assets/metro_exits.json').readAsStringSync());
const _syn = (37.9755, 23.7355);
const _plakentias = '6928c3c050ab5bc72b39cdca';
// A bus stop 100 m from Σύνταγμα: «Στάσεις λεωφορείων κοντά» lists it.
const _ix = TripIndex(v: '', s: [('ΣΥΝΤΑΓΜΑ', 37.9762, 23.7360)], l: {'040': {'1': [0]}}, ids: ['1']);

http.Response _json(Object body) => http.Response.bytes(utf8.encode(jsonEncode(body)), 200, headers: {'content-type': 'application/json; charset=utf-8'});

MockClient _net() => MockClient((r) async {
      final u = r.url.toString();
      if (u.contains('/v1/rail/stasy/departures')) {
        return _json({
          'stop': 'ΣΥΝΤΑΓΜΑ',
          'indicative': false,
          'departures': [
            {'line': 'M3', 'headsign': 'Δ. ΠΛΑΚΕΝΤΙΑΣ', 't': '10:04', 'in_s': 240},
            {'line': 'M3', 'headsign': 'ΑΓ. ΜΑΡΙΝΑ', 't': '10:02', 'in_s': 120},
            {'line': 'M2', 'headsign': 'ΕΛΛΗΝΙΚΟ', 't': '10:03', 'in_s': 180},
          ],
        });
      }
      if (u.contains('railway.gov.gr') && u.contains(_plakentias)) {
        final at = DateTime.now().toUtc();
        String iso(int m) => at.add(Duration(minutes: m)).toIso8601String();
        return _json({
          'departures': [
            {'trainNumber': '1601', 'to': 'Παλλήνη', 'scheduledTime': iso(8), 'status': 'scheduled', 'delay': 0}, // to the airport
            {'trainNumber': '1602', 'to': 'Πεντέλης', 'scheduledTime': iso(12), 'status': 'scheduled', 'delay': 0}, // to Πειραιάς
            {'trainNumber': '1603', 'to': 'Παλλήνη', 'scheduledTime': iso(20), 'status': 'cancelled', 'delay': 0},
          ],
        });
      }
      return http.Response('', 404);
    });

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 20; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await t.pump();
  }
}

Future<void> _open(WidgetTester t, StationSel sel) async {
  debugLocale = greek;
  SharedPreferences.setMockInitialValues({});
  final api = Api(client: _net(), cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
  t.view.physicalSize = const Size(1080, 3200);
  t.view.devicePixelRatio = 2.75;
  addTearDown(t.view.reset);
  await t.pumpWidget(Deps(
    store: AppStore(await SharedPreferences.getInstance()),
    live: LiveHub(api),
    api: api,
    child: MaterialApp(
      theme: buildTheme(Brightness.light),
      locale: greek,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(body: StationPanel(sel: sel, ix: _ix, scroll: ScrollController())),
    ),
  ));
  await _settle(t);
}

void main() {
  setUp(() => setMetroExitsForTest(_exits));
  tearDown(() {
    setMetroExitsForTest(null);
    debugLocale = null;
    rootBundle.clear();
  });

  testWidgets('from a trip: its entrance and its line\'s way first; exits and bus stops behind «όλος ο σταθμός»', (t) async {
    await _open(
        t,
        const StationSel('ΣΥΝΤΑΓΜΑ', _syn,
            lines: ['M2', 'M3'],
            focusLine: 'M3',
            focusToward: 'Δ. ΠΛΑΚΕΝΤΙΑΣ',
            focusExit: 'Μεγάλη Βρεταννία',
            focusExitAt: (37.976211, 23.735607),
            fromTrip: true));
    expect(find.byKey(const ValueKey('stationTripBanner')), findsOneWidget);
    expect(find.textContaining('Για τη διαδρομή σου: M3 προς'), findsOneWidget);
    expect(find.text('Είσοδος/έξοδος: Μεγάλη Βρεταννία'), findsOneWidget);
    expect(find.byKey(const ValueKey('stationTripExitWalk')), findsOneWidget);
    // Only M3 toward Δ. Πλακεντίας.
    expect(find.textContaining('Πλακεντιας'), findsWidgets);
    expect(find.textContaining('Μαρινα'), findsNothing);
    expect(find.textContaining('Ελληνικο'), findsNothing);
    expect(find.text('Έξοδοι σταθμού'), findsNothing);
    expect(find.text('Στάσεις λεωφορείων κοντά'), findsNothing);

    await t.tap(find.byKey(const ValueKey('stationTripShowAll')));
    await t.pump();
    expect(find.textContaining('Μαρινα'), findsOneWidget);
    expect(find.textContaining('Ελληνικο'), findsOneWidget);
    expect(find.text('Έξοδοι σταθμού'), findsOneWidget);
    expect(find.text('Στάσεις λεωφορείων κοντά'), findsOneWidget);
    expect(find.text('Μόνο ό,τι χρειάζεται η διαδρομή'), findsOneWidget);
  });

  testWidgets('a way the timetable does not name: every departure of the trip\'s line, never an empty list', (t) async {
    await _open(t, const StationSel('ΣΥΝΤΑΓΜΑ', _syn, lines: ['M2', 'M3'], focusLine: 'M3', focusToward: 'ΑΕΡΟΔΡΟΜΙΟ', fromTrip: true));
    expect(find.textContaining('Πλακεντιας'), findsOneWidget);
    expect(find.textContaining('Μαρινα'), findsOneWidget);
    expect(find.textContaining('Ελληνικο'), findsNothing);
    expect(find.byKey(const ValueKey('stationTripExit')), findsNothing); // no entrance named: none shown
  });

  testWidgets('not from a trip: the station as before, no banner', (t) async {
    await _open(t, const StationSel('ΣΥΝΤΑΓΜΑ', _syn, lines: ['M2', 'M3']));
    expect(find.byKey(const ValueKey('stationTripBanner')), findsNothing);
    expect(find.textContaining('Μαρινα'), findsOneWidget);
    expect(find.textContaining('Ελληνικο'), findsOneWidget);
    expect(find.text('Έξοδοι σταθμού'), findsOneWidget);
    expect(find.text('Στάσεις λεωφορείων κοντά'), findsOneWidget);
  });

  testWidgets('a suburban station from a trip: the trains of its way; a cancelled one in the error pill', (t) async {
    await _open(
        t,
        const StationSel('Δουκίσσης Πλακεντίας', (38.024612, 23.834269),
            lines: ['PIRAIR'], railId: _plakentias, focusLine: 'PIRAIR', focusToward: 'Αεροδρόμιο', fromTrip: true));
    expect(find.text('Για τη διαδρομή σου: Πειραιάς – Αεροδρόμιο προς Αεροδρόμιο'), findsOneWidget);
    expect(find.textContaining('Τρένο 1601'), findsOneWidget);
    expect(find.textContaining('Τρένο 1602'), findsNothing); // the other way
    final chip = find.byType(CancelledChip);
    expect(chip, findsOneWidget);
    final box = t.widget<Container>(find.descendant(of: chip, matching: find.byType(Container)).first);
    expect((box.decoration! as BoxDecoration).color, Tones.light.problemBg);

    await t.tap(find.byKey(const ValueKey('stationTripShowAll')));
    await t.pump();
    expect(find.textContaining('Τρένο 1602'), findsOneWidget);
  });
}
