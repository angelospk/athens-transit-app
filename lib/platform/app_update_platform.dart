// The real update platform: the Android Play In-App Updates channel (MainActivity.kt) and the system browser
// for store links. Every native failure becomes a non-fatal value; the service decides whether to fall back.

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/app_update.dart';

class MethodChannelUpdatePlatform implements UpdatePlatform {
  MethodChannelUpdatePlatform({MethodChannel? channel}) : _channel = channel ?? const MethodChannel('gr.staseis.app/update') {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'flexibleDownloaded') _flexible.add(null);
      return null;
    });
  }

  final MethodChannel _channel;
  final _flexible = StreamController<void>.broadcast();

  @override
  Stream<void> get flexibleDownloaded => _flexible.stream;

  @override
  Future<PlayUpdateInfo?> checkPlayUpdate() async {
    try {
      final r = await _channel.invokeMethod<Object?>('checkPlayUpdate');
      if (r is! Map) return null;
      final code = r['availableVersionCode'];
      if (code is! int) return null;
      return PlayUpdateInfo(
        availableVersionCode: code,
        immediateAllowed: r['immediateAllowed'] == true,
        flexibleAllowed: r['flexibleAllowed'] == true,
        updateAvailable: r['updateAvailable'] == true,
        downloaded: r['downloaded'] == true,
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<UpdateFlowResult> _flow(String method) async {
    try {
      final r = await _channel.invokeMethod<String>(method);
      return switch (r) {
        'ok' => UpdateFlowResult.ok,
        'canceled' => UpdateFlowResult.canceled,
        _ => UpdateFlowResult.failed,
      };
    } on PlatformException {
      return UpdateFlowResult.failed;
    } on MissingPluginException {
      return UpdateFlowResult.failed;
    }
  }

  @override
  Future<UpdateFlowResult> startImmediateUpdate() => _flow('startImmediateUpdate');

  @override
  Future<UpdateFlowResult> startFlexibleUpdate() => _flow('startFlexibleUpdate');

  @override
  Future<UpdateFlowResult> completeFlexibleUpdate() => _flow('completeFlexibleUpdate');

  @override
  Future<bool> openUrl(String url) async {
    try {
      return await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _channel.setMethodCallHandler(null);
    unawaited(_flexible.close());
  }
}
