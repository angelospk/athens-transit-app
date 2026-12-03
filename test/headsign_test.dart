// A headsign is long ("ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ (22:00-06:00) (ΠΡΟΣΩΡΙΝΗ ΛΟΓΩ ΕΡΓΩΝ)") and was cut on the
// bus card. Shown as where the bus goes, short, with the brackets as a note on their own line.
import 'package:athens_transit/core/names.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the place after the last dash, the brackets as a note', () {
    expect(headsignTo('ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ(ΠΡΟΣΩΡΙΝΗ ΛΟΓΩ ΕΡΓΩΝ)'), (to: 'ΣΥΝΤΑΓΜΑ', note: 'ΠΡΟΣΩΡΙΝΗ ΛΟΓΩ ΕΡΓΩΝ'));
    expect(headsignTo('ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ (22:00-06:00) (ΠΡΟΣΩΡΙΝΗ ΛΟΓΩ ΕΡΓΩΝ)'),
        (to: 'ΣΥΝΤΑΓΜΑ', note: '22:00-06:00 · ΠΡΟΣΩΡΙΝΗ ΛΟΓΩ ΕΡΓΩΝ'));
    expect(headsignTo('ΣΤ. ΚΟΡΩΠΙ - ΑΥΛΑΚΙ'), (to: 'ΑΥΛΑΚΙ', note: null));
    expect(headsignTo('ΠΕΙΡΑΙΑΣ - ΣΤ. ΣΥΓΓΡΟΥ-ΦΙΞ'), (to: 'ΣΤ. ΣΥΓΓΡΟΥ-ΦΙΞ', note: null)); // a dash inside a name
  });

  test('one place, or a day at the end (Thessaloniki), keeps the place', () {
    expect(headsignTo('ΚΗΦΙΣΙΑ'), (to: 'ΚΗΦΙΣΙΑ', note: null));
    expect(headsignTo('ΚΗΦΙΣΙΑ (ΚΥΚΛΙΚΗ)'), (to: 'ΚΗΦΙΣΙΑ', note: 'ΚΥΚΛΙΚΗ'));
    expect(headsignTo('ΚΤΕΛ - ΑΕΡΟΔΡΟΜΙΟ - ΣΑΒΒΑΤΟ'), (to: 'ΑΕΡΟΔΡΟΜΙΟ', note: 'ΣΑΒΒΑΤΟ'));
    expect(headsignTo('Νέος Σιδηροδρομικός Σταθμός - Κυριακή'), (to: 'Κυριακή', note: null)); // a day alone stays
    expect(headsignTo(''), (to: '', note: null));
  });
}
