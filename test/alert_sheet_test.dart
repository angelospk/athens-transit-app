import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/background/ios_push.dart' show PushStatus;
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/tglink.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/app_localizations.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/alert_sheet.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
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
  final stopIds = st.variants[vid]!.stops;
  final ix = TripIndex(
    v: '2026-07-08',
    s: [
      for (final id in stopIds)
        (
          st.stops[id]?.name ?? '',
          st.stops[id]?.lat ?? 0,
          st.stops[id]?.lon ?? 0,
        ),
    ],
    l: {
      '040': {
        vid: [for (var k = 0; k < stopIds.length; k++) k],
      },
    },
    ids: stopIds,
  );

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

  Future<AppStore> pumpRoute(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final api = Api(
      client: MockClient((_) async => http.Response('', 503)),
      cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
    );
    final store = AppStore(prefs);
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('flutter_foreground_task/methods'),
      (call) async => switch (call.method) {
        'checkNotificationPermission' || 'requestNotificationPermission' => 0,
        'isRunningService' => false,
        _ => null,
      },
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async => null,
    );
    addTearDown(() {
      messenger.setMockMethodCallHandler(
        const MethodChannel('flutter_foreground_task/methods'),
        null,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('dexterous.com/flutter/local_notifications'),
        null,
      );
    });
    await t.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      Deps(
        store: store,
        live: LiveHub(api),
        api: api,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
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
                        ),
                      ),
                    ),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    return store;
  }

  Future<void> tapVisible(WidgetTester t, Finder finder) async {
    await t.ensureVisible(finder);
    await t.pumpAndSettle();
    await t.tap(finder);
    await t.pumpAndSettle();
  }

  test('one-off alerts last two hours', () {
    expect(oneOffS, 2 * 60 * 60);
  });

  const presets = [
    (
      mask: 0x1F,
      label: 'Καθημερινές',
      action: 'Ειδοποίησέ με τις καθημερινές',
      confirmation: 'Κανόνας: Καθημερινές τέτοια ώρα.',
    ),
    (
      mask: 0x7F,
      label: 'Κάθε μέρα',
      action: 'Ειδοποίησέ με κάθε μέρα',
      confirmation: 'Κανόνας: Κάθε μέρα τέτοια ώρα.',
    ),
    (
      mask: 0x60,
      label: 'Σαββατοκύριακο',
      action: 'Ειδοποίησέ με κάθε Σαββατοκύριακο',
      confirmation: 'Κανόνας: Σαββατοκύριακο τέτοια ώρα.',
    ),
  ];
  for (final p in presets) {
    testWidgets(
      'weekly preset ${p.label}: saves days ${p.mask} and names them in the action, confirmation and bot payload',
      (t) async {
        final store = await pumpRoute(t);
        await t.tap(find.text('Περισσότερες επιλογές'));
        await t.pumpAndSettle();
        expect(find.text('Επανάληψη'), findsOneWidget);
        for (final q in presets) {
          expect(find.text(q.label), findsOneWidget, reason: q.label);
        }
        await tapVisible(t, find.text(p.label));
        expect(
          find.text(p.action),
          findsOneWidget,
          reason: 'the action names the chosen days',
        );
        await tapVisible(t, find.text(p.action));
        final rule = store.rules.single;
        expect(rule.days, p.mask);
        expect(rule.untilS, isNull);
        expect(find.text(p.confirmation), findsOneWidget);
        final payload = encodeRule(ix, rule);
        expect(payload, isNotNull);
        final decoded = decodeAlert(ix, payload!);
        expect(decoded.ok, isTrue);
        expect(decoded.rep?.days, p.mask);
      },
    );
  }

  testWidgets(
    'weekly presets and their action/confirmation copy name the chosen days in English',
    (t) async {
      debugLocale = english;
      addTearDown(() => debugLocale = greek);
      final store = await pumpRoute(t);
      await t.tap(find.text('More options'));
      await t.pumpAndSettle();
      expect(find.text('Repeat'), findsOneWidget);
      for (final (label, action) in [
        ('Weekdays', 'Notify me on weekdays'),
        ('Every day', 'Notify me every day'),
        ('Weekends', 'Notify me every weekend'),
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
        await tapVisible(t, find.text(label));
        expect(
          find.text(action),
          findsOneWidget,
          reason: 'the action names the chosen days',
        );
      }
      await tapVisible(t, find.text('Notify me every weekend'));
      final rule = store.rules.single;
      expect(rule.days, 0x60);
      expect(find.text('Rule: Weekends at this time.'), findsOneWidget);
      final decoded = decodeAlert(ix, encodeRule(ix, rule)!);
      expect(decoded.rep?.days, 0x60);
    },
  );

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
        'Επανάληψη',
        'Καθημερινές',
        'Ειδοποίησέ με τις καθημερινές',
        'Για το τελευταίο της ημέρας',
        'Στάσεις πριν',
      ]) {
        expect(find.text(s), findsNothing, reason: s);
      }
      await t.tap(find.text('Περισσότερες επιλογές'));
      await t.pumpAndSettle();
      for (final s in [
        'Πες μου και αν αργεί',
        'Επανάληψη',
        'Καθημερινές',
        'Κάθε μέρα',
        'Σαββατοκύριακο',
        'Ειδοποίησέ με τις καθημερινές',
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
      int days = 0,
      bool exact = true,
      bool leave = false,
    }) => alertMessage(
      el,
      ok: ok,
      push: push,
      days: days,
      exact: exact,
      leave: leave,
      line: '040',
    );

    test('no status (Android) and registered: the usual text', () {
      expect(msg(), 'Θα σε ειδοποιήσουμε για το 040.');
      expect(
        msg(push: PushStatus.registered),
        'Θα σε ειδοποιήσουμε για το 040.',
      );
      expect(
        msg(push: PushStatus.registered, days: 31),
        'Κανόνας: Καθημερινές τέτοια ώρα.',
      );
      expect(
        msg(push: PushStatus.registered, leave: true),
        el.alertLeaveSet('040'),
      );
    });
    test('a weekly confirmation names the chosen days', () {
      expect(msg(days: 31), 'Κανόνας: Καθημερινές τέτοια ώρα.');
      expect(msg(days: 127), 'Κανόνας: Κάθε μέρα τέτοια ώρα.');
      expect(msg(days: 96), 'Κανόνας: Σαββατοκύριακο τέτοια ώρα.');
      expect(
        msg(days: 96, exact: false),
        'Κανόνας: Σαββατοκύριακο τέτοια ώρα. ${el.alertWeeklyInexact}',
      );
    });
    test('pending and refused say so, also for a weekly alert', () {
      expect(
        msg(push: PushStatus.pending),
        'Η ειδοποίηση αποθηκεύτηκε, αλλά ο server δεν την επιβεβαίωσε ακόμη. Θα ξαναδοκιμάσω.',
      );
      expect(
        msg(push: PushStatus.refused, days: 31),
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
