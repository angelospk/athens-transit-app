// Discovery, not a scenario: starts the app on the real network and prints what it asked.
// tool/e2e.sh integration_test/discover.dart (it always fails: the failure message is the list)
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('discover', (t) async {
    final net = FakeNet(passThrough: true);
    await startApp(t, net, () async {
      await idle(t, const Duration(seconds: 15));
      fail('SCREEN ${screenText()}\nASKED ${net.asked.length}\n${net.asked.join('\n')}');
    });
  });
}
