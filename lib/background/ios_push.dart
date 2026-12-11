// #37: stop alerts on an iPhone. iOS runs no code with the app suspended, so the phone cannot watch the bus
// as the Android service does. The alert goes to the push server instead (push.staseis.gr, the web's bot,
// staseis-map #82): the rule's link payload (core/tglink.dart), the city, the APNs device token and, when the
// phone allows it, the push token of a Live Activity. The server watches the bus, sends each hit as a
// notification (its "open" object is what a tap opens, as parseOpen reads it) and updates the Live Activity.
// Deleting, stopping or turning off the rule, and «Διαγραφή όλων», delete it there.
//
// A stop alert without «Για κάθε λεωφορείο» (everyBus false) alerts once on the server too: it locks on that
// bus, its Live Activity follows it to the stop (at most 3′ lost, 20′ in all), then the server ends the alert
// (rules.dart HitLock is the phone's copy, for Android). A one-off's end goes as `until`.
//
// What the phone registered stays in the preferences: rule id → the server's id, until when, and what was
// sent. AlertService.sync reconciles: new and changed rules are sent, the gone ones deleted, the rest stay.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:live_card/live_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/city.dart';
import '../core/models.dart';
import '../core/rules.dart';
import '../core/tglink.dart';
import '../l10n/l10n.dart';
import '../ui/widgets.dart' show titleCase;

/// The push server (overridable at build time: --dart-define=PUSH_URL=...).
const pushUrl = String.fromEnvironment('PUSH_URL', defaultValue: 'https://push.staseis.gr');

const pushKey = 'ios_push_v1';
const _gonePrefix = '~'; // a record kept only to delete it on the server (no rule has this id)
const _laMaxAgeS = 8 * 3600; // iOS ends a Live Activity after at most 8 hours: a later window needs a new one

typedef DeviceToken = ({String token, String env});

/// The phone's side of push alerts (a fake in tests).
abstract class PushDevice {
  /// The APNs device token, after the notification permission; null without it.
  Future<DeviceToken?> register();

  /// A Live Activity for [r] that the server updates; its push token, or null (no Live Activities).
  Future<String?> startActivity(Rule r);

  /// End the Live Activity of [ruleId]; null: all of them.
  Future<void> endActivity(String? ruleId);
}

/// iOS: the AppDelegate's channel (ios/Runner/AppDelegate.swift, ApnsBridge) and live_card's push activities.
class IosPushDevice implements PushDevice {
  static const _ch = MethodChannel('gr.staseis.app/apns');

