import 'dart:convert';

import 'package:athens_transit/background/disruption_push.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'favourite line notices opt in, update favourites, and unsubscribe after reconnecting',
    (t) async {
      final requests = <http.Request>[];
      final net = athens()
        ..on(r'/line-disruptions(?:/\w+)?$', (r) {
          requests.add(r as http.Request);
          return json(null, r.method == 'POST' ? 201 : 204);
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
          await waitFor(t, find.text(l.settingsLineDisruptionsBody));
          await push.sync();
          expect(t.widget<SwitchListTile>(toggle).value, isTrue);
          final registered = jsonDecode(requests.single.body) as Map;
          expect(registered['lines'], ['oasa:154']);

          push.store.toggleMyLine('227');
          await push.sync();
          expect(jsonDecode(requests.last.body)['lines'], [
            'oasa:154',
            'oasa:227',
          ]);
          expect(jsonDecode(requests.last.body)['id'], registered['id']);

          net.offline = (url) => url.path.startsWith('/line-disruptions/');
          await tapToggle();
          await waitFor(t, find.text(l.settingsLineDisruptionsRemoving));
          expect(t.widget<SwitchListTile>(toggle).value, isFalse);

          net.offline = (_) => false;
          await push.sync();
          await waitFor(t, find.text(l.settingsLineDisruptionsBody));
          expect(requests.last.method, 'DELETE');
          expect(
            requests.last.url.path,
            '/line-disruptions/${registered['id']}',
          );
          expect(prompts, 2);
        },
        disruptions: (store) {
          store.toggleMyLine('154');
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
