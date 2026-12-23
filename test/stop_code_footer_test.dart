import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/stop_arrival_summary.dart' show StopCode;
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _stop = StopRef(name: 'Δημαρχείο', lat: 38, lon: 23.7, lines: []);

class _StopApi extends Api {
  _StopApi(this.code);
  final String? code;

  @override
  Future<TripIndex> trips() async => const TripIndex(
    v: 'test',
    s: [('Δημαρχείο', 38.0, 23.7)],
    l: {},
    ids: ['internal-42'],
    dn: ['ΚΕΝΤΡΟ'],
    ds: [
      [null, 0],
    ],
  );

  @override
  Future<String?> publicStopCode(String id) async => code;
}

Future<void> _pump(WidgetTester t, String? code, {double scale = 1}) async {
  debugLocale = greek;
  addTearDown(() => debugLocale = null);
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(await SharedPreferences.getInstance());
  final api = _StopApi(code);
  final live = LiveHub(api);
  final scroll = ScrollController();
  addTearDown(store.dispose);
  addTearDown(live.dispose);
  addTearDown(scroll.dispose);
  await t.binding.setSurfaceSize(const Size(320, 1000));
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(
    Deps(
      store: store,
      live: live,
      api: api,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        locale: greek,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(320, 1000),
            textScaler: TextScaler.linear(scale),
          ),
          child: Scaffold(
            body: StopPanel(stop: _stop, scroll: scroll),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  expect(find.text(_stop.name), findsOneWidget);
  expect(find.text('προς ΚΕΝΤΡΟ'), findsOneWidget);
  expect(t.takeException(), isNull);
}

void main() {
  for (final scale in [1.0, 2.5]) {
    testWidgets(
      'sign code sits in the compact footer Wrap without overflow on a narrow panel (scale $scale)',
      (t) async {
        await _pump(t, '040054', scale: scale);
        const label = 'Κωδ. 040054';
        expect(find.text(label), findsOneWidget);
        final code = find.byType(StopCode);
        final liveNote = find.byType(LiveNote);
        final wrap = find.ancestor(of: code, matching: find.byType(Wrap)).first;
        expect(find.descendant(of: wrap, matching: liveNote), findsOneWidget);
        expect(t.getTopLeft(code).dy, greaterThanOrEqualTo(t.getTopLeft(liveNote).dy));
        expect(t.getBottomRight(code).dx, lessThanOrEqualTo(t.getBottomRight(find.byType(ListView)).dx));
      },
    );
  }

  for (final value in <String?>[null, '   ']) {
    testWidgets(
      'no label or internal ID for a missing or blank sign code ($value)',
      (t) async {
        await _pump(t, value);
        expect(find.byType(StopCode), findsNothing);
        expect(find.textContaining('Κωδ.'), findsNothing);
        expect(find.textContaining('internal-42'), findsNothing);
      },
    );
  }
}
