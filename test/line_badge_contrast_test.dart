// Web->App parity (app#167): a line badge keeps the feed's `text_color` only when it reaches
// 4.5:1 against the line colour; otherwise it picks pure black or white, whichever contrasts more.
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

Api _apiWithLines(List<Map<String, String>> lines) => Api(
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
  late AppStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = AppStore(await SharedPreferences.getInstance());
    operatorColors.value = const {};
  });
  tearDown(() => operatorColors.value = const {});

  test('loadLineColors keeps a readable feed text color and picks black or white when it fails 4.5:1', () async {
    final api = _apiWithLines([
      {'id': '17', 'color': '#ff9800', 'text_color': '#ffffff'},
      {'id': '23', 'color': '#787878', 'text_color': '#ffffff'},
      {'id': '20', 'color': '#4caf50', 'text_color': '#ffffff'},
      {'id': '07', 'color': '#2196f3', 'text_color': '#ffffff'},
      {'id': 'readable', 'color': '#ffdd00', 'text_color': '#1a237e'},
      {'id': 'dark-bad', 'color': '#1a237e', 'text_color': '#000000'},
    ]);
    await loadLineColors(api);

    final colors = operatorColors.value;
    expect(colors['17']!.bg, const Color(0xFFFF9800));
    expect(colors['17']!.fg, Colors.black);
    expect(colors['23']!.fg, Colors.black);
    expect(colors['20']!.fg, Colors.black);
    expect(colors['07']!.fg, Colors.black);
    expect(colors['readable']!.fg, const Color(0xFF1A237E));
    expect(colors['dark-bad']!.fg, Colors.white);
    for (final entry in colors.entries) {
      expect(
        contrastRatio(entry.value.fg, entry.value.bg),
        greaterThanOrEqualTo(4.5),
        reason: entry.key,
      );
    }
  });

  testWidgets(
    'LineBadge renders the fallback foreground loaded from the feed',
    (tester) async {
      final api = _apiWithLines([
        {'id': '17', 'color': '#ff9800', 'text_color': '#ffffff'},
      ]);
      await tester.runAsync(() => loadLineColors(api));
      await tester.pumpWidget(
        Deps(
          store: store,
          live: LiveHub(api),
          api: api,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: const Scaffold(body: LineBadge('17')),
          ),
        ),
      );
      final container = tester.widget<Container>(
        find.descendant(
          of: find.byType(LineBadge),
          matching: find.byType(Container),
        ),
      );
      final bg = (container.decoration! as BoxDecoration).color!;
      final fg = tester.widget<Text>(find.text('17')).style!.color!;
      expect(fg, Colors.black);
      expect(contrastRatio(fg, bg), greaterThanOrEqualTo(4.5));
    },
  );
}
