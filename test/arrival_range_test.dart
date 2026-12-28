// The stop card's arrival range: the server's at_low, at_high and waiting, from the answer to the plate.
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/eta.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/stop_board.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/help.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_cache.dart';

const _nowS = 1798322400; // the fixture's updated_at

Map<String, dynamic> _fixture() =>
    jsonDecode(File('test/fixtures/stop-range-v1.json').readAsStringSync())
        as Map<String, dynamic>;

Arrival _a(
  int etaS, {
  int? low,
  int? high,
  bool waiting = false,
  int? stopsLeft,
  int? distanceM,
  int? delayS,
}) => Arrival(
  line: '171',
  variant: '3897',
  headsign: 'ΒΑΡΚΙΖΑ',
  vehicleId: 'V',
  etaS: etaS,
  stopsLeft: stopsLeft,
  delayS: delayS,
  positionAt: _nowS,
  distanceM: distanceM,
  lowS: low,
  highS: high,
  waiting: waiting,
);

void main() {
  tearDown(() => debugLocale = null);

  group('parse', () {
    final rows = {
      for (final a in parseServerStopBoard(_fixture())!.arrivals) a.vehicle: a,
    };

    test('reads the range and the wait of a live row', () {
      final v1 = rows['V1']!.toArrival(_nowS)!;
      expect((v1.lowS, v1.highS, v1.waiting), (195, 452, false));
      final v2 = rows['V2']!.toArrival(_nowS + 10)!;
      expect((v2.lowS, v2.highS, v2.waiting), (390, 830, true));
    });

    test(
      'a row without the fields, or with bounds that do not hold, has no range',
      () {
        for (final id in ['V3', 'V4']) {
          final a = rows[id]!.toArrival(_nowS)!;
          expect((a.lowS, a.highS, a.waiting), (null, null, false), reason: id);
        }
        for (final broken in [
          {'at_high': null},
          {'at_low': 'x'},
          {'at_low': _nowS + 301}, // after `at`
          {'at_high': _nowS + 299}, // before `at`
          {'source': 'schedule'},
        ]) {
          final j = _fixture();
          final row = {...(j['arrivals'] as List).first as Map, ...broken};
          final a = parseServerStopBoard({
            ...j,
            'arrivals': [row],
          })!.arrivals.single;
          expect((a.atLow, a.atHigh), (null, null), reason: '$broken');
        }
      },
    );

    test('an estimate from a saved board has neither', () {
      final a = rows['V2']!.toArrival(_nowS, estimate: true)!;
      expect((a.lowS, a.highS, a.waiting), (null, null, false));
    });
  });

  test(
    'mergeArrivals keeps the range and the wait of a bus the phone also knows',
    () {
      final m = mergeArrivals(
        [_a(300, low: 195, high: 452, waiting: true)],
        [_a(320, stopsLeft: 4)],
      ).single;
      expect(m.stopsLeft, 4); // merged with the phone's own row
      expect((m.lowS, m.highS, m.waiting), (195, 452, true));
      // A bus only the phone knows has none.
      final own = mergeArrivals(const [], [_a(320)]).single;
      expect((own.lowS, own.highS, own.waiting), (null, null, false));
    },
  );

  Future<void> host(
    WidgetTester t,
    Widget child, {
    Locale locale = greek,
    Object? board,
  }) async {
    debugLocale = locale;
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final api = Api(
      client: MockClient((r) async {
        if (board != null && r.url.path.contains('/v1/stops/')) {
          return http.Response.bytes(utf8.encode(jsonEncode(board)), 200);
        }
        return http.Response('', 404);
      }),
      cache: MemoryCache(),
      clockMs: () => _nowS * 1000,
    );
    final live = LiveHub(api, clockMs: () => _nowS * 1000);
    addTearDown(live.dispose);
    await t.pumpWidget(
      Deps(
        store: AppStore(prefs),
        live: live,
        api: api,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(body: child),
        ),
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
  }

  String plate(WidgetTester t) {
    final x = t.widget<Text>(
      find.descendant(of: find.byType(EtaText), matching: find.byType(Text)),
    );
    return x.data ?? x.textSpan!.toPlainText();
  }

  Widget row(Arrival a, {bool estimate = false, bool range = true}) =>
      ArrivalRow(first: a, estimate: estimate, range: range, minutesOnly: true);

  group('the first bus of a row', () {
    final cases = <(String, Arrival, String)>[
      (
        'at the stop',
        _a(300, low: 200, high: 400, stopsLeft: 1, distanceM: 30),
        'στη στάση',
      ),
      ('under 45 s', _a(44, low: 10, high: 90), 'τώρα'),
      ('1′', _a(60, low: 20, high: 130), '1′'),
      ('2′', _a(149, low: 60, high: 250), '2′'),
      ('3′', _a(180, low: 125, high: 235), '2–4′'),
      ('5′', _a(300, low: 200, high: 415), '3–7′'),
      ('8′', _a(480, low: 370, high: 590), '6–10′'),
      ('10′', _a(600, low: 490, high: 715), '8–12′'),
      ('never under 1′', _a(180, low: 20, high: 235), '1–4′'),
      ('11′', _a(660, low: 500, high: 800), '~11′'),
      ('waiting', _a(720, waiting: true), '~12′'),
      ('waiting, close', _a(240, low: 200, high: 300, waiting: true), '~4′'),
      ('no fields', _a(300), '5′'),
      ('no fields, far', _a(720), '12′'),
    ];
    for (final (name, a, shown) in cases) {
      testWidgets('$name: $shown', (t) async {
        await host(t, row(a));
        expect(plate(t), shown);
        expect(find.byType(BoardPlate), findsOneWidget);
        expect(
          find.text('στην αφετηρία'),
          a.waiting ? findsOneWidget : findsNothing,
        );
      });
    }

    testWidgets('only the first bus has it, and only on the stop card', (
      t,
    ) async {
      final a = _a(300, low: 200, high: 415);
      await host(
        t,
        ArrivalRow(
          first: a,
          then: [_a(720, low: 600, high: 900), _a(1440)],
          range: true,
        ),
      );
      expect(plate(t), '3–7′');
      expect(find.text('μετά 12′, 24′'), findsOneWidget);
      await host(t, row(a, range: false));
      expect(plate(t), '5′');
      await host(t, row(a, estimate: true));
      expect(plate(t), '~5′');
      expect(find.byType(BoardPlate), findsNothing);
    });

    testWidgets('a waiting bus says so instead of its delay', (t) async {
      await host(
        t,
        ArrivalRow(
          first: _a(720, waiting: true, delayS: 300, stopsLeft: 6),
          range: true,
        ),
      );
      expect(find.text('στην αφετηρία'), findsOneWidget);
      expect(find.byType(StopsDots), findsNothing);
    });

    testWidgets(
      'a waiting bus with an old fix is an estimate, still at the start',
      (t) async {
        await host(t, row(_a(720, waiting: true), estimate: true));
        expect(plate(t), '~12′');
        expect(find.byType(BoardPlate), findsNothing);
        expect(find.text('στην αφετηρία'), findsOneWidget);
      },
    );

    testWidgets('is spoken in words', (t) async {
      final range = _a(300, low: 200, high: 415);
      final far = _a(720, low: 600, high: 900);
      for (final (locale, a, label) in [
        (greek, range, 'ζωντανά: σε 3 έως 7 λεπτά'),
        (greek, far, 'ζωντανά: περίπου 12 λεπτά'),
        (greek, _a(300), 'ζωντανά: 5′'),
        (const Locale('en'), range, 'live: in 3 to 7 minutes'),
        (const Locale('en'), far, 'live: about 12 minutes'),
      ]) {
        await host(t, row(a), locale: locale);
        expect(t.getSemantics(find.byType(BoardPlate)).label, contains(label));
      }
    });

    testWidgets('in English a waiting bus is «at the start»', (t) async {
      await host(t, row(_a(720, waiting: true)), locale: const Locale('en'));
      expect(plate(t), '~12′');
      expect(find.text('at the start'), findsOneWidget);
    });
  });

  group('the stop card', () {
    const panel = StopRef(
      name: 'ΣΤ. ΑΡΓΥΡΟΥΠΟΛΗ',
      lat: 37.90289,
      lon: 23.74566,
      lines: ['171', '124'],
      stopId: '590023',
    );

    List<String> plates(WidgetTester t) => [
      for (final x in t.widgetList<Text>(
        find.descendant(
          of: find.byType(BoardPlate),
          matching: find.byType(Text),
        ),
      ))
        x.data ?? x.textSpan!.toPlainText(),
    ];

    Map<String, dynamic> only(
      String vehicle, [
      Map<String, Object?> change = const {},
    ]) {
      final j = _fixture();
      j['arrivals'] = [
        for (final r in j['arrivals'] as List)
          if ((r as Map)['vehicle'] == vehicle) {...r, ...change},
      ];
      return j;
    }

    testWidgets('draws the range from the server answer', (t) async {
      await host(
        t,
        StopPanel(stop: panel, scroll: ScrollController()),
        board: only('V1'),
      );
      expect(plates(t), ['3–8′']);
    });

    testWidgets('keeps a range live past 90 s of GPS age, and only a range', (
      t,
    ) async {
      const old = {'position_at': _nowS - 110};
      await host(
        t,
        StopPanel(stop: panel, scroll: ScrollController()),
        board: only('V1', old),
      );
      expect(plates(t), ['3–8′']);
      await t.pumpWidget(const SizedBox());
      await host(
        t,
        StopPanel(stop: panel, scroll: ScrollController()),
        board: only('V3', old),
      );
      expect(plates(t), isEmpty);
      expect(find.text('~8′'), findsOneWidget);
    });

    for (final locale in [greek, const Locale('en')]) {
      testWidgets('fits a 360 px phone at text scale 1.3 ($locale)', (t) async {
        t.view.physicalSize = const Size(360, 800);
        t.view.devicePixelRatio = 1;
        t.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(t.view.reset);
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        final j = _fixture();
        // The widest range (8–12′) on one row, a waiting bus on the other.
        (j['arrivals'] as List).first
          ..['at'] = _nowS + 600
          ..['at_low'] = _nowS + 490
          ..['at_high'] = _nowS + 715;
        (j['arrivals'] as List).removeLast();
        (j['arrivals'] as List).removeLast();
        await host(
          t,
          StopPanel(stop: panel, scroll: ScrollController()),
          board: j,
          locale: locale,
        );
        expect(plates(t), unorderedEquals(['8–12′', '~10′']));
        expect(t.takeException(), isNull);
        for (final e in find.byType(BoardPlate).evaluate()) {
          expect(
            (e.renderObject! as RenderBox).localToGlobal(Offset.zero).dx,
            greaterThan(100),
          );
        }
      });
    }
  });

  testWidgets('the help explains the range in both languages', (t) async {
    for (final (locale, text) in [
      (
        greek,
        'Το 3–7′ σημαίνει ότι το λεωφορείο έρχεται συνήθως μέσα σε αυτά τα λεπτά: περίπου 8 στις 10 φορές, από μετρήσεις Δεκεμβρίου στην Αθήνα.',
      ),
      (
        const Locale('en'),
        '3–7′ means the bus usually comes within those minutes: about 8 times in 10, from December measurements in Athens.',
      ),
    ]) {
      late BuildContext context;
      await host(
        t,
        Builder(
          builder: (c) {
            context = c;
            return const SizedBox.expand();
          },
        ),
        locale: locale,
      );
      showMapHelp(context);
      await t.pumpAndSettle();
      final f = find.textContaining(text, findRichText: true);
      await t.scrollUntilVisible(
        f,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(f, findsOneWidget);
      Navigator.of(context).pop();
      await t.pumpAndSettle();
    }
  });
}
