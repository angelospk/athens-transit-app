// Walking directions from searched places and search results open the phone's map app.
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/names.dart' show setAccents;
import 'package:athens_transit/core/places_index.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_screen.dart' show PlacePanel;
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/search.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _channel = MethodChannel('plugins.flutter.io/url_launcher');

List<String> _captureLaunches() {
  final urls = <String>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(_channel, (call) async {
    if (call.method == 'launch') {
      urls.add((call.arguments as Map<Object?, Object?>)['url'] as String);
      return true;
    }
    return null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));
  return urls;
}

Future<Widget> _deps(Widget home, Api api) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return Deps(
    store: AppStore(prefs),
    live: LiveHub(api),
    api: api,
    child: MaterialApp(
      theme: buildTheme(Brightness.light),
      locale: greek,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(body: home),
    ),
  );
}

void main() {
  setUpAll(() {
    setAccents(
      (jsonDecode(File('assets/accents.json').readAsStringSync()) as List)
          .cast<String>(),
    );
  });
  tearDownAll(() => setAccents(null));
  tearDown(() => mapSel.value = null);

  testWidgets('the place card opens walking directions in the map app', (
    t,
  ) async {
    final urls = _captureLaunches();
    final api = Api(
      client: MockClient((_) async => throw const SocketException('offline')),
      cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
    );
    await t.pumpWidget(
      await _deps(
        SizedBox(
          width: 360,
          child: PlacePanel(
            name: 'Πλατεία',
            at: (37.98, 23.73),
            me: null,
            ix: null,
            stations: const [],
            corridorNames: const {},
            scroll: ScrollController(),
          ),
        ),
        api,
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('placeWalkMaps')), findsOneWidget);
    await t.ensureVisible(find.byKey(const ValueKey('placeWalkMaps')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('placeWalkMaps')));
    await t.pumpAndSettle();
    expect(urls, [
      'https://www.google.com/maps/dir/?api=1&destination=37.98,23.73&travelmode=walking&dir_action=navigate',
    ]);
  });

  testWidgets(
    'a place search result offers walking directions in the map app',
    (t) async {
      final urls = _captureLaunches();
      final api = Api(
        client: MockClient((r) async {
          if (r.url.path.endsWith('lines.json')) {
            return http.Response('{"lines": []}', 200);
          }
          if (r.url.host == 'geocode.haroldpoi.dev') {
            return http.Response.bytes(
              utf8.encode(
                jsonEncode({
                  'features': [
                    {
                      'properties': {'name': 'Κτίριο Δοκιμής', 'city': 'Αθήνα'},
                      'geometry': {
                        'coordinates': [23.7413, 37.9775],
                      },
                    },
                  ],
                }),
              ),
              200,
            );
          }
          return http.Response('', 404);
        }),
        cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
      );
      await t.runAsync(loadPlacesIndex);
      await t.pumpWidget(
        await _deps(
          const SafeArea(child: Column(children: [SearchField(ix: null)])),
          api,
        ),
      );
      await t.enterText(find.byType(TextField), 'Κτίριο Δοκιμ');
      await t.pump(const Duration(milliseconds: 150));
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pump();
      expect(find.byIcon(Icons.directions_walk), findsOneWidget);
      await t.tap(find.byIcon(Icons.directions_walk));
      await t.pumpAndSettle();
      expect(urls, [
        'https://www.google.com/maps/dir/?api=1&destination=37.9775,23.7413&travelmode=walking&dir_action=navigate',
      ]);
    },
  );
}
