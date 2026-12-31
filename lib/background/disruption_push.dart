import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../data/store.dart';
import 'ios_push.dart';

enum DisruptionStatus {
  idle,
  waitingForLines,
  syncing,
  active,
  activeLimited,
  pending,
  rejected,
  permissionDenied,
  removing,
}

final _lineId = RegExp(r'^oasa:\p{Lu}?\d{1,3}\p{Lu}?$', unicode: true);

bool _isEligibleLine(String id) => _lineId.hasMatch(id);

typedef DisruptionLink = ({String line, Uri notice});

DisruptionLink? disruptionLink(String? payload) {
  const prefix = 'disruption:';
  if (payload == null || !payload.startsWith(prefix)) return null;
  final parts = payload.substring(prefix.length).split('|');
  if (parts.length != 2 || !_isEligibleLine(parts.first)) return null;
  final url = Uri.tryParse(parts.last);
  final isOasa =
      url != null &&
      const {'www.oasa.gr', 'oasa.gr'}.contains(url.host) &&
      url.path.startsWith('/blog/');
  final isStasy =
      url != null &&
      const {'www.stasy.gr', 'stasy.gr'}.contains(url.host) &&
      url.path.startsWith('/');
  if (url == null ||
      url.scheme != 'https' ||
      (!isOasa && !isStasy) ||
      url.userInfo.isNotEmpty ||
      url.hasPort) {
    return null;
  }
  return (line: parts.first, notice: url);
}

/// Opt-in and server deletion survive a failed request or an app restart.
class DisruptionPush extends ValueNotifier<DisruptionStatus> {
  DisruptionPush(
    this.store, {
    required this.askPermission,
    Future<DeviceToken?> Function()? register,
    http.Client? client,
    String url = pushUrl,
  }) : _register = register ?? IosPushDevice().register,
       _client = client ?? http.Client(),
       _endpoint = Uri.parse(
         '${url.replaceAll(RegExp(r'/+$'), '')}/line-disruptions',
       ),
       super(DisruptionStatus.idle);

  static const _deleting = 'delete:';
  static const _revision = 'disruption_push_revision';
  static const _enabled = 'disruption_push_enabled';
  static const _key = 'disruption_push_key';
  static const _rejectedRequest = 'disruption_push_rejected_request';
  static const lineLimit = 30; // POST /line-disruptions in bot/disruptions.ts.
  final AppStore store;
  final Future<bool> Function() askPermission;
  final Future<DeviceToken?> Function() _register;
  final http.Client _client;
  final Uri _endpoint;
  Future<void> _queue = Future.value();
  DeviceToken? _device;
  String? _lastSent;
  DateTime? _lastRegistered;
  bool _disposed = false;

  bool get enabled => store.prefs.getBool(_enabled) ?? false;

  Future<void> _enqueue(Future<void> Function() action) {
    return _queue = _queue
        .then((_) async {
          if (!_disposed) await action();
        })
        .catchError((Object _) {
          _show(DisruptionStatus.pending);
        });
  }

  Future<void> setEnabled(bool on) => _enqueue(() async {
    _show(DisruptionStatus.syncing);
    if (on && !await askPermission()) {
      _show(DisruptionStatus.permissionDenied);
      return;
    }
    await store.prefs.setBool(_enabled, on);
    await _sync();
  });

  Future<void> sync({bool refreshToken = false}) => _enqueue(() async {
    if (refreshToken) _device = null;
    await _sync();
  });

  Future<void> reset() => _enqueue(() async {
    await store.prefs.setBool(_enabled, false);
    await _sync();
    await store.reset(pendingDeletionKey: _key);
  });

  void _show(DisruptionStatus status) {
    if (!_disposed) value = status;
  }

