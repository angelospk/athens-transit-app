import 'dart:convert';

import 'package:athens_transit/background/disruption_push.dart';
import 'package:athens_transit/data/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'posts at most 30 eligible favourites and promotes the next line',
    () async {
      final lines = List.generate(31, (i) => '${100 + i}');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        stateKey,
        jsonEncode({
          'myLines': [...lines.take(30).toList().reversed, 'stasy:M1', 'stasy:M1'],
        }),
      );
      final store = AppStore(prefs);
      final posts = <Map<String, dynamic>>[];
      final keys = <String?>[];
      final push = DisruptionPush(
        store,
        askPermission: () async => true,
        register: () async => (token: 'ab' * 32, env: 'sandbox'),
        client: MockClient((req) async {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          posts.add(body);
          keys.add(req.headers['authorization']);
          return http.Response(
            '',
            (body['lines'] as List).length <= 30 ? 201 : 400,
          );
        }),
      );
      addTearDown(push.dispose);

      await push.setEnabled(true);
      expect(posts.single['lines'], [
        for (final line in lines.take(30)) 'oasa:$line',
      ]);
      expect(push.value, DisruptionStatus.active);

      // The Settings flow can encounter previously saved lists above today's star limit.
      store.myLines.insert(0, lines.last);
      await push.sync();
      expect(posts, hasLength(1));
      expect(push.value, DisruptionStatus.activeLimited);

      expect(store.toggleMyLine(lines.first), isTrue);
      await push.sync();
      expect(posts.last['lines'], [
        for (final line in lines.skip(1)) 'oasa:$line',
      ]);
      expect(keys.first, matches(RegExp(r'^Bearer [a-f0-9]{64}$')));
      expect(keys.last, keys.first);
      expect(posts.last.containsKey('id'), isFalse);
      expect(
        posts.last['revision'],
        greaterThan(posts.first['revision'] as int),
      );
      expect(posts, hasLength(2));
      expect(push.value, DisruptionStatus.active);
    },
  );

  test(
    'includes STASY rail IDs in both scripts and accepts official STASY links',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final store = AppStore(prefs);
      const rail = ['M1', 'M2', 'M3', 'T6', 'T7', 'Μ1', 'Μ2', 'Μ3', 'Τ6', 'Τ7'];
      store.myLines = [
        ...rail,
        '040',
        '19Β',
        'Α1',
        '871Τ',
        'Τ1',
        'M9',
        'stasy:M3',
      ];
      final requests = <http.Request>[];
      final push = DisruptionPush(
        store,
        askPermission: () async => true,
        register: () async => (token: 'ab' * 32, env: 'sandbox'),
        client: MockClient((req) async {
          requests.add(req);
          return http.Response('', req.method == 'POST' ? 201 : 204);
        }),
      );
      addTearDown(push.dispose);

      await push.setEnabled(true);
      final registered = jsonDecode(requests.single.body) as Map;
      expect(registered['lines'], [
        'oasa:040',
        'oasa:19Β',
        'oasa:871Τ',
        'oasa:M1',
        'oasa:M2',
        'oasa:M3',
        'oasa:M9',
        'oasa:T6',
        'oasa:T7',
        'oasa:Α1',
        'oasa:Μ1',
        'oasa:Μ2',
        'oasa:Μ3',
        'oasa:Τ1',
        'oasa:Τ6',
        'oasa:Τ7',
      ]);
      const stasyUrl =
          'https://www.stasy.gr/wp-content/uploads/2026/12/holiday.pdf';
      for (final line in rail) {
        final link = disruptionLink('disruption:oasa:$line|$stasyUrl');
        expect(link?.line, 'oasa:$line');
        expect(link?.notice.toString(), stasyUrl);
      }
      expect(
        disruptionLink(
          'disruption:oasa:M2|https://www.stasy.gr.evil.example/holiday.pdf',
        ),
        isNull,
      );
      expect(
        disruptionLink('disruption:oasa:M2|http://www.stasy.gr/holiday.pdf'),
        isNull,
      );

      store.myLines = ['stasy:M3'];
      await push.sync();
      expect(requests, hasLength(2));
      expect(requests.last.method, 'DELETE');
      expect(requests.last.url.path, '/line-disruptions');
      expect(
        requests.last.headers['authorization'],
        requests.first.headers['authorization'],
      );
      expect(push.value, DisruptionStatus.waitingForLines);
      expect(push.enabled, isTrue);
    },
  );

  test('a rejected update stops retrying across restarts but can recover or unsubscribe', () async {
    final prefs = await SharedPreferences.getInstance();
    final store = AppStore(prefs)..toggleMyLine('154');
    final requests = <http.Request>[];
    var status = 201;
    List<dynamic>? serverLines;
    DisruptionPush create() => DisruptionPush(
      store,
      askPermission: () async => true,
      register: () async => (token: 'ab' * 32, env: 'sandbox'),
      client: MockClient((req) async {
        requests.add(req);
        if (req.method == 'DELETE') {
          serverLines = null;
          return http.Response('', 204);
        }
        if (status == 201) serverLines = jsonDecode(req.body)['lines'] as List;
        return http.Response('', status);
      }),
    );

    final first = create();
    await first.setEnabled(true);
    final id = requests.single.headers['authorization'];
    store.toggleMyLine('227');
    status = 400;
    await first.sync();
    expect(serverLines, ['oasa:154']);
    expect(first.enabled, isTrue);
    expect(first.value, DisruptionStatus.rejected);
    await first.sync(refreshToken: true);
    expect(requests, hasLength(2));
    first.dispose();

    final restored = create();
    addTearDown(restored.dispose);
    await restored.sync();
    expect(requests, hasLength(2));
    expect(restored.value, DisruptionStatus.rejected);

    store.toggleMyLine('040');
    status = 201;
    await restored.sync();
    expect(restored.value, DisruptionStatus.active);
    expect(requests.last.headers['authorization'], id);
    expect(serverLines, ['oasa:040', 'oasa:154', 'oasa:227']);

    store.toggleMyLine('550');
    status = 400;
    await restored.sync();
    await restored.setEnabled(false);
    expect(requests.last.method, 'DELETE');
    expect(requests.last.headers['authorization'], id);
    expect(serverLines, isNull);
    expect(restored.value, DisruptionStatus.idle);
  });

  for (final status in [408, 429, 503]) {
    test(
      'retries HTTP $status with the same subscription capability',
      () async {
        final prefs = await SharedPreferences.getInstance();
        final store = AppStore(prefs)..toggleMyLine('154');
        final ids = <Object?>[];
        final push = DisruptionPush(
          store,
          askPermission: () async => true,
          register: () async => (token: 'ab' * 32, env: 'sandbox'),
          client: MockClient((req) async {
            ids.add(req.headers['authorization']);
            return http.Response('', ids.length == 1 ? status : 201);
          }),
        );
        addTearDown(push.dispose);

        await push.setEnabled(true);
        expect(push.value, DisruptionStatus.pending);
        await push.sync();
        expect(ids, [ids.first, ids.first]);
        expect(push.value, DisruptionStatus.active);
      },
    );
  }

  test(
    'an unconfirmed registration can still be unsubscribed after restart',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final store = AppStore(prefs)..toggleMyLine('154');
      final requests = <http.Request>[];
      DisruptionPush create() => DisruptionPush(
        store,
        askPermission: () async => true,
        register: () async => (token: 'ab' * 32, env: 'sandbox'),
        client: MockClient((req) async {
          requests.add(req);
          if (req.method == 'POST') throw http.ClientException('response lost');
          return http.Response('', 204);
        }),
      );

      final first = create();
      await first.sync();
      expect(requests, isEmpty);
      await first.setEnabled(true);
      expect(first.value, DisruptionStatus.pending);
      final id = requests.single.headers['authorization'];
      first.dispose();

      final restored = create();
      addTearDown(restored.dispose);
      expect(restored.enabled, isTrue);
      await restored.setEnabled(false);
      expect(restored.enabled, isFalse);
      expect(requests.last.method, 'DELETE');
      expect(requests.last.headers['authorization'], id);
      expect(restored.value, DisruptionStatus.idle);
    },
  );

  test(
    'offline Delete All retains only the pending deletion until restart',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final store = AppStore(prefs)..toggleMyLine('154');
      final requests = <http.Request>[];
      var offline = true;
      DisruptionPush create() => DisruptionPush(
        store,
        askPermission: () async => true,
        register: () async => (token: 'ab' * 32, env: 'sandbox'),
        client: MockClient((req) async {
          requests.add(req);
          if (req.method == 'POST') return http.Response('', 201);
          if (offline) throw http.ClientException('lost response');
          return http.Response('', 204);
        }),
      );
      final push = create();
      await push.setEnabled(true);
      final original = requests.single.headers['authorization'];
      await push.reset();
      push.dispose();
      await prefs.reload();
      expect(prefs.getKeys(), {'disruption_push_key'});
      expect(store.myLines, isEmpty);
      final restored = create();
      addTearDown(restored.dispose);
      expect(restored.enabled, isFalse);
      offline = false;
      await restored.sync();
      expect(requests.last.method, 'DELETE');
      expect(requests.last.headers['authorization'], original);
      expect(prefs.getKeys(), isEmpty);
      store.toggleMyLine('154');
      await restored.setEnabled(true);
      expect(requests.last.headers['authorization'], isNot(original));
    },
  );

  test(
    'a lost DELETE is confirmed before opting back in under a new key',
    () async {
      final store = AppStore(await SharedPreferences.getInstance())
        ..toggleMyLine('154');
      final requests = <http.Request>[];
      final push = DisruptionPush(
        store,
        askPermission: () async => true,
        register: () async => (token: 'ab' * 32, env: 'sandbox'),
        client: MockClient((req) async {
          requests.add(req);
          return http.Response(
            '',
            req.method == 'POST'
                ? 201
                : requests.length == 2
                ? 503
                : 204,
          );
        }),
      );
      addTearDown(push.dispose);
      await push.setEnabled(true);
      await push.setEnabled(false);
      await push.setEnabled(true);
      expect(requests.map((r) => r.method), [
        'POST',
        'DELETE',
        'DELETE',
        'POST',
      ]);
      expect(
        requests[2].headers['authorization'],
        requests.first.headers['authorization'],
      );
      expect(
        requests.last.headers['authorization'],
        isNot(requests.first.headers['authorization']),
      );
    },
  );

  test('favourite line push routes accept only OASA line IDs', () {
    const url = 'https://www.oasa.gr/blog/notice/';
    expect(disruptionLink('disruption:oasa:Α1|$url'), (
      line: 'oasa:Α1',
      notice: Uri.parse(url),
    ));
    expect(disruptionLink('disruption:stasy:M2|$url'), isNull);
    expect(disruptionLink('disruption:oasa:154/other|$url'), isNull);
    expect(
      disruptionLink(
        'disruption:oasa:154|https://www.oasa.gr.example.com/blog/a',
      ),
      isNull,
    );
    expect(
      disruptionLink('disruption:oasa:154|http://www.oasa.gr/blog/a'),
      isNull,
    );
    expect(disruptionLink('trip:1234'), isNull);
  });
}
