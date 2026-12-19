// «Σχετικά» (#8): the version, «Τι νέο» from GitHub, and the feedback form with its screenshot and «Τι στέλνεται».
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/feedback.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/about.dart';
import 'package:athens_transit/ui/menu.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

// A 1×1 PNG.
final _png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');

final _releases = jsonEncode([
  {'tag_name': 'dev-65', 'name': 'Στάσεις dev dev-65', 'published_at': '2026-12-10T14:31:16Z', 'draft': false, 'prerelease': true, 'body': 'Build of main'},
  {'tag_name': 'v0.3.0', 'name': 'Athens Transit v0.3.0', 'published_at': '2026-10-31T01:41:19Z', 'draft': false, 'body': '- Νέα αρχική οθόνη\n- Κοντά σου'},
  {'tag_name': 'v0.2.0', 'name': 'Athens Transit v0.2.0', 'published_at': '2026-10-28T13:30:58Z', 'draft': false, 'body': '- Ειδοποιήσεις'},
]);

/// The screen on a fake network: GitHub answers [releases], the Apps Script [feedback]; [posts] collects what was sent.
Future<List<Map<String, dynamic>>> pumpAbout(
  WidgetTester t, {
  http.Response Function()? releases,
  http.Response Function()? feedback,
  PickImage? pick,
}) async {
  t.view.physicalSize = const Size(1080, 2400);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  PackageInfo.setMockInitialValues(appName: 'Στάσεις', packageName: 'gr.staseis.app', version: '1.1.0', buildNumber: '10', buildSignature: '');
  SharedPreferences.setMockInitialValues({});
  final posts = <Map<String, dynamic>>[];
  final client = MockClient((r) async {
    if (r.url.host == 'api.github.com') return releases?.call() ?? http.Response.bytes(utf8.encode(_releases), 200);
    if (r.method == 'POST') {
      posts.add(jsonDecode(r.body) as Map<String, dynamic>);
      return feedback?.call() ?? http.Response('', 302, headers: {'location': 'https://script.googleusercontent.com/macros/echo?k=1'});
    }
    if (r.url.host == 'script.googleusercontent.com') return http.Response('{"ok":true}', 200);
    return http.Response('{}', 404);
  });
  final store = AppStore(await SharedPreferences.getInstance());
  final api = Api(client: client, cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
  await t.pumpWidget(Deps(
    store: store,
    live: LiveHub(api),
    api: api,
    child: MaterialApp(theme: buildTheme(Brightness.light), home: Scaffold(body: AboutScreen(pickImage: pick ?? () async => null))),
  ));
  await t.pumpAndSettle();
  return posts;
}

Finder get _field => find.byKey(const ValueKey('feedback-text'));
Finder get _send => find.widgetWithText(FilledButton, 'Αποστολή');
bool _enabled(WidgetTester t) => t.widget<FilledButton>(_send).onPressed != null;

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('the version, and «Τι νέο»: the newest release open, older ones folded, no dev builds', (t) async {
    await pumpAbout(t);
    expect(find.text('Έκδοση 1.1.0 (10)'), findsOneWidget);
    expect(find.text('Τι άλλαξε σε αυτή την έκδοση'), findsOneWidget);
    expect(find.text('Έκδοση 1.1.0'), findsOneWidget);
    expect(find.text('Τι νέο'), findsOneWidget);
    expect(find.text('Athens Transit v0.3.0'), findsOneWidget);
    expect(find.text('31 Οκτωβρίου'), findsOneWidget);
    expect(find.text('Νέα αρχική οθόνη'), findsOneWidget);
    expect(find.text('Athens Transit v0.2.0'), findsOneWidget);
    expect(find.text('Ειδοποιήσεις'), findsNothing);
    expect(find.textContaining('dev-65'), findsNothing);
    await _tap(t, find.text('Athens Transit v0.2.0'));
    expect(find.text('Ειδοποιήσεις'), findsOneWidget);
    await _tap(t, find.text('Athens Transit v0.3.0'));
    expect(find.text('Νέα αρχική οθόνη'), findsNothing);
    expect(find.text('Όλες οι εκδόσεις ›'), findsOneWidget);
    // The old Google Form link is gone: the form is here.
    expect(find.text('Πρότεινε μια ιδέα'), findsNothing);
    expect(find.text('Όροι χρήσης'), findsOneWidget);
  });

  testWidgets('«Τι νέο» that did not load says so and links to GitHub', (t) async {
    await pumpAbout(t, releases: () => http.Response('{"message":"rate limit"}', 403));
    expect(find.text('Δεν φορτώθηκαν.'), findsOneWidget);
    expect(find.text('Δες τες στο GitHub ›'), findsOneWidget);
  });

  testWidgets('«Τι νέο» with no releases yet says so', (t) async {
    await pumpAbout(t, releases: () => http.Response('[]', 200));
    expect(find.text('Καμία έκδοση ακόμα.'), findsOneWidget);
  });

  testWidgets('feedback: send only with 3+ characters; «Τι στέλνεται» shows it; sent, then thanks', (t) async {
    final posts = await pumpAbout(t);
    expect(find.text('Γνώμη ή πρόβλημα;'), findsOneWidget);
    expect(_enabled(t), isFalse);
    await t.enterText(_field, 'ab');
    await t.pump();
    expect(find.text('2/2000'), findsOneWidget);
    expect(_enabled(t), isFalse);
    await t.enterText(_field, 'Το 040 άργησε');
    await t.pump();
    expect(find.text('13/2000'), findsOneWidget);
    expect(_enabled(t), isTrue);

    await _tap(t, find.text('Τι στέλνεται'));
    final shown = t.widget<SelectableText>(find.byKey(const ValueKey('feedback-json'))).data!;
    final j = jsonDecode(shown) as Map<String, dynamic>;
    expect(j['text'], 'Το 040 άργησε');
    expect(j['version'], '1.1.0 (10)');
    expect(j['page'], 'app/athens/about');
    expect(j['ua'], matches(RegExp(r'^Στάσεις app · \w+ .* · 360×800 dp · 1080×2400 px$')));
    expect(j['diag'], contains('requests'));
    expect((j['diag']['requests'] as List).map((r) => r['url']), contains('api.github.com/repos/angelospk/athens-transit-app/releases'));
    expect(j.containsKey('image'), isFalse);

    await _tap(t, _send);
    expect(posts.single['text'], 'Το 040 άργησε');
    expect(posts.single['version'], '1.1.0 (10)');
    expect(posts.single.containsKey('image'), isFalse);
    expect(find.text('Ευχαριστούμε, το πήραμε!'), findsOneWidget);
    expect(find.text('Ακολούθησε το @twiceuponatimes'), findsOneWidget);

    await _tap(t, find.text('Στείλε κι άλλο'));
    expect(t.widget<TextField>(_field).controller!.text, isEmpty, reason: 'the sent draft is gone');
    expect(_enabled(t), isFalse);
  });

  testWidgets('a failed send keeps the draft and the image and says why', (t) async {
    final posts = await pumpAbout(t, pick: () async => _png, feedback: () => http.Response('{"ok":false,"error":"failed"}', 200));
    await t.enterText(_field, 'Λάθος ώρα στη στάση');
    await _tap(t, find.text('Πρόσθεσε screenshot'));
    expect(find.text('Εικόνα μαζί'), findsOneWidget);
    expect(find.text('Πρόσθεσε screenshot'), findsNothing);

    await _tap(t, find.text('Τι στέλνεται'));
    final shown = t.widget<SelectableText>(find.byKey(const ValueKey('feedback-json'))).data!;
    expect(jsonDecode(shown)['image'], {'type': 'image/png', 'data': '… 1 KB'});

    await _tap(t, _send);
    expect(posts.single['image'], {'type': 'image/png', 'data': base64Encode(_png)});
    expect(find.text('Δεν στάλθηκε. Έλεγξε τη σύνδεση και ξαναδοκίμασε σε λίγο.'), findsOneWidget);
    expect(t.widget<TextField>(_field).controller!.text, 'Λάθος ώρα στη στάση');
    expect(find.text('Εικόνα μαζί'), findsOneWidget);
    expect(_enabled(t), isTrue, reason: 'it can be sent again');

    await _tap(t, find.byTooltip('Αφαίρεση εικόνας'));
    expect(find.text('Εικόνα μαζί'), findsNothing);
    expect(find.text('Πρόσθεσε screenshot'), findsOneWidget);
  });

  for (final (error, says) in [
    ('busy', 'Πολλά μηνύματα αυτή τη στιγμή. Ξαναδοκίμασε σε ένα λεπτό.'),
    ('bad_image', 'Η εικόνα δεν έγινε δεκτή. Αφαίρεσέ την ή δοκίμασε άλλη.'),
  ]) {
    testWidgets('the script says $error: its own words', (t) async {
      await pumpAbout(t, feedback: () => http.Response('{"ok":false,"error":"$error"}', 200));
      await t.enterText(_field, 'abc');
      await _tap(t, _send);
      expect(find.text(says), findsOneWidget);
    });
  }

  for (final (name, PickImage pick, String? says) in <(String, PickImage, String?)>[
    ('not an image', () async => Uint8List.fromList(utf8.encode('GIF89a not ours')), 'Η εικόνα δεν διαβάστηκε. Δοκίμασε άλλη.'),
    ('the picker fails', () async => throw Exception('no access'), 'Η εικόνα δεν διαβάστηκε. Δοκίμασε άλλη.'),
    ('too large', () async => Uint8List(maxImageBytes + 1)..setAll(0, [0xff, 0xd8, 0xff]), 'Η εικόνα είναι πολύ μεγάλη. Δοκίμασε άλλη.'),
    ('none picked', () async => null, null),
  ]) {
    testWidgets('a screenshot that cannot go: $name', (t) async {
      await pumpAbout(t, pick: pick);
      await _tap(t, find.text('Πρόσθεσε screenshot'));
      expect(find.text('Εικόνα μαζί'), findsNothing);
      expect(find.text('Πρόσθεσε screenshot'), findsOneWidget);
      if (says != null) expect(find.text(says), findsOneWidget);
      expect(find.textContaining('Η εικόνα '), says == null ? findsNothing : findsOneWidget);
    });
  }

  test('the device line', () {
    expect(deviceLine('android', '14', const Size(411.4, 914.3), 2.625), 'Στάσεις app · android 14 · 411×914 dp · 1080×2400 px');
  });
}
