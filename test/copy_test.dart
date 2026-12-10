import 'package:athens_transit/l10n/app_localizations_el.dart';
import 'package:athens_transit/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // TalkBack reads the walk button: «1 λεπτό», not «1 λεπτά».
  test('the walk label agrees with its number in Greek', () {
    final el = AppLocalizationsEl();
    expect(el.mapWalkDirectionsMin(1), 'Οδηγίες με τα πόδια, 1 λεπτό');
    expect(el.mapWalkDirectionsMin(4), 'Οδηγίες με τα πόδια, 4 λεπτά');
  });
}
