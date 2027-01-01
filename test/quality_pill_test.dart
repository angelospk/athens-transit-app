// The line card's quality pill (web QualityPill.svelte): «Χθες · αναμονή ~7′ (κανονικά ~4½′)»; a tap opens the day's
// detail and the last 7 days under it, fetched only then.
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/quality_pill.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> settle(WidgetTester t, bool Function() done) async {
  for (var i = 0; i < 200 && !done(); i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await t.pump();
  }
}

const _headers = {'content-type': 'application/json; charset=utf-8'};
final _dayRe = RegExp(r'/days/(\d{4}-\d{2}-\d{2})\.json$');
final _asked = <String>[];

Map<String, dynamic> _hw(
  String line,
  int dir,
  double cv,
  double wait,
  double mean,
) => {
  'line': line,
  'dir': dir,
  'n': 90,
  'mean_headway_s': mean,
  'median_headway_s': 450,
  'cv_h': cv,
  'wait_min': wait,
  'ewt_min': 1,
  'off_headway_share': 0.2,
  'los': 'D',
};

Future<void> _pump(
  WidgetTester t, {
  String? headsign,
  String line = '040',
  Locale locale = greek,
}) async {
  debugLocale = locale;
  _asked.clear();
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final client = MockClient((r) async {
    final m = _dayRe.firstMatch(r.url.path);
    if (m != null) {
      _asked.add(m[1]!);
      return http.Response(
        jsonEncode({
          'version': 1,
          'date': m[1],
          'headways': {
            'from_h': 7,
            'to_h': 21,
            'by_line': [_hw('040', 0, 0.75, 7.0, 540)],
          },
          'origin_otp': {
            'early_s': 60,
            'late_s': 300,
            'by_line': [
              {
                'line': '601',
                'runs': 22,
                'measured': 20,
                'on_time': 15,
                'early': 2,
                'late': 3,
                'share': 0.75,
              },
            ],
          },
        }),
        200,
        headers: _headers,
      );
    }
    if (r.url.path.endsWith('/schedule')) {
      return http.Response(
        jsonEncode({
          'directions': [
            {
              'direction': 0,
              'headsign': 'ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ',
              'departures': [],
            },
            {
              'direction': 1,
              'headsign': 'ΣΥΝΤΑΓΜΑ - ΠΕΙΡΑΙΑΣ',
              'departures': [],
            },
          ],
        }),
        200,
        headers: _headers,
      );
    }
    return http.Response('', 404);
  });
  final api = Api(
    client: client,
    cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
  );
  await t.pumpWidget(
    Deps(
      store: AppStore(prefs),
      live: LiveHub(api),
      api: api,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: SingleChildScrollView(
            child: QualityPill(line: line, headsign: headsign),
          ),
        ),
      ),
    ),
  );
}

