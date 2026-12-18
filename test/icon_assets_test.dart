// The official icon is the only app mark: Android round/adaptive/legacy launcher resources, notification and
// Wear monochrome marks, the launch background, widget picker previews, the About header and the store images.
import 'dart:io';
import 'dart:typed_data';

import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/menu.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _root = 'android/app/src/main/res';
const _wear = 'android/wear/src/main/res';

String _read(String path) => File(path).readAsStringSync();

class _Png {
  _Png(this.width, this.height, this.colorType, this.bytes);
  final int width, height, colorType;
  final Uint8List bytes;
  bool get rgb => colorType == 2;
  bool get rgba => colorType == 6;
}

_Png _png(String path) {
  final b = File(path).readAsBytesSync();
  expect(b.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10], reason: path);
  final d = ByteData.sublistView(b);
  return _Png(d.getUint32(16), d.getUint32(20), b[25], b);
}

void main() {
  test('Android manifest declares the round icon and adaptive resources exist', () {
    final manifest = _read('android/app/src/main/AndroidManifest.xml');
    expect(manifest, contains('android:icon="@mipmap/ic_launcher"'));
    expect(manifest, contains('android:roundIcon="@mipmap/ic_launcher_round"'));
    for (final xml in ['$_root/mipmap-anydpi-v26/ic_launcher.xml', '$_root/mipmap-anydpi-v26/ic_launcher_round.xml']) {
      final s = _read(xml);
      expect(s, contains('<adaptive-icon'));
      expect(s, contains('@drawable/ic_launcher_bg'));
      expect(s, contains('@drawable/ic_launcher_fg'));
      expect(s, contains('@drawable/ic_launcher_mono'));
    }
    final wearManifest = _read('android/wear/src/main/AndroidManifest.xml');
    expect(wearManifest, contains('android:roundIcon="@mipmap/ic_launcher"'));
  });

  test('all legacy launcher densities are present with the right sizes; round icons are RGBA', () {
    const sizes = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192};
    for (final e in sizes.entries) {
      final normal = _png('$_root/mipmap-${e.key}/ic_launcher.png');
      expect((normal.width, normal.height), (e.value, e.value), reason: e.key);
      expect(normal.rgb, isTrue, reason: '${e.key} launcher must be opaque RGB');
      final round = _png('$_root/mipmap-${e.key}/ic_launcher_round.png');
      expect((round.width, round.height), (e.value, e.value), reason: '${e.key} round');
      expect(round.rgba, isTrue, reason: '${e.key} round corners are transparent');
    }
  });

  test('notification and Wear icons use the new monochrome route-and-stop mark, not the old bus glyph', () {
    for (final path in ['$_root/drawable/ic_stat_bus.xml', '$_wear/drawable/ic_bus.xml']) {
      final s = _read(path);
      expect(s, contains('android:width="24dp"'));
      expect(s, contains('M150,830'), reason: '$path has the route');
      expect(s, contains('M382,512'), reason: '$path has the stop dot');
      expect(s, isNot(contains('M8,2h8')), reason: '$path still has the old bus');
      expect(RegExp(r'#[0-9A-Fa-f]{8}').allMatches(s).map((m) => m.group(0)!.toUpperCase()).toSet(), {'#FFFFFFFF'}, reason: '$path must be single-colour white');
      expect(s, isNot(contains('strokeColor="#FF1E58C6"')), reason: 'no colour accents in a notification mark');
    }
  });

  test('both launch backgrounds show the official mark; Android 12 splash styles exist', () {
    for (final path in ['$_root/drawable/launch_background.xml', '$_root/drawable-v21/launch_background.xml']) {
      final s = _read(path);
      expect(s, contains('@drawable/launch_logo'), reason: path);
      expect(s, contains('@drawable/ic_launcher_bg'), reason: '$path blue background');
    }
    final logo = _read('$_root/drawable/launch_logo.xml');
    expect(logo, contains('M150,830'));
    expect(logo, contains('M408,512'));
    for (final path in ['$_root/values-v31/styles.xml', '$_root/values-night-v31/styles.xml']) {
      final s = _read(path);
      expect(s, contains('android:windowSplashScreenBackground'), reason: path);
      expect(s, contains('android:windowSplashScreenAnimatedIcon'), reason: path);
      expect(s, contains('@mipmap/ic_launcher'), reason: path);
    }
    expect(_read('$_root/values/colors.xml'), contains('launch_bg'));
  });

  test('widget picker previews include the app mark without changing live widget layouts', () {
    for (final path in ['$_root/layout/home_last_preview.xml', '$_root/layout/stop_widget_preview.xml']) {
      final s = _read(path);
      expect(s, contains('<ImageView'), reason: path);
      expect(s, contains('@mipmap/ic_launcher'), reason: path);
    }
    for (final path in ['$_root/layout/home_last_widget.xml', '$_root/layout/stop_widget.xml']) {
      expect(_read(path), isNot(contains('@mipmap/ic_launcher')), reason: '$path is the live layout');
    }
  });

  test('About uses the packaged app icon asset', () {
    final menu = _read('lib/ui/menu.dart');
    expect(menu, contains("ValueKey('about-app-icon')"));
    expect(menu, contains("'assets/app_icon.png'"));
    expect(_read('pubspec.yaml'), contains('assets/app_icon.png'));
    final icon = _png('assets/app_icon.png');
    expect(icon.width, icon.height);
    expect(icon.width, greaterThanOrEqualTo(192));
    expect(icon.rgb || icon.rgba, isTrue);
  });

  testWidgets('the About header renders the app icon', (t) async {
    PackageInfo.setMockInitialValues(appName: 'Στάσεις', packageName: 'gr.staseis.app', version: '0.3.0', buildNumber: '9', buildSignature: '');
    SharedPreferences.setMockInitialValues({});
    final api = Api(
      client: MockClient((_) async => http.Response('[]', 200)),
      cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
    );
    final store = AppStore(await SharedPreferences.getInstance());
    await t.pumpWidget(Deps(
      store: store,
      live: LiveHub(api),
      api: api,
      child: MaterialApp(theme: buildTheme(Brightness.light), home: const Scaffold(body: AboutScreen())),
    ));
    await t.pumpAndSettle();
    final icon = find.byKey(const ValueKey('about-app-icon'));
    expect(icon, findsOneWidget);
    expect(t.widget<Image>(icon).image, isA<AssetImage>());
    expect((t.widget<Image>(icon).image as AssetImage).assetName, 'assets/app_icon.png');
  });

  test('store graphics have the store sizes and the notification mockup drops the old bus glyph', () {
    final icon512 = _png('docs/store/graphics/icon-512.png');
    expect((icon512.width, icon512.height), (512, 512));
    expect(icon512.rgb, isTrue);
    final source = _png('docs/store/graphics/icon-src.png');
    expect((source.width, source.height), (1024, 1024));
    expect(source.rgb, isTrue);

    final notif = File('docs/store/screenshots/src/notif.png').readAsBytesSync();
    expect(sha256.convert(notif).toString(), isNot('a50fb6c9b6aef8c97cf9fc51965776da048cd46b6bedcb9bd39fd1331cb20f48'),
        reason: 'notif.png still shows the old bus icon');
    final p = _png('docs/store/screenshots/src/notif.png');
    expect((p.width, p.height), (1080, 422));
    expect(p.rgb, isTrue);
  });
}
