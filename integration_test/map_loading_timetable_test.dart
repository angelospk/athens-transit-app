// A timetable-only city has no live vehicles: the map's vehicle loading bar never shows there.
import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/ui/map_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a timetable-only city shows no vehicle loading or failure bar', (
    t,
  ) async {
    var asked = 0;
    final net = athens()
      ..on(r'/v1/vehicles/tiles/', (_) {
        asked++;
        return json({'error': 'boom'}, 500);
      });
    await startApp(t, net, city: City.drama, () async {
      await waitFor(t, find.byType(HomeBar));
      await waitUntil(t, () => asked > 0, 'the first vehicle tile request');
      await idle(t, const Duration(seconds: 2));
      expect(find.text('Φορτώνουμε τα οχήματα…'), findsNothing);
      expect(find.textContaining('Δεν φορτώθηκαν τα οχήματα'), findsNothing);
    });
  });
}