  Future<void> _sync() async {
    final prefs = store.prefs;
    var id = prefs.getString(_key);
    final favourites = {
      for (final l in store.athensMyLines)
        if (_isEligibleLine('oasa:$l')) 'oasa:$l',
    }.toList()..sort();
    final wantsPush = enabled && favourites.isNotEmpty;
    if (!wantsPush || (id?.startsWith(_deleting) ?? false)) {
      final status = enabled
          ? DisruptionStatus.waitingForLines
          : DisruptionStatus.idle;
      if (id == null) {
        if (value != DisruptionStatus.permissionDenied) _show(status);
        return;
      }
      _show(DisruptionStatus.removing);
      _lastSent = null; // A lost DELETE response may still mean removal.
      // Finish an uncertain DELETE before subscribing with a new key.
      if (id.startsWith(_deleting)) {
        id = id.substring(_deleting.length);
      } else if (!await prefs.setString(_key, '$_deleting$id')) {
        return;
      }
      try {
        final response = await _client
            .delete(_endpoint, headers: {'authorization': 'Bearer $id'})
            .timeout(const Duration(seconds: 8));
        if (response.statusCode != 204) return;
        await prefs.remove(_key);
        await prefs.remove(_rejectedRequest);
        await prefs.remove(_revision);
        if (!wantsPush) return _show(status);
        id = null;
      } catch (_) {
        // Keep the capability offline and try again on resume or reconnection.
        return;
      }
    }

    _device ??= await _register();
    final device = _device;
    if (device == null) return _show(DisruptionStatus.pending);
    final lang =
        (store.localeCode ?? PlatformDispatcher.instance.locale.languageCode) ==
            'en'
        ? 'en'
        : 'el';
    final lines = favourites.take(lineLimit).toList();
    final active = favourites.length > lineLimit
        ? DisruptionStatus.activeLimited
        : DisruptionStatus.active;
    if (id == null) {
      final random = Random.secure();
      id = List.generate(
        32,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      // Store before sending so a timeout can always be followed by a delete.
      if (!await prefs.setString(_key, id)) {
        return _show(DisruptionStatus.pending);
      }
    }
    final body = {
      'lines': lines,
      'apns': {'token': device.token, 'env': device.env, 'lang': lang},
    };
    // Remember validation failures across launches without persisting the APNs token.
    final requestHash = sha256
        .convert(utf8.encode(jsonEncode(body)))
        .toString();
    final now = DateTime.now();
    if (_lastSent == requestHash &&
        now.difference(_lastRegistered!) < const Duration(days: 7)) {
      return _show(active);
    }
    if (prefs.getString(_rejectedRequest) == requestHash) {
      return _show(DisruptionStatus.rejected);
    }

    _show(DisruptionStatus.syncing);
    try {
      // Bound the lifetime of an in-flight POST and order edits across restarts.
      final revision = max(
        now.millisecondsSinceEpoch,
        (prefs.getInt(_revision) ?? 0) + 1,
      );
      if (!await prefs.setInt(_revision, revision)) {
        return _show(DisruptionStatus.pending);
      }
      final response = await _client
          .post(
            _endpoint,
            headers: {
              'content-type': 'application/json',
              'authorization': 'Bearer $id',
            },
            body: jsonEncode({...body, 'revision': revision}),
          )
          .timeout(const Duration(seconds: 8));
      if (response.statusCode == 201) {
        _lastSent = requestHash;
        _lastRegistered = now;
        if (prefs.containsKey(_rejectedRequest)) {
          await prefs.remove(_rejectedRequest);
        }
        return _show(active);
      }
      if (const {400, 413, 422}.contains(response.statusCode)) {
        // The rejected POST leaves any previous subscription available for DELETE.
        await prefs.setString(_rejectedRequest, requestHash);
        return _show(DisruptionStatus.rejected);
      }
    } catch (_) {
      // Retry the same registration capability.
    }
    _lastSent = null; // An unconfirmed update may have replaced the old lines.
    _show(DisruptionStatus.pending);
  }

  @override
  void dispose() {
    _disposed = true;
    _client.close();
    super.dispose();
  }
}
