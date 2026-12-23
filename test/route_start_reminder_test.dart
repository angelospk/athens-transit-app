// #104: «Πες μου πότε να ξεκινήσω» on a planned trip: one switch that arms a reminder at the trip's departure,
// says when it will speak, stays on when the trip is reopened, and cancels when turned off. A trip that has
// already started has no start left to be reminded of.
import 'package:athens_transit/background/service.dart';
import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_sel.dart' show PlanEnd;
import 'package:athens_transit/ui/route_screen.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_cache.dart';

// The app's clock, and a departure ten minutes from it: the alarm has to be in the future to be scheduled.
final _nowS = DateTime.now().millisecondsSinceEpoch ~/ 1000;
final _departS = _nowS + 600;
const Pt _start = (37.9755, 23.7355), _depot = (37.9810, 23.7310), _end = (38.0734, 23.8082);
const _reminder = ValueKey('routeStartReminder');
const _atKey = 'start_note_v1';

final PlanEnd _from = (label: 'Σύνταγμα', pts: const [_start]);
final PlanEnd _to = (label: 'Κηφισιά', pts: const [_end]);
const _ix = TripIndex(v: '', s: [], l: {}, ids: []);

const _steps = [
  RouteStep(kind: StepKind.walk, from: '', to: 'ΑΡΧΗ', toAt: _depot, min: 4),
  RouteStep(kind: StepKind.bus, line: '040', from: 'ΑΡΧΗ', to: 'ΤΕΛΟΣ', toward: 'ΤΕΛΟΣ', fromAt: _depot, toAt: _end, stops: 3, min: 8),
];

DateTime _depart(int seconds) => DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
String _hm(int seconds) => RouteScreen.hm(_depart(seconds));
String get _key => '${_from.label}→${_to.label}@$_departS';

/// The notification calls the app made, in order.
List<MethodCall> _notifications(WidgetTester t) {
  AndroidFlutterLocalNotificationsPlugin.registerWith();
  final calls = <MethodCall>[];
  final messenger = t.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    const MethodChannel('dexterous.com/flutter/local_notifications'),
    (call) async {
      calls.add(call);
      return null;
    },
  );
  messenger.setMockMethodCallHandler(
    const MethodChannel('flutter_foreground_task/methods'),
    (call) async => 0, // the notification permission, granted
  );
  addTearDown(() {
    messenger.setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('flutter_foreground_task/methods'),
      null,
    );
  });
  return calls;
}

