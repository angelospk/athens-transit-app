import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('legacy plugin adapter keeps complete property expressions', () {
    final settings = File('android/settings.gradle').readAsStringSync();
    expect(settings, contains(r')\s+(.+)$'));
    expect(settings, isNot(contains("(['\\\"a-z])")));

    final properties = RegExp(
      r'^(\s*)(group|version|namespace|coreLibraryDesugaringEnabled|multiDexEnabled|ndkVersion)\s+(.+)$',
      multiLine: true,
    );
    const source = '''
group 'com.example.plugin'
version flutterVersionName
namespace "com.example.plugin"
coreLibraryDesugaringEnabled true
multiDexEnabled true
ndkVersion flutter.ndkVersion
''';
    final adapted = source.replaceAllMapped(properties, (match) {
      return '${match.group(1)}${match.group(2)} = ${match.group(3)}';
    });
    expect(adapted, '''
group = 'com.example.plugin'
version = flutterVersionName
namespace = "com.example.plugin"
coreLibraryDesugaringEnabled = true
multiDexEnabled = true
ndkVersion = flutter.ndkVersion
''');
  });
}
