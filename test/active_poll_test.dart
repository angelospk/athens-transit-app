import 'package:athens_transit/core/metro.dart';
import 'package:athens_transit/ui/active_poll.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Probe extends StatefulWidget {
  const _Probe(this.ticks);
  final List<int> ticks;
  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe>
    with WidgetsBindingObserver, ActivePollMixin {
  @override
  void onPoll(int tick) => widget.ticks.add(tick);
  @override
  void onPollResume() {}
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

void main() {
  testWidgets('polls every 30 s, stops while hidden and after dispose', (
    t,
  ) async {
    final ticks = <int>[];
    Widget app({required bool shown}) =>
        TickerMode(enabled: shown, child: _Probe(ticks));
    await t.pumpWidget(app(shown: true));
    await t.pump(const Duration(seconds: 61));
    expect(ticks, [1, 2]);
    await t.pumpWidget(app(shown: false));
    await t.pump(const Duration(minutes: 5));
    expect(ticks, [1, 2]);
    await t.pumpWidget(app(shown: true));
    await t.pump(const Duration(seconds: 31));
    expect(ticks, [1, 2, 1]); // starts again from 1
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(minutes: 5));
    expect(ticks, [1, 2, 1]);
  });

  test('metro.json becomes typed stations, in the file\'s order', () {
    final stops = metroStops({
      'stations': [
        {
          'name': 'Α',
          'lat': 38,
          'lon': 23.5,
          'lines': ['M1', 'T6'],
        },
        {'name': 'Β', 'lat': 37.9, 'lon': 23},
      ],
    });
    expect(stops.map((s) => s.name), ['Α', 'Β']);
    expect(stops.first.lat, 38.0);
    expect(stops.first.lines, ['M1', 'T6']);
    expect(stops.last.lines, isEmpty);
    expect(metroStops(const {}), isEmpty);
  });
}
