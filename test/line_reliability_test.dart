// The line card's reliability block: the backend's central file first, the day files when it cannot be read.
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/core/stats.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/line_reliability.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_cache.dart';

Map<String, dynamic> _central() =>
    jsonDecode(File('test/fixtures/reliability-v1.json').readAsStringSync())
        as Map<String, dynamic>;

// A complete day as the live Athens files are: gtfs_expired, line 040 planned from the daily timetable.
Map<String, dynamic> _day(String date, int planned, int missed) {
  final first =
      DateTime.parse('${date}T00:00:00+02:00').millisecondsSinceEpoch ~/ 1000;
  return {
    'version': 1,
    'date': date,
    'tz': 'Europe/Athens',
    'first_fix': first,
    'last_fix': first + 86399,
    'fixes': 24,
    'hours': [
      for (var h = 0; h < 24; h++)
        {'h': h, 'fixes': 1, 'vehicles': 1, 'dist_m': 1, 'time_s': 1},
    ],
    'by_line': <Object>[],
    'trips': {
      'gtfs': 'g',
      'gtfs_expired': true,
      'planned': planned,
      'run': planned - missed,
      'partial': 0,
      'missed': missed,
      'unmeasured': 0,
      'by_line': [
        {
          'line': '040',
          'planned': planned,
          'run': planned - missed,
          'partial': 0,
          'missed': missed,
          'unmeasured': 0,
          'schedule_source': 'oasa_daily',
        },
      ],
    },
  };
}

// Friday, Saturday, Monday: the parts add up to the central fixture's line 040.
final _days = {
  '2026-12-18': _day('2026-12-18', 1000, 80),
  '2026-12-19': _day('2026-12-19', 300, 31),
  '2026-12-21': _day('2026-12-21', 240, 7),
};

class _Net {
  Object? central; // null: 404
  bool days = true;
  final asked = <String>[];

  late final client = MockClient((r) async {
    final p = r.url.path;
    asked.add(p.split('/stats/v1/').last);
    http.Response json(Object body) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
    if (p.endsWith('/reliability.json')) {
      return central == null ? http.Response('', 404) : json(central!);
    }
    if (!days) return http.Response('', 500);
    if (p.endsWith('/index.json')) {
      return json({'version': 1, 'days': _days.keys.toList()});
    }
    return json(_days[p.substring(p.length - 15, p.length - 5)]!);
  });
}

