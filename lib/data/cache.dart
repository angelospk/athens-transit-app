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

// Top level: the isolate's closure must hold only primitive data, nothing of the cache.
Future<dynamic> _decodeOff(String path) => Isolate.run(() => jsonDecode(File(path).readAsStringSync()));
Future<void> _writeOff(String path, String tmpPath, Object? json) => Isolate.run(() {
      final tmp = File(tmpPath);
      tmp.writeAsStringSync(jsonEncode(json));
      tmp.renameSync(path);
    });

bool _isBigKey(String key) =>
    key.endsWith('trips') || key.endsWith('metro') || key.endsWith('municipal') || key.endsWith('style_dark') || key.contains('line_');

class DiskCache {
  DiskCache({this.dir});

  Directory? dir;
  bool _dirReady = false;

  Future<File> _file(String key) async {
    dir ??= Directory('${(await getApplicationSupportDirectory()).path}/cache');
    if (!_dirReady) {
      await dir!.create(recursive: true);
      _dirReady = true;
    }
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
      _dirReady = false;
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
    final tmpPath = '${f.path}.$pid.${DateTime.now().microsecondsSinceEpoch}.${Random().nextInt(1 << 32)}.tmp';
    if (_isBigKey(key)) {
      await _writeOff(f.path, tmpPath, json);
      return;
    }
    final tmp = File(tmpPath);
    await tmp.writeAsString(jsonEncode(json));
    await tmp.rename(f.path);
  }
}
