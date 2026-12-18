// #37: an iPhone's stop alerts live on the push server. The phone sends each wanted rule once, sends it
// again when it changes, deletes it when it is gone, and never runs the foreground task for it.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/background/ios_push.dart';
import 'package:athens_transit/background/service.dart' show serviceWatches, wantsService;
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/rules.dart';
import 'package:athens_transit/core/tglink.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

final ix = TripIndex(v: '2026-07-08', s: [for (var k = 0; k < 10; k++) ('S$k', 38.0, 23.7)], l: {
  '622': {'5433': [0, 1, 2, 3]},
});

final now = DateTime.utc(2026, 12, 7, 7, 40); // Monday 09:40 Athens
final nowS = now.millisecondsSinceEpoch ~/ 1000;

Rule stopRule(String id, {int n = 3, bool enabled = true, RuleKind kind = RuleKind.arrive, int? untilS, int days = 0, int start = 0, int end = 0, String city = 'athens', bool live = true, bool everyBus = false}) => Rule(
      id: id,
      line: '622',
      variant: '5433',
      stopIndex: 2,
      stopId: 'S2',
      stopName: 'STOP',
      mode: AlertMode.stops,
      n: n,
      days: days,
      startMin: start,
      endMin: end,
      untilS: days == 0 ? (untilS ?? nowS + 5400) : null,
      enabled: enabled,
      kind: kind,
      city: city,
      live: live,
      everyBus: everyBus,
    );

class FakeDevice implements PushDevice {
  DeviceToken? token = (token: 'abcd01', env: 'sandbox');
  String? la = 'la01';
  final started = <String>[];
  final ended = <String?>[];
  int registers = 0;

  @override
  Future<DeviceToken?> register() async {
    registers++;
    return token;
  }

  @override
  Future<String?> startActivity(Rule r) async {
    started.add(r.id);
    return la;
  }

  @override
  Future<void> endActivity(String? ruleId) async => ended.add(ruleId);
}

class Server {
  final posts = <Map<String, dynamic>>[];
  final deletes = <String>[];
  int postStatus = 201, deleteStatus = 204;
  String postError = '';
  bool offline = false;
  int _next = 0;

  late final client = MockClient((req) async {
    if (offline) throw const SocketException('offline');
    if (req.method == 'POST' && req.url.toString() == 'https://push.test/alerts') {
      posts.add(jsonDecode(req.body) as Map<String, dynamic>);
      if (postStatus != 201) {
        return http.Response(postError.isEmpty ? '' : jsonEncode({'error': postError}), postStatus);
      }
      return http.Response(jsonEncode({'id': 'remote${++_next}', 'until': nowS + 5400}), 201);
    }
    if (req.method == 'DELETE' && req.url.path.startsWith('/alerts/')) {
      deletes.add(req.url.pathSegments.last);
      return http.Response('', deleteStatus);
    }
    return http.Response('', 404);
  });
}

