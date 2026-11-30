// Search as on the web (athens-transit-map src/lib/search.ts, finder.ts): Greeklish keys, ranked stops,
// line numbers with or without leading zeros.
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/nearby.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Greeklish the way people type it', () {
    expect(nameMatches('ΑΙΓΑΛΕΩ', 'egaleo'), isTrue);
    expect(nameMatches('ΑΙΓΑΛΕΩ', 'aigaleo'), isTrue);
    expect(nameMatches('ΕΙΡΗΝΗ', 'irini'), isTrue);
    expect(nameMatches('ΕΥΑΓΓΕΛΙΣΜΟΣ', 'evangelismos'), isTrue);
    expect(nameMatches('ΞΕΝΙΑ', 'ksenia'), isTrue);
    expect(nameMatches('ΞΕΝΙΑ', 'xenia'), isTrue);
    expect(nameMatches('ΜΠΡΑΧΑΜΙ', 'brahami'), isTrue);
    expect(nameMatches('ΝΤΑΒΑΚΗ', 'davaki'), isTrue);
    expect(nameMatches('ΑΜΠΕΛΟΚΗΠΟΙ', 'ampelokipi'), isTrue);
    expect(nameMatches('ΑΜΠΕΛΟΚΗΠΟΙ', 'abelokipoi'), isTrue);
    expect(nameMatches('ΘΗΣΕΙΟ', 'thiseio'), isTrue);
    // Still Greek-safe and not everything.
    expect(nameMatches('ΑΚΡΟΠΟΛΗ', 'egaleo'), isFalse);
    expect(nameMatches('ΣΥΝΤΑΓΜΑ', 'σύνταγ'), isTrue);
  });

  test('a half-typed Latin word already finds the stop («synt» is ΣΥΝΤ)', () {
    expect(nameMatches('ΣΥΝΤΑΓΜΑ', 'syn'), isTrue);
    expect(nameMatches('ΣΥΝΤΑΓΜΑ', 'synt'), isTrue);
    expect(nameMatches('ΑΜΠΕΛΟΚΗΠΟΙ', 'amp'), isTrue);
  });

  test('stops: the name that starts with the query first, a word start next, then the rest', () {
    const ix = TripIndex(v: '', s: [
      ('ΠΛΑΤΕΙΑ ΣΥΝΤΑΓΜΑΤΟΣ', 37.975, 23.735), // 0: a word starts with it
      ('ΑΣΥΝΤΑΓΜΑΤΙΣΤΟΙ', 37.990, 23.700), // 1: only inside a word
      ('ΣΥΝΤΑΓΜΑ', 37.976, 23.736), // 2: starts with it
      ('ΣΥΝΤΑΓΜΑ', 37.9761, 23.7362), // 3: the same stop across the road
    ], l: {});
    expect(stopHits(ix, 'συνταγμ'), [2, 3, 0, 1]);
  });

  test('stops: a cap still keeps the best ones', () {
    final ix = TripIndex(v: '', s: [
      for (var i = 0; i < 8; i++) ('ΟΔΟΣ ΚΗΦΙΣΙΑΣ $i', 37.9 + i * .01, 23.7),
      ('ΚΗΦΙΣΙΑ', 38.07, 23.81),
    ], l: const {});
    expect(stopHits(ix, 'κηφισια', max: 3).first, 8);
  });

  test('lines: «40» finds 040, the exact number first, then the prefix, then names', () {
    const lines = [
      LineInfo(id: '400', name: 'ΑΚΑΔΗΜΙΑ - ΠΕΙΡΑΙΑΣ'),
      LineInfo(id: '040', name: 'ΣΥΝΤΑΓΜΑ - ΠΕΙΡΑΙΑΣ'),
      LineInfo(id: '140', name: 'ΠΟΛΥΓΩΝΟ - ΓΛΥΦΑΔΑ'),
      LineInfo(id: 'Α1', name: 'ΠΕΙΡΑΙΑΣ - ΒΟΥΛΑ'),
    ];
    expect(lineHits(lines, '40').map((l) => l.id), ['040', '400']);
    expect(lineHits(lines, '040').map((l) => l.id), ['040', '400']); // as the web: 040 is 40, 400 starts with it
    expect(lineHits(lines, 'a1').map((l) => l.id), ['Α1']); // Latin look-alike
    // A name: lines whose name has it, after any number hit.
    expect(lineHits(lines, 'πειρ').map((l) => l.id), ['400', '040', 'Α1']);
    expect(lineHits(lines, 'glyfada').map((l) => l.id), ['140']);
    expect(lineHits(lines, 'π').map((l) => l.id), isEmpty); // one letter: numbers only, no names
  });
}
