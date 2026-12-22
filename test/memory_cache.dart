import 'dart:convert';
import 'dart:typed_data';

import 'package:athens_transit/data/cache.dart';

// Fixture reads and writes complete as microtasks on the widget test clock.
class MemoryCache extends DiskCache {
  final _entries = <String, Object?>{};
  final _meta = <String, Map<String, Object?>>{};

  @override
  Future<Object?> read(String key) async => _entries[key];

  @override
  Future<void> write(String key, Object? json) async {
    _entries[key] = json;
  }

  @override
  Future<void> writeBytes(String key, Uint8List bytes) async {
    _entries[key] = jsonDecode(utf8.decode(bytes));
  }

  @override
  Future<Map<String, Object?>?> readMeta(String key) async => _meta[key];

  @override
  Future<void> writeMeta(String key, Map<String, Object?> meta) async {
    _meta[key] = Map<String, Object?>.from(meta);
  }

  @override
  Future<void> remove(String key) async {
    _entries.remove(key);
    _meta.remove(key);
  }

  @override
  Future<void> clear() async {
    _entries.clear();
    _meta.clear();
  }
}
