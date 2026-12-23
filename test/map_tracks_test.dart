import 'dart:convert';

import 'package:athens_transit/data/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('rail tracks start hidden on upgrade; stations stay visible; choice persists', () async {
    SharedPreferences.setMockInitialValues({stateKey: jsonEncode({'showMetro': true, 'showRail': true})});
    final prefs = await SharedPreferences.getInstance();
    final store = AppStore(prefs);
    expect(store.showTracks, isFalse);
    expect(store.autoFrame, isFalse);
    store.setAutoFrame(true);
    expect(AppStore(prefs).autoFrame, isTrue);
    store.setAutoFrame(false);
    expect((store.showMetro, store.showTram, store.showRail), (true, true, true));
    store.setRail(tracks: true);
    expect(AppStore(prefs).showTracks, isTrue);
    store.setRail(metro: false);
    expect(store.showTracks, isTrue);
    await store.reset();
    expect(store.showTracks, isFalse);
  });
}
