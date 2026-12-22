// The dark map style, lightened as on the web (core/basemap.dart), as a JSON string for MapLibre. The
// disk copy serves at once; the network refreshes it behind with ETag/If-None-Match after a TTL window.

import 'dart:convert';
import 'dart:isolate';

import 'package:http/http.dart' as http;

import '../core/basemap.dart';
import 'cache.dart';

const darkStyleUrl = 'https://tiles.openfreemap.org/styles/dark';
const darkStyleTtlMs = 24 * 3600 * 1000;

String? _memo;

void clearDarkStyleMemo() => _memo = null;

Future<String> _encodeLightened(Map<String, dynamic> raw) => Isolate.run(() => jsonEncode(lightenDark(raw)));

Future<String?> darkStyle({DiskCache? cache, http.Client? client, int Function()? clockMs}) async {
  if (_memo != null) return _memo;
  final c = cache ?? DiskCache();
  final nowMs = clockMs ?? (() => DateTime.now().millisecondsSinceEpoch);
  Future<Map<String, dynamic>?> fetch({String? etag}) async {
    final owned = client == null;
    final cl = client ?? http.Client();
    try {
      final headers = <String, String>{if (etag != null && etag.isNotEmpty) 'if-none-match': etag};
      final r = await cl.get(Uri.parse(darkStyleUrl), headers: headers).timeout(const Duration(seconds: 15));
      if (r.statusCode == 304) {
        await c.writeMeta('style_dark', {'etag': r.headers['etag'] ?? etag, 'fetchedAt': nowMs()});
        return null;
      }
      if (r.statusCode != 200) return null;
      final bytes = r.bodyBytes;
      final j = (bytes.length > bigJsonBytes
          ? await Isolate.run(() => jsonDecode(utf8.decode(bytes)))
          : jsonDecode(utf8.decode(bytes))) as Map<String, dynamic>;
      await c.writeBytes('style_dark', bytes);
      final newEtag = r.headers['etag'];
      await c.writeMeta('style_dark', {'etag': ?newEtag, 'fetchedAt': nowMs()});
      return j;
    } finally {
      if (owned) cl.close();
    }
  }

  var raw = await c.read('style_dark') as Map<String, dynamic>?;
  if (raw != null) {
    final meta = await c.readMeta('style_dark');
    final fetchedAt = meta?['fetchedAt'];
    final fresh = fetchedAt is num && nowMs() - fetchedAt.toInt() < darkStyleTtlMs;
    if (!fresh) {
      () async {
        final refreshed = await fetch(etag: meta?['etag'] as String?);
        if (refreshed != null) {
          _memo = await _encodeLightened(refreshed);
        }
      }().ignore();
    }
  } else {
    try {
      raw = await fetch();
    } catch (_) {
      return null; // the map falls back to the plain dark style URL
    }
  }
  return raw == null ? null : _memo = await _encodeLightened(raw);
}
