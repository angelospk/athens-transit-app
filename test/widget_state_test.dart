// «Η στάση μου» home-screen widget: who owns it, and that its writes never interleave (review round 1).
import 'dart:io';

import 'package:athens_transit/background/widget.dart';
import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/settings_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/welcome.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The `home_widget` channel as an in-memory map. [delay] makes every call slow, so calls can overlap.
Map<String, Object?> _mockWidget({Map<String, Object?> saved = const {}, Duration delay = Duration.zero, List<String>? log}) {
  final data = {...saved};
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('home_widget'),
      (c) async {
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    final a = c.arguments;
    switch (c.method) {
      case 'getWidgetData':
        return data[(a as Map)['id']];
      case 'saveWidgetData':
        final m = a as Map;
        log?.add('save ${m['id']}');
        if (m['data'] == null) {
          data.remove(m['id']);
        } else {
          data[m['id'] as String] = m['data'];
        }
        return true;
      default:
        return true;
    }
  });
  return data;
}

Future<AppStore> _store({bool fav = false}) async {
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(await SharedPreferences.getInstance());
  if (fav) store.addFav(const FavStop(name: 'ΣΤΑΣΗ', lat: 37.97, lon: 23.73));
  return store;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  group('a widget saved before w_city existed', () {
    test('another city without stops clears the old stop', () async {
      final data = _mockWidget(saved: {'w_title': 'Στάση του Αθηνα'});
      final store = await _store()..setCity(City.thessaloniki);
      await pushWidget(store, LiveHub(Api()), force: true);
      expect(data['w_title'], isNull);
    });

    test('Athens without stops still takes it away', () async {
      final data = _mockWidget(saved: {'w_title': 'Στάση του Αθηνα'});
      final store = await _store();
      await pushWidget(store, LiveHub(Api()), force: true);
      expect(data.containsKey('w_title'), isFalse);
    });
  });

  group('pushWidget keeps one city and one write order', () {
    test('a city switch while a push runs does not tag the stop with the new city', () async {
      final data = _mockWidget(delay: const Duration(milliseconds: 5));
      final store = await _store(fav: true);
      final push = pushWidget(store, LiveHub(Api()), force: true);
      store.setCity(City.thessaloniki); // the push has not written yet
      await push;
      expect(data['w_title'], isNull);
      expect(data['w_city'], isNull);
    });

    test('a push is rejected after the selected stop lines change', () async {
      final data = _mockWidget();
      final store = await _store(fav: true);
      final push = pushWidget(store, LiveHub(Api()), force: true);
      store.updateFav(const FavStop(name: 'ΣΤΑΣΗ', lat: 37.97, lon: 23.73, lines: ['040']));
      await push;
      expect(data['w_title'], isNull);
    });

    test('two pushes never interleave their writes', () async {
      final log = <String>[];
      _mockWidget(delay: const Duration(milliseconds: 2), log: log);
      final store = await _store(fav: true);
      final live = LiveHub(Api());
      await Future.wait([pushWidget(store, live, force: true), pushWidget(store, live, force: true)]);
      const one = ['save w_title', 'save w_sub', 'save w_rows', 'save w_at', 'save w_city'];
      expect(log, [...one, ...one], reason: log.join(', '));
    });
  });

  group('delete all clears the home-screen widgets, whatever city owns them', () {
    const mine = {
      'w_title': 'Στάση Πάτρας',
      'w_sub': 'Σπίτι',
      'w_rows': '[]',
      'w_at': 1,
      'w_city': 'patras',
      'h_from': 'ΣΤΑΣΗ',
      'h_at': 1,
      'h_rows': '[]',
    };

    test('clearAllWidgets takes both widgets\' data away, also another city\'s stop', () async {
      final data = _mockWidget(saved: mine);
      await clearAllWidgets();
      expect(data, isEmpty);
    });

    test('h_at goes with the other h_* keys', () async {
      final data = _mockWidget(saved: mine);
      await clearAllWidgets();
      expect(data.containsKey('h_at'), isFalse);
      expect(data.keys.where((k) => k.startsWith('h_')), isEmpty);
    });

    test('a stop push built before the delete writes nothing after it', () async {
      final data = _mockWidget(delay: const Duration(milliseconds: 5), saved: mine);
      final store = await _store(fav: true);
      final push = pushWidget(store, LiveHub(Api()), force: true);
      final clear = clearAllWidgets();
      await Future.wait([push, clear]);
      expect(data, isEmpty, reason: data.toString());
    });

    test('a home push built before the delete writes nothing after it', () async {
      final data = _mockWidget(delay: const Duration(milliseconds: 5), saved: mine);
      final store = await _store();
      final push = pushHomeWidget(
        store,
        [(line: '040', stop: 'ΣΤΑΣΗ', atS: 100, at: DateTime.utc(2026, 12, 4, 20))],
        from: 'ΣΤΑΣΗ',
      );
      final clear = clearAllWidgets();
      await Future.wait([push, clear]);
      expect(data, isEmpty, reason: data.toString());
    });

    test('a go-home card that asked before the delete cannot push its answer after it', () async {
      final data = _mockWidget(saved: mine);
      final store = await _store();
      final asked = widgetGeneration; // the card takes it when it starts to ask (timetables, statics)
      await clearAllWidgets();
      await pushHomeWidget(
        store,
        [(line: '040', stop: 'ΣΤΑΣΗ', atS: 100, at: DateTime.utc(2026, 12, 4, 20))],
        from: 'ΣΤΑΣΗ',
        gen: asked, // the answer arrives after the delete
      );
      expect(data, isEmpty, reason: data.toString());
    });

    test('a push after the delete writes again', () async {
      final data = _mockWidget(saved: mine);
      final store = await _store(fav: true);
      await clearAllWidgets();
      await pushWidget(store, LiveHub(Api()), force: true);
      expect(data['w_title'], 'Σταση');
    });

    testWidgets('«Διαγραφή όλων» in Athens clears the stop a Patras session left', (t) async {
      final data = _mockWidget(saved: mine);
      SharedPreferences.setMockInitialValues({});
      final store = AppStore(await SharedPreferences.getInstance());
      final api = Api(cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
      showWelcome.value = false;
      await t.pumpWidget(Deps(
        store: store,
        live: LiveHub(api),
        api: api,
        child: MaterialApp(navigatorKey: navKey, theme: buildTheme(Brightness.light), home: const Scaffold(body: SettingsScreen())),
      ));
      final del = find.text('Διαγραφή όλων των δεδομένων');
      await t.scrollUntilVisible(del, 200);
      await t.ensureVisible(del); // built in the cache extent is not yet on screen
      await t.pumpAndSettle();
      await t.tap(del);
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Διαγραφή'));
      for (var i = 0; i < 100 && !showWelcome.value; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await t.pump();
      }
      expect(showWelcome.value, isTrue);
      expect(data, isEmpty);
      debugDefaultTargetPlatformOverride = null; // testWidgets checks the debug variables before tearDown
    });
  });
}