void main() {
  tearDown(() => debugLocale = null);

  group('parseReliability', () {
    test('reads the version 1 file of Athens', () {
      const window = (from: '2026-11-29', to: '2026-12-26', usedDays: 24);
      final f = parseReliability(_central());
      expect(f['040'], (
        weekday: (missed: 87, measured: 1240),
        weekend: (missed: 31, measured: 300),
        window: window,
      ));
      expect(f['608']!.weekend, isNull);
      expect((f['909']!.weekday, f['909']!.weekend), (null, null));
      expect(f['999'], isNull);
    });

    test('refuses another version or city, and a broken file', () {
      final broken = <Object?>[
        null,
        const <Object>[],
        _central()..['version'] = 2,
        _central()..['city'] = 'thessaloniki',
        _central()..['window'] = null,
        _central()..['lines'] = null,
        _central()..['lines'] = [null],
        for (final part in <Object>[
          'x',
          {'missed': 0, 'measured': 0},
          {'missed': 5, 'measured': 4},
          {'missed': -1, 'measured': 4},
          {'missed': 1.5, 'measured': 4},
        ])
          _central()
            ..['lines'] = [
              {'line': '040', 'weekday': part, 'weekend': null},
            ],
      ];
      for (final b in broken) {
        expect(() => parseReliability(b), throwsFormatException, reason: '$b');
      }
    });
  });

  test(
    'Api.reliability keeps the file for an hour, and never a failure',
    () async {
      var now = 0;
      final net = _Net();
      final api = Api(
        client: net.client,
        cache: MemoryCache(),
        clockMs: () => now,
      );
      await expectLater(api.reliability(), throwsA(isA<ApiError>()));
      net.central = _central();
      await api.reliability();
      now = 3599 * 1000;
      await api.reliability();
      expect(net.asked, hasLength(2));
      now = 3600 * 1000;
      await api.reliability();
      expect(net.asked, hasLength(3));
    },
  );

  group('LineReliability', () {
    Future<void> pump(
      WidgetTester t,
      _Net net, {
      String line = '040',
      City city = City.athens,
      Locale locale = greek,
      Api? api,
    }) async {
      debugLocale = locale;
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      api ??= Api(client: net.client, cache: MemoryCache(), city: city);
      final live = LiveHub(api);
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
            home: Scaffold(
              body: Column(children: [LineReliability(line: line)]),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
    }

    List<String> texts(WidgetTester t) => [
      for (final x in t.widgetList<Text>(
        find.descendant(
          of: find.byType(LineReliability),
          matching: find.byType(Text),
        ),
      ))
        x.data ?? x.textSpan!.toPlainText(),
    ];

    const figures =
        'Δεν φάνηκαν καθημερινές 7% (87/1240) · Σαββατοκύριακα 10% (31/300)';

    testWidgets('shows the central figures and asks for no day file', (
      t,
    ) async {
      final net = _Net()..central = _central();
      await pump(t, net);
      expect(texts(t), [
        figures,
        '29/11–26/12 · 24 πλήρεις μέρες. Μπορεί να έλειπε μόνο το GPS.',
      ]);
      expect(net.asked, ['reliability.json']);
    });

    testWidgets('in English', (t) async {
      await pump(t, _Net()..central = _central(), locale: const Locale('en'));
      expect(texts(t), [
        'Not seen weekdays 7% (87/1240) · weekends 10% (31/300)',
        '29/11–26/12 · 24 full days. It may only have been missing GPS.',
      ]);
    });

    testWidgets('one part null shows the other; another line replaces it', (
      t,
    ) async {
      final net = _Net()..central = _central();
      final api = Api(client: net.client, cache: MemoryCache());
      await pump(t, net, line: '608', api: api);
      expect(texts(t).first, 'Δεν φάνηκαν καθημερινές 5% (45/900)');
      await pump(t, net, api: api);
      expect(texts(t).first, figures);
    });

    testWidgets('both parts null, or a line not in the file, shows nothing', (
      t,
    ) async {
      for (final line in ['909', '999']) {
        final net = _Net()..central = _central();
        await pump(t, net, line: line);
        expect(texts(t), isEmpty, reason: line);
        expect(net.asked, ['reliability.json']);
      }
    });

    testWidgets('another city shows nothing and asks nothing', (t) async {
      final net = _Net()..central = _central();
      await pump(t, net, city: City.thessaloniki);
      expect(texts(t), isEmpty);
      expect(net.asked, isEmpty);
    });

    testWidgets(
      'counts the same figures from the day files when the central file is missing or unknown',
      (t) async {
        for (final central in [null, _central()..['version'] = 2]) {
          await pump(t, _Net()..central = central);
          expect(texts(t), [
            figures,
            '18/12–21/12 · 3 πλήρεις μέρες. Μπορεί να έλειπε μόνο το GPS.',
          ]);
        }
      },
    );

    testWidgets('says so when neither can be read', (t) async {
      await pump(t, _Net()..days = false);
      expect(texts(t), ['Η αξιοπιστία δεν είναι διαθέσιμη τώρα.']);
    });

    testWidgets('fits a 360 px phone at text scale 1.3', (t) async {
      t.view.physicalSize = const Size(360, 800);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(t, _Net()..central = _central());
      expect(t.takeException(), isNull);
      expect(texts(t).first, figures);
      expect(
        t.getSize(find.byType(LineReliability)).width,
        lessThanOrEqualTo(360),
      );
    });
  });
}
