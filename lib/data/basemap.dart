// Cached OpenFreeMap styles. A complete style is kept on disk so MapLibre can start without
// resolving a remote style or TileJSON URL. Refreshes use ETags in the background.

import 'dart:convert';
import 'dart:isolate';

import 'package:http/http.dart' as http;

import '../core/basemap.dart';
import 'cache.dart';

const lightStyleUrl = 'https://tiles.openfreemap.org/styles/positron';
const darkStyleUrl = 'https://tiles.openfreemap.org/styles/dark';
const styleTtlMs = 24 * 3600 * 1000;
const darkStyleTtlMs = styleTtlMs;

String? _darkMemo, _lightMemo;

void clearDarkStyleMemo() {
  _darkMemo = null;
  _lightMemo = null;
}

bool validMapStyle(Object? value) {
  if (value is! Map) return false;
  return value['layers'] is List && (value['sources'] is Map || value['version'] is num);
}

Future<String> _encode(Map<String, dynamic> style, {required bool dark}) =>
    Isolate.run(() => jsonEncode(dark ? lightenDark(style) : style));

Future<String?> _style({
  required bool dark,
  DiskCache? cache,
  http.Client? client,
  int Function()? clockMs,
}) async {
  final c = cache ?? DiskCache();
  final key = dark ? 'style_dark' : 'style_light';
  final url = dark ? darkStyleUrl : lightStyleUrl;
  final nowMs = clockMs ?? (() => DateTime.now().millisecondsSinceEpoch);
  if (dark ? _darkMemo != null : _lightMemo != null) return dark ? _darkMemo : _lightMemo;

  Future<Map<String, dynamic>?> fetch({String? etag}) async {
    final owned = client == null;
    final cl = client ?? http.Client();
    try {
      final headers = <String, String>{if (etag != null && etag.isNotEmpty) 'if-none-match': etag};
      final r = await cl.get(Uri.parse(url), headers: headers).timeout(const Duration(seconds: 15));
      if (r.statusCode == 304) {
        await c.writeMeta(key, {'etag': r.headers['etag'] ?? etag, 'fetchedAt': nowMs()});
        return null;
      }
      if (r.statusCode != 200) return null;
      final decoded = (r.bodyBytes.length > bigJsonBytes
          ? await Isolate.run(() => jsonDecode(utf8.decode(r.bodyBytes)))
          : jsonDecode(utf8.decode(r.bodyBytes)));
      if (!validMapStyle(decoded)) return null;
      final style = (decoded as Map).cast<String, dynamic>();
      await c.writeBytes(key, r.bodyBytes);
      await c.writeMeta(key, {'etag': ?r.headers['etag'], 'fetchedAt': nowMs()});
      return style;
    } finally {
      if (owned) cl.close();
    }
  }

  var raw = await c.read(key);
  if (!validMapStyle(raw)) {
    raw = null;
    await c.remove(key);
  }
  if (raw is Map) {
    final meta = await c.readMeta(key);
    final fetchedAt = meta?['fetchedAt'];
    final fresh = fetchedAt is num && nowMs() - fetchedAt.toInt() < styleTtlMs;
    if (!fresh) {
      () async {
        try {
          final refreshed = await fetch(etag: meta?['etag'] as String?);
          if (refreshed != null) {
            final encoded = await _encode(refreshed, dark: dark);
            if (dark) {
              _darkMemo = encoded;
            } else {
              _lightMemo = encoded;
            }
          }
        } catch (_) {/* keep the validated disk copy for offline startup */}
      }().ignore();
    }
  } else {
    try {
      raw = await fetch();
    } catch (_) {
      return null;
    }
  }
  if (raw is! Map || !validMapStyle(raw)) return null;
  final encoded = await _encode(raw.cast<String, dynamic>(), dark: dark);
  if (dark) {
    _darkMemo = encoded;
  } else {
    _lightMemo = encoded;
  }
  return encoded;
}

Future<String?> darkStyle({DiskCache? cache, http.Client? client, int Function()? clockMs}) =>
    _style(dark: true, cache: cache, client: client, clockMs: clockMs);

Future<String?> lightStyle({DiskCache? cache, http.Client? client, int Function()? clockMs}) =>
    _style(dark: false, cache: cache, client: client, clockMs: clockMs);

/// Reads only the validated disk copy. It never waits for or attempts a network request.
Future<String?> cachedStyle({required bool dark, DiskCache? cache}) async {
  final c = cache ?? DiskCache();
  final raw = await c.read(dark ? 'style_dark' : 'style_light');
  if (!validMapStyle(raw) || raw is! Map) return null;
  final encoded = await _encode(raw.cast<String, dynamic>(), dark: dark);
  if (dark) {
    _darkMemo = encoded;
  } else {
    _lightMemo = encoded;
  }
  return encoded;
}

Future<void> prefetchMapStyles({DiskCache? cache, http.Client? client, int Function()? clockMs}) async {
  await Future.wait([
    lightStyle(cache: cache, client: client, clockMs: clockMs),
    darkStyle(cache: cache, client: client, clockMs: clockMs),
  ]);
}
