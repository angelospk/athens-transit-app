import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:path_provider/path_provider.dart';

/// The foreground and the service run in separate isolates. Dart's file locks
/// are process-scoped on POSIX, whereas flock locks each open file description.
class TripLock {
  TripLock(String path) : _path = path;
  TripLock.app() : _path = null;

  final String? _path;
  Future<String>? _appPath;
  Future<void>? _tail;

  static final _lib = Platform.isAndroid
      ? DynamicLibrary.open('libc.so')
      : DynamicLibrary.process();
  static final _create = _lib
      .lookupFunction<
        Int Function(Pointer<Utf8>, Uint32),
        int Function(Pointer<Utf8>, int)
      >('creat');
  static final _flock = _lib
      .lookupFunction<Int Function(Int, Int), int Function(int, int)>('flock');
  static final _close = _lib
      .lookupFunction<Int Function(Int), int Function(int)>('close');
  static final _errno = _lib
      .lookupFunction<Pointer<Int> Function(), Pointer<Int> Function()>(
        Platform.isAndroid
            ? '__errno'
            : (Platform.isLinux ? '__errno_location' : '__error'),
      );

  Future<T> run<T>(Future<T> Function() body) {
    final previous = _tail;
    final result = previous == null ? _run(body) : previous.then((_) => _run(body));
    late final Future<void> tail;
    void finish() {
      if (identical(_tail, tail)) _tail = null;
    }
    tail = result.then<void>((_) => finish(), onError: (Object _, StackTrace _) => finish());
    _tail = tail;
    return result;
  }

  Future<T> _run<T>(Future<T> Function() body) async {
    final path = _path ?? await (_appPath ??= getApplicationSupportDirectory().then((dir) => '${dir.path}/trip.lock'));
    final nativePath = path.toNativeUtf8();
    final fd = _create(nativePath, 0x180); // owner read/write (0600)
    malloc.free(nativePath);
    if (fd < 0) throw FileSystemException('Cannot open trip lock', path);
    try {
      // Do not block an isolate while another engine awaits a preference write.
      while (_flock(fd, 2 | 4) != 0) {
        // LOCK_EX | LOCK_NB
        final error = _errno().value;
        final wouldBlock = Platform.isAndroid || Platform.isLinux ? 11 : 35;
        if (error != wouldBlock && error != 4) {
          throw FileSystemException(
            'Cannot lock trip',
            path,
            OSError('', error),
          );
        }
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      return await body();
    } finally {
      _close(fd); // releases the lock, including if reading or writing failed
    }
  }
}
