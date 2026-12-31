import 'dart:math';

import 'package:athens_transit/core/trip.dart';
import 'package:flutter_test/flutter_test.dart';

const _base = (37.975, 23.735);
const _earthR = 6371008.8;
const _rad = pi / 180;

(double, double) _north((double, double) p, double m) =>
    (p.$1 + m / (_earthR * _rad), p.$2);

(double, double) _east((double, double) p, double m) =>
    (p.$1, p.$2 + m / (_earthR * _rad * cos(p.$1 * _rad)));

void main() {
  group('endsGapM', () {
    test('is the minimum distance over all point pairs', () {
      final from = [_east(_base, -200), _base];
      final to = [_north(_base, 400), _east(_base, 50)];
      expect(endsGapM(from, to), closeTo(50, 0.01));
    });
  });

  group('endsRelation', () {
    test('same centre is same even when the nearest points are apart', () {
      final from = [_east(_base, -50), _east(_base, 50)];
      expect(endsRelation('Α', from, 'Β', [_base]), EndsRelation.same);
    });

    test('centres under 30 m are same even with different names', () {
      expect(
        endsRelation('Αφετηρία', [_base], 'Τέρμα', [_north(_base, 29.5)]),
        EndsRelation.same,
      );
    });

    test(
      'same-name stops near each other are same even when centres are far',
      () {
        final from = [_base, _north(_base, 200)];
        final to = [_north(_base, 5)];
        expect(
          endsRelation('Σύνταγμα', from, 'ΣΥΝΤΑΓΜΑ', to),
          EndsRelation.same,
        );
      },
    );

    test('same-name places far apart are far, not close', () {
      expect(
        endsRelation('ΣΥΝΤΑΓΜΑ', [_base], 'ΣΥΝΤΑΓΜΑ', [_north(_base, 1000)]),
        EndsRelation.far,
      );
    });

    test('different-name stops 31 m apart are close', () {
      expect(
        endsRelation('Α', [_base], 'Β', [_north(_base, 30.5)]),
        EndsRelation.close,
      );
      expect(
        endsRelation('Α', [_base], 'Β', [_north(_base, 100)]),
        EndsRelation.close,
      );
    });

    test('same-name stops 31 m apart are close', () {
      expect(
        endsRelation('ΣΥΝΤΑΓΜΑ', [_base], 'ΣΥΝΤΑΓΜΑ', [_north(_base, 30.5)]),
        EndsRelation.close,
      );
    });

    test('under 300 m is close, over is far', () {
      expect(
        endsRelation('Α', [_base], 'Β', [_north(_base, 299)]),
        EndsRelation.close,
      );
      expect(
        endsRelation('Α', [_base], 'Β', [_north(_base, 301)]),
        EndsRelation.far,
      );
    });
  });

  group('walkEstimate', () {
    test('applies the street detour and walking speed', () {
      final w = walkEstimate(100);
      expect(w.m, closeTo(130, 1e-9));
      expect(w.min, 2);
    });

    test('never says less than one minute', () {
      expect(walkEstimate(0).m, 0.0);
      expect(walkEstimate(0).min, 1);
      expect(walkEstimate(10).m, closeTo(13, 1e-9));
      expect(walkEstimate(10).min, 1);
    });

    test('rounds the minutes to the nearest one', () {
      expect(walkEstimate(300).m, closeTo(390, 1e-9));
      expect(walkEstimate(300).min, 5);
      expect(walkEstimate(500).min, 9);
    });
  });
}
