import 'dart:convert';

import 'package:athens_transit/background/disruption_push.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/main.dart' show openDisruption;
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'fixtures.g.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'favourite line notices opt in, update favourites, and unsubscribe after reconnecting',
    (t) async {
      final catalogue = jsonDecode(fixtures['lines']!)['lines'] as List;
      final busLines = [
        for (final line in catalogue)
          if (RegExp(r'^\d{3}$').hasMatch(line['id'] as String))
            line['id'] as String,
      ]..sort();
      final favourites = [...busLines.take(30), 'Α1'];
      final requests = <http.Request>[];
      var rejectUpdate = false;
      final net = athens()
        ..on(r'/line-disruptions$', (r) {
          requests.add(r as http.Request);
          if (r.method == 'DELETE') return json(null, 204);
          final lines = jsonDecode(r.body)['lines'] as List;
          return json(null, rejectUpdate || lines.length > 30 ? 400 : 201);
        });
      var permission = false;
      var prompts = 0;
      late DisruptionPush push;
      await startApp(
        t,
        net,
        () async {
          final l = lookupAppLocalizations(greek);
          await waitFor(t, find.byTooltip(l.mapMenu));
          await t.tap(find.byTooltip(l.mapMenu));
          final menuSettings = find.text(l.menuSettings).hitTestable();
          await waitFor(t, menuSettings);
          await t.tap(menuSettings);
          final settings = find.byType(SettingsScreen);
          await waitFor(t, settings);
          final scroll = find
              .descendant(of: settings, matching: find.byType(Scrollable))
              .first;
          final toggle = find.byKey(const ValueKey('settingsLineDisruptions'));
          await t.pumpAndSettle();
          await t.scrollUntilVisible(
            find.text(l.settingsGroupAlerts),
            200,
            scrollable: scroll,
          );
          expect(toggle, findsOneWidget);
          Future<void> tapToggle() async {
            await Scrollable.ensureVisible(t.element(toggle), alignment: .5);
            await t.pumpAndSettle();
            await t.tap(toggle.hitTestable());
          }

          expect(t.widget<SwitchListTile>(toggle).value, isFalse);
          expect(requests, isEmpty);
          expect(prompts, 0);

          await tapToggle();
          await waitFor(t, find.text(l.settingsLineDisruptionsPermission));
          expect(requests, isEmpty);
          permission = true;
          await tapToggle();
          await push.sync();
          await t.pump();
          expect(t.widget<SwitchListTile>(toggle).value, isTrue);
          final registered = jsonDecode(requests.first.body) as Map;
          final authorization = requests.first.headers['authorization'];
          expect(authorization, matches(RegExp(r'^Bearer [a-f0-9]{64}$')));
          expect(registered.containsKey('id'), isFalse);
          expect(registered['lines'], [
            for (final line in favourites.take(30)) 'oasa:$line',
          ]);
          expect(requests, hasLength(1));
          await waitFor(
            t,
            find.text(l.settingsLineDisruptionsLimited(30)).hitTestable(),
          );

          expect(push.store.toggleMyLine(favourites.first), isTrue);
          await push.sync();
          expect(jsonDecode(requests.last.body)['lines'], [
            for (final line in favourites.skip(1)) 'oasa:$line',
          ]);
          expect(requests.last.headers['authorization'], authorization);
          expect(
            jsonDecode(requests.last.body)['revision'],
            greaterThan(registered['revision'] as int),
          );
          await waitFor(t, find.text(l.settingsLineDisruptionsBody));

          rejectUpdate = true;
          expect(push.store.toggleMyLine(favourites[1]), isTrue);
          await push.sync();
          await waitFor(t, find.text(l.settingsLineDisruptionsRejected));
          await push.sync(refreshToken: true);
          expect(requests, hasLength(3));

          net.offline = (url) => url.path == '/line-disruptions';
          await tapToggle();
          await waitFor(t, find.text(l.settingsLineDisruptionsRemoving));
          expect(t.widget<SwitchListTile>(toggle).value, isFalse);

          net.offline = (_) => false;
          await push.sync();
          await waitFor(t, find.text(l.settingsLineDisruptionsBody));
          expect(requests.last.method, 'DELETE');
          expect(requests.last.url.path, '/line-disruptions');
          expect(requests.last.headers['authorization'], authorization);
          expect(prompts, 2);
          const url = 'https://www.oasa.gr/blog/notice/';
          final link = disruptionLink('disruption:oasa:040|$url')!;
          await openDisruption(push.store, link);
          await waitFor(t, find.text(l.noticeOpenOasa).hitTestable());
          final selection = mapSel.value as LineSel;
          expect(selection.line, '040');
          expect(selection.notice, Uri.parse(url));
        },
        disruptions: (store) {
          store.myLines = ['Τ6', 'M2', ...favourites.reversed];
          return push = DisruptionPush(
            store,
            askPermission: () async {
              prompts++;
              return permission;
            },
            register: () async => (token: 'ab' * 32, env: 'sandbox'),
            client: net,
          );
        },
      );
    },
  );
}
