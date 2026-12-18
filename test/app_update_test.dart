// The update check and its update action: Play availability gates Android; the App Store lookup gates iOS.
// A failed or unverifiable source never shows a prompt, and a newer version is compared numerically.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/app_update.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/releases.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';

class FakeUpdatePlatform implements UpdatePlatform {
  FakeUpdatePlatform({this.play, this.playError});

  PlayUpdateInfo? play;
  Object? playError;
  UpdateFlowResult immediate = UpdateFlowResult.ok;
  UpdateFlowResult flexible = UpdateFlowResult.ok;
  UpdateFlowResult complete = UpdateFlowResult.ok;
  bool urlResult = true;
  final calls = <String>[];
  final urls = <String>[];
  final _flexible = StreamController<void>.broadcast();

  @override
  Future<PlayUpdateInfo?> checkPlayUpdate() async {
    calls.add('checkPlayUpdate');
    if (playError != null) throw playError!;
    return play;
  }

  @override
  Future<UpdateFlowResult> startImmediateUpdate() async {
    calls.add('startImmediateUpdate');
    return immediate;
  }

  @override
  Future<UpdateFlowResult> startFlexibleUpdate() async {
    calls.add('startFlexibleUpdate');
    return flexible;
  }

  @override
  Future<UpdateFlowResult> completeFlexibleUpdate() async {
    calls.add('completeFlexibleUpdate');
    return complete;
  }

  @override
  Future<bool> openUrl(String url) async {
    calls.add('openUrl');
    urls.add(url);
    return urlResult;
  }

  @override
  Stream<void> get flexibleDownloaded => _flexible.stream;

  void downloaded() => _flexible.add(null);

  @override
  void dispose() => _flexible.close();
}

PackageInfo installed({String version = '0.3.0', String build = '9', String? installerStore = 'com.android.vending'}) => PackageInfo(
      appName: 'Στάσεις',
      packageName: 'gr.staseis.app',
      version: version,
      buildNumber: build,
      buildSignature: '',
      installerStore: installerStore,
    );

Release release(String tag, {List<String> notes = const ['Νέα πράγματα'], String? body}) => Release(
      tag: tag,
      title: 'Στάσεις $tag',
      date: DateTime.utc(2026, 12, 12),
      url: 'https://github.com/angelospk/athens-transit-app/releases/tag/$tag',
      notes: body == null ? notes : releaseNotes(body),
    );

AppUpdateService service(
  FakeUpdatePlatform platform, {
  TargetPlatform target = TargetPlatform.android,
  PackageInfo? info,
  Future<List<Release>> Function()? releases,
  Future<Map<String, dynamic>?> Function()? lookup,
}) =>
    AppUpdateService(
      platform: platform,
      packageInfo: () async => info ?? installed(),
      releases: releases ?? () async => [release('v0.4.0')],
      appStoreLookup: lookup ?? () async => null,
      target: target,
    );

Map<String, dynamic> appStore({String version = '1.0.1', String notes = '• Faster map\n• Better alerts', String? url = 'https://apps.apple.com/gr/app/staseis-live-transit/id6834789305?uo=4'}) => {
      'bundleId': 'gr.staseis.app',
      'version': version,
      'releaseNotes': notes,
      'trackViewUrl': ?url,
    };

