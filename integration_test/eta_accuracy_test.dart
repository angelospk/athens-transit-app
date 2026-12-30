// #121: the weekly arrival accuracy under «Τάσεις» in Athens. There are no stored days: the section has its own
// file and shows without them.
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Athens stats trends show last week\'s arrival accuracy', (
    t,
  ) async {
    final net = athens()
      ..on(r'/stats/v1/index\.json$', (_) => json({'version': 1, 'days': []}))
      ..on(
        r'/staseis-map/eta/v1/latest\.json$',
        (_) => json({
          'v': 1,
          'from': '2026-12-21',
          'to': '2026-12-27',
          'stops': 5,
          'preds': 469795,
          'buckets': [
            {'label': '0-5′', 'n': 68700, 'median_s': 33, 'within_120': 0.94},
            {'label': '5-10′', 'n': 56103, 'median_s': 67, 'within_120': 0.74},
          ],
          'phantom_share': 0.1,
        }),
      );
    await startApp(t, net, () async {
      Future<void> tap(Finder f) async {
        await waitFor(t, f);
        await t.tap(f.first);
        await idle(t, const Duration(seconds: 1));
      }

      await tap(find.byTooltip('Μενού'));
      await tap(find.text('Στατιστικά'));
      await tap(find.text('Τάσεις'));
      await waitFor(t, find.text('Ακρίβεια των αφίξεων'));
      expect(find.text('έως 5′'), findsOneWidget);
      expect(find.text('±33″'), findsOneWidget);
    });
  });
}