void main() {
  tearDown(() => debugLocale = null);

  const pill = 'Χθες · αναμονή ~7′ (κανονικά ~4½′)';
  const disclosure = 'Ποιότητα γραμμής';

  testWidgets(
    'closed by default: «Ποιότητα γραμμής» only; no Χθες/Προχθές or 7-day files yet',
    (t) async {
      await _pump(t, headsign: 'ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ');
      await settle(t, () => _asked.isNotEmpty);
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text(disclosure), findsOneWidget);
      expect(find.textContaining('Χθες'), findsNothing);
      expect(find.textContaining('Προχθές'), findsNothing);
      expect(find.text('Στατιστικά'), findsNothing);
      expect(find.textContaining('τελευταίες 7 μέρες'), findsNothing);
      expect(
        _asked.length,
        lessThanOrEqualTo(2),
      ); // yesterday, maybe the day before
    },
  );

  testWidgets(
    'expanding reveals summary, stats button, and 7-day wait chart; collapsing hides them',
    (t) async {
      await _pump(t, headsign: 'ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ');
      await settle(t, () => _asked.isNotEmpty);
      await t.pump(const Duration(milliseconds: 100));
      await t.tap(find.byKey(const ValueKey('qualityDisclosure')));
      await t.pump();
      await settle(
        t,
        () =>
            find.text(pill, findRichText: true).evaluate().isNotEmpty &&
            find.textContaining('διελεύσεις').evaluate().isNotEmpty &&
            _asked.toSet().length >= 7,
      );
      expect(find.text(pill, findRichText: true), findsOneWidget);
      expect(find.text('Στατιστικά'), findsOneWidget);
      expect(
        find.text('Μέση αναμονή στη στάση, τελευταίες 7 μέρες'),
        findsOneWidget,
      );
      expect(_asked.toSet().length, greaterThanOrEqualTo(7));
      expect(
        find.textContaining(
          'Χθες: 91 διελεύσεις 07–21, κάθε ~9′ κατά μέσο όρο· 2 στις 10 ήρθαν μαζί με άλλο ή μετά από μεγάλο κενό.',
        ),
        findsOneWidget,
      );
      expect(find.byType(CustomPaint), findsWidgets);
      // Unlit meter bars use t.outline: visually distinct from colored lit bars while meeting WCAG 2.2 SC 1.4.11 (>= 3.0:1).
      final bars = t
          .widgetList<Container>(find.byType(Container))
          .where(
            (c) =>
                c.constraints?.maxWidth == 4 && c.decoration is BoxDecoration,
          )
          .map((c) => (c.decoration! as BoxDecoration).color!)
          .toList();
      expect(bars, hasLength(3));
      expect(bars, contains(Tones.light.outline));
      await t.tap(find.byKey(const ValueKey('qualityDisclosure')));
      await t.pumpAndSettle();
      expect(
        find.text('Μέση αναμονή στη στάση, τελευταίες 7 μέρες'),
        findsNothing,
      );
      expect(find.textContaining('Χθες'), findsNothing);
      expect(find.text('Στατιστικά'), findsNothing);
    },
  );

  testWidgets(
    'a sparse line: expanding reveals the on-time split and 7-day share',
    (t) async {
      await _pump(t, line: '601');
      const otp = 'Χθες · 8 στα 10 δρομολόγια στην ώρα';
      await settle(t, () => _asked.isNotEmpty);
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text(otp, findRichText: true), findsNothing);
      await t.tap(find.byKey(const ValueKey('qualityDisclosure')));
      await t.pump();
      await settle(
        t,
        () =>
            _asked.toSet().length >= 7 &&
            find.text(otp, findRichText: true).evaluate().isNotEmpty,
      );
      expect(
        find.text('Χθες, αναχώρηση από την αφετηρία (20 δρομολόγια)'),
        findsOneWidget,
      );
      expect(find.text('νωρίτερα 2'), findsOneWidget);
      expect(find.text('στην ώρα 15'), findsOneWidget);
      expect(find.text('πιο αργά 3'), findsOneWidget);
      expect(find.text('Στην ώρα, τελευταίες 7 μέρες'), findsOneWidget);
      expect(
        find.textContaining(
          '«Στην ώρα»: από 1′ νωρίτερα έως 5′ αργότερα από το πρόγραμμα.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('in English, with no Greek in the detail', (t) async {
    await _pump(t, headsign: 'ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ', locale: english);
    const en = 'Yesterday · wait ~7′ (usually ~4½′)';
    await settle(t, () => _asked.isNotEmpty);
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Line quality'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('qualityDisclosure')));
    await t.pump();
    await settle(
      t,
      () =>
          find.text(en, findRichText: true).evaluate().isNotEmpty &&
          find.textContaining('passes').evaluate().isNotEmpty,
    );
    expect(find.text('Average wait at the stop, last 7 days'), findsOneWidget);
    expect(
      find.textContaining('Yesterday: 91 passes 07–21, every ~9′ on average'),
      findsOneWidget,
    );
  });
}
