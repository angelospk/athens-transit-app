// Unit tests for the doubled-letter rules of reliable search (athens-transit-map src/lib/search.ts).
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/nearby.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'keepsDoubles: doubled vowel, a letter 3+ times, or one letter twice',
    () {
      for (final q in [
        'foo',
        'zoo',
        'zzzz',
        'zz',
        'syntagmaaa',
        'FOO',
        'ooo',
      ]) {
        expect(keepsDoubles(q), isTrue, reason: q);
      }
      for (final q in [
        'kifissia',
        'kall',
        'ell',
        'syntagma',
        '040',
        '11',
        'z',
        '',
      ]) {
        expect(keepsDoubles(q), isFalse, reason: q);
      }
    },
  );

  test('greeklish keeps or collapses doubles with separate caches', () {
    debugClearGreeklishCache();
    debugGreeklishComputeCount = 0;
    expect(greeklish('ΖΩΟΔΟΧΟΥ'), 'zodoxu');
    expect(debugGreeklishComputeCount, 1);
    expect(greeklish('ΖΩΟΔΟΧΟΥ', doubles: true), 'zoodoxu');
    expect(debugGreeklishComputeCount, 2);
    expect(greeklish('ΖΩΟΔΟΧΟΥ'), 'zodoxu');
    expect(greeklish('ΖΩΟΔΟΧΟΥ', doubles: true), 'zoodoxu');
    expect(debugGreeklishComputeCount, 2, reason: 'both forms stay cached');
  });

  test('greeklishKeys keeps doubles, pair slots and mid-word keys', () {
    expect(greeklishKeys('zoo'), contains('zoo'));
    expect(greeklishKeys('foo'), contains('foo'));
    expect(greeklishKeys('zoo').any((k) => k == 'zo'), isFalse);
    final syn = greeklishKeys('syn');
    expect(syn, contains('sin')); // y folds to i
    expect(syn, contains('sid')); // n -> d (synt-)
    expect(syn, contains('sig')); // n -> g (syng-, as in syntagma)
    expect(greeklishKeys('tagma'), contains('dagma')); // mid-word ντ
    expect(greeklishKeys('syntagma'), contains(greeklish('ΣΥΝΤΑΓΜΑ')));
    expect(
      greeklishKeys('syntagmaaa'),
      contains(greeklish('syntagmaaa', doubles: true)),
    );
  });

  test('stop greeklish names cache both forms and only the form asked for', () {
    const ix = TripIndex(
      v: 'doubles',
      s: [
        ('ΖΩΟΔΟΧΟΥ', 37.970, 23.740),
        ('ΠΡΟΟΔΟΥ', 37.960, 23.750),
        ('ΣΥΝΤΑΓΜΑ', 37.975, 23.735),
      ],
      l: {},
    );
    String? first(String q) {
      final hits = stopHits(ix, q);
      return hits.isEmpty ? null : ix.s[hits.first].$1;
    }

    expect(first('zoo'), 'ΖΩΟΔΟΧΟΥ');
    expect(first('proodou'), 'ΠΡΟΟΔΟΥ');
    expect(first('syntagma'), 'ΣΥΝΤΑΓΜΑ');
    expect(stopHits(ix, 'foo'), isEmpty);
    expect(stopHits(ix, 'zzzz'), isEmpty);

    // Both per-index name caches are warm: only the queries themselves compute greeklish.
    debugClearGreeklishCache();
    debugGreeklishComputeCount = 0;
    expect(first('zoo'), 'ΖΩΟΔΟΧΟΥ');
    expect(first('syntagma'), 'ΣΥΝΤΑΓΜΑ');
    expect(first('foo'), isNull);
    expect(debugGreeklishComputeCount, lessThanOrEqualTo(12));
  });
}
