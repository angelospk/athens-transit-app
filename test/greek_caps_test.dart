import 'package:athens_transit/core/nearby.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Greek capitals take no accents: «ΑΠΟ ΑΓΙΑ ΠΑΡΑΣΚΕΥΗ», not «ΑΓΊΑ ΠΑΡΑΣΚΕΥΉ» (the home card's kicker).
  test('greekCaps drops the accents a plain toUpperCase keeps', () {
    expect('Αγία Παρασκευή'.toUpperCase(), 'ΑΓΊΑ ΠΑΡΑΣΚΕΥΉ');
    expect(greekCaps('Αγία Παρασκευή'), 'ΑΓΙΑ ΠΑΡΑΣΚΕΥΗ');
    expect(greekCaps('Ώρα Έξοδος Όμηρος Ύδρα Ήλιος Άλσος'), 'ΩΡΑ ΕΞΟΔΟΣ ΟΜΗΡΟΣ ΥΔΡΑ ΗΛΙΟΣ ΑΛΣΟΣ');
    expect(greekCaps('Syntagma 2'), 'SYNTAGMA 2');
  });
}
