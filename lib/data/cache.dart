// JSON files in the app's support directory: static data, the trip index and the last live copy of
// each line (what the offline estimate starts from).

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:path_provider/path_provider.dart';

/// Files over this size (trips.json, metro.json, a big line) are read and decoded off the UI isolate, so a cold
/// start or a city switch never drops a frame; smaller ones are not worth an isolate's start.
const bigJsonBytes = 64 * 1024;

// Top level: the isolate's closure must hold the path only, nothing of the cache.
Future<dynamic> _decodeOff(String path) => Isolate.run(() => jsonDecode(File(path).readAsStringSync()));

class DiskCache {
  DiskCache({this.dir});

  Directory? dir;

  Future<File> _file(String key) async {
    dir ??= Directory('${(await getApplicationSupportDirectory()).path}/cache');
    await dir!.create(recursive: true);
    return File('${dir!.path}/${Uri.encodeComponent(key)}.json');
  }

  Future<dynamic> read(String key) async {
    try {
      final f = await _file(key);
      final n = await f.length(); // throws for a missing file: one call where exists() + read were two
      return n > bigJsonBytes ? await _decodeOff(f.path) : jsonDecode(await f.readAsString());
    } catch (_) {
      return null; // a missing or broken file is as good as none
    }
  }

  /// «Διαγραφή όλων»: every saved answer. The next read asks the network again.
  Future<void> clear() async {
    try {
      final d = (await _file('_')).parent;
      if (await d.exists()) await d.delete(recursive: true);
    } catch (_) {/* nothing to clear */}
  }

  Future<void> remove(String key) async {
    try {
      await (await _file(key)).delete();
    } catch (_) {/* not there */}
  }

  /// Every saved key starting with [prefix].
  Future<List<String>> keys(String prefix) async {
    final out = <String>[];
    try {
      final d = (await _file('_')).parent;
      await for (final f in d.list()) {
        final name = f.uri.pathSegments.last;
        if (!name.endsWith('.json')) continue;
        final k = Uri.decodeComponent(name.substring(0, name.length - 5));
        if (k.startsWith(prefix)) out.add(k);
      }
    } catch (_) {/* no directory: nothing saved */}
    return out;
  }

  Future<void> write(String key, Object? json) async {
    final f = await _file(key);
    // Own temp name per write: the UI and the alert service isolates may write the same key.
    final tmp = File('${f.path}.$pid.${DateTime.now().microsecondsSinceEpoch}.${Random().nextInt(1 << 32)}.tmp');
    await tmp.writeAsString(jsonEncode(json));
    await tmp.rename(f.path);
  }
}
