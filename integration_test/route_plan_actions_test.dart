// #104: a planned trip's own actions. «Πες μου πότε να ξεκινήσω» arms the reminder at its departure,
// «Στείλε το στο Telegram» shares it with its start time, and a bus stop's step opens that stop's board
// in place (its next arrivals, asked again every 30 s) with «Κάρτα στάσης ›» for the full card.
import 'package:athens_transit/background/service.dart';
import 'package:athens_transit/core/names.dart' show titleCase;
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/plan_rows.dart' show PlanRow;
import 'package:athens_transit/ui/route_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

const _stopId = '100';
const _start = (38.0766, 23.8102),
    _board = (38.0737, 23.8083),
    _off = (37.9842, 23.7281),
    _end = (37.9754, 23.7354);

Map<String, dynamic> _leg(
  String kind,
  String? a,
  String? b,
  (double, double) p,
  (double, double) q,
  int dep,
  int arr, {
  String? line,
  String? mode,
  String? head,
  int? hops,
  int? dist,
}) => {
  'kind': kind,
  'from': {'stop': a, 'lat': p.$1, 'lon': p.$2},
  'to': {'stop': b, 'lat': q.$1, 'lon': q.$2},
  'depart_at': dep,
  'arrive_at': arr,
  'shape': [
    [p.$1, p.$2],
    [q.$1, q.$2],
  ],
  'line': ?line,
  'mode': ?mode,
  'headsign': ?head,
  'hops': ?hops,
  'distance_m': ?dist,
};

/// One trip in two minutes: walk to the stop, bus 040 to the centre, walk to the end.
Map<String, dynamic> _plan(int n) => {
  'service_day': '2026-12-10',
  'after': n,
  'last': false,
  'walk_only': null,
  'sources': [],
  'lines': {
    'oasa:040': {
      'id': 'oasa:040',
      'label': '040',
      'mode': 'bus',
      'color': '#1122AA',
      'text_color': '#FFFFFF',
    },
  },
  'stops': {
    'oasa:$_stopId': {'id': 'oasa:$_stopId', 'name': 'ΑΡΧΗ'},
    'oasa:200': {'id': 'oasa:200', 'name': 'ΤΕΛΟΣ'},
  },
  'itineraries': [
    {
      'depart_at': n,
      'arrive_at': n + 1700,
      'duration_s': 1700,
      'transfers': 0,
      'walk_m': 500,
      'legs': [
        _leg(
          'walk',
          null,
          'oasa:$_stopId',
          _start,
          _board,
          n,
          n + 300,
          dist: 400,
        ),
        _leg(
          'ride',
          'oasa:$_stopId',
          'oasa:200',
          _board,
          _off,
          n + 420,
          n + 1500,
          line: 'oasa:040',
          mode: 'bus',
          head: 'ΤΕΛΟΣ',
          hops: 8,
        ),
        _leg(
          'walk',
          'oasa:200',
          null,
          _off,
          _end,
          n + 1500,
          n + 1700,
          dist: 200,
        ),
      ],
    },
  ],
};

/// The stop's own board (the same shape as `/v1/stops/{id}`): line 040 in two minutes.
Map<String, dynamic> _stopBoard(int at) => {
  'stop': {'id': _stopId, 'name': 'ΑΡΧΗ', 'lat': _board.$1, 'lon': _board.$2},
  'lines': ['040'],
  'arrivals': [
    {
      'line': '040',
      'headsign': 'ΤΕΛΟΣ',
      'vehicle': 'S1',
      'eta_s': 120,
      'at': at,
      'delay_s': 0,
      'source': 'live',
      'position_at': nowS(),
    },
  ],
  'usual': [],
  'warming': false,
  'refreshing': false,
  'updated_at': nowS(),
};

