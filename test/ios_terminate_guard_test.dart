// iOS gives a terminating app about 5 s before it kills it: the app freezes on screen and the kill is recorded
// as a crash (0x8BADF00D). No widget test can see that — it happens in a plugin's termination hook, in Swift,
// on the phone — so this guard reads the sources the build actually uses and holds them to the budget:
//
//   ios/Runner/AppDelegate.swift ends the local Live Activity (up to 2 s), so nothing else on the termination
//   path may wait longer than 1 s, and every plugin's iOS hook must be a bounded wait.
//
// The bug it was written for: Runner-2026-12-16-164418.ips (build 16, iPhone 17 Pro Max). The main thread sat
// in sleep() inside FlutterPluginAppLifeCycleDelegate -handleWillTerminate:, called from
// SwiftFlutterForegroundTaskPlugin.applicationWillTerminate — flutter_foreground_task's sleep(5), its "chance
// to handle onDestroy" — which is the whole budget, so a swipe during a ride always ended as 0x8BADF00D.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// What the app's own termination path may spend before the plugins run (LiveCardPlugin.endBeforeExit waits
/// this long for a Live Activity to end). The rest of the 5 s budget is for the plugins: at most [_left].
const _appSpend = 2.0;
const _budget = 5.0;
const _left = _budget - _appSpend;

void main() {
  late String delegate;
  late Map<String, Directory> roots;

  setUpAll(() {
    delegate = File('ios/Runner/AppDelegate.swift').readAsStringSync();
    roots = _packageRoots();
  });

  test('the app ends the Live Activity first, and does not wait for anything else', () {
    final body = _body(delegate, 'override func applicationWillTerminate(');
    expect(body, isNotNull, reason: 'ios/Runner/AppDelegate.swift has no applicationWillTerminate');
    expect(body, contains('LiveCardPlugin.endBeforeExit()'),
        reason: 'a local Live Activity would stay on the lock screen for hours after the app is gone');
    expect(_waits(body!), isEmpty,
        reason: 'this runs before the plugins, inside the same 5 s: it must not wait');
  });

  test('no dependency waits more than ${_left.toStringAsFixed(0)} s in an iOS termination hook', () {
    for (final MapEntry(key: name, value: root) in roots.entries) {
      for (final file in _sources(root, 'ios', const ['.swift', '.m', '.mm'])) {
        final text = file.readAsStringSync();
        for (final at in _occurrences(text, 'applicationWillTerminate')) {
          final waits = _waits(_window(text, at));
          expect(waits, isEmpty,
              reason: '$name waits in applicationWillTerminate (${file.path}): iOS kills the app at '
                  '$_budget s, and the app itself spends up to ${_appSpend}s before the plugins run');
        }
      }
    }
  });

  test('flutter_foreground_task is the patched copy in packages/', () {
    final root = roots['flutter_foreground_task'];
    expect(root, isNotNull, reason: 'the app no longer depends on flutter_foreground_task');
    expect(root!.path.endsWith('packages/flutter_foreground_task'), isTrue,
        reason: 'the published plugin sleeps 5 s while terminating (0x8BADF00D): use the copy that sleeps '
            '1 s (packages/flutter_foreground_task/PATCH.md)');
  });

  test('no dependency blocks Android service teardown', () {
    final hits = <String>[];
    for (final MapEntry(key: name, value: root) in roots.entries) {
      for (final file in _sources(root, 'android', const ['.kt', '.java'])) {
        final text = file.readAsStringSync();
        for (final hook in const ['onDestroy()', 'onTaskRemoved(']) {
          for (final at in _occurrences(text, hook)) {
            if (_unbounded.hasMatch(_window(text, at))) hits.add('$name: ${file.path} ($hook)');
          }
        }
      }
    }
    expect(hits, isEmpty,
        reason: 'a service blocks its own teardown: Android raises an ANR (or restarts the service) where iOS '
            'kills the app, so keep teardown off the main thread');
  });
}

/// Every way [code] waits, as readable seconds ("sleep(5)"), so a hook that blocks fails with what it does.
List<String> _waits(String code) {
  final out = <String>[];
  for (final m in _sleep.allMatches(code)) {
    final seconds = double.parse(m.group(1)!);
    if (seconds > _left) out.add('${m.group(0)} (${seconds}s)');
  }
  for (final m in _microSleep.allMatches(code)) {
    final seconds = double.parse(m.group(1)!) / 1e6;
    if (seconds > _left) out.add('${m.group(0)} (${seconds}s)');
  }
  for (final m in _unbounded.allMatches(code)) {
    out.add(m.group(0)!);
  }
  return out;
}

final _sleep = RegExp(r'\bsleep\s*\(\s*([0-9.]+)\s*\)');
final _microSleep = RegExp(r'\busleep\s*\(\s*([0-9.]+)\s*\)');
final _unbounded = RegExp(r'runBlocking|CountDownLatch|Thread\.join\(|DispatchSemaphore[^;]*?\.wait\(\)');

/// The code of a hook: the 900 characters after its name cover a whole implementation.
String _window(String text, int at) => text.substring(at, (at + 900).clamp(0, text.length));

/// Where each package of the lock lives (the pub cache, or packages/ for the app's own plugins).
Map<String, Directory> _packageRoots() {
  final config = File('.dart_tool/package_config.json');
  final json = jsonDecode(config.readAsStringSync()) as Map;
  final out = <String, Directory>{};
  for (final p in (json['packages'] as List).cast<Map>()) {
    final uri = Uri.parse('${p['rootUri']}');
    // A path dependency's rootUri is relative to .dart_tool/, where the config sits; a hosted one is file://.
    final path = uri.isScheme('file') ? uri.toFilePath() : config.parent.uri.resolveUri(uri).toFilePath();
    final dir = Directory(path);
    if (dir.existsSync()) out['${p['name']}'] = dir;
  }
  return out;
}

/// The Swift/ObjC/Kotlin sources under [dir] with one of [ext].
Iterable<File> _sources(Directory root, String dir, List<String> ext) {
  final at = Directory('${root.path}/$dir');
  if (!at.existsSync()) return const [];
  return at.listSync(recursive: true, followLinks: false).whereType<File>().where(
        (f) => ext.any(f.path.endsWith),
      );
}

/// The start offsets of [needle] in [text].
Iterable<int> _occurrences(String text, String needle) sync* {
  for (var at = text.indexOf(needle); at != -1; at = text.indexOf(needle, at + 1)) {
    yield at;
  }
}

/// The body of the function whose signature [signature] starts at, or null when it is not there.
String? _body(String source, String signature) {
  final at = source.indexOf(signature);
  if (at == -1) return null;
  final open = source.indexOf('{', at);
  if (open == -1) return null;
  var depth = 0;
  for (var i = open; i < source.length; i++) {
    final c = source.codeUnitAt(i);
    if (c == 0x7B) depth++;
    if (c == 0x7D && --depth == 0) return source.substring(at, i + 1);
  }
  return null;
}
