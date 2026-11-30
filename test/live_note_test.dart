// Web v0.2.37 (eaf2538): the green dot and «Live» are gone; «τελ. ενημέρωση: HH:MM:SS» shows once a fetch worked.
import 'dart:io';

import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<LiveHub> _pump(WidgetTester t, Locale locale) async {
  debugLocale = locale;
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
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: const Scaffold(body: LiveNote()),
    ),
  ));
  return live;
}

void main() {
  tearDown(() => debugLocale = null);

  testWidgets('plain «τελ. ενημέρωση: HH:MM:SS», no dot, nothing before the first fetch', (t) async {
    final live = await _pump(t, greek);
    expect(find.byType(Text), findsNothing);
    expect(find.byType(Dot), findsNothing);
    live.markOk();
    await t.pump();
    expect(find.textContaining(RegExp(r'^τελ\. ενημέρωση: \d\d:\d\d:\d\d$')), findsOneWidget);
    expect(find.byType(Dot), findsNothing);
  });

  testWidgets('in English: «last update: HH:MM:SS»', (t) async {
    final live = await _pump(t, english);
    live.markOk();
    await t.pump();
    expect(find.textContaining(RegExp(r'^last update: \d\d:\d\d:\d\d$')), findsOneWidget);
  });
}
