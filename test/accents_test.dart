import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/names.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(
    () => setAccents(
      (jsonDecode(File('assets/accents.json').readAsStringSync()) as List)
          .cast<String>(),
    ),
  );

  group('synced accents table', () {
    test('line and place words from the web table get their accents back', () {
      expect(titleCase('ΓΕΡΑΚΑΣ'), 'Γέρακας');
      expect(titleCase('ΣΠΑΤΑ'), 'Σπάτα');
      expect(titleCase('ΚΥΚΛΙΚΗ'), 'Κυκλική');
    });

    test('Heraklion names the line feed lacks keep their accents', () {
      expect(titleCase('ΔΟΥΚΟΣ ΜΠΟΦΟΡ'), 'Δουκός Μποφόρ');
      expect(titleCase('ΠΡΩΙ'), 'Πρωί');
    });

    test('recorded Athens stop names keep their accents', () {
      expect(
        titleCase('ΤΕΡΜΑ ΑΠΟΒΙΒΑΣΗΣ ΑΜΠΕΛΟΚΗΠΟΙ'),
        'Τέρμα Αποβίβασης Αμπελόκηποι',
      );
      expect(
        titleCase('ΣΤ. ΠΑΝΟΡΜΟΥ (ΠΡΟΣ ΕΥΑΓΓΕΛΙΣΜΟ)'),
        'Στ. Πανόρμου (Προς Ευαγγελισμό)',
      );
    });

    test('greeklish lookup finds a word added in the synced table', () {
      final words = (jsonDecode(
        File('assets/accents.json').readAsStringSync(),
      ) as List).cast<String>();
      final dict = buildGreeklishDict(words);
      expect(greeklishToGreekQuery('spata gerakas', dict), 'σπάτα γέρακας');
    });
  });
}
