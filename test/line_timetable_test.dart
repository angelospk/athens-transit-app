// Today's timetable on the line card: confirmed departures and elapsed runs count in «έγιναν X από Y ως
// τώρα»; a future seen:false run stays upcoming, as on the web (staseis-map timetable.ts, #89).
import 'dart:convert';
import 'dart:io';
import 'dart:async';

import 'package:athens_transit/core/athens_time.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/line_panel.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

int _nowMin() {
  final w = athensWall(DateTime.now().toUtc());
  return w.hour * 60 + w.minute;
}

// "HH:MM" (GTFS "24:xx" too) of [minute] since Athens midnight.
String _hm(int minute) => '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';
String _past(int ago) { final n = _nowMin(); return _hm(n - ago.clamp(1, n)); }
String _future(int ahead) => _hm(_nowMin() + ahead);

Future<void> _waitFor(WidgetTester t, Finder finder) async {
  for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
  expect(finder, findsWidgets);
}

// Keep the fixture's current minute from rolling over while the panel builds (and at 00:00, when no
// clock time is past yet, wait for 00:01).
Future<void> _settleClock(WidgetTester t) async {
  while (true) {
    final now = DateTime.now();
    final w = athensWall(now.toUtc());
    if (!(w.hour == 0 && w.minute == 0) && now.second < 50) return;
    final waitMs = (60 - now.second) * 1000 - now.millisecond + 50;
    await t.runAsync(() => Future<void>.delayed(Duration(milliseconds: waitMs)));
  }
}

Map<String, dynamic> _schedule(List<Map<String, dynamic>> deps) => {
      'line': '040',
      'date': athensDay(DateTime.now().toUtc()),
      'expired': false,
      'source': 'oasa-daily',
      'directions': [
        {'direction': 0, 'headsign': 'ΣΥΝΤΑΓΜΑ', 'departures': deps},
      ],
    };

Map<String, dynamic> _historyDay(String date, String time) => {
      'version': 1,
      'date': date,
      'tz': 'Europe/Athens',
      'first_fix': DateTime.utc(int.parse(date.substring(0, 4)), int.parse(date.substring(5, 7)), int.parse(date.substring(8, 10)) - 1, 22).millisecondsSinceEpoch ~/ 1000,
      'last_fix': DateTime.utc(int.parse(date.substring(0, 4)), int.parse(date.substring(5, 7)), int.parse(date.substring(8, 10)), 21).millisecondsSinceEpoch ~/ 1000,
      'fixes': 24,
      'hours': [for (var h = 0; h < 24; h++) {'h': h, 'fixes': 1, 'vehicles': 1, 'dist_m': 1, 'time_s': 1}],
      'by_line': [{'line': '040', 'dist_m': 1, 'time_s': 1}],
      'trips': {
        'planned': 20, 'run': 15, 'partial': 2, 'missed': 1, 'unmeasured': 0,
        'by_line': [{'line': '040', 'schedule_source': 'oasa_daily', 'planned': 4, 'run': 3, 'partial': 1, 'missed': 1, 'unmeasured': 0, 'missed_trips': ['go $time']}],
      },
    };

