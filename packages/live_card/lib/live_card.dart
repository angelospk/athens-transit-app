// The bus's live card: an ongoing notification with the bus's progress to the stop. On Android 16 it
// asks to be a Live Update (the chip in the status bar and the top of the lock screen); elsewhere it is
// a normal ongoing notification with a progress bar. It replaces the notification with the same id, so
// it can stand in for a foreground service's notification. On iOS 16.2+ it is a Live Activity (lock
// screen and Dynamic Island, ios/StaseisLive); there the end button is not wired yet, and a tap opens the app
// with [open] (staseis://live, which the app's scene hands to the plugin), as [takeOpen] / [onOpen] give it.
// iOS also has push Live Activities (startPush): one chosen stop alert, updated by push.staseis.gr over
// APNs, also with the app killed. show/end touch only the app's own (local) card, never those.

import 'dart:io' show Platform;

import 'package:flutter/services.dart';

class LiveCard {
  static const _ch = MethodChannel('dev.haroldpoi/live_card');

  /// [progress] is 0..100, or negative for no bar. [chip] is the short status-bar text ("3′"). The end
  /// button ([endLabel], the caller's language) reports [ruleId] through [takeEnded]; a tap on the card opens the app with [open], which
  /// [takeOpen] returns. Returns false if iOS could not start a Live Activity.
  static Future<bool> show({
    required int id,
    required String title,
    required String text,
    String? sub,
    int progress = -1,
    String? chip,
    String? endLabel, // null: the plugin's own «Σταμάτα» / "Stop" in the device's language
    String? stale, // iOS: the line shown when the app stopped updating the card (the minutes are hidden then)
    String ruleId = '',
    String? open,
  }) async {
    try {
      final shown = await _ch.invokeMethod<bool>('show', {
        'id': id, 'title': title, 'text': text, 'sub': sub, 'progress': progress, 'chip': chip, 'endLabel': endLabel,
        'stale': stale, 'ruleId': ruleId, 'open': open,
      });
      return shown ?? true; // Android acknowledges a posted notification with null.
    } on MissingPluginException {
      return false;
    }
  }

  /// iOS: end the Live Activity (the rules stopped, or the app cannot keep it current). Android drops
  /// the card with the service's notification, so it has no native side for this.
  static Future<void> end() async {
    try {
      await _ch.invokeMethod('end');
    } on MissingPluginException {
      // No Live Activity on this platform.
    }
  }

  /// iOS 16.2+: a Live Activity for the stop alert [ruleId] that the push server updates (APNs, its
  /// content-state is the card's fields). Returns its push token (hex) for the server, or null: older iOS,
  /// Live Activities off for the app, no token within a few seconds, or another platform (Android has no
  /// such card). An activity of [ruleId] that runs already is kept, and its token returned.
  static Future<String?> startPush({
    required String ruleId,
    required String title,
    required String text,
    String? sub,
    String? chip,
    String? stale,
  }) async {
    if (!Platform.isIOS) return null;
    try {
      return await _ch.invokeMethod<String>('startPush', {
        'ruleId': ruleId, 'title': title, 'text': text, 'sub': sub, 'progress': -1, 'chip': chip, 'stale': stale,
      });
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// iOS: end the push Live Activity of [ruleId]; null: every push Live Activity.
  static Future<void> endPush({String? ruleId}) async {
    if (!Platform.isIOS) return;
    try {
      await _ch.invokeMethod('endPush', {'ruleId': ruleId});
    } on MissingPluginException {
      // No Live Activity on this platform.
    } on PlatformException {
      // Nothing to end.
    }
  }

  /// The rule ids whose card the user ended since the last call (each is returned once); empty on a
  /// platform without the native side.
  static Future<List<String>> takeEnded() async {
    try {
      return [...?await _ch.invokeListMethod<String>('takeEnded')];
    } on MissingPluginException {
      return const [];
    }
  }

  /// What the tapped card asked to open, once; null when the app was not opened from the card (or on a
  /// platform without the native side).
  static Future<String?> takeOpen() async {
    try {
      return await _ch.invokeMethod<String>('takeOpen');
    } on MissingPluginException {
      return null;
    }
  }

  static void Function(String)? _open;
  static void Function(String ruleId, String token)? _pushToken;

  static void _listen() => _ch.setMethodCallHandler((c) async {
        if (c.method == 'open' && _open != null) {
          // Android sends the payload directly. On iOS the resume handler may have taken it already.
          final payload = c.arguments as String? ?? await takeOpen();
          if (payload != null) _open?.call(payload);
        }
        if (c.method == 'pushToken' && c.arguments is Map) {
          final a = c.arguments as Map;
          if (a['ruleId'] is String && a['token'] is String) _pushToken?.call(a['ruleId'] as String, a['token'] as String);
        }
      });

  /// A tap on the card while the app is already open (no launch, no resume): [f] gets its payload.
  static void onOpen(void Function(String) f) {
    _open = f;
    _listen();
  }

  /// iOS: a push Live Activity got a new push token (ActivityKit may rotate it): the server needs it.
  static void onPushToken(void Function(String ruleId, String token) f) {
    _pushToken = f;
    _listen();
  }
}
