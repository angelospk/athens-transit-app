import 'package:athens_transit/data/cache.dart';

// Fixture reads and writes complete as microtasks on the widget test clock.
class MemoryCache extends DiskCache {
  final _entries = <String, Object?>{};

  @override
  Future<Object?> read(String key) async => _entries[key];

  @override
  Future<void> write(String key, Object? json) async {
    _entries[key] = json;
  }

  @override
  Future<void> remove(String key) async {
    _entries.remove(key);
  }
}
