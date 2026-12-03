// Without a native side (tests, or iOS before 16.2 where ActivityKit is missing) every call must be a quiet
// no-op: the rule service calls show, end and takeEnded on each tick.
import 'package:flutter_test/flutter_test.dart';
import 'package:live_card/live_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('show is a no-op without the native side', () async {
    await LiveCard.show(id: 1, title: 't', text: 'x');
  });

  test('end is a no-op without the native side', () async {
    await LiveCard.end();
  });

  test('takeEnded is empty without the native side', () async {
    expect(await LiveCard.takeEnded(), isEmpty);
  });

  test('takeOpen is null without the native side', () async {
    expect(await LiveCard.takeOpen(), isNull);
  });
}