Future<void> _pump(WidgetTester t, Map<String, dynamic> Function() schedule, {Future<http.Response> Function(Uri)? history, ValueNotifier<String>? selectedLine}) async {
  debugLocale = greek;
  t.view.physicalSize = const Size(900, 2400);
  t.view.devicePixelRatio = 2.5;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  String fixture(String name) => File('test/fixtures/$name').readAsStringSync();
  final client = MockClient((r) async {
    final p = r.url.path;
    if (p.endsWith('/schedule')) return http.Response(jsonEncode(schedule()), 200, headers: {'content-type': 'application/json'});
    if (p.contains('/stats/v1/days/') && history != null) return history(r.url);
    if (p.endsWith('/lines.json')) return http.Response(fixture('lines.json'), 200, headers: {'content-type': 'application/json'});
    if (p.endsWith('/lines/040.json')) return http.Response(fixture('lines-040.json'), 200, headers: {'content-type': 'application/json'});
    return http.Response(fixture('line-040.json'), 200, headers: {'content-type': 'application/json'});
  });
  final api = Api(client: client, cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
  await t.pumpWidget(Deps(
    store: AppStore(prefs),
    live: LiveHub(api),
    api: api,
    child: MaterialApp(
      theme: buildTheme(Brightness.light),
      locale: greek,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(body: selectedLine == null ? LinePanel(line: '040', scroll: ScrollController()) : ValueListenableBuilder<String>(valueListenable: selectedLine, builder: (_, line, __) => LinePanel(line: line, scroll: ScrollController()))),
    ),
  ));
  await t.pump();
  for (var i = 0; i < 100 && find.text('Δρομολόγια').evaluate().isEmpty; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await t.pump();
  }
  await t.tap(find.text('Δρομολόγια'));
  await t.pump();
  for (var i = 0; i < 100 && find.textContaining('δρομολόγια σήμερα').evaluate().isEmpty; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await t.pump();
  }
}

void main() {
  tearDown(() {
    mapSel.value = null;
    debugLocale = null;
  });

  testWidgets('future seen:false stays upcoming and is not counted in ran-so-far', (t) async {
    await _settleClock(t);
    late String past, future;
    await _pump(t, () {
      past = _past(3);
      future = _future(20);
      return _schedule([
        {'t': past, 'seen': true},
        {'t': future, 'seen': false},
      ]);
    });
    final sum = find.text('2 δρομολόγια σήμερα · έγιναν 1 από 1 ως τώρα');
    expect(sum, findsOneWidget);
    expect(t.widget<Text>(sum).style!.color, Tones.light.muted);
    final futureText = t.widget<Text>(find.text(gtfsClock(future)));
    expect(futureText.style!.decoration, isNull);
    expect(futureText.style!.fontWeight, FontWeight.w600);
    expect(t.widget<Text>(find.text(gtfsClock(past))).style!.color, Tones.light.muted);
  });

  testWidgets('after the unseen run passes it counts as missed: 1 of 2 ran', (t) async {
    await _settleClock(t);
    late String seenPast, missedPast;
    await _pump(t, () {
      seenPast = _past(10);
      missedPast = _past(3);
      return _schedule([
        {'t': seenPast, 'seen': true},
        {'t': missedPast, 'seen': false},
      ]);
    });
    final sum = find.text('2 δρομολόγια σήμερα · έγιναν 1 από 2 ως τώρα');
    expect(sum, findsOneWidget);
    expect(t.widget<Text>(sum).style!.color, Tones.light.late);
    // Near 00:00 both past runs show the same clock time; only the unseen one is struck.
    final struck = t.widgetList<Text>(find.text(gtfsClock(missedPast))).where((w) => w.style!.decoration == TextDecoration.lineThrough).toList();
    expect(struck, hasLength(1));
    expect(struck.single.style!.color, Tones.light.late);
  });

  testWidgets('a 24:xx unseen run is shown as 00:xx and stays upcoming', (t) async {
    await _settleClock(t);
    await _pump(t, () => _schedule([
          {'t': '24:10', 'seen': false},
        ]));
    expect(find.text('1 δρομολόγια σήμερα'), findsOneWidget);
    expect(find.textContaining('έγιναν'), findsNothing);
    final late = t.widget<Text>(find.text('00:10'));
    expect(late.style!.decoration, isNull);
    expect(late.style!.fontWeight, FontWeight.w600);
  });

  testWidgets('a run at the current minute is not yet counted or struck', (t) async {
    await _settleClock(t);
    late String past, now, future;
    await _pump(t, () {
      past = _past(5);
      now = _hm(_nowMin());
      future = _future(20);
      return _schedule([
        {'t': past, 'seen': true},
        {'t': now, 'seen': false},
        {'t': future},
      ]);
    });
    expect(find.text('3 δρομολόγια σήμερα · έγιναν 1 από 1 ως τώρα'), findsOneWidget);
    final current = t.widget<Text>(find.text(gtfsClock(now)));
    expect(current.style!.decoration, isNull);
    expect(current.style!.fontWeight, FontWeight.w600);
    expect(current.style!.color, isNot(Tones.light.late));
  });

  testWidgets('a confirmed departure stays past when the clock goes back', (t) async {
    late String confirmed;
    await _pump(t, () {
      confirmed = _future(20);
      return _schedule([
        {'t': confirmed, 'seen': true},
        {'t': _future(30), 'seen': false},
      ]);
    });
    expect(find.text('2 δρομολόγια σήμερα · έγιναν 1 από 1 ως τώρα'), findsOneWidget);
    final style = t.widget<Text>(find.text(gtfsClock(confirmed))).style!;
    expect(style.fontWeight, FontWeight.w400);
    expect(style.color, Tones.light.muted);
    expect(style.decoration, isNull);
  });

  testWidgets('often-missed flags appear after five measured history days', (
    t,
  ) async {
    await _settleClock(t);
    late String future;
    await _pump(
      t,
      () {
        future = _future(20);
        return _schedule([
          {'t': future, 'seen': null},
        ]);
      },
      history: (uri) async {
        final date = uri.pathSegments.last.substring(0, 10);
        return http.Response(
          jsonEncode(_historyDay(date, future)),
          200,
          headers: {'content-type': 'application/json'},
        );
      },
    );
    await _waitFor(t, find.textContaining('Συχνά δεν περνάει'));
    expect(find.textContaining(gtfsClock(future)), findsWidgets);
  });

  testWidgets('timetable renders before history responds', (t) async {
    await _settleClock(t);
    late String future;
    final historyGate = Completer<http.Response>();
    await _pump(t, () {
      future = _future(20);
      return _schedule([
        {'t': future, 'seen': null},
      ]);
    }, history: (_) => historyGate.future);
    expect(find.text(gtfsClock(future)), findsOneWidget);
    expect(find.textContaining('Συχνά δεν περνάει'), findsNothing);
    historyGate.complete(
      http.Response('{}', 200, headers: {'content-type': 'application/json'}),
    );
    await t.pump(const Duration(milliseconds: 100));
  });

  testWidgets('history failure leaves the timetable intact', (t) async {
    await _settleClock(t);
    late String future;
    await _pump(t, () {
      future = _future(20);
      return _schedule([
        {'t': future, 'seen': null},
      ]);
    }, history: (_) async => http.Response('{}', 500));
    expect(find.text(gtfsClock(future)), findsOneWidget);
    expect(find.textContaining('Συχνά δεν περνάει'), findsNothing);
  });

  testWidgets('a late history response for a previous line is ignored', (
    t,
  ) async {
    await _settleClock(t);
    final selected = ValueNotifier<String>('040');
    addTearDown(selected.dispose);
    late String future;
    final oldHistory = Completer<http.Response>();
    await _pump(
      t,
      () {
        future = _future(20);
        return _schedule([
          {'t': future, 'seen': null},
        ])..['source'] = selected.value == '040' ? 'oasa-daily' : 'gtfs';
      },
      history: (_) => oldHistory.future,
      selectedLine: selected,
    );
    selected.value = '609';
    await t.pump();
    oldHistory.complete(
      http.Response('{}', 200, headers: {'content-type': 'application/json'}),
    );
    await t.pump(const Duration(milliseconds: 200));
    expect(find.textContaining('Συχνά δεν περνάει'), findsNothing);
  });

  testWidgets(
    'often-missed colouring does not strike through an upcoming run',
    (t) async {
      await _settleClock(t);
      late String future;
      await _pump(
        t,
        () {
          future = _future(20);
          return _schedule([
            {'t': future, 'seen': null},
          ]);
        },
        history: (uri) async {
          final date = uri.pathSegments.last.substring(0, 10);
          return http.Response(
            jsonEncode(_historyDay(date, future)),
            200,
            headers: {'content-type': 'application/json'},
          );
        },
      );
      await _waitFor(t, find.textContaining('Συχνά δεν περνάει'));
      final run = t.widget<Text>(find.text(gtfsClock(future)).first);
      expect(run.style!.color, Tones.light.late);
      expect(run.style!.decoration, isNull);
    },
  );
}
