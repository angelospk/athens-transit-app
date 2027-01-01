import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/plan_rows.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'harness.dart';

const _from = (37.970, 23.730);
const _to = (37.990, 23.749);

Map<String, Object> _stop(String id, (double, double) at) => {
  'stop': 'oasa:$id',
  'lat': at.$1,
  'lon': at.$2,
};

Map<String, Object> _ride(
  String line,
  int from,
  int to,
  String first,
  String last,
) => {
  'kind': 'ride',
  'mode': 'bus',
  'line': 'oasa:$line',
  'headsign': 'ΣΥΝΤΑΓΜΑ',
  'depart_at': from,
  'arrive_at': to,
  'hops': 4,
  'from': _stop(first, _from),
  'to': _stop(last, _to),
};

Map<String, Object> _trip(List<Map<String, Object>> legs) {
  final from = legs.first['depart_at']! as int,
      to = legs.last['arrive_at']! as int;
  return {
    'depart_at': from,
    'arrive_at': to,
    'duration_s': to - from,
    'legs': legs,
  };
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'live bus outranks the timetable and warns about the missed connection',
    (t) async {
      final now = nowS();
      final net = athens()
        ..on(r'trips\.json$', (_) => json({'v': 'e2e', 's': [], 'l': {}}))
        ..on(
          r'/v2/plan\?',
          (_) => json({
            'itineraries': [
              _trip([
                _ride('550', now + 240, now + 900, 'A', 'B')
                  ..remove('headsign'),
              ]),
              _trip([
                _ride('040', now + 420, now + 1080, 'C', 'D')
                  ..['source'] = 'live'
                  ..['run'] = 'confirmed',
              ]),
              _trip([
                _ride('022', now + 240, now + 540, 'E', 'F'),
                _ride('025', now + 870, now + 1170, 'F', 'D'),
              ]),
            ],
            'stops': {
              for (final id in ['A', 'B', 'C', 'D', 'E', 'F'])
                'oasa:$id': {'name': id},
            },
          }),
        )
        ..on(r'/v2/stops/', (request) {
          final stop = request.url.pathSegments.last;
          return json({
            'arrivals': [
              if (stop == 'oasa:A')
                {
                  'line': 'oasa:550',
                  'headsign': 'Πειραιάς',
                  'source': 'live',
                  'at': now + 240,
                },
              if (stop == 'oasa:F')
                {
                  'line': 'oasa:025',
                  'headsign': 'Σύνταγμα',
                  'source': 'live',
                  'at': now + 870,
                },
              if (stop == 'oasa:C' || stop == 'oasa:E')
                {
                  'line': stop == 'oasa:C' ? 'oasa:040' : 'oasa:022',
                  'headsign': 'Σύνταγμα',
                  'source': 'live',
                  'at': now + (stop == 'oasa:C' ? 360 : 600),
                },
            ],
          });
        });
      await startApp(t, net, () async {
        showPlanner(
          from: (label: 'Αφετηρία', pts: [_from]),
          to: (label: 'Προορισμός', pts: [_to]),
        );
        await waitFor(t, find.text('ζωντανά'));
        final rows = find.byType(PlanRow);
        expect(
          find.descendant(of: rows.first, matching: find.text('040')),
          findsOneWidget,
        );
        expect(
          t.widget<PlanRow>(rows.first).it.rides.single.departAt,
          now + 420,
        );
        expect(
          net.asked.any(
            (url) => Uri.parse(url).pathSegments.lastOrNull == 'oasa:C',
          ),
          isFalse,
        );
        expect(
          find.descendant(of: rows.at(1), matching: find.text('πρόγραμμα')),
          findsOneWidget,
        );
        LineBadge badge(String line) => t.widget<LineBadge>(
          find.ancestor(of: find.text(line), matching: find.byType(LineBadge)),
        );
        expect(badge('550').quiet, isTrue);
        expect(badge('022').quiet, isFalse);
        expect(badge('025').quiet, isTrue);
        final missed = find.text('Μάλλον χάνεται');
        await t.scrollUntilVisible(missed, 160);
        await t.tap(missed);
        await waitFor(t, find.text('Οριακά: η ανταπόκριση μάλλον χάνεται'));
        expect(find.text('μάλλον χάνεται · ώρα κατ’ εκτίμηση'), findsOneWidget);
      });
    },
  );
}