String _hm(int seconds) =>
    RouteScreen.hm(DateTime.fromMillisecondsSinceEpoch(seconds * 1000));

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'a planned trip arms its start, shares it and opens its stop\'s board in place',
    (t) async {
      var departAt = 0;
      final net = athens()
        ..on(
          r'trips\.json$',
          (_) => json({
            'v': 'e2e',
            's': [
              ['ΑΡΧΗ', _board.$1, _board.$2, _stopId],
              ['ΤΕΛΟΣ', _off.$1, _off.$2, '200'],
            ],
            'l': {
              '040': {
                '040-out': [0, 1],
              },
            },
          }),
        )
        ..on(r'metro\.json$', (_) => json({'stations': []}))
        ..on(r'/v2/plan\?', (_) {
          // Built around the moment it is asked, so the trip is always two minutes away.
          departAt = nowS() ~/ 60 * 60 + 120;
          return json(_plan(departAt));
        })
        ..on('/v1/stops/$_stopId\$', (_) => json(_stopBoard(nowS() + 120)))
        ..on(
          '/v2/stops/$_stopId\$',
          (_) => json({
            'stop': {'code': '040054'},
          }),
        );
      // The trip as a message: exercise the share link when the bot is unavailable.
      final shared = <Uri>[];
      final previousRequester = tripTelegramRequester;
      tripTelegramRequester = (_, _) async => null;
      addTearDown(() => tripTelegramRequester = previousRequester);
      final previousLauncher = tripShareLauncher;
      tripShareLauncher = (url) async {
        shared.add(url);
        return true;
      };
      addTearDown(() => tripShareLauncher = previousLauncher);
      await startApp(t, net, () async {
        await beat(t);
        showPlanner(
          from: (label: 'Κηφισιά', pts: [_start]),
          to: (label: 'Σύνταγμα', pts: [_end]),
        );
        await waitFor(t, find.text('Επόμενες διαδρομές'));
        final row = find.byType(PlanRow);
        await waitFor(t, row);
        await t.tap(row.first);
        await waitFor(t, find.byType(RouteScreen));

        // The trip's reminder and share buttons.
        const reminder = ValueKey('routeStartReminder');
        const telegram = ValueKey('routeShareTelegram');
        await waitFor(t, find.byTooltip('Πες μου πότε να ξεκινήσω'));
        expect(find.byTooltip('Στείλε το στο Telegram'), findsOneWidget);
        expect(t.widget<IconButton>(find.byKey(reminder)).isSelected, isFalse);
        await idle(t, const Duration(seconds: 1));

        // A bus step opens its stop's board here, not the stop's page; a second tap closes it.
        const board = ValueKey('routeInlineBoard');
        await t.tap(find.byKey(const ValueKey('routeStepTap1')));
        await waitFor(t, find.byKey(board));
        expect(find.text('Επόμενες αφίξεις'), findsOneWidget);
        expect(find.text('Ενημέρωση κάθε 30″'), findsOneWidget);
        expect(find.text('Κάρτα στάσης ›'), findsOneWidget);
        await waitFor(
          t,
          find.descendant(of: find.byKey(board), matching: find.text('040')),
        );
        // The stop's own board answers with its next arrival, in minutes.
        Finder minutes() => find.descendant(
          of: find.byKey(board),
          matching: find.textContaining('′'),
        );
        final until = DateTime.now().add(const Duration(seconds: 10));
        while (minutes().evaluate().isEmpty && DateTime.now().isBefore(until)) {
          await t.pump(const Duration(milliseconds: 200));
        }
        expect(
          minutes(),
          findsWidgets,
          reason:
              'the next arrival; on screen: ${screenText()}; unfaked: ${net.missing}',
        );
        await idle(t, const Duration(seconds: 1));
        await t.tap(find.byKey(const ValueKey('routeStepTap1')));
        await waitGone(t, find.byKey(board));

        // «Στείλε το στο Telegram»: the trip and its start time, in the link passed to Telegram.
        await t.tap(find.byKey(telegram));
        await waitUntil(t, () => shared.isNotEmpty, 'the Telegram share link');
        expect(shared.single.host, 't.me');
        expect(shared.single.path, '/share/url');
        final text = shared.single.queryParameters['text']!;
        expect(text, startsWith('Διαδρομή: Κηφισιά → Σύνταγμα'));
        expect(text, contains('Ξεκίνα στις ${_hm(departAt)}'));
        expect(
          text,
          contains(
            '040 προς ${titleCase('ΤΕΛΟΣ')}: ${titleCase('ΑΡΧΗ')} → ${titleCase('ΤΕΛΟΣ')}',
          ),
        );
        expect(t.widget<IconButton>(find.byKey(telegram)).onPressed, isNotNull);
        await idle(t, const Duration(seconds: 1));

        // «Πες μου πότε να ξεκινήσω»: the answer to the notification question is the rider's tap, not a
        // system dialog the emulator would hold on screen.
        final messenger = t.binding.defaultBinaryMessenger;
        const permissions = MethodChannel('flutter_foreground_task/methods');
        messenger.setMockMethodCallHandler(permissions, (call) async {
          if (call.method == 'checkNotificationPermission' ||
              call.method == 'requestNotificationPermission')
            return 0;
          return null;
        });
        addTearDown(
          () => messenger.setMockMethodCallHandler(permissions, null),
        );
        await t.tap(find.byKey(reminder));
        await waitUntil(
          t,
          () => t
              .widget<IconButton>(find.byKey(reminder))
              .tooltip!
              .startsWith('Θα σου πω στις ${_hm(departAt)}'),
          'the armed reminder time',
        );
        expect(t.widget<IconButton>(find.byKey(reminder)).isSelected, isTrue);
        expect(await AlertService.startReminder(), (
          key: 'Κηφισιά→Σύνταγμα@$departAt',
          at: departAt,
        ));
        // Off again: nothing stays armed for a trip the rider no longer wants a reminder for.
        await t.tap(find.byKey(reminder));
        await waitFor(t, find.byTooltip('Πες μου πότε να ξεκινήσω'));
        expect(t.widget<IconButton>(find.byKey(reminder)).isSelected, isFalse);
        expect(await AlertService.startReminder(), isNull);

        // «Κάρτα στάσης ›» is the full stop card, on the map, as the step opened before.
        await t.tap(find.byKey(const ValueKey('routeStepTap1')));
        await waitFor(t, find.byKey(const ValueKey('routeInlineBoardCard')));
        await t.tap(find.byKey(const ValueKey('routeInlineBoardCard')));
        await waitUntil(
          t,
          () => mapSel.value is StopSel,
          'the stop card on the map',
        );
        final sel = mapSel.value! as StopSel;
        expect(sel.stop.name, 'ΑΡΧΗ');
        expect(sel.stop.stopId, _stopId);
        await t.pumpAndSettle();
      });
    },
  );
}
