import 'dart:io';

import 'package:athens_transit/core/geo.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('stopOffsetsOff gives the same offsets as stopOffsets', () async {
    const shape = <Pt>[(38.0, 23.7), (38.01, 23.7)];
    const stops = <Pt>[(38.001, 23.7), (38.005, 23.7)];
    expect(await stopOffsetsOff(shape, stops), stopOffsets(shape, stops));
  });

  // A closure in a State method shares its context with `this`, and a State cannot go to an isolate.
  test('no Isolate.run in lib/ui: call a top-level function in lib/core or lib/data', () {
    final bad = [
      for (final f in Directory('lib/ui').listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart') && f.readAsStringSync().contains('Isolate.run(')) f.path,
    ];
    expect(bad, isEmpty);
  });
}