void main() {
  test('AppVersion compares numeric versions and build numbers, not strings', () {
    expect(AppVersion.parse('v0.4.0')! > AppVersion.parse('0.3.0')!, isTrue);
    expect(AppVersion.parse('0.3.0+10')! > AppVersion.parse('0.3.0+9')!, isTrue);
    expect(AppVersion.parse('1.0.10')! > AppVersion.parse('1.0.9')!, isTrue);
    expect(AppVersion.parse('1.0.0') == AppVersion.parse('1.0'), isTrue);
    expect(AppVersion.parse('1.0.0-beta') == AppVersion.parse('1.0.0'), isTrue);
    for (final bad in ['', 'v', 'dev-129', '1.x.0', '1.0.0+', '1.0.0+abc', '  ', '-1.0.0']) {
      expect(AppVersion.parse(bad), isNull, reason: bad);
    }
  });

  test('Android: Play availability and a higher version code show the update with notes', () async {
    final p = FakeUpdatePlatform(play: const PlayUpdateInfo(availableVersionCode: 10, immediateAllowed: true, flexibleAllowed: true));
    final u = await service(p).check();
    expect(u, isNotNull);
    expect(u!.installedVersion, '0.3.0 (9)');
    expect(u.availableVersion, '10');
    expect(u.notes, ['Νέα πράγματα']);
    expect(u.kind, AppUpdateKind.android);
    expect(u.storeUrl, playStoreUrl);
    expect(u.immediateAllowed, isTrue);
    expect(u.flexibleAllowed, isTrue);
  });

  test('Android: current, older, unavailable, or failed Play data never shows a prompt', () async {
    for (final info in [
      const PlayUpdateInfo(availableVersionCode: 9, immediateAllowed: true, flexibleAllowed: true),
      const PlayUpdateInfo(availableVersionCode: 8, immediateAllowed: true, flexibleAllowed: true),
      const PlayUpdateInfo(availableVersionCode: 10, immediateAllowed: true, flexibleAllowed: true, updateAvailable: false),
      const PlayUpdateInfo(availableVersionCode: 10, immediateAllowed: true, flexibleAllowed: true, downloaded: true),
      null,
    ]) {
      final p = FakeUpdatePlatform(play: info);
      expect(await service(p).check(), isNull, reason: '$info');
    }
    final failed = FakeUpdatePlatform(playError: Exception('Play unavailable'));
    expect(await service(failed).check(), isNull);
    final badBuild = FakeUpdatePlatform(play: const PlayUpdateInfo(availableVersionCode: 10, immediateAllowed: true, flexibleAllowed: true));
    expect(await service(badBuild, info: installed(build: 'not-a-number')).check(), isNull);
    final play = FakeUpdatePlatform(play: const PlayUpdateInfo(availableVersionCode: 10, immediateAllowed: true, flexibleAllowed: true));
    for (final store in [null, 'com.google.android.packageinstaller', 'com.example.store']) {
      expect(await service(play, info: installed(installerStore: store)).check(), isNull, reason: '$store');
    }
    expect(await service(play, info: installed()).check(), isNotNull, reason: 'com.android.vending');
  });

  test('Android: a GitHub failure hides the prompt; missing notes still prompt with the fallback', () async {
    final p = FakeUpdatePlatform(play: const PlayUpdateInfo(availableVersionCode: 10, immediateAllowed: true, flexibleAllowed: true));
    expect(await service(p, releases: () async => throw const SocketException('offline')).check(), isNull);
    final noNotes = await service(p, releases: () async => [release('v0.3.0')]).check();
    expect(noNotes, isNotNull);
    expect(noNotes!.notes, isEmpty);
    final blank = await service(p, releases: () async => [release('v0.4.0', notes: const [])]).check();
    expect(blank, isNotNull);
    expect(blank!.notes, isEmpty);
    // GitHub releases are notes only: an available Play update is still required.
    final current = FakeUpdatePlatform(play: const PlayUpdateInfo(availableVersionCode: 9, immediateAllowed: true, flexibleAllowed: true));
    expect(await service(current, releases: () async => [release('v0.4.0')]).check(), isNull);
  });

  test('iOS: a newer App Store version shows its notes and returned URL; equal/older/invalid does not', () async {
    final p = FakeUpdatePlatform();
    final u = await service(p, target: TargetPlatform.iOS, lookup: () async => appStore()).check();
    expect(u, isNotNull);
    expect(u!.installedVersion, '0.3.0');
    expect(u.availableVersion, '1.0.1');
    expect(u.notes, ['Faster map', 'Better alerts']);
    expect(u.kind, AppUpdateKind.ios);
    expect(u.storeUrl, 'https://apps.apple.com/gr/app/staseis-live-transit/id6834789305?uo=4');

    expect(await service(p, target: TargetPlatform.iOS, lookup: () async => appStore(version: '0.3.0')).check(), isNull);
    expect(await service(p, target: TargetPlatform.iOS, lookup: () async => appStore(version: '0.2.0')).check(), isNull);
    expect(await service(p, target: TargetPlatform.iOS, lookup: () async => appStore(version: '1.0.10')).check(), isNotNull);
    expect(await service(p, target: TargetPlatform.iOS, lookup: () async => appStore(version: '1.0.9')).check(), isNotNull);
    expect(await service(p, target: TargetPlatform.iOS, lookup: () async => null).check(), isNull);
    expect(await service(p, target: TargetPlatform.iOS, lookup: () async => throw const SocketException('offline')).check(), isNull);
    expect(await service(p, target: TargetPlatform.iOS, lookup: () async => appStore(version: '')).check(), isNull);
    expect(await service(p, target: TargetPlatform.iOS, lookup: () async => appStore(url: null)).check(), isNull);
    expect(await service(p, target: TargetPlatform.iOS, lookup: () async => appStore(url: 'not a url')).check(), isNull);
  });

  test('Android update action prefers immediate, then flexible, then the Play Store link', () async {
    AppUpdate androidUpdate({bool immediate = false, bool flexible = false}) => AppUpdate(
          installedVersion: '0.3.0 (9)',
          availableVersion: '10',
          notes: const [],
          storeUrl: playStoreUrl,
          kind: AppUpdateKind.android,
          immediateAllowed: immediate,
          flexibleAllowed: flexible,
        );

    final immediate = FakeUpdatePlatform();
    final s1 = service(immediate);
    expect(await s1.update(androidUpdate(immediate: true, flexible: true)), UpdateOutcome.opened);
    expect(immediate.calls, ['startImmediateUpdate']);
    expect(immediate.urls, isEmpty);

    final flexible = FakeUpdatePlatform();
    final s2 = service(flexible);
    expect(await s2.update(androidUpdate(flexible: true)), UpdateOutcome.flexibleStarted);
    expect(flexible.calls, ['startFlexibleUpdate']);
    expect(flexible.urls, isEmpty);

    final store = FakeUpdatePlatform();
    final s3 = service(store);
    expect(await s3.update(androidUpdate()), UpdateOutcome.opened);
    expect(store.calls, ['openUrl']);
    expect(store.urls, [playStoreUrl]);
    store.urlResult = false;
    expect(await s3.update(androidUpdate()), UpdateOutcome.failed);

    final failedImmediate = FakeUpdatePlatform()..immediate = UpdateFlowResult.failed;
    final s4 = service(failedImmediate);
    expect(await s4.update(androidUpdate(immediate: true, flexible: true)), UpdateOutcome.flexibleStarted);
    expect(failedImmediate.calls, ['startImmediateUpdate', 'startFlexibleUpdate']);

    final canceled = FakeUpdatePlatform()..immediate = UpdateFlowResult.canceled;
    final s5 = service(canceled);
    expect(await s5.update(androidUpdate(immediate: true, flexible: true)), UpdateOutcome.canceled);
    expect(canceled.calls, ['startImmediateUpdate']);
  });

  test('iOS update action opens the returned App Store URL', () async {
    final p = FakeUpdatePlatform();
    final s = service(p, target: TargetPlatform.iOS, lookup: () async => appStore());
    final u = await s.check();
    expect(await s.update(u!), UpdateOutcome.opened);
    expect(p.urls, ['https://apps.apple.com/gr/app/staseis-live-transit/id6834789305?uo=4']);
    p.urlResult = false;
    expect(await s.update(u), UpdateOutcome.failed);
  });

  test('Api.appStoreLookup validates the bundle and parses the iTunes result', () async {
    http.BaseRequest? asked;
    final api = Api(
      client: MockClient((r) async {
        asked = r;
        return http.Response.bytes(
            utf8.encode('{"resultCount":1,"results":[{"bundleId":"gr.staseis.app","version":"1.0.1","releaseNotes":"• Faster","trackViewUrl":"https://apps.apple.com/gr/app/id6834789305"}]}'),
            200);
      }),
      cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
    );
    final result = await api.appStoreLookup();
    expect(asked!.url.toString(), appStoreLookupUrl);
    expect(result!['version'], '1.0.1');

    final wrong = Api(
      client: MockClient((_) async => http.Response('{"resultCount":1,"results":[{"bundleId":"com.other","version":"9.0.0"}]}', 200)),
      cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
    );
    expect(await wrong.appStoreLookup(), isNull);
    final empty = Api(
      client: MockClient((_) async => http.Response('{"resultCount":0,"results":[]}', 200)),
      cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
    );
    expect(await empty.appStoreLookup(), isNull);
  });

  test('release notes accept the App Store bullet marker too', () {
    expect(releaseNotes('• Faster map\n• Better alerts'), ['Faster map', 'Better alerts']);
  });
}