void main() {
  late SharedPreferences prefs;
  late FakeDevice device;
  late Server server;
  late PushAlerts push;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    device = FakeDevice();
    server = Server();
    push = PushAlerts(prefs: prefs, device: device, index: (_) async => ix, client: server.client, url: 'https://push.test/');
  });

  test('a suspended stop in the index still allows iOS registration and retry', () async {
    final closed = TripIndex(v: '2026-11-18-closed-400507', s: ix.s, l: ix.l);
    push = PushAlerts(prefs: prefs, device: device, index: (_) async => closed, client: server.client, url: 'https://push.test/');
    final rules = [stopRule('a')];
    server.postStatus = 503;
    await push.sync(rules, now: now);
    expect(server.posts.single['p'], '31qw7nod0xsp86300002');
    expect(push.statusOf('a'), PushStatus.pending);
    server.postStatus = 201;
    await push.sync(rules, now: now);
    expect(push.statusOf('a'), PushStatus.registered);
    expect(server.posts, hasLength(2));
    final weekly = encodeRule(closed, stopRule('w', days: 31, start: 480, end: 540))!;
    expect(decodeAlert(closed, weekly).rep, (days: 31, start: 480, len: 60));
    expect(decodeAlert(ix, weekly).why, 'old');
  });

  test('a new stop alert goes to the server once: payload, city, rule, device token, Live Activity, language', () async {
    final r = stopRule('a');
    await push.sync([r], now: now, lang: 'en');
    expect(server.posts, [
      {
        'p': encodeRule(ix, r),
        'city': 'athens',
        'everyBus': false,
        'until': nowS + 5400,
        'rule': {'mode': 'stops', 'n': 3, 'kind': 'arrive'},
        'apns': {'token': 'abcd01', 'env': 'sandbox', 'la': 'la01', 'lang': 'en'},
      }
    ]);
    expect(device.started, ['a']);
    expect(push.registered, {'a'});
    // Unchanged: nothing is sent again, no new Live Activity.
    await push.sync([r], now: now.add(const Duration(minutes: 1)), lang: 'en');
    expect(server.posts, hasLength(1));
    expect(device.started, ['a']);
    expect(server.deletes, isEmpty);
  });

  test('the server knows the lifecycle: everyBus always, until only for a one-off', () async {
    await push.sync([stopRule('a', everyBus: true, untilS: nowS + 600), stopRule('w', days: 0x1F, start: 420, end: 480)], now: now);
    expect(server.posts[0]['everyBus'], isTrue);
    expect(server.posts[0]['until'], nowS + 600);
    expect(server.posts[1]['everyBus'], isFalse);
    expect(server.posts[1].containsKey('until'), isFalse);
  });

  test('«Για κάθε λεωφορείο» turned on or off, or a new end: sent again, the old alert deleted', () async {
    await push.sync([stopRule('a')], now: now);
    await push.sync([stopRule('a', everyBus: true)], now: now);
    expect(server.posts, hasLength(2));
    expect(server.posts.last['everyBus'], isTrue);
    expect(server.deletes, ['remote1']);
    await push.sync([stopRule('a')], now: now);
    expect(server.posts, hasLength(3));
    expect(server.posts.last['everyBus'], isFalse);
    expect(server.deletes, ['remote1', 'remote2']);
    await push.sync([stopRule('a', untilS: nowS + 7200)], now: now);
    expect(server.posts, hasLength(4));
    expect(server.posts.last['until'], nowS + 7200);
    expect(server.deletes, ['remote1', 'remote2', 'remote3']);
    expect(push.registered, {'a'});
    expect(device.started, ['a'], reason: 'one Live Activity for the window');
  });

  test('a once alert the server ended after its bus is not sent again when the app opens', () async {
    final r = stopRule('a');
    await push.sync([r], now: now);
    // The bus came and went; the server ended the alert and its Live Activity. The app opens later, twice.
    for (final m in [25, 40]) {
      await push.sync([r], now: now.add(Duration(minutes: m)));
    }
    expect(server.posts, hasLength(1));
    expect(server.deletes, isEmpty);
    expect(device.started, ['a'], reason: 'no second Live Activity within its 8 h');
  });

  test('a refused alert is tried again once «Για κάθε λεωφορείο» changes', () async {
    server.postStatus = 400;
    server.postError = 'bad';
    await push.sync([stopRule('a')], now: now);
    await push.sync([stopRule('a')], now: now);
    expect(server.posts, hasLength(1));
    server.postStatus = 201;
    server.postError = '';
    await push.sync([stopRule('a', everyBus: true)], now: now);
    expect(server.posts, hasLength(2));
    expect(push.registered, {'a'});
  });

  test('a changed rule is sent again, then the old one deleted', () async {
    await push.sync([stopRule('a', n: 3)], now: now);
    await push.sync([stopRule('a', n: 5)], now: now);
    expect(server.posts, hasLength(2));
    expect(server.deletes, ['remote1']);
    expect(push.registered, {'a'});
    // The new language is a change too (the server writes the hits in it).
    await push.sync([stopRule('a', n: 5)], now: now, lang: 'en');
    expect(server.posts, hasLength(3));
  });

  test('deleted, turned off or stopped: deleted on the server, its Live Activity ended', () async {
    await push.sync([stopRule('a'), stopRule('b'), stopRule('c')], now: now);
    expect(server.posts, hasLength(3));
    await push.sync([stopRule('b', enabled: false), stopRule('c')], now: now, stopped: {'c'});
    expect(server.deletes.toSet(), {'remote1', 'remote2', 'remote3'});
    expect(device.ended.toSet(), {'a', 'b', 'c'});
    expect(push.registered, isEmpty);
    expect(prefs.getString(pushKey), isNull);
  });

  test('a run-out one-off is deleted; rides and followed trips stay with the phone', () async {
    await push.sync([stopRule('a', untilS: nowS - 1), stopRule('r', kind: RuleKind.ride), stopRule('b', kind: RuleKind.board)], now: now);
    expect(server.posts, isEmpty);
    expect(device.registers, 0); // nothing wanted: no token asked
  });

  test('without Live Activities (old iOS, turned off) the alert still goes, without la', () async {
    device.la = null;
    await push.sync([stopRule('a')], now: now);
    expect((server.posts.single['apns'] as Map).containsKey('la'), isFalse);
    expect(push.registered, {'a'});
    // The live card switched off for the rule: no Live Activity asked.
    await push.sync([stopRule('b', live: false)], now: now);
    expect(device.started, ['a']);
  });

  test('a weekly rule goes with its schedule; its Live Activity only inside its window', () async {
    // Weekdays 07:00-08:00 Athens: now (09:40) is outside.
    final r = stopRule('w', days: 0x1F, start: 420, end: 480);
    await push.sync([r], now: now);
    final p = server.posts.single['p'] as String;
    expect(p[0], '2');
    expect(decodeAlert(ix, p).rep, (days: 31, start: 420, len: 60));
    expect(device.started, isEmpty);
    expect(server.posts.single['apns'], isNot(contains('la')));
    // Inside the window (Tuesday 07:10 Athens): a Live Activity, sent with the alert again.
    await push.sync([r], now: DateTime.utc(2026, 12, 8, 5, 10));
    expect(device.started, ['w']);
    expect(server.posts, hasLength(2));
    expect((server.posts.last['apns'] as Map)['la'], 'la01');
    expect(server.deletes, ['remote1']);
  });

  test('no notification permission or token: nothing is sent', () async {
    device.token = null;
    await push.sync([stopRule('a')], now: now);
    expect(server.posts, isEmpty);
    expect(device.started, isEmpty);
    expect(push.registered, isEmpty);
  });

  test('a server that is down (503) or no network: Live Activity is ended, nothing saved, next sync tries again (#66)', () async {
    server.postStatus = 503;
    server.postError = 'updating';
    await push.sync([stopRule('a')], now: now);
    expect(push.registered, isEmpty);
    expect(device.ended, ['a']);
    server.postStatus = 201;
    server.postError = '';
    server.offline = true;
    await push.sync([stopRule('a')], now: now);
    expect(push.registered, isEmpty);
    expect(device.ended, ['a', 'a']);
    server.offline = false;
    await push.sync([stopRule('a')], now: now);
    expect(push.registered, {'a'});
  });

  test('permanent 400 bad or 409 old ends Live Activity and does not retry until payload or index changes (#66)', () async {
    var currentIx = ix;
    final p = PushAlerts(prefs: prefs, device: device, index: (_) async => currentIx, client: server.client, url: 'https://push.test/');
    server.postStatus = 409;
    server.postError = 'old';
    await p.sync([stopRule('a')], now: now);
    expect(p.registered, isEmpty);
    expect(device.ended, ['a']);
    expect(server.posts, hasLength(1));
    // Same stale index: skipped without starting another Live Activity or hammering the server.
    await p.sync([stopRule('a')], now: now);
    expect(server.posts, hasLength(1));
    expect(device.started, ['a']);
    // Fresh stop index arrives: payload changes, so the next sync registers cleanly.
    currentIx = TripIndex(v: '2026-12-10', s: ix.s, l: ix.l);
    server.postStatus = 201;
    server.postError = '';
    await p.sync([stopRule('a')], now: now);
    expect(server.posts, hasLength(2));
    expect(p.registered, {'a'});
  });

  test('400 bad stops retrying for the same rule; 409 full remains transient (#66)', () async {
    server.postStatus = 400;
    server.postError = 'bad';
    await push.sync([stopRule('a')], now: now);
    expect(device.ended, ['a']);
    await push.sync([stopRule('a')], now: now);
    expect(server.posts, hasLength(1));
    // 409 full is transient and retries on the next sync.
    server.postStatus = 409;
    server.postError = 'full';
    await push.sync([stopRule('b')], now: now);
    expect(device.ended, ['a', 'b']);
    server.postStatus = 201;
    server.postError = '';
    await push.sync([stopRule('b')], now: now);
    expect(push.registered, {'b'});
  });

  test('409 old refreshes trips.json once and registers on the very first sync (#66)', () async {
    final freshIx = TripIndex(v: '2026-11-18', s: ix.s, l: ix.l);
    var refreshes = 0;
    final freshP = encodeRule(freshIx, stopRule('a'));
    final client = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      if (body['p'] != freshP) return http.Response(jsonEncode({'error': 'old'}), 409);
      return http.Response(jsonEncode({'id': 'remote1', 'until': nowS + 5400}), 201);
    });
    final p = PushAlerts(
      prefs: prefs,
      device: device,
      index: (_) async => ix, // stale cached trips.json
      refreshIndex: (_) async {
        refreshes++;
        return freshIx;
      },
      client: client,
      url: 'https://push.test/',
    );
    await p.sync([stopRule('a')], now: now);
    expect(refreshes, 1);
    expect(p.registered, {'a'});
    expect(device.started, ['a']);
    expect(device.ended, isEmpty); // Live Activity kept alive since the retry succeeded
  });

  group('registration status the UI reads (iOS alert feedback)', () {
    test('a rule the slow sync already settled keeps its result when another rule stalls', () async {
      final gate = Completer<void>();
      var n = 0;
      final slow = PushAlerts(prefs: prefs, device: device, index: (_) async => ix, url: 'https://push.test/',
          client: MockClient((req) async {
        if (++n == 2) await gate.future; // the second rule's POST hangs
        return http.Response(jsonEncode({'id': 'r$n', 'until': nowS + 5400}), 201);
      }));
      unawaited(slow.sync([stopRule('a'), stopRule('b')], now: now));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(await slow.statusAfterSync('a', max: const Duration(milliseconds: 50)), PushStatus.registered);
      expect(await slow.statusAfterSync('b', max: const Duration(milliseconds: 50)), PushStatus.pending);
      gate.complete();
      await slow.idle;
    });

    test('a slow server: statusAfterSync gives up after its limit and says pending (the sheet never hangs)', () async {
      final gate = Completer<void>();
      final slow = PushAlerts(prefs: prefs, device: device, index: (_) async => ix, url: 'https://push.test/',
          client: MockClient((req) async {
        await gate.future;
        return http.Response(jsonEncode({'id': 'r1', 'until': nowS + 5400}), 201);
      }));
      unawaited(slow.sync([stopRule('a')], now: now));
      expect(await slow.statusAfterSync('a', max: const Duration(milliseconds: 50)), PushStatus.pending);
      gate.complete();
      await slow.idle;
      expect(await slow.statusAfterSync('a'), PushStatus.registered);
    });

    test('201 with an id: registered; an unchanged rule stays registered', () async {
      await push.sync([stopRule('a')], now: now);
      expect(push.statusOf('a'), PushStatus.registered);
      await push.sync([stopRule('a')], now: now);
      expect(push.statusOf('a'), PushStatus.registered);
      expect(push.statusOf('unknown'), isNull);
    });

    test('503 updating: pending, then registered when the server is back', () async {
      server.postStatus = 503;
      server.postError = 'updating';
      await push.sync([stopRule('a')], now: now);
      expect(push.statusOf('a'), PushStatus.pending);
      expect(push.registered, isEmpty);
      server.postStatus = 201;
      server.postError = '';
      await push.sync([stopRule('a')], now: now);
      expect(push.statusOf('a'), PushStatus.registered);
    });

    test('a network error, 408, 429 and 409 full: pending', () async {
      server.offline = true;
      await push.sync([stopRule('a')], now: now);
      expect(push.statusOf('a'), PushStatus.pending);
      server.offline = false;
      for (final (code, err) in [(408, ''), (429, ''), (409, 'full')]) {
        server.postStatus = code;
        server.postError = err;
        await push.sync([stopRule('a')], now: now);
        expect(push.statusOf('a'), PushStatus.pending, reason: '$code $err');
      }
    });

    test('no device token or no trip index yet: pending', () async {
      device.token = null;
      await push.sync([stopRule('a')], now: now);
      expect(push.statusOf('a'), PushStatus.pending);
      final noIx = PushAlerts(prefs: prefs, device: FakeDevice(), index: (_) async => null, client: server.client, url: 'https://push.test/');
      await noIx.sync([stopRule('b')], now: now);
      expect(noIx.statusOf('b'), PushStatus.pending);
    });

    test('400 bad: refused, and still refused when the same payload is skipped', () async {
      server.postStatus = 400;
      server.postError = 'bad';
      await push.sync([stopRule('a')], now: now);
      expect(push.statusOf('a'), PushStatus.refused);
      await push.sync([stopRule('a')], now: now);
      expect(server.posts, hasLength(1));
      expect(push.statusOf('a'), PushStatus.refused);
    });

    test('409 old after the refresh-and-retry path: refused', () async {
      final freshIx = TripIndex(v: '2026-11-18', s: ix.s, l: ix.l);
      server.postStatus = 409;
      server.postError = 'old';
      final p = PushAlerts(
          prefs: prefs, device: device, index: (_) async => ix, refreshIndex: (_) async => freshIx, client: server.client, url: 'https://push.test/');
      await p.sync([stopRule('a')], now: now);
      expect(server.posts, hasLength(2)); // the first try and the retry with the fresh index
      expect(p.statusOf('a'), PushStatus.refused);
    });

    test('a rule that is no longer wanted loses its status', () async {
      await push.sync([stopRule('a')], now: now);
      await push.sync([], now: now);
      expect(push.statusOf('a'), isNull);
    });

    test('idle completes after the sync in flight, so the caller reads the final status', () async {
      server.postStatus = 503;
      unawaited(push.sync([stopRule('a')], now: now));
      await push.idle;
      expect(push.statusOf('a'), PushStatus.pending);
    });
  });

  test('a delete that fails is kept and tried again', () async {
    await push.sync([stopRule('a')], now: now);
    server.deleteStatus = 503;
    await push.sync([], now: now);
    expect(push.registered, {'a'});
    server.deleteStatus = 404; // gone already counts as deleted
    await push.sync([], now: now);
    expect(push.registered, isEmpty);
    expect(server.deletes, ['remote1', 'remote1']);
  });

  test('the server ended it (until passed): sent again while the rule still wants it', () async {
    await push.sync([stopRule('a', untilS: nowS + 3 * 3600)], now: now);
    await push.sync([stopRule('a', untilS: nowS + 3 * 3600)], now: now.add(const Duration(hours: 2)));
    expect(server.posts, hasLength(2));
  });

  test('«Διαγραφή όλων» deletes every alert and ends every push Live Activity', () async {
    await push.sync([stopRule('a'), stopRule('b')], now: now);
    expect(await push.clearAll(), isEmpty);
    expect(server.deletes.toSet(), {'remote1', 'remote2'});
    expect(device.ended, [null]);
    expect(prefs.getString(pushKey), isNull);
  });

  test('«Διαγραφή όλων» offline: the ids are kept past the clearing and deleted on the next sync', () async {
    await push.sync([stopRule('a')], now: now);
    server.offline = true;
    final left = await push.clearAll();
    expect(left, ['remote1']);
    await prefs.clear(); // AppStore.reset
    await push.keep(left);
    expect(push.registered, isEmpty); // not a rule
    server.offline = false;
    await push.sync([], now: now);
    expect(server.deletes, ['remote1']);
    expect(prefs.getString(pushKey), isNull);
  });

  test('a rotated Live Activity token is sent again', () async {
    await push.sync([stopRule('a')], now: now);
    await push.laRotated('a', 'la02');
    await push.sync([stopRule('a')], now: now);
    expect(server.posts, hasLength(2));
    expect((server.posts.last['apns'] as Map)['la'], 'la02');
    expect(device.started, ['a']); // the same Live Activity
  });

  test('a rotation during a sync in flight is not overwritten by that sync', () async {
    await push.sync([stopRule('a')], now: now);
    // A slow server: the sync is still waiting on its post when ActivityKit rotates the token.
    var hold = Completer<void>();
    final slow = PushAlerts(
      prefs: prefs,
      device: device,
      index: (_) async => ix,
      client: MockClient((req) async {
        await hold.future;
        return server.client.send(http.Request(req.method, req.url)..body = req.body).then(http.Response.fromStream);
      }),
      url: 'https://push.test/',
    );
    final syncing = slow.sync([stopRule('a', n: 5)], now: now); // a change: posts, then saves its copy of the records
    await Future<void>.delayed(Duration.zero);
    final rotating = slow.laRotated('a', 'la02');
    hold.complete();
    await Future.wait([syncing, rotating]);
    final saved = jsonDecode(prefs.getString(pushKey)!) as Map<String, dynamic>;
    expect((saved['a'] as Map)['la'], 'la02');
    expect((saved['a'] as Map)['sent'], '', reason: 'the rotated token is sent on the next sync');
    hold = Completer()..complete();
    await slow.sync([stopRule('a', n: 5)], now: now);
    expect((server.posts.last['apns'] as Map)['la'], 'la02');
  });

  test('a weekly rule is not sent again when the server\'s until passes between windows', () async {
    final r = stopRule('w', days: 0x1F, start: 420, end: 480);
    await push.sync([r], now: now); // the server answers until = now + 1.5 h
    await push.sync([r], now: now.add(const Duration(hours: 3)));
    await push.sync([r], now: now.add(const Duration(hours: 6)));
    expect(server.posts, hasLength(1));
    expect(server.deletes, isEmpty);
  });

  test('a replaced alert whose old delete fails is kept and deleted on the next sync', () async {
    await push.sync([stopRule('a', n: 3)], now: now);
    server.deleteStatus = 503;
    await push.sync([stopRule('a', n: 5)], now: now);
    expect(server.posts, hasLength(2));
    expect(server.deletes, ['remote1']);
    expect(push.registered, {'a'});
    server.deleteStatus = 204;
    await push.sync([stopRule('a', n: 5)], now: now);
    expect(server.deletes, ['remote1', 'remote1']);
    expect(server.posts, hasLength(2), reason: 'the new alert stays');
    final saved = jsonDecode(prefs.getString(pushKey)!) as Map<String, dynamic>;
    expect(saved.keys, ['a']);
    expect((saved['a'] as Map)['id'], 'remote2');
  });

  test('a rule the index does not know is not sent', () async {
    await push.sync([stopRule('a').copyWith(line: '999')], now: now);
    expect(server.posts, isEmpty);
  });

  test('two syncs at once register a rule once', () async {
    await Future.wait([push.sync([stopRule('a')], now: now), push.sync([stopRule('a')], now: now)]);
    expect(server.posts, hasLength(1));
  });

  test('non-Greek locales fall back to en for the push server', () async {
    await push.sync([stopRule('a')], now: now, lang: 'de');
    expect((server.posts.single['apns'] as Map)['lang'], 'en');
  });

  test('v3 rule: minutes mode, leave kind, lateMin and exact windows (>4h and 23:55-23:59) go to the server', () async {
    final leaveMin = stopRule('l', kind: RuleKind.leave).copyWith(mode: AlertMode.minutes, n: 12, lateMin: 5);
    final longWin = stopRule('w', days: 0x1F, start: 360, end: 1320); // 06:00–22:00 (16 h)
    final lateNight = stopRule('n', days: 0x01, start: 1435, end: 1439); // 23:55–23:59 (4 min)
    await push.sync([leaveMin, longWin, lateNight], now: now);
    expect(server.posts, hasLength(3));
    expect(server.posts[0]['rule'], {'mode': 'minutes', 'n': 12, 'kind': 'leave', 'lateMin': 5});
    expect(server.posts[1]['rule'], {
      'mode': 'stops',
      'n': 3,
      'kind': 'arrive',
      'window': {'days': 0x1F, 'startMin': 360, 'endMin': 1320},
    });
    // 23:55–23:59 does not fit the quantized `2...` link format, so it falls back to a `1...` link + exact rule.window.
    expect((server.posts[2]['p'] as String).startsWith('1'), isTrue);
    expect(server.posts[2]['rule'], {
      'mode': 'stops',
      'n': 3,
      'kind': 'arrive',
      'window': {'days': 0x01, 'startMin': 1435, 'endMin': 1439},
    });
    // Changing lateMin or kind triggers a re-post.
    await push.sync([leaveMin.copyWith(lateMin: 10), longWin, lateNight], now: now);
    expect(server.posts, hasLength(4));
    expect((server.posts.last['rule'] as Map)['lateMin'], 10);
  });

  test('offline deletion of a legacy recurring record (past until, sent starting with 2) is retried when back online', () async {
    await prefs.setString(
      pushKey,
      jsonEncode({
        'old_weekly': {'id': 'legacy1', 'until': nowS - 3600, 'sent': '2abc31f000400001|athens|el|abcd01|sandbox||false|'},
      }),
    );
    server.offline = true;
    await push.sync(const [], now: now);
    // Must NOT drop the record as expired: it is recurring and still lives on the server.
    expect(prefs.getString(pushKey), contains('legacy1'));
    server.offline = false;
    await push.sync(const [], now: now);
    expect(server.deletes, ['legacy1']);
    expect(prefs.getString(pushKey), isNull);
  });

  group('one Live Activity at a time (#37, #60)', () {
    late Map<String, int?> eta;
    setUp(() {
      eta = {};
      push = PushAlerts(
          prefs: prefs, device: device, index: (_) async => ix, client: server.client, url: 'https://push.test/', nextBus: (r) async => eta[r.id]);
    });

    test('two live stop alerts: only the one whose bus comes soonest gets it', () async {
      eta = {'a': 900, 'b': 240};
      await push.sync([stopRule('a'), stopRule('b', n: 5)], now: now);
      expect(device.started, ['b']);
      expect(push.laHolder, 'b');
      final byP = {for (final p in server.posts) p['p']: (p['apns'] as Map)['la']};
      expect(byP, {encodeRule(ix, stopRule('a')): null, encodeRule(ix, stopRule('b', n: 5)): 'la01'});
      expect(push.registered, {'a', 'b'}, reason: 'both alerts still notify');
    });

    test('an arrival absent from the trip index cannot displace the current card', () async {
      eta = {'a': 300, 'b': 60};
      await push.sync([stopRule('a')], now: now);
      await push.sync([stopRule('a'), stopRule('b').copyWith(line: '999')], now: now);
      expect(push.statusOf('b'), PushStatus.pending);
      expect(push.laHolder, 'a');
      expect(device.ended, isEmpty);
      await push.sync([stopRule('a'), stopRule('b', n: 5)], now: now);
      expect(push.laHolder, 'b');
    });

    test('a refused alert cannot take the card from a working alert', () async {
      eta = {'a': 300, 'b': 900};
      await push.sync([stopRule('a')], now: now);
      server.postStatus = 400;
      server.postError = 'bad';
      await push.sync([stopRule('a'), stopRule('b')], now: now);
      expect(push.statusOf('b'), PushStatus.refused);
      eta['b'] = 60;
      await push.sync([stopRule('a'), stopRule('b')], now: now);
      expect(push.laHolder, 'a');
      expect(device.ended, isEmpty);
    });

    test('a notification-only alert never gets it, even with the soonest bus', () async {
      eta = {'a': 900, 'b': 60};
      await push.sync([stopRule('a'), stopRule('b', live: false)], now: now);
      expect(device.started, ['a']);
    });

    test('an offline edit keeps the existing card visible, but stopping invalidates its token', () async {
      await push.sync([stopRule('a')], now: now);
      server.offline = true;
      await push.sync([stopRule('a', n: 1)], now: now);
      expect(push.laHolder, 'a');
      expect(device.ended, isEmpty);
      await push.sync([stopRule('a')], now: now, stopped: {'a'});
      expect(push.laHolder, isNull);
      expect(device.ended, ['a']);
      server.offline = false;
      await push.sync([stopRule('a')], now: now);
      expect(device.started, ['a', 'a']);
    });

    test('switching to notifications only ends the card even offline and never reuses its token', () async {
      await push.sync([stopRule('a')], now: now);
      server.offline = true;
      await push.sync([stopRule('a', live: false)], now: now);
      expect(device.ended, ['a']);
      expect(push.laHolder, isNull);
      server.offline = false;
      await push.sync([stopRule('a')], now: now);
      expect(device.started, ['a', 'a']);
    });

    test('the holder keeps it while the other bus is not clearly sooner; else it moves, the old one ended and sent without la', () async {
      eta = {'a': 300, 'b': 900};
      await push.sync([stopRule('a'), stopRule('b', n: 5)], now: now);
      expect(device.started, ['a']);
      eta = {'a': 300, 'b': 280};
      await push.sync([stopRule('a'), stopRule('b', n: 5)], now: now.add(const Duration(minutes: 1)));
      expect(device.started, ['a'], reason: 'within the hysteresis');
      eta = {'a': 600, 'b': 120};
      final before = server.posts.length;
      await push.sync([stopRule('a'), stopRule('b', n: 5)], now: now.add(const Duration(minutes: 2)));
      expect(device.started, ['a', 'b']);
      expect(device.ended, ['a']);
      final resent = server.posts.sublist(before);
      expect(resent, hasLength(2));
      final byP = {for (final p in resent) p['p']: (p['apns'] as Map)['la']};
      expect(byP, {encodeRule(ix, stopRule('a')): null, encodeRule(ix, stopRule('b', n: 5)): 'la01'});
      expect(push.laHolder, 'b');
    });

    test('starting a trip preempts a pending push switch before the network answers', () async {
      final started = Completer<void>();
      final answer = Completer<int?>();
      push = PushAlerts(
        prefs: prefs, device: device, index: (_) async => ix, client: server.client, url: 'https://push.test/',
        nextBus: (r) async {
          if (r.id == 'a') return 900;
          started.complete();
          return answer.future;
        },
      );
      await push.sync([stopRule('a')], now: now);
      final rules = [stopRule('a'), stopRule('b')];
      final switching = push.sync(rules, now: now);
      await started.future;
      final trip = push.sync(rules, now: now, busy: true);
      final shortcut = push.laHolder;
      answer.complete(60);
      await switching;
      await trip;
      expect(shortcut, isNull);
      expect(device.started, ['a'], reason: 'a stale sync must not start b over the trip');
      expect(push.registered, {'a', 'b'});
    });

    test('a ride or a trip holds the card (busy): every push Live Activity ends; after it, one comes back', () async {
      eta = {'a': 300};
      await push.sync([stopRule('a')], now: now);
      expect(device.started, ['a']);
      await push.sync([stopRule('a')], now: now, busy: true);
      expect(device.ended, ['a']);
      expect(push.laHolder, isNull);
      expect((server.posts.last['apns'] as Map).containsKey('la'), isFalse);
      expect(push.registered, {'a'}, reason: 'the alert itself stays');
      await push.sync([stopRule('a')], now: now.add(const Duration(minutes: 5)));
      expect(device.started, ['a', 'a']);
      expect(push.laHolder, 'a');
    });

    test('records saved before this change (one la per rule) are cut to one on the next sync', () async {
      final noPick = PushAlerts(prefs: prefs, device: device, index: (_) async => ix, client: server.client, url: 'https://push.test/');
      // Simulate the old phone: each rule saved with its own Live Activity.
      await noPick.sync([stopRule('a')], now: now);
      await noPick.sync([stopRule('a'), stopRule('b')], now: now, busy: false);
      final old = jsonDecode(prefs.getString(pushKey)!) as Map<String, dynamic>;
      old['b'] = {...(old['b'] as Map<String, dynamic>), 'la': 'laB', 'laAt': nowS};
      await prefs.setString(pushKey, jsonEncode(old));
      eta = {'a': 900, 'b': 100};
      await push.sync([stopRule('a'), stopRule('b')], now: now.add(const Duration(minutes: 1)));
      expect(push.laHolder, 'b', reason: 'the soonest of the two that hold one keeps it');
      expect(device.ended, ['a']);
    });
  });

  group('the foreground task', () {
    final arrive = stopRule('a'), leave = stopRule('l', kind: RuleKind.leave);
    final ride = stopRule('r', kind: RuleKind.ride), board = stopRule('b', kind: RuleKind.board);

    test('iOS: not for a stop alert (the push server has it)', () {
      expect(wantsService([arrive, leave], trip: false, ios: true), isFalse);
      expect(serviceWatches(arrive, ios: true), isFalse);
    });

    test('iOS: still for a ride, a followed trip (#57) and trip mode (#60)', () {
      expect(wantsService([arrive, ride], trip: false, ios: true), isTrue);
      expect(wantsService([board], trip: false, ios: true), isTrue);
      expect(wantsService([], trip: true, ios: true), isTrue);
      expect(serviceWatches(board, ios: true), isTrue);
    });

    test('Android: as before, every active rule', () {
      expect(wantsService([arrive], trip: false, ios: false), isTrue);
      expect(wantsService([leave], trip: false, ios: false), isTrue);
      expect(wantsService([], trip: false, ios: false), isFalse);
      expect(wantsService([], trip: true, ios: false), isTrue);
      expect([arrive, leave, ride, board].every((r) => serviceWatches(r, ios: false)), isTrue);
    });
  });
}