Future<void> _mount(WidgetTester t, {int? depart}) async {
  final at = depart ?? _departS;
  final api = Api(
    client: MockClient((_) async => http.Response('', 404)),
    cache: MemoryCache(),
    clockMs: () => _nowS * 1000,
  );
  final live = LiveHub(api, clockMs: () => _nowS * 1000);
  final store = AppStore(await SharedPreferences.getInstance());
  addTearDown(live.dispose);
  addTearDown(store.dispose);
  t.view.physicalSize = const Size(1080, 2600);
  t.view.devicePixelRatio = 2.75;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    Deps(
      api: api,
      live: live,
      store: store,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: RouteScreen(
          ix: _ix,
          steps: _steps,
          from: _from,
          to: _to,
          live: false,
          timed: (depart: _depart(at), arrive: _depart(at + 1800)),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> _dispose(WidgetTester t) async {
  await t.pumpWidget(const SizedBox.shrink());
  await t.pump();
}

String? _body(List<MethodCall> calls) {
  final schedule = calls.where((c) => c.method == 'zonedSchedule');
  if (schedule.isEmpty) return null;
  final args = schedule.last.arguments;
  return args is Map ? args['body'] as String? : null;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the reminder toggle arms a reminder at the departure and updates tooltip', (t) async {
    final calls = _notifications(t);
    await _mount(t);
    expect(find.byKey(_reminder), findsOneWidget);
    expect(t.widget<IconButton>(find.byKey(_reminder)).tooltip, 'Tell me when to start');
    expect(find.text('Start at ${_hm(_departS)} · Follow'), findsOneWidget);
    expect(await AlertService.startReminder(), isNull);

    await t.tap(find.byKey(_reminder));
    await t.pumpAndSettle();
    expect(await AlertService.startReminder(), (key: _key, at: _departS));
    expect(t.widget<IconButton>(find.byKey(_reminder)).isSelected, isTrue);
    expect(t.widget<IconButton>(find.byKey(_reminder)).tooltip, "I'll tell you at ${_hm(_departS)} (in 10′).");
    expect(
      calls.where((c) => c.method == 'zonedSchedule'),
      isNotEmpty,
      reason: 'the alarm is set for the departure',
    );
    expect(_body(calls), 'Σύνταγμα → Κηφισιά · Start at ${_hm(_departS)}');

    await t.tap(find.byKey(_reminder));
    await t.pumpAndSettle();
    expect(await AlertService.startReminder(), isNull);
    expect(t.widget<IconButton>(find.byKey(_reminder)).isSelected, isFalse);
    expect(t.widget<IconButton>(find.byKey(_reminder)).tooltip, 'Tell me when to start');
    await _dispose(t);
  });

  testWidgets('a reopened trip already shows its reminder on', (t) async {
    _notifications(t);
    await AlertService.setStartReminder(_key, _departS, 'Time to start!', 'Σύνταγμα → Κηφισιά');
    await _mount(t);
    expect(t.widget<IconButton>(find.byKey(_reminder)).isSelected, isTrue);
    expect(t.widget<IconButton>(find.byKey(_reminder)).tooltip, "I'll tell you at ${_hm(_departS)} (in 10′).");
    await t.tap(find.byKey(_reminder));
    await t.pumpAndSettle();
    expect(await AlertService.startReminder(), isNull);
    await _dispose(t);
  });

  testWidgets('another trip\'s reminder does not turn this toggle on', (t) async {
    _notifications(t);
    expect((await SharedPreferences.getInstance()).getStringList(_atKey), isNull);
    await AlertService.setStartReminder('other→trip@1', _departS, 'Time to start!', 'other → trip');
    await _mount(t);
    expect(t.widget<IconButton>(find.byKey(_reminder)).isSelected, isFalse);
    expect(await AlertService.startReminder(), (key: 'other→trip@1', at: _departS));
    await _dispose(t);
  });

  testWidgets('a trip that already started cannot arm a reminder', (t) async {
    _notifications(t);
    await _mount(t, depart: _nowS - 600);
    expect(find.byKey(_reminder), findsOneWidget);
    expect(t.widget<IconButton>(find.byKey(_reminder)).onPressed, isNull);
    await t.tap(find.byKey(_reminder));
    await t.pumpAndSettle();
    expect(await AlertService.startReminder(), isNull);
    await _dispose(t);
  });

  testWidgets('a rebuilt route screen gives the action bar the new trip', (t) async {
    _notifications(t);
    // The reminder of the trip the screen moves to, armed when it was shown before.
    final later = _departS + 300;
    final laterKey = '${_from.label}→${_to.label}@$later';
    await AlertService.setStartReminder(laterKey, later, 'Time to start!', 'Σύνταγμα → Κηφισιά');
    final previous = tripShareLauncher;
    final prevReq = tripTelegramRequester;
    tripTelegramRequester = (trip, city) async => null;
    tripShareLauncher = (url) async => true;
    addTearDown(() {
      tripShareLauncher = previous;
      tripTelegramRequester = prevReq;
    });
    final at = ValueNotifier(_departS);
    addTearDown(at.dispose);
    final api = Api(
      client: MockClient((_) async => http.Response('', 404)),
      cache: MemoryCache(),
      clockMs: () => _nowS * 1000,
    );
    final live = LiveHub(api, clockMs: () => _nowS * 1000);
    final store = AppStore(await SharedPreferences.getInstance());
    addTearDown(live.dispose);
    addTearDown(store.dispose);
    t.view.physicalSize = const Size(1080, 2600);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      Deps(
        api: api,
        live: live,
        store: store,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: ValueListenableBuilder<int>(
            valueListenable: at,
            builder: (_, depart, _) => RouteScreen(
              ix: _ix,
              steps: _steps,
              from: _from,
              to: _to,
              live: false,
              timed: (depart: _depart(depart), arrive: _depart(depart + 1800)),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    const telegram = ValueKey('routeShareTelegram');
    expect(t.widget<IconButton>(find.byKey(_reminder)).isSelected, isFalse, reason: 'another trip\'s reminder');
    expect(find.byKey(telegram), findsOneWidget);

    // The same screen, another trip: its own state, never the old trip's.
    at.value = later;
    await t.pumpAndSettle();
    expect(t.widget<IconButton>(find.byKey(_reminder)).isSelected, isTrue, reason: 'the new trip\'s reminder');
    expect(t.widget<IconButton>(find.byKey(_reminder)).tooltip, "I'll tell you at ${_hm(later)} (in 15′).");
    await _dispose(t);
  });

  testWidgets('a trip leaving now has no start reminder and uses Follow the trip CTA', (t) async {
    _notifications(t);
    final api = Api(client: MockClient((_) async => http.Response('', 404)), cache: MemoryCache());
    final live = LiveHub(api);
    final store = AppStore(await SharedPreferences.getInstance());
    addTearDown(live.dispose);
    addTearDown(store.dispose);
    t.view.physicalSize = const Size(1080, 2600);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      Deps(
        api: api,
        live: live,
        store: store,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const RouteScreen(ix: _ix, steps: _steps, from: (label: 'a', pts: [_start]), to: (label: 'b', pts: [_end]), live: true),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(_reminder), findsNothing);
    expect(find.byKey(const ValueKey('routeShareTelegram')), findsOneWidget);
    expect(find.text('Follow the trip'), findsOneWidget);
    await _dispose(t);
  });
}
