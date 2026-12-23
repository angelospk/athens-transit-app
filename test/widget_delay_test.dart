// The home-screen widget «Η στάση μου»: the delay of the first bus of a line goes into the row payload in the app's
// own words, and only when the backend gives one (athens-transit-app#9).
import 'dart:convert';

import 'package:athens_transit/background/widget.dart';
import 'package:athens_transit/core/eta.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Arrival _a(String line, int etaS, int? delayS, {String head = 'ΠΕΙΡΑΙΑΣ'}) => Arrival(
      line: line,
      variant: 'v',
      headsign: head,
      vehicleId: '$line-$etaS',
      etaS: etaS,
      stopsLeft: 3,
      delayS: delayS,
      positionAt: 0,
    );

void main() {
  late AppStore store;
  setUp(() async {
    debugLocale = greek;
    SharedPreferences.setMockInitialValues({});
    store = AppStore(await SharedPreferences.getInstance());
  });
  tearDown(() => debugLocale = null);

  List<Map<String, Object?>> rows(List<(Arrival, List<Arrival>)> g) => widgetRows(store, g, 1000);

  test('a late first bus: «αργεί 7′», in the app\'s words, marked late; the times are clock times', () {
    final r = rows([(_a('040', 120, 420), [_a('040', 900, 0)])]).single;
    expect(r['delay'], 'αργεί 7′');
    expect(r['late'], isTrue);
    expect(r['line'], '040');
    expect(r['at'], [1120, 1900]);
  });

  test('an early first bus: «νωρίτερα 3′», not marked late', () {
    final r = rows([(_a('040', 120, -180), const [])]).single;
    expect(r['delay'], 'νωρίτερα 3′');
    expect(r['late'], isFalse);
  });

  test('on time (-59 s to +119 s) shows nothing: no delay key; late >= 120 s, early <= -60 s', () {
    expect(rows([(_a('040', 120, 59), const [])]).single.containsKey('delay'), isFalse);
    expect(rows([(_a('040', 120, 119), const [])]).single.containsKey('delay'), isFalse);
    expect(rows([(_a('040', 120, -59), const [])]).single.containsKey('delay'), isFalse);
    expect(rows([(_a('040', 120, 0), const [])]).single.containsKey('delay'), isFalse);
    expect(rows([(_a('040', 120, 120), const [])]).single['delay'], 'αργεί 2′');
    expect(rows([(_a('040', 120, -60), const [])]).single['delay'], 'νωρίτερα 1′');
  });

  test('no delay from the backend (citybus.gr: delay_s is null): nothing shown, and the payload stays valid JSON', () {
    final g = [(_a('101', 120, null), [_a('101', 600, 500)])];
    final r = rows(g).single;
    expect(r.containsKey('delay'), isFalse);
    expect(r.containsKey('late'), isFalse);
    expect(jsonDecode(jsonEncode(rows(g))), isA<List>());
  });

  test('only the first bus of a row counts: a late second bus does not label the row', () {
    final r = rows([(_a('040', 120, 0), [_a('040', 900, 900)])]).single;
    expect(r.containsKey('delay'), isFalse);
  });

  test('English: «7′ late»', () {
    debugLocale = english;
    expect(rows([(_a('040', 120, 420), const [])]).single['delay'], '7′ late');
  });
}
