import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/go_home_card.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/stop_arrival_summary.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_cache.dart';

const _stops = {
  'here': StopInfo(name: 'STOP', lat: 38, lon: 23.7),
  'across': StopInfo(name: 'STOP', lat: 38.0003, lon: 23.7),
  'start': StopInfo(name: 'START', lat: 37.984, lon: 23.7),
  'end': StopInfo(name: 'END', lat: 38.01, lon: 23.7),
};

void main() {
  const fix = 10000;
  late int now;
  late Api api;
  late AppStore store;
  late LiveHub hub;
  setUp(() async {
    now = fix + 60;
    api = Api(
      cache: MemoryCache(),
      client: MockClient((r) async => http.Response('{}', 404)),
    );
    hub = LiveHub(api, clockMs: () => now * 1000);
    hub.statics['054'] = LineStatic(
      id: '054',
      variants: const {
        'out': Variant(
          headsign: 'START - END',
          direction: 0,
          shape: [(37.984, 23.7), (38.01, 23.7)],
          stops: ['start', 'here', 'end'],
        ),
        'back': Variant(
          headsign: 'END - START',
          direction: 1,
          shape: [(38.01, 23.7), (37.984, 23.7)],
          stops: ['end', 'across', 'start'],
        ),
      },
      stops: _stops,
    );
    hub.lives['054'] = const LineLive(
      line: '054',
      updatedAt: fix,
      nextUpdateAt: fix + 120,
      vehicles: [
        Vehicle(
          id: 'bus',
          lat: 37.984,
          lon: 23.7,
          positionAt: fix,
          variant: 'out',
          nextStopId: 'here',
          alongM: 0,
        ),
        Vehicle(
          id: 'opposite',
          lat: 38.01,
          lon: 23.7,
          positionAt: fix,
          variant: 'back',
          nextStopId: 'across',
          alongM: 0,
        ),
      ],
    );
    SharedPreferences.setMockInitialValues({});
    store = AppStore(await SharedPreferences.getInstance());
  });

  Future<void> show(WidgetTester t, Widget child) async {
    await t.pumpWidget(
      Deps(
        api: api,
        live: hub,
        store: store,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(body: child),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets(
    'a saved platform shows labelled estimates and keeps quiet lines actionable',
    (t) async {
      hub.offline.add('054');
      await show(
        t,
        const StopArrivalSummary(
          name: 'STOP',
          lat: 38,
          lon: 23.7,
          lines: ['054', '911'],
          stopId: 'here',
        ),
      );
      final row = find.byType(ArrivalRow);
      expect(t.widget<ArrivalRow>(row).first.vehicleId, 'bus');
      expect(t.widget<ArrivalRow>(row).estimate, isTrue);
      expect(find.text('estimate'), findsOneWidget);
      final quiet = find.widgetWithText(LineButton, '911');
      expect(quiet, findsOneWidget);
      await t.tap(quiet);
      final sel = mapSel.value as LineSel;
      expect(sel.line, '911');
      expect(sel.stop?.stopId, 'here');
      mapSel.value = null;

      now = fix + 1801;
      await t.pump(const Duration(seconds: 30));
      await t.pumpAndSettle();
      expect(row, findsNothing);
      expect(find.text('No arrival data'), findsOneWidget);
      expect(find.widgetWithText(LineButton, '054'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      hub.dispose();
    },
  );

  testWidgets(
    'the next favourite promotes only a fresh departure within walking reach',
    (t) async {
      store.addFav(
        const FavStop(
          name: 'STOP',
          lat: 38,
          lon: 23.7,
          lines: ['054'],
          stopId: 'here',
        ),
      );

      await show(t, const SmartCard(me: (37.92, 23.7), ix: null));
      expect(find.byType(SmartShell), findsNothing);
      await show(t, const SmartCard(me: (37.993, 23.7), ix: null));
      expect(
        find.byType(SmartShell),
        findsNothing,
      ); // walk is longer than the wait

      await show(t, const SmartCard(me: (37.9995, 23.7), ix: null));
      expect(
        t.widget<SmartShell>(find.byType(SmartShell)).title,
        contains('054'),
      );
      api.net.value = false;
      await t.pumpAndSettle();
      expect(find.byType(SmartShell), findsNothing);
      await t.pumpWidget(const SizedBox());
      hub.dispose();
    },
  );
}
