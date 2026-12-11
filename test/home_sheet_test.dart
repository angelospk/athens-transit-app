import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/home_sheet.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/names.dart';
import 'package:athens_transit/core/near_home.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_screen.dart' show HomeHeader, HomeSummary, LiveStamp;
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

NearPlace place(String name, NearKind kind, double m, List<String> lines) =>
    NearPlace(kind: kind, name: name, lat: 37.98, lon: 23.73, distM: m, lines: lines);

// 2026-11-02 is a Monday; Athens is UTC+2 in November.
DateTime athens(int day, int hour) => DateTime.utc(2026, 11, day, hour - 2);

void main() {
  group('homeGroups', () {
    test('first the nearest bus stop with my lines, then the nearest rail station, then the rest by distance', () {
      final near = [
        place('Α', NearKind.bus, 50, ['550']),
        place('ΣΥΝΤΑΓΜΑ', NearKind.metro, 120, ['M2']),
        place('Β', NearKind.bus, 200, ['040', '550']),
        place('Γ', NearKind.bus, 300, ['040']),
        place('ΣΤΑΘΜΟΣ', NearKind.rail, 400, ['A1']),
      ];
      expect(homeGroups(near, ['040']).map((p) => p.name), ['Β', 'ΣΥΝΤΑΓΜΑ', 'Α', 'Γ', 'ΣΤΑΘΜΟΣ']);
    });

    test('without my lines there: the nearest bus stop', () {
      final near = [
        place('ΣΥΝΤΑΓΜΑ', NearKind.metro, 20, ['M2']),
        place('Α', NearKind.bus, 50, ['550']),
        place('Β', NearKind.bus, 90, ['230']),
      ];
      expect(homeGroups(near, ['040']).map((p) => p.name), ['Α', 'ΣΥΝΤΑΓΜΑ', 'Β']);
    });

    test('a bus stop and a station of one name stay two groups', () {
      final near = [place('ΣΥΝΤΑΓΜΑ', NearKind.bus, 30, ['040']), place('ΣΥΝΤΑΓΜΑ', NearKind.metro, 60, ['M2'])];
      expect(homeGroups(near, const []).map((p) => p.kind), [NearKind.bus, NearKind.metro]);
    });

    test('a tram stop counts as a rail station', () {
      final near = [place('Α', NearKind.bus, 30, ['040']), place('Β', NearKind.bus, 40, ['550']), place('ΤΡΑΜ', NearKind.tram, 300, ['T6'])];
      expect(homeGroups(near, const []).map((p) => p.name), ['Α', 'ΤΡΑΜ', 'Β']);
    });

    test('nothing near: nothing', () => expect(homeGroups(const [], ['040']), isEmpty));

    test('three stops close by do not hide the stop of my line or the station further away', () {
      Pt north(double m) => (37.98 + m / 111195, 23.73);
      final ix = TripIndex(v: 't', s: [
        for (final (n, m) in [('Α', 100.0), ('Β', 200.0), ('Γ', 300.0), ('Δ', 900.0)]) (n, north(m).$1, north(m).$2),
      ], l: {
        '550': {'v': [0, 1, 2]},
        '040': {'v': [3]},
      });
      final st = Station(name: 'ΜΕΤΡΟ', lat: north(1000).$1, lon: north(1000).$2, lines: const ['M2']);
      final got = homeGroups(NearMemo().places(ix, [st], (37.98, 23.73)), ['040']);
      expect(got.take(3).map((p) => p.name), ['Δ', 'ΜΕΤΡΟ', 'Α']);
      expect(got.length, lessThanOrEqualTo(8));
    });

    test('many bus stops close by do not hide the nearest metro, tram and suburban station', () {
      final near = [
        for (var i = 0; i < 10; i++) place('S$i', NearKind.bus, 20.0 + i * 10, ['040']),
        place('ΜΕΤΡΟ', NearKind.metro, 300, ['M3']),
        place('ΜΕΤΡΟ 2', NearKind.metro, 400, ['M2']),
        place('ΤΡΑΜ', NearKind.tram, 600, ['T6']),
        place('ΠΡΟΑΣΤΙΑΚΟΣ', NearKind.rail, 900, ['PIRAIR']),
        place('ΜΑΚΡΙΑ', NearKind.rail, 1800, ['KIATO']),
      ];
      final got = homeGroups(near, const []).map((p) => p.name).toList();
      expect(got, hasLength(8));
      expect(got.take(2), ['S0', 'ΜΕΤΡΟ']);
      expect(got, containsAll(['ΤΡΑΜ', 'ΠΡΟΑΣΤΙΑΚΟΣ']));
      expect(got, isNot(contains('ΜΕΤΡΟ 2')));
      expect(got, isNot(contains('ΜΑΚΡΙΑ')));
    });

    test('a hundred stops close by do not hide the stop of my line either', () {
      Pt north(double m) => (37.98 + m / 111195, 23.73);
      final ix = TripIndex(v: 't', s: [
        for (var i = 0; i < 100; i++) ('S$i', north(5.0 + i * 8).$1, north(5.0 + i * 8).$2),
        ('ΜΟΥ', north(1500).$1, north(1500).$2),
      ], l: {
        '550': {'v': [for (var i = 0; i < 100; i++) i]},
        '040': {'v': [100]},
      });
      expect(homeGroups(NearMemo().places(ix, const [], (37.98, 23.73)), ['040']).first.name, 'ΜΟΥ');
    });
  });

  test('the kind of a stop in words', () {
    expect(kindLabel(NearKind.bus), 'στάση λεωφορείων');
    expect(kindLabel(NearKind.metro), 'σταθμός μετρό');
    expect(kindLabel(NearKind.tram), 'στάση τραμ');
    expect(kindLabel(NearKind.rail), 'σταθμός προαστιακού');
  });

  test('the walk button opens Google Maps walking directions to the stop', () {
    expect(walkUri(37.975, 23.735).toString(), 'google.navigation:q=37.975,23.735&mode=w');
    expect(walkWebUri(37.975, 23.735).toString(), 'https://www.google.com/maps/dir/?api=1&destination=37.975,23.735&travelmode=walking');
  });

  group('pickSmart', () {
    const home = (37.968, 23.744);
    const work = (38.0, 23.8);
    const away = (37.9, 23.6);
    test('a weekday morning at home with a «Δουλειά»: to work', () {
      expect(pickSmart(utc: athens(2, 8), me: home, home: home, work: work, hasFav: true), Smart.toWork);
    });
    test('the same morning without «Δουλειά»: the next favourite line', () {
      expect(pickSmart(utc: athens(2, 8), me: home, home: home, work: null, hasFav: true), Smart.nextFav);
    });
    test('at home after 10:00, or on Saturday: not to work', () {
      expect(pickSmart(utc: athens(2, 10), me: home, home: home, work: work, hasFav: true), Smart.nextFav);
      expect(pickSmart(utc: athens(7, 8), me: home, home: home, work: work, hasFav: false), Smart.none);
      expect(pickSmart(utc: athens(2, 5), me: home, home: home, work: work, hasFav: false), Smart.none);
    });
    test('away from home: home', () {
      expect(pickSmart(utc: athens(2, 8), me: away, home: home, work: work, hasFav: true), Smart.goHome);
      expect(pickSmart(utc: athens(2, 22), me: away, home: home, work: null, hasFav: false), Smart.goHome);
    });
    test('no «Σπίτι»: the next favourite line, or a question for it', () {
      expect(pickSmart(utc: athens(2, 8), me: away, home: null, work: null, hasFav: true), Smart.nextFav);
      expect(pickSmart(utc: athens(2, 8), me: away, home: null, work: null, hasFav: false), Smart.askHome);
    });
    test('no position: the next favourite line', () {
      expect(pickSmart(utc: athens(2, 8), me: null, home: home, work: work, hasFav: true), Smart.nextFav);
      expect(pickSmart(utc: athens(2, 8), me: null, home: home, work: work, hasFav: false), Smart.none);
    });
  });

  group('the home sheet\'s top row', () {
    setUpAll(() => setAccents((jsonDecode(File('assets/accents.json').readAsStringSync()) as List).cast<String>()));
    tearDownAll(() => setAccents(null));
    Future<LiveHub> header(WidgetTester t, {required bool collapsed, HomeSummary? summary, double width = 360, VoidCallback? onToggle}) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final api = Api(client: MockClient((_) async => throw const SocketException('offline')), cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
      final live = LiveHub(api);
      await t.pumpWidget(Deps(
        store: AppStore(prefs),
        live: live,
        api: api,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          locale: greek,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(width: width, child: HomeHeader(tab: 0, collapsed: collapsed, summary: summary, onToggle: onToggle ?? () {})),
            ),
          ),
        ),
      ));
      await t.pumpAndSettle();
      return live;
    }

    const summary = HomeSummary(kind: NearKind.bus, name: 'ΠΛΑΤΕΙΑ ΚΑΝΙΓΓΟΣ ΚΑΙ ΑΚΑΔΗΜΙΑΣ ΠΟΛΥ ΜΑΚΡΥ', line: '040', when: '3′', live: true);

    for (final w in [280.0, 360.0]) {
      testWidgets('open: both tabs, the update time and a chevron that folds; no overflow at $w dp', (t) async {
        final live = await header(t, collapsed: false, summary: summary, width: w);
        live.markOk();
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(find.text('Κοντά σου'), findsOneWidget);
        expect(find.text('Αγαπημένα'), findsOneWidget);
        expect(find.byType(LiveStamp), findsOneWidget);
        expect(find.textContaining(RegExp(r'^\d\d:\d\d$')), findsOneWidget);
        expect(find.byKey(const ValueKey('homeSummary')), findsNothing);
        expect(find.byTooltip('Μάζεμα'), findsOneWidget);
      });

      testWidgets('folded: one line, the nearest stop and its next bus, live; no overflow at $w dp', (t) async {
        await header(t, collapsed: true, summary: summary, width: w);
        expect(t.takeException(), isNull);
        expect(find.byKey(const ValueKey('homeSummary')), findsOneWidget);
        expect(find.textContaining('Πλατεία'), findsOneWidget);
        expect(find.text('040'), findsOneWidget);
        expect(find.byType(EtaChip), findsOneWidget);
        expect(t.widget<EtaChip>(find.byType(EtaChip)).live, isTrue);
        expect(find.text('Κοντά σου'), findsNothing);
        expect(find.byTooltip('Άνοιγμα'), findsOneWidget);
      });
    }

    testWidgets('a tap on the folded line or the chevron opens the sheet again', (t) async {
      var taps = 0;
      await header(t, collapsed: true, summary: summary, onToggle: () => taps++);
      await t.tap(find.byKey(const ValueKey('homeSummary')));
      await t.tap(find.byKey(const ValueKey('homeCollapseBtn')));
      expect(taps, 2);
    });

    testWidgets('folded without a stop near: «Κοντά σου»', (t) async {
      await header(t, collapsed: true);
      expect(t.takeException(), isNull);
      expect(find.text('Κοντά σου'), findsOneWidget);
      expect(find.byType(EtaChip), findsNothing);
    });

    testWidgets('the chevron turns as the row folds', (t) async {
      await header(t, collapsed: false);
      expect(t.widget<AnimatedRotation>(find.byType(AnimatedRotation)).turns, 0);
      await header(t, collapsed: true);
      expect(t.widget<AnimatedRotation>(find.byType(AnimatedRotation)).turns, .5);
    });

    testWidgets('the update time says the whole note to a screen reader; nothing before the first fetch', (t) async {
      final h = t.ensureSemantics();
      final live = await header(t, collapsed: false);
      expect(find.textContaining(RegExp(r'^\d\d:\d\d$')), findsNothing);
      live.markOk();
      await t.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp(r'^τελ\. ενημέρωση: \d\d:\d\d:\d\d$')), findsOneWidget);
      h.dispose();
    });
  });
}
