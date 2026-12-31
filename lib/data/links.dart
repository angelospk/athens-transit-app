// #65: the staseis.gr links the phone gives the app (Android App Links, iOS Universal Links). The native side
// (MainActivity.kt, AppDelegate.swift) keeps the link that started the app for [take], and sends a link that
// comes while the app runs as "link". Flutter's own deep linking is off (manifest, Info.plist): it would push
// the URL's path as a route, which the app does not have.
//
// A place shared from a map app comes the same way as a share: Android's share sheet (ACTION_SEND text/plain:
// its text and subject) or a geo: link (Android ACTION_VIEW, the iOS URL scheme; its text is the link). The
// one that started the app waits for "takeShare"; one while the app runs comes as "share" ({text, subject}).

import 'package:flutter/services.dart';

typedef Share = ({String text, String? subject});

class Links {
  static const _ch = MethodChannel('gr.staseis.app/links');

  /// Listens for links (and shares) while the app runs, then hands over the ones that started it (if any). The
  /// listener comes first: one that arrives in between is kept by the native side for the take.
  static Future<void> init(
    void Function(String url) onLink, {
    void Function(String text, String? subject)? onShare,
  }) async {
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'link' && call.arguments is String)
        onLink(call.arguments as String);
      if (call.method == 'share' && onShare != null) {
        if (shareOf(call.arguments) case final s?) onShare(s.text, s.subject);
      }
    });
    if (await take() case final url?) onLink(url);
    if (onShare != null) {
      if (await takeShare() case final s?) onShare(s.text, s.subject);
    }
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

  /// The share (or geo: link) that opened the app, once; null without one.
  static Future<Share?> takeShare() async {
    try {
      return shareOf(await _ch.invokeMethod<Object?>('takeShare'));
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// A share from the channel: {text, subject}, or the text alone; null for anything else or an empty text.
  static Share? shareOf(Object? a) {
    final (text, subject) = switch (a) {
      String s => (s, null),
      Map<dynamic, dynamic> m => (m['text'], m['subject']),
      _ => (null, null),
    };
    if (text is! String || text.trim().isEmpty || text.length > 4000)
      return null;
    return (
      text: text,
      subject: subject is String && subject.trim().isNotEmpty ? subject : null,
    );
  }
}
