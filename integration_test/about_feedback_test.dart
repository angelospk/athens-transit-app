// «Σχετικά» (#8): the version, «Τι νέο» from the app's GitHub Releases (the dev builds left out), and feedback
// sent from the app: «Τι στέλνεται» shows the payload, the Apps Script answers with a redirect to its reply, and
// the screen thanks the user.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

String _daysAgo(int d) => DateTime.now().toUtc().subtract(Duration(days: d)).toIso8601String();

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('«Σχετικά»: version, «Τι νέο», and feedback sent with what it carries', (t) async {
    Map<String, dynamic>? sent;
    final net = athens()
      ..on(r'api\.github\.com/repos/angelospk/athens-transit-app/releases', (_) => json([
            {'tag_name': 'dev-70', 'name': 'Στάσεις dev dev-70', 'published_at': _daysAgo(0), 'draft': false, 'prerelease': true, 'body': 'Build of main'},
            {'tag_name': 'v0.4.0', 'name': 'Στάσεις v0.4.0', 'published_at': _daysAgo(1), 'draft': false, 'body': '- Γνώμη με screenshot στα «Σχετικά»\n- «Τι νέο» από το GitHub'},
            {'tag_name': 'v0.3.0', 'name': 'Στάσεις v0.3.0', 'published_at': _daysAgo(40), 'draft': false, 'body': '- Νέα αρχική οθόνη'},
          ]))
      // The Apps Script: a POST answered with a redirect, the reply read with a GET.
      ..on(r'script\.google\.com/macros/', (r) {
        sent = jsonDecode((r as http.Request).body) as Map<String, dynamic>;
        return http.Response('', 302, headers: {'location': 'https://script.googleusercontent.com/macros/echo?user_content_key=e2e'});
      })
      ..on(r'script\.googleusercontent\.com/macros/echo', (_) => json({'ok': true}));

    await startApp(t, net, () async {
      await waitFor(t, find.byTooltip('Μενού'));
      await t.tap(find.byTooltip('Μενού'));
      await idle(t, const Duration(seconds: 1));
      await t.tap(find.text('Σχετικά'));
      await waitFor(t, find.textContaining('Έκδοση '));

      // «Τι νέο»: the newest release open, the dev build left out.
      await waitFor(t, find.text('Στάσεις v0.4.0'));
      await t.ensureVisible(find.text('Στάσεις v0.4.0'));
      await beat(t);
      expect(find.text('Γνώμη με screenshot στα «Σχετικά»'), findsOneWidget);
      expect(find.text('Στάσεις v0.3.0'), findsOneWidget);
      expect(find.text('Νέα αρχική οθόνη'), findsNothing);
      expect(find.textContaining('dev-70'), findsNothing);
      await t.tap(find.text('Στάσεις v0.3.0'));
      await waitFor(t, find.text('Νέα αρχική οθόνη'));

      // Feedback.
      final field = find.byKey(const ValueKey('feedback-text'));
      await t.ensureVisible(field);
      await beat(t);
      await t.enterText(field, 'Το 040 έδειχνε 3′ αλλά ήρθε σε 10′');
      await idle(t, const Duration(milliseconds: 600));
      FocusManager.instance.primaryFocus?.unfocus(); // the keyboard goes: the rest of the form shows
      await idle(t, const Duration(milliseconds: 600));

      final shown = find.text('Τι στέλνεται');
      await t.ensureVisible(shown);
      await t.tap(shown);
      await waitFor(t, find.byKey(const ValueKey('feedback-json')));
      await t.ensureVisible(find.byKey(const ValueKey('feedback-json')));
      await beat(t);
      expect(find.textContaining('"page": "app/athens/about"'), findsOneWidget, reason: screenText());

      final send = find.widgetWithText(FilledButton, 'Αποστολή');
      await t.ensureVisible(send);
      await beat(t);
      await t.tap(send);
      await waitFor(t, find.text('Ευχαριστούμε, το πήραμε!'));
      await beat(t);

      expect(sent, isNotNull, reason: 'asked: ${net.asked.where((u) => u.contains('script')).toList()}');
      expect(sent!['text'], 'Το 040 έδειχνε 3′ αλλά ήρθε σε 10′');
      expect(sent!['version'], matches(RegExp(r'^\d+\.\d+\.\d+ \(\d+\)$')));
      expect(sent!['page'], 'app/athens/about');
      expect(sent!['ua'], startsWith('Στάσεις app · android '));
      expect(sent!.containsKey('image'), isFalse);
      final reqs = ((sent!['diag'] as Map)['requests'] as List).cast<Map>();
      expect(reqs.map((r) => r['url']), contains('api.github.com/repos/angelospk/athens-transit-app/releases'));
      expect(reqs.every((r) => !(r['url'] as String).contains('?')), isTrue, reason: 'no query strings');
      expect(net.asked.where((u) => u.contains('script.googleusercontent.com')), hasLength(1));
    });
  });
}
