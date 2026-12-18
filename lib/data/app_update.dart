// Store update check: Play In-App Updates is the Android truth, the App Store lookup is the iOS truth.
// GitHub Releases only supplies Android notes after Play confirms an update. A failed or unverified source
// returns null, so the app never prompts without a real store update.

import 'dart:async';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:package_info_plus/package_info_plus.dart';

import 'releases.dart';

const playStoreUrl = 'https://play.google.com/store/apps/details?id=gr.staseis.app';

/// A numeric version, with an optional build number (`+10`). A leading `v` and a pre-release suffix are ignored.
class AppVersion implements Comparable<AppVersion> {
  const AppVersion(this.major, this.minor, this.patch, [this.build = 0]);
  final int major, minor, patch, build;

  static AppVersion? parse(String? raw) {
    if (raw == null) return null;
    var s = raw.trim();
    if (s.startsWith('v') || s.startsWith('V')) s = s.substring(1);
    if (s.isEmpty) return null;
    var versionPart = s;
    var build = 0;
    final plus = s.indexOf('+');
    if (plus >= 0) {
      versionPart = s.substring(0, plus);
      final b = s.substring(plus + 1);
      if (!RegExp(r'^\d+$').hasMatch(b)) return null;
      final n = int.tryParse(b);
      if (n == null) return null;
      build = n;
    }
    final dash = versionPart.indexOf('-');
    if (dash >= 0) versionPart = versionPart.substring(0, dash);
    if (versionPart.isEmpty) return null;
    final parts = versionPart.split('.');
    if (parts.length > 3) return null;
    final nums = <int>[];
    for (final p in parts) {
      if (!RegExp(r'^\d+$').hasMatch(p)) return null;
      final n = int.tryParse(p);
      if (n == null) return null;
      nums.add(n);
    }
    while (nums.length < 3) {
      nums.add(0);
    }
    return AppVersion(nums[0], nums[1], nums[2], build);
  }

  @override
  int compareTo(AppVersion other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    if (patch != other.patch) return patch.compareTo(other.patch);
    return build.compareTo(other.build);
  }

  bool operator >(AppVersion other) => compareTo(other) > 0;
  bool operator <(AppVersion other) => compareTo(other) < 0;
  bool operator >=(AppVersion other) => compareTo(other) >= 0;
  bool operator <=(AppVersion other) => compareTo(other) <= 0;

  @override
  bool operator ==(Object other) =>
      other is AppVersion && major == other.major && minor == other.minor && patch == other.patch && build == other.build;

  @override
  int get hashCode => Object.hash(major, minor, patch, build);

  @override
  String toString() => '$major.$minor.$patch${build == 0 ? '' : '+$build'}';
}

/// What Play reports for this install: availability and allowed flow types, without release notes.
class PlayUpdateInfo {
  const PlayUpdateInfo({
    required this.availableVersionCode,
    required this.immediateAllowed,
    required this.flexibleAllowed,
    this.updateAvailable = true,
    this.downloaded = false,
  });
  final int availableVersionCode;
  final bool immediateAllowed, flexibleAllowed;
  final bool updateAvailable, downloaded;
}

enum UpdateFlowResult { ok, canceled, failed }

enum AppUpdateKind { android, ios }

enum UpdateOutcome { opened, flexibleStarted, canceled, failed }

/// The platform side of the update flow: Play In-App Updates on Android, URL opening on both platforms.
abstract class UpdatePlatform {
  Future<PlayUpdateInfo?> checkPlayUpdate();
  Future<UpdateFlowResult> startImmediateUpdate();
  Future<UpdateFlowResult> startFlexibleUpdate();
  Future<UpdateFlowResult> completeFlexibleUpdate();
  Future<bool> openUrl(String url);
  Stream<void> get flexibleDownloaded;
  void dispose() {}
}

class AppUpdate {
  const AppUpdate({
    required this.installedVersion,
    required this.availableVersion,
    required this.notes,
    required this.storeUrl,
    required this.kind,
    this.immediateAllowed = false,
    this.flexibleAllowed = false,
  });

  final String installedVersion, availableVersion, storeUrl;
  final List<String> notes;
  final AppUpdateKind kind;
  final bool immediateAllowed, flexibleAllowed;
}

class AppUpdateService {
  AppUpdateService({
    required this.platform,
    required this.packageInfo,
    required this.releases,
    required this.appStoreLookup,
    this.target,
    this.timeout = const Duration(seconds: 12),
  });

