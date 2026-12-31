// Parity with the web stop card freshness (athens-transit-map src/lib/stops.ts, StopCard.svelte):
// one board freshness label with the update time, and aged GPS fixes show their age instead of an on-time note.
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_cache.dart';

const _nowS = 1798322400; // the fixture's updated_at

Map<String, dynamic> _fixture() =>
    jsonDecode(File('test/fixtures/stop-range-v1.json').readAsStringSync())
        as Map<String, dynamic>;

Map<String, dynamic> _only(
  String vehicle, [
  Map<String, Object?> change = const {},
]) {
  final j = _fixture();
  j['arrivals'] = [
    for (final r in j['arrivals'] as List)
      if ((r as Map)['vehicle'] == vehicle) {...r, ...change},
  ];
  return j;
}

void main() {
  tearDown(() => debugLocale = null);

  const panel = StopRef(
    name: 'ΣΤ. ΑΡΓΥΡΟΥΠΟΛΗ',
    lat: 37.90289,
    lon: 23.74566,
    lines: ['171', '124'],
    stopId: '590023',
  );

  Future<void> host(WidgetTester t, Object board) async {
    debugLocale = greek;
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final api = Api(
      client: MockClient((r) async {
        if (r.url.path.contains('/v1/stops/')) {
          return http.Response.bytes(utf8.encode(jsonEncode(board)), 200);
        }
        return http.Response('', 404);
      }),
      cache: MemoryCache(),
      clockMs: () => _nowS * 1000,
    );
    final live = LiveHub(api, clockMs: () => _nowS * 1000);
    addTearDown(live.dispose);
    await t.pumpWidget(
      Deps(
        store: AppStore(prefs),
        live: live,
        api: api,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          locale: greek,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: StopPanel(stop: panel, scroll: ScrollController()),
          ),
        ),
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
  }

  String plate(WidgetTester t) {
    final x = t.widget<Text>(
      find.descendant(of: find.byType(EtaText), matching: find.byType(Text)),
    );
    return x.data ?? x.textSpan!.toPlainText();
  }

  testWidgets('a fresh live board shows the live freshness label', (t) async {
    final j = _only('V1', {'position_at': _nowS - 20});
    j['arrivals'][0]['at_low'] = _nowS + 195;
    j['arrivals'][0]['at_high'] = _nowS + 452;
    await host(t, j);
    expect(find.text('Ζωντανά'), findsOneWidget);
  });

  testWidgets(
    'an old GPS fix shows its age, keeps the range plate and never says on time',
    (t) async {
      final j = _only('V1', {
        'position_at': _nowS - 110,
        'stops_away': null,
        'delay_s': 0,
        'at': _nowS + 300,
        'at_low': _nowS + 195,
        'at_high': _nowS + 452,
      });
      await host(t, j);
      expect(plate(t), '3–8′');
      expect(find.textContaining('Θέση πριν'), findsOneWidget);
      expect(find.text('στην ώρα του'), findsNothing);
      expect(find.text('Ζωντανά'), findsNothing);
      expect(find.text('Εκτίμηση'), findsOneWidget);
    },
  );

  testWidgets('a fresh row shows no age note and a live label', (t) async {
    final j = _only('V1', {
      'position_at': _nowS - 20,
      'stops_away': null,
      'delay_s': 0,
      'at': _nowS + 300,
      'at_low': _nowS + 195,
      'at_high': _nowS + 452,
    });
    await host(t, j);
    expect(find.textContaining('Θέση πριν'), findsNothing);
    expect(find.text('Ζωντανά'), findsOneWidget);
  });
}
