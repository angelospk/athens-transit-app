import 'package:athens_transit/core/alerts.dart';
import 'package:flutter_test/flutter_test.dart';

int _atUtc(int y, int m, int d, [int h = 12]) =>
    DateTime.utc(y, m, d, h).millisecondsSinceEpoch ~/ 1000;

ServiceAlert _alert({
  String id = 'a',
  String title = 'Δοκιμαστική ανακοίνωση',
  String? from,
  String? until,
  int published = 0,
  List<String> lines = const [],
  List<String> stops = const [],
}) => ServiceAlert(
  id: id,
  source: 'oasa',
  title: title,
  url: '',
  published: published,
  from: from,
  until: until,
  lines: lines,
  stops: stops,
);

void main() {
  group('ServiceAlert.isActiveAt', () {
    final today = _atUtc(2026, 12, 30);

    test(
      'dates are inclusive Athens days; expired and future notices are hidden',
      () {
        final active = _alert(from: '2026-12-30', until: '2026-12-30');
        final ongoing = _alert(from: '2026-12-23');
        final expired = _alert(from: '2026-12-23', until: '2026-12-29');
        final future = _alert(from: '2026-12-31');
        final untilOnly = _alert(until: '2026-12-30');
        expect(active.isActiveAt(today), isTrue);
        expect(ongoing.isActiveAt(today), isTrue);
        expect(untilOnly.isActiveAt(today), isTrue);
        expect(expired.isActiveAt(today), isFalse);
        expect(future.isActiveAt(today), isFalse);
        expect(active.isActiveAt(_atUtc(2026, 12, 31)), isFalse);
        expect(future.isActiveAt(_atUtc(2026, 12, 31)), isTrue);
      },
    );

    test('with no dates a notice is active for three days after published', () {
      final a = _alert(published: _atUtc(2026, 12, 27));
      expect(a.isActiveAt(_atUtc(2026, 12, 30)), isTrue);
      expect(a.isActiveAt(_atUtc(2026, 12, 31)), isFalse);
    });
  });

  group('alertsForStop', () {
    final now = _atUtc(2026, 12, 30);
    final alerts = [
      _alert(
        id: 'by-stop',
        title: 'Δεν σταματά εδώ',
        from: '2026-12-30',
        until: '2026-12-30',
        stops: ['oasa:40054'],
      ),
      _alert(
        id: 'by-line',
        title: 'Τροποποίηση γραμμής',
        from: '2026-12-30',
        lines: ['oasa:040'],
      ),
      _alert(
        id: 'other',
        title: 'Άλλη στάση',
        from: '2026-12-30',
        stops: ['oasa:99999'],
        lines: ['oasa:550'],
      ),
      _alert(
        id: 'expired',
        title: 'Παλιό',
        from: '2026-12-20',
        until: '2026-12-21',
        stops: ['40054'],
        lines: ['040'],
      ),
    ];

    test('matches the stop or any of its lines, active now only', () {
      final got = alertsForStop(alerts, '40054', ['040'], now);
      expect(got.map((a) => a.id), ['by-stop', 'by-line']);
      // Namespaced stop id and zero-padded line ids match too.
      expect(
        alertsForStop(alerts, 'oasa:40054', ['oasa:040'], now).map((a) => a.id),
        ['by-stop', 'by-line'],
      );
      expect(alertsForStop(alerts, '99999', ['550'], now).map((a) => a.id), [
        'other',
      ]);
      expect(alertsForStop(alerts, null, const [], now), isEmpty);
    });
  });

  group('alertsForLine', () {
    final now = _atUtc(2026, 12, 30);
    final alerts = [
      _alert(
        id: 'by-line',
        title: 'Εκτροπή γραμμής 040',
        from: '2026-12-30',
        lines: ['oasa:040'],
      ),
      _alert(
        id: 'other',
        title: 'Άλλη γραμμή',
        from: '2026-12-30',
        lines: ['oasa:550'],
      ),
      _alert(
        id: 'expired',
        title: 'Παλιό',
        from: '2026-12-20',
        until: '2026-12-21',
        lines: ['oasa:040'],
      ),
      _alert(
        id: 'future',
        title: 'Αργότερα',
        from: '2026-12-31',
        lines: ['oasa:040'],
      ),
    ];

    test('matches the line with or without namespace, active now only', () {
      expect(alertsForLine(alerts, '040', now).map((a) => a.id), ['by-line']);
      expect(alertsForLine(alerts, 'oasa:040', now).map((a) => a.id), [
        'by-line',
      ]);
      expect(alertsForLine(alerts, '550', now).map((a) => a.id), ['other']);
      expect(alertsForLine(alerts, '999', now), isEmpty);
      expect(alertsForLine(alerts, '', now), isEmpty);
    });

    test('alertLinesIn names the stop card lines a notice applies to', () {
      final a = _alert(
        id: 'multi',
        from: '2026-12-30',
        lines: ['oasa:040', 'oasa:550', 'oasa:040', 'oasa:021'],
      );
      expect(alertLinesIn(a, ['040', 'oasa:550', '999']), ['040', '550']);
      expect(alertLinesIn(a, const []), isEmpty);
    });
  });
}