  final UpdatePlatform platform;
  final Future<PackageInfo> Function() packageInfo;
  final Future<List<Release>> Function() releases;
  final Future<Map<String, dynamic>?> Function() appStoreLookup;
  final TargetPlatform? target;
  final Duration timeout;

  TargetPlatform get _target => target ?? defaultTargetPlatform;

  Stream<void> get flexibleDownloaded => platform.flexibleDownloaded;

  /// The newer store release, or null when current, unverifiable, offline, or on another platform.
  Future<AppUpdate?> check() async {
    try {
      if (_target == TargetPlatform.android) return await _checkAndroid().timeout(timeout);
      if (_target == TargetPlatform.iOS) return await _checkIos().timeout(timeout);
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<AppUpdate?> _checkAndroid() async {
    final info = await platform.checkPlayUpdate();
    if (info == null || !info.updateAvailable || info.downloaded) return null;
    final pkg = await packageInfo();
    if (pkg.installerStore != 'com.android.vending') return null; // Play only verifies Play-installed builds
    final installed = int.tryParse(pkg.buildNumber);
    if (installed == null || info.availableVersionCode <= installed) return null;
    List<String> notes = const [];
    try {
      final rs = await releases();
      final installedVersion = AppVersion.parse(pkg.version);
      Release? match;
      for (final r in rs) {
        if (r.tag.startsWith('dev-')) continue;
        final tagVersion = AppVersion.parse(r.tag);
        if (installedVersion == null || tagVersion == null) continue;
        if (tagVersion > installedVersion) {
          match = r;
          break;
        }
      }
      notes = match?.notes ?? const [];
    } catch (_) {
      return null; // notes are part of the prompt: without GitHub there is no prompt
    }
    return AppUpdate(
      installedVersion: '${pkg.version} (${pkg.buildNumber})',
      availableVersion: '${info.availableVersionCode}',
      notes: notes,
      storeUrl: playStoreUrl,
      kind: AppUpdateKind.android,
      immediateAllowed: info.immediateAllowed,
      flexibleAllowed: info.flexibleAllowed,
    );
  }

  Future<AppUpdate?> _checkIos() async {
    final pkg = await packageInfo();
    final installed = AppVersion.parse(pkg.version);
    if (installed == null) return null;
    final result = await appStoreLookup();
    if (result == null) return null;
    final versionRaw = result['version'];
    if (versionRaw is! String) return null;
    final available = AppVersion.parse(versionRaw);
    if (available == null || !(available > installed)) return null;
    final urlRaw = result['trackViewUrl'];
    if (urlRaw is! String) return null;
    final uri = Uri.tryParse(urlRaw);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
    final rawNotes = result['releaseNotes'];
    return AppUpdate(
      installedVersion: pkg.version,
      availableVersion: versionRaw,
      notes: releaseNotes(rawNotes is String ? rawNotes : null),
      storeUrl: urlRaw,
      kind: AppUpdateKind.ios,
    );
  }

  Future<UpdateOutcome> update(AppUpdate update) async {
    if (update.kind == AppUpdateKind.ios) return _open(update.storeUrl);
    if (update.immediateAllowed) {
      try {
        final r = await platform.startImmediateUpdate();
        if (r == UpdateFlowResult.ok) return UpdateOutcome.opened;
        if (r == UpdateFlowResult.canceled) return UpdateOutcome.canceled;
      } catch (_) {/* fall through to the next available path */}
    }
    if (update.flexibleAllowed) {
      try {
        final r = await platform.startFlexibleUpdate();
        if (r == UpdateFlowResult.ok) return UpdateOutcome.flexibleStarted;
        if (r == UpdateFlowResult.canceled) return UpdateOutcome.canceled;
      } catch (_) {/* fall through to the store link */}
    }
    return _open(update.storeUrl);
  }

  Future<UpdateOutcome> _open(String url) async {
    try {
      return await platform.openUrl(url) ? UpdateOutcome.opened : UpdateOutcome.failed;
    } catch (_) {
      return UpdateOutcome.failed;
    }
  }

  Future<bool> completeFlexible() async {
    try {
      return await platform.completeFlexibleUpdate() == UpdateFlowResult.ok;
    } catch (_) {
      return false;
    }
  }

  void dispose() => platform.dispose();
}
