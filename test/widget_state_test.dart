// «Η στάση μου» home-screen widget: who owns it, and that its writes never interleave (review round 1).
import 'package:athens_transit/background/widget.dart';
import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The `home_widget` channel as an in-memory map. [delay] makes every call slow, so calls can overlap.
Map<String, Object?> _mockWidget({Map<String, Object?> saved = const {}, Duration delay = Duration.zero, List<String>? log}) {
  final data = {...saved};
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('home_widget'),
      (c) async {
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    final a = c.arguments;
    switch (c.method) {
      case 'getWidgetData':
        return data[(a as Map)['id']];
      case 'saveWidgetData':
        final m = a as Map;
        log?.add('save ${m['id']}');
        if (m['data'] == null) {
          data.remove(m['id']);
        } else {
          data[m['id'] as String] = m['data'];
        }
        return true;
      default:
        return true;
    }
  });
  return data;
}

Future<AppStore> _store({bool fav = false}) async {
  SharedPreferences.setMockInitialValues({});
  final store = AppStore(await SharedPreferences.getInstance());
  if (fav) store.addFav(const FavStop(name: 'ΣΤΑΣΗ', lat: 37.97, lon: 23.73));
  return store;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  group('a widget saved before w_city existed', () {
    test('belongs to Athens: another city without stops leaves it alone', () async {
      final data = _mockWidget(saved: {'w_title': 'Στάση του Αθηνα'});
      final store = await _store()..setCity(City.thessaloniki);
      await pushWidget(store, LiveHub(Api()), force: true);
      expect(data['w_title'], 'Στάση του Αθηνα');
    });

    test('Athens without stops still takes it away', () async {
      final data = _mockWidget(saved: {'w_title': 'Στάση του Αθηνα'});
      final store = await _store();
      await pushWidget(store, LiveHub(Api()), force: true);
      expect(data.containsKey('w_title'), isFalse);
    });
  });
}
