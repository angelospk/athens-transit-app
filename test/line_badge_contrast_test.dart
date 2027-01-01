// Feed line text_color on LineBadge: as the web's lineColors.ts badgeTextColor (app#167).
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Api _api(List<Map<String, String>> lines) => Api(
  client: MockClient(
    (_) async => http.Response(
      jsonEncode({'lines': lines}),
      200,
      headers: {'content-type': 'application/json'},
    ),
  ),
  cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
);

void main() {
  tearDown(() => operatorColors.value = const {});

  test(
    'loadLineColors keeps readable feed text and falls back to black or white',
    () async {
      await loadLineColors(
        _api([
          {'id': 'gray', 'color': '#787878', 'text_color': '#ffffff'},
          {'id': 'orange', 'color': '#ff9800', 'text_color': '#ffffff'},
          {'id': 'readable', 'color': '#ffdd00', 'text_color': '#1a237e'},
          {'id': 'dark', 'color': '#1a237e', 'text_color': '#ffffff'},
          {'id': 'invalid', 'color': '#ffdd00', 'text_color': 'navy'},
        ]),
      );
      final colors = operatorColors.value;
      expect(colors['gray']!.fg, Colors.black);
      expect(colors['orange']!.fg, Colors.black);
      expect(colors['readable']!.fg, const Color(0xFF1A237E));
      expect(colors['dark']!.fg, Colors.white);
      expect(colors['invalid']!.fg, Colors.black);
      for (final c in colors.values) {
        expect(
          contrastRatio(c.fg, c.bg),
          greaterThanOrEqualTo(4.5),
          reason: '${hex(c.fg)} on ${hex(c.bg)}',
        );
      }
    },
  );

  testWidgets(
    'LineBadge shows accessible black/white when the feed text fails 4.5:1',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final api = _api([
        {'id': 'gray', 'color': '#787878', 'text_color': '#ffffff'},
        {'id': 'orange', 'color': '#ff9800', 'text_color': '#ffffff'},
      ]);
      await t.runAsync(() => loadLineColors(api));
      await t.pumpWidget(
        Deps(
          store: AppStore(prefs),
          live: LiveHub(api),
          api: api,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: const Scaffold(
              body: Column(children: [LineBadge('gray'), LineBadge('orange')]),
            ),
          ),
        ),
      );
      for (final line in ['gray', 'orange']) {
        final badge = find.ancestor(
          of: find.text(line),
          matching: find.byType(LineBadge),
        );
        final box = t.widget<Container>(
          find.descendant(of: badge, matching: find.byType(Container)),
        );
        final bg = (box.decoration! as BoxDecoration).color!;
        final fg = t.widget<Text>(find.text(line)).style!.color!;
        expect(fg, Colors.black);
        expect(contrastRatio(fg, bg), greaterThanOrEqualTo(4.5));
      }
    },
  );
}
