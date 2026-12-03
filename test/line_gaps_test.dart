// «Ανάμεσα στα λεωφορεία»: the gaps text of the line card says what it counts (phone test 2026-12-04).
import 'package:athens_transit/l10n/app_localizations_el.dart';
import 'package:athens_transit/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the gaps line names the buses, and reads on into the big gap', () {
    final el = AppLocalizationsEl();
    final en = AppLocalizationsEn();
    expect(el.lineGaps('3 · 11'), 'Ανάμεσα στα λεωφορεία: 3 · 11 στάσεις');
    expect(en.lineGaps('3 · 11'), 'Between the buses: 3 · 11 stops');
    expect('${el.lineGaps('3 · 11')} · ${el.lineBigGap(2)}', 'Ανάμεσα στα λεωφορεία: 3 · 11 στάσεις · μεγάλο κενό μετά το 2ο λεωφορείο');
  });
}
