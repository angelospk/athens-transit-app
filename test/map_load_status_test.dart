// The map's initial vehicle load uses only the existing bottom bar text: no spinner or other effect.
// Loading waits 400 ms, success ends it for the session, failure has a retry action, and the
// existing connection bar keeps precedence over it.
import 'dart:io';

import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/main.dart';
import 'package:athens_transit/ui/map_load_status.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Api> _pumpBar(WidgetTester t, {Locale locale = greek}) async {
  SharedPreferences.setMockInitialValues({});
  final api = Api(
    client: MockClient((_) async => http.Response('{}', 404)),
    cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
  );
  await t.pumpWidget(
    Deps(
      store: AppStore(await SharedPreferences.getInstance()),
      live: LiveHub(api),
      api: api,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (c, child) => NetBar(child: child!),
        home: const Scaffold(body: Text('app')),
      ),
    ),
  );
  await t.pump();
  return api;
}

void main() {
  setUp(mapLoadStatus.reset);
  tearDown(mapLoadStatus.reset);

  testWidgets(
    'loading appears only after 400 ms, hides on success and never returns',
    (t) async {
      await _pumpBar(t);
      expect(find.text('Φορτώνουμε τα οχήματα…'), findsNothing);

      mapLoadStatus.start();
      await t.pump(const Duration(milliseconds: 399));
      expect(find.text('Φορτώνουμε τα οχήματα…'), findsNothing);
      await t.pump(const Duration(milliseconds: 1));
      expect(find.text('Φορτώνουμε τα οχήματα…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);

      mapLoadStatus.succeed();
      await t.pump();
      expect(find.text('Φορτώνουμε τα οχήματα…'), findsNothing);
      mapLoadStatus
          .start(); // a later refresh must not bring the loading bar back
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Φορτώνουμε τα οχήματα…'), findsNothing);
    },
  );

  testWidgets('a fast success never shows the loading text', (t) async {
    await _pumpBar(t);
    mapLoadStatus.start();
    mapLoadStatus.succeed();
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Φορτώνουμε τα οχήματα…'), findsNothing);
  });

  testWidgets(
    'failure shows the retry bar; retry returns to loading and can succeed',
    (t) async {
      await _pumpBar(t);
      var retries = 0;
      mapLoadStatus.onRetry = () => retries++;

      mapLoadStatus.start();
      mapLoadStatus.fail();
      await t.pumpAndSettle();
      expect(find.text('Δεν φορτώθηκαν τα οχήματα ·'), findsOneWidget);
      expect(find.text('Ξανά'), findsOneWidget);
      expect(find.text('Φορτώνουμε τα οχήματα…'), findsNothing);

      await t.tap(find.byKey(const ValueKey('mapLoadRetry')));
      expect(retries, 1);

      mapLoadStatus.start();
      await t.pump();
      expect(find.text('Δεν φορτώθηκαν τα οχήματα ·'), findsNothing);
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('Φορτώνουμε τα οχήματα…'), findsOneWidget);
      mapLoadStatus.succeed();
      await t.pump();
      expect(find.text('Φορτώνουμε τα οχήματα…'), findsNothing);
    },
  );

  testWidgets('existing offline state keeps precedence over the load bar', (
    t,
  ) async {
    final api = await _pumpBar(t);
    mapLoadStatus.start();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Φορτώνουμε τα οχήματα…'), findsOneWidget);

    api.net.value = false;
    await t.pump();
    expect(find.textContaining('Χωρίς δίκτυο'), findsOneWidget);
    expect(find.text('Φορτώνουμε τα οχήματα…'), findsNothing);

    mapLoadStatus.fail();
    await t.pump();
    expect(find.textContaining('Χωρίς δίκτυο'), findsOneWidget);
    expect(find.textContaining('Δεν φορτώθηκαν τα οχήματα'), findsNothing);

    api.net.value = true;
    await t.pump();
    expect(find.text('Συνδέθηκε · ενημέρωση…'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
    expect(find.text('Ξανά'), findsOneWidget);
  });

  testWidgets('the bar is translated in English', (t) async {
    await _pumpBar(t, locale: english);
    mapLoadStatus.start();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Loading vehicles…'), findsOneWidget);
    mapLoadStatus.fail();
    await t.pump();
    expect(find.text('Couldn’t load vehicles ·'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets(
    'city layer off or timetable-only: nothing shows, a late failure too',
    (t) async {
      await _pumpBar(t);
      mapLoadStatus.start();
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('Φορτώνουμε τα οχήματα…'), findsOneWidget);

      mapLoadStatus.eligible = false;
      await t.pumpAndSettle();
      expect(find.text('Φορτώνουμε τα οχήματα…'), findsNothing);
      mapLoadStatus.fail(); // the request that was already on its way
      mapLoadStatus.start();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Φορτώνουμε τα οχήματα…'), findsNothing);
      expect(find.textContaining('Δεν φορτώθηκαν'), findsNothing);

      // Back on before any load succeeded: the next attempt shows it again.
      mapLoadStatus.eligible = true;
      mapLoadStatus.start();
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('Φορτώνουμε τα οχήματα…'), findsOneWidget);
      mapLoadStatus.succeed();
      await t.pumpAndSettle();
    },
  );

  testWidgets('after a success, the layer off and on never shows it again', (
    t,
  ) async {
    await _pumpBar(t);
    mapLoadStatus.start();
    mapLoadStatus.succeed();
    mapLoadStatus.eligible = false;
    mapLoadStatus.eligible = true;
    mapLoadStatus.start();
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Φορτώνουμε τα οχήματα…'), findsNothing);
  });

  testWidgets('reset clears a visible bar', (t) async {
    await _pumpBar(t);
    mapLoadStatus.start();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Φορτώνουμε τα οχήματα…'), findsOneWidget);
    mapLoadStatus.reset();
    await t.pump();
    expect(find.text('Φορτώνουμε τα οχήματα…'), findsNothing);
  });
}
