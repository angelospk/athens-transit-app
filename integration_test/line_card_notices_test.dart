// Web parity (#191): the line card shows active /v2/alerts notices for the line, and
// expands to the full title, diversion note and official notice link.
import 'package:athens_transit/core/athens_time.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'line card shows an active service notice for the line and expands the notice',
    (t) async {
      final today = athensDay(DateTime.now().toUtc());
      final net = athens()
        ..on(r'/v2/alerts$', (_) {
          return json({
            'updated_at': nowS(),
            'alerts': [
              {
                'id': 'oasa:line',
                'source': 'oasa',
                'title': 'Εκτροπή της γραμμής 040 λόγω έργων',
                'url': 'https://www.oasa.gr/blog/notice',
                'published': nowS() - 3600,
                'from': today,
                'until': today,
                'lines': ['oasa:040'],
                'stops': <String>[],
                'modes': ['bus'],
                'urgent': false,
              },
              {
                'id': 'oasa:other',
                'source': 'oasa',
                'title': 'Ανακοίνωση για άλλη γραμμή',
                'url': 'https://www.oasa.gr/blog/other',
                'published': nowS() - 3600,
                'from': today,
                'until': today,
                'lines': ['oasa:550'],
                'stops': <String>[],
                'modes': ['bus'],
                'urgent': false,
              },
              {
                'id': 'oasa:expired',
                'source': 'oasa',
                'title': 'Παλιά ανακοίνωση',
                'url': 'https://www.oasa.gr/blog/old',
                'published': nowS() - 864000,
                'from': '2020-01-01',
                'until': '2020-01-02',
                'lines': ['oasa:040'],
                'stops': <String>[],
                'modes': ['bus'],
                'urgent': false,
              },
            ],
          });
        });

      await startApp(t, net, () async {
        await openLine(t, '040');
        await t.tap(find.text('Πειραιάς - Σύνταγμα').first);
        final row = find.byKey(const ValueKey('alert-row-oasa:line'));
        await waitFor(t, row.hitTestable());
        expect(
          find.byKey(const ValueKey('alert-row-oasa:other')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('alert-row-oasa:expired')),
          findsNothing,
        );
        expect(find.textContaining('Εκτροπή'), findsWidgets);
        await t.tap(row.hitTestable());
        await waitFor(t, find.text('Εκτροπή της γραμμής 040 λόγω έργων'));
        expect(find.text('Άνοιγμα ανακοίνωσης'), findsOneWidget);
        expect(find.textContaining('κανονική διαδρομή'), findsOneWidget);
      });
    },
  );
}
