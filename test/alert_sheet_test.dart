import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/background/ios_push.dart' show PushStatus;
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/app_localizations.dart';
import 'package:athens_transit/ui/alert_sheet.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final st = LineStatic.fromJson(
    jsonDecode(File('test/fixtures/lines-040.json').readAsStringSync())
        as Map<String, dynamic>,
  );
  final vid = st.variants.keys.first;
  final sid = st.variants[vid]!.stops[10];
  final info = st.stops[sid]!;

  Future<void> pump(WidgetTester t, {bool leave = false}) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final api = Api(
      client: MockClient((_) async => http.Response('', 503)),
      cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
    );
    await t.binding.setSurfaceSize(const Size(400, 900));
    await t.pumpWidget(
      Deps(
        store: AppStore(prefs),
        live: LiveHub(api),
        api: api,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(
            body: SingleChildScrollView(
              child: AlertSheet(
                stop: StopRef(
                  name: info.name,
                  lat: info.lat,
                  lon: info.lon,
                  lines: const ['040'],
                ),
                line: '040',
                variantId: vid,
                st: st,
                stopIndex: 10,
                etaS: 600,
                leave: leave,
              ),
            ),
          ),
        ),
      ),
    );
  }

  test('one-off alerts last two hours', () {
    expect(oneOffS, 2 * 60 * 60);
  });

  test(
    'one-off alerts without a live bus watch for the next run: twelve hours',
    () {
      expect(oneOffNextRunS, 12 * 60 * 60);
      expect(oneOffUntilS(1000, liveArrival: true), 1000 + oneOffS);
      expect(oneOffUntilS(1000, liveArrival: false), 1000 + oneOffNextRunS);
    },
  );

  testWidgets(
    'no live bus: the line sheet still opens and watches for the next run (12 h)',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final api = Api(
        client: MockClient((_) async => http.Response('', 503)),
        cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
      );
      final live = LiveHub(api)..statics['040'] = st;
      final stop = StopRef(
        name: info.name,
        lat: info.lat,
        lon: info.lon,
        lines: const ['040'],
      );
      await t.binding.setSurfaceSize(const Size(400, 900));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        Deps(
          store: AppStore(prefs),
          live: live,
          api: api,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () =>
                      showLineAlertSheet(context, stop: stop, line: '040'),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Open'));
      await t.pumpAndSettle();
      final sheet = t.widget<AlertSheet>(find.byType(AlertSheet));
      expect(sheet.line, '040');
      expect(sheet.etaS, isNull);
      expect(
        find.text('Η εφάπαξ ειδοποίηση ισχύει για 12 ώρες.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'the sheet opens on one button; the rest waits under «Περισσότερες επιλογές»',
    (t) async {
      await pump(t);
      expect(find.text('Ειδοποίησέ με 5′ πριν'), findsOneWidget);
      expect(
        find.text('Τώρα αυτό σημαίνει'),
        findsOneWidget,
      ); // the preview stays
      expect(find.text('Περισσότερες επιλογές'), findsOneWidget);
      expect(
        find.text('Η εφάπαξ ειδοποίηση ισχύει για 2 ώρες.'),
        findsOneWidget,
      );
      for (final s in [
        'Πες μου και αν αργεί',
        'Κάθε καθημερινή τέτοια ώρα;',
        'Για το τελευταίο της ημέρας',
        'Στάσεις πριν',
      ]) {
        expect(find.text(s), findsNothing, reason: s);
      }
      await t.tap(find.text('Περισσότερες επιλογές'));
      await t.pumpAndSettle();
      for (final s in [
        'Πες μου και αν αργεί',
        'Κάθε καθημερινή τέτοια ώρα;',
        'Για το τελευταίο της ημέρας',
        'Στάσεις πριν',
        'Φύγε εγκαίρως',
      ]) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
    },
  );

  testWidgets('«Φύγε εγκαίρως» from a trip opens the sheet on that mode', (
    t,
  ) async {
    await pump(t, leave: true);
    expect(find.text('Πόσο απέχεις από τη στάση;'), findsOneWidget);
    expect(find.text('Πες μου πότε να φύγω'), findsOneWidget);
  });

  // The live card on the lock screen is in sight on both platforms, without «Περισσότερες επιλογές»:
  // Android's card, iPhone's Live Activity from the push server (#37).
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      '${platform.name}: «Live στην οθόνη κλειδώματος» shows under the button, folded options closed',
      (t) async {
        debugDefaultTargetPlatformOverride = platform;
        try {
          await pump(t);
          final live = find.byKey(const ValueKey('alertLive'));
          expect(live.hitTestable(), findsOneWidget);
          expect(find.text('Live στην οθόνη κλειδώματος'), findsOneWidget);
          expect(
            find.text('Πες μου και αν αργεί'),
            findsNothing,
          ); // the folded options stay closed
          expect(
            t.widget<SwitchListTile>(live).value,
            isTrue,
          ); // the settings' default
          await t.tap(live);
          await t.pump();
          expect(t.widget<SwitchListTile>(live).value, isFalse);
          expect(find.text('Μόνο ειδοποίηση'), findsOneWidget);
          // Opened, the folded options do not show it twice.
          await t.tap(find.text('Περισσότερες επιλογές'));
          await t.pumpAndSettle();
          expect(find.text('Live στην οθόνη κλειδώματος'), findsOneWidget);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  }

  // iOS: the push server may not have the alert yet. The snackbar says so instead of «Θα σε ειδοποιήσουμε».
  // (The sheet's own flow needs the notification plugins, which a widget test has not, so the text is tested here.)
  group('the snackbar follows the push status', () {
    late AppLocalizations el;
    setUp(() => el = lookupAppLocalizations(const Locale('el')));
    String msg({
      PushStatus? push,
      bool ok = true,
      bool weekly = false,
      bool leave = false,
    }) => alertMessage(
      el,
      ok: ok,
      push: push,
      weekly: weekly,
      exact: true,
      leave: leave,
      line: '040',
    );

    test('no status (Android) and registered: the usual text', () {
      expect(msg(), 'Θα σε ειδοποιήσουμε για το 040.');
      expect(
        msg(push: PushStatus.registered),
        'Θα σε ειδοποιήσουμε για το 040.',
      );
      expect(msg(push: PushStatus.registered, weekly: true), el.alertWeeklySet);
      expect(
        msg(push: PushStatus.registered, leave: true),
        el.alertLeaveSet('040'),
      );
    });
    test('pending and refused say so, also for a weekly alert', () {
      expect(
        msg(push: PushStatus.pending),
        'Η ειδοποίηση αποθηκεύτηκε, αλλά ο server δεν την επιβεβαίωσε ακόμη. Θα ξαναδοκιμάσω.',
      );
      expect(
        msg(push: PushStatus.refused, weekly: true),
        'Ο server δεν δέχτηκε την ειδοποίηση. Δοκίμασε ξανά αργότερα.',
      );
    });
    test('without the notification permission, that comes first', () {
      expect(
        msg(ok: false, push: PushStatus.pending),
        el.commonNoNotificationPermission,
      );
    });
  });
}
