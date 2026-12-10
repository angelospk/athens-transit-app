// #65: the staseis.gr links the phone gives the app (Android App Links, iOS Universal Links). The native side
// (MainActivity.kt, AppDelegate.swift) keeps the link that started the app for [take], and sends a link that
// comes while the app runs as "link". Flutter's own deep linking is off (manifest, Info.plist): it would push
// the URL's path as a route, which the app does not have.

import 'package:flutter/services.dart';

class Links {
  static const _ch = MethodChannel('gr.staseis.app/links');

  /// Listens for links while the app runs, then hands over the one that started it (if any). The listener comes
  /// first: a link that arrives in between is kept by the native side for the take.
  static Future<void> init(void Function(String url) onLink) async {
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'link' && call.arguments is String) onLink(call.arguments as String);
    });
    if (await take() case final url?) onLink(url);
  }

  /// The link that opened the app, once; null without one.
  static Future<String?> take() async {
    try {
      return await _ch.invokeMethod<String>('takeLink');
    } on MissingPluginException {
      return null; // a test, or a platform without the channel
    } on PlatformException {
      return null;
    }
  }
}
