// The line card's header at phone width: the chip keeps its size, the name wraps to two lines at most.
import 'dart:convert';
import 'dart:io';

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

const _long = 'ΕΛ.ΜΕ.ΠΑ. (ΕΛΛΗΝΙΚΟ ΜΕΣΟΓΕΙΑΚΟ ΠΑΝΕΠΙΣΤΗΜΙΟ)';

String _answer(http.Request r) {
  if (r.url.host == 'transit.haroldpoi.dev')
    return File('test/fixtures/line-040.json').readAsStringSync();
  if (r.url.path.endsWith('/lines.json')) {
    return jsonEncode({
      'lines': [
        {
          'id': '040',
          'name': _long,
          'name_en': _long,
          'color': '#153ce0',
          'text_color': '#ffffff',
          'kind': 'bus',
        },
      ],
    });
  }
  return File('test/fixtures/lines-040.json').readAsStringSync();
}

void main() {
  tearDown(() {
    mapSel.value = null;
    debugLocale = null;
  });

  testWidgets(
    'long line name at 360 px: no overflow, chip whole, name on two lines at most',
    (t) async {
      debugLocale = greek;
      t.view.physicalSize = const Size(360 * 3, 800 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final client = MockClient(
        (r) async => http.Response(
          _answer(r),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );
      final api = Api(
        client: client,
        cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
      );
      mapSel.value = const LineSel('040');
      await t.pumpWidget(
        Deps(
          store: AppStore(prefs),
          live: LiveHub(api),
          api: api,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            locale: greek,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Scaffold(
              body: LinePanel(line: '040', scroll: ScrollController()),
            ),
          ),
        ),
      );
      for (
        var i = 0;
        i < 100 && find.textContaining('Ελ.Με.Πα').evaluate().isEmpty;
        i++
      ) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await t.pump();
      }
      expect(t.takeException(), isNull);
      final name = find.byWidgetPredicate(
        (w) => w is Text && (w.data ?? '').toLowerCase().contains('ελ.με.πα'),
      );
      expect(name, findsOneWidget);
      final box = t.getSize(name);
      final style = t.widget<Text>(name).style!;
      expect(
        box.height,
        lessThanOrEqualTo(style.fontSize! * 1.6 + 1),
      ); // single compact header row
      final badge = t.getSize(find.byType(LineBadge));
      expect(badge.width, greaterThanOrEqualTo(44));
      // The name still has room for more than a sliver even beside back, badge, star and close.
      expect(box.width, greaterThan(100));
      expect(find.byKey(const ValueKey('lineFitRoute')), findsNothing);
      // BackSel is compact icon-only with the back label in its tooltip.
      expect(find.byTooltip('Κοντά σου'), findsOneWidget);
      expect(find.text('Κοντά σου'), findsNothing);
    },
  );
}