  @override
  Future<DeviceToken?> register() async {
    try {
      final m = await _ch.invokeMapMethod<String, String>('register');
      final token = m?['token'], env = m?['env'];
      return token == null || token.isEmpty || env == null ? null : (token: token, env: env);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<String?> startActivity(Rule r) => LiveCard.startPush(
      ruleId: r.id, title: '${r.line} · ${titleCase(r.stopName)}', text: l10n.serviceNoBusYet, stale: l10n.serviceLiveStale);

  @override
  Future<void> endActivity(String? ruleId) => LiveCard.endPush(ruleId: ruleId);

  /// The bus of a push alert whose tap opened the app (once), as parseOpen reads it.
  static Future<String?> takeOpen() async {
    try {
      return await _ch.invokeMethod<String>('takeOpen');
    } on MissingPluginException {
      return null;
    }
  }

  /// A tap on a push alert while the app is in front.
  static void onOpen(void Function(String) f) => _ch.setMethodCallHandler((c) async {
        if (c.method == 'open' && c.arguments is String) f(c.arguments as String);
      });
}

/// One alert on the server.
class PushRecord {
  const PushRecord({required this.id, this.until, this.sent = '', this.la, this.laAt});
  final String id; // the server's
  final int? until; // Unix s, the server's end of the alert
  final String sent; // what was sent: a change sends it again
  final String? la; // the Live Activity's push token sent with it
  final int? laAt; // when that Live Activity started

  bool expired(int nowS) => until != null && until! <= nowS;

  Map<String, dynamic> toJson() => {'id': id, 'until': ?until, 'sent': sent, 'la': ?la, 'laAt': ?laAt};
  factory PushRecord.fromJson(Map<String, dynamic> j) => PushRecord(
      id: j['id'] as String,
      until: (j['until'] as num?)?.toInt(),
      sent: j['sent'] as String? ?? '',
      la: j['la'] as String?,
      laAt: (j['laAt'] as num?)?.toInt());
}

class PushAlerts {
  PushAlerts({
    required this.prefs,
    required this.device,
    required this.index,
    this.refreshIndex,
    this.offsets,
    http.Client? client,
    String url = pushUrl,
  })  : _client = client ?? http.Client(),
        _url = url.replaceAll(RegExp(r'/+$'), '');

  final SharedPreferences prefs;
  final PushDevice device;

  /// The city's trip index (trips.json): the payload's indexes are of it.
  final Future<TripIndex?> Function(String city) index;

  /// Fetches a fresh trip index from the network when the push server answers 409 `old` (#66).
  final Future<TripIndex?> Function(String city)? refreshIndex;

  /// The metres along the rule's variant of each stop, for a rule in minutes (tglink.dart stopsAhead).
  final Future<List<double>?> Function(Rule r)? offsets;
  final http.Client _client;
  final String _url;
  DeviceToken? _token; // asked once per run of the app
  final _refused = <String, String>{}; // rule id → refused payload key (400 bad / 409 old): skip until payload changes
  Future<void> _queue = Future.value(); // one reconcile at a time: two must not register a rule twice

  /// The stop alerts the server should watch now: a stop alert (not a ride) that is on, not paused, not
  /// stopped, a one-off not run out or a weekly rule with days, in a city the bot knows.
  static bool wanted(Rule r, int nowS, {Set<String> stopped = const {}}) =>
      (r.kind == RuleKind.arrive || r.kind == RuleKind.leave) &&
      r.enabled &&
      !stopped.contains(r.id) &&
      (r.pausedUntilS == null || r.pausedUntilS! <= nowS) &&
      (r.untilS != null ? nowS <= r.untilS! : r.days & 0x7F != 0) &&
      City.values.any((c) => c.id == r.city);

  Map<String, PushRecord> _load() {
    try {
      final j = jsonDecode(prefs.getString(pushKey) ?? '{}') as Map<String, dynamic>;
      return {for (final e in j.entries) e.key: PushRecord.fromJson(e.value as Map<String, dynamic>)};
    } catch (_) {
      return {};
    }
  }

  Future<void> _save(Map<String, PushRecord> recs) =>
      recs.isEmpty ? prefs.remove(pushKey) : prefs.setString(pushKey, jsonEncode({for (final e in recs.entries) e.key: e.value.toJson()}));

  /// The rule ids registered on the server now.
  Set<String> get registered => _load().keys.where((k) => !k.startsWith(_gonePrefix)).toSet();

  /// Send the alerts [rules] want and delete the rest. Never throws: a failure is retried on the next call.
  Future<void> sync(List<Rule> rules, {required DateTime now, Set<String> stopped = const {}, String lang = 'el'}) =>
      _queue = _queue.then((_) => _sync(rules, now, stopped, lang)).catchError((Object _) {});

  Future<void> _sync(List<Rule> rules, DateTime now, Set<String> stopped, String lang) async {
    final nowS = now.millisecondsSinceEpoch ~/ 1000;
    final recs = _load();
    final want = {for (final r in rules) if (wanted(r, nowS, stopped: stopped)) r.id: r};
    for (final id in recs.keys.where((k) => !want.containsKey(k)).toList()) {
      final rec = recs[id]!;
      if (await _delete(rec.id) || rec.expired(nowS)) recs.remove(id);
      if (!id.startsWith(_gonePrefix)) {
        _refused.remove(id);
        await device.endActivity(id);
      }
      await _save(recs);
    }
    _refused.removeWhere((id, _) => !want.containsKey(id));
    for (final r in want.values) {
      final rec = recs[r.id];
      final p = await _payload(r);
      if (p == null) continue; // not in the city's index (yet): the next sync tries again
      final dev = _token ??= await device.register();
      if (dev == null) return; // no permission or no token: nothing can come by push
      // The server's lifecycle (one alert, then the card follows that bus; or every bus) and the one-off's end
      // are not in the payload: a change to them is a change of the alert.
      final shape = '${r.everyBus}|${r.untilS ?? ''}';
      final refuseKey = [p, r.city, dev.token, dev.env, shape].join('|');
      if (_refused[r.id] == refuseKey) continue; // server already rejected this exact payload (#66)
      // A Live Activity while the alert watches now, once per window (a weekly rule's next one needs a new one).
      var la = rec?.la, laAt = rec?.laAt;
      var startedLa = false;
      if (r.live && r.activeAt(now) && (laAt == null || nowS - laAt > _laMaxAgeS)) {
        final t = await device.startActivity(r);
        if (t != null) {
          (la, laAt) = (t, nowS);
          startedLa = true;
        }
      }
      final l = lang == 'el' ? 'el' : 'en'; // the push server knows only el and en
      var currentP = p;
      var sent = [currentP, r.city, l, dev.token, dev.env, la ?? '', shape].join('|');
      // A recurring rule has no end: the server's `until` there is not the alert's end, so it never runs out.
      if (rec != null && rec.sent == sent && !(r.untilS != null && rec.expired(nowS))) continue;
      var res = await _post({
        'p': currentP,
        'city': r.city,
        'everyBus': r.everyBus,
        'until': ?r.untilS,
        'apns': {'token': dev.token, 'env': dev.env, 'la': ?la, 'lang': l},
      });
      // #66: stale-while-revalidate trips.json can encode an old index version on the first open;
      // refresh trips.json once on 409 `old` and retry immediately so alerts work on the first open.
      if (res.record == null && res.error == 'old' && refreshIndex != null) {
        final p2 = await _payload(r, fresh: true);
        if (p2 != null && p2 != currentP) {
          currentP = p2;
          sent = [currentP, r.city, l, dev.token, dev.env, la ?? '', shape].join('|');
          res = await _post({
            'p': currentP,
            'city': r.city,
            'everyBus': r.everyBus,
            'until': ?r.untilS,
            'apns': {'token': dev.token, 'env': dev.env, 'la': ?la, 'lang': l},
          });
        }
      }
      final got = res.record;
      if (got == null) {
        // #66: end any Live Activity we just started so the lock screen never shows a dead card.
        if (startedLa) await device.endActivity(r.id);
        if (res.permanent) _refused[r.id] = [currentP, r.city, dev.token, dev.env, shape].join('|');
        continue; // transient errors are retried on the next sync; permanent ones wait for payload/index to change
      }
      _refused.remove(r.id);
      // The old one after the new one is on; a failed delete is kept so the next sync tries it again.
      if (rec != null && rec.id != got.id && !await _delete(rec.id)) {
        recs['$_gonePrefix${rec.id}'] = PushRecord(id: rec.id, until: r.untilS == null ? null : rec.until);
      }
      recs[r.id] = PushRecord(id: got.id, until: got.until, sent: sent, la: la, laAt: laAt);
      await _save(recs);
    }
  }

  /// «Διαγραφή όλων»: every alert off the server, and every push Live Activity ended. Returns the server
  /// ids it could not delete (no network), for [keep] after the preferences are cleared.
  Future<List<String>> clearAll() async {
    final left = <String>[];
    await (_queue = _queue.then((_) async {
      for (final rec in _load().values) {
        if (!await _delete(rec.id)) left.add(rec.id);
      }
      await prefs.remove(pushKey);
      _refused.clear();
      await device.endActivity(null);
    }).catchError((Object _) {}));
    return left;
  }

  /// Keep server ids [ids] to delete on the next sync (after «Διαγραφή όλων» cleared the preferences).
  Future<void> keep(List<String> ids) async {
    if (ids.isEmpty) return;
    final recs = _load();
    for (final id in ids) {
      recs['$_gonePrefix$id'] = PushRecord(id: id);
    }
    await _save(recs);
  }

  /// A Live Activity's push token changed (ActivityKit rotates it): the rule is sent again on the next sync.
  /// In the queue: a sync in flight must not save its old copy of the records over the new token.
  Future<void> laRotated(String ruleId, String token) => _queue = _queue.then((_) async {
        final recs = _load();
        final rec = recs[ruleId];
        if (rec == null || rec.la == token) return;
        recs[ruleId] = PushRecord(id: rec.id, until: rec.until, sent: '', la: token, laAt: rec.laAt);
        await _save(recs);
      }).catchError((Object _) {});

  Future<String?> _payload(Rule r, {bool fresh = false}) async {
    try {
      final ix = fresh && refreshIndex != null ? await refreshIndex!(r.city) : await index(r.city);
      if (ix == null) return null;
      final offs = r.mode == AlertMode.minutes && offsets != null ? await offsets!(r) : null;
      return encodeRule(ix, r, offsets: offs);
    } catch (_) {
      return null;
    }
  }

  Future<({({String id, int? until})? record, bool permanent, String? error})> _post(Map<String, dynamic> body) async {
    try {
      final res = await _client
          .post(Uri.parse('$_url/alerts'), headers: {'content-type': 'application/json'}, body: jsonEncode(body))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 201) {
        String? err;
        try {
          final j = jsonDecode(res.body);
          if (j is Map && j['error'] is String) err = j['error'] as String;
        } catch (_) {}
        final permanent = res.statusCode == 400 ||
            (res.statusCode == 409 && err == 'old') ||
            (res.statusCode >= 400 && res.statusCode < 500 && res.statusCode != 408 && res.statusCode != 409 && res.statusCode != 429);
        return (record: null, permanent: permanent, error: err);
      }
      final j = jsonDecode(res.body);
      if (j is! Map || j['id'] is! String) return (record: null, permanent: false, error: null);
      return (record: (id: j['id'] as String, until: (j['until'] as num?)?.toInt()), permanent: false, error: null);
    } catch (_) {
      return (record: null, permanent: false, error: null);
    }
  }

  /// true when the server has it no more (deleted now, or gone already).
  Future<bool> _delete(String id) async {
    try {
      final res = await _client.delete(Uri.parse('$_url/alerts/${Uri.encodeComponent(id)}')).timeout(const Duration(seconds: 15));
      return res.statusCode == 204 || res.statusCode == 200 || res.statusCode == 404;
    } catch (_) {
      return false;
    }
  }
}
