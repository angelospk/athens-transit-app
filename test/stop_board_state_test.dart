// The stop board's single freshness label (issue #171, parity with the web's boardState/BOARD_LABEL).
import 'package:athens_transit/core/eta.dart';
import 'package:flutter_test/flutter_test.dart';

const _now = 1000000;

Arrival _arrival({
  int positionAt = _now,
  bool estimate = false,
  String line = '171',
}) => Arrival(
  line: line,
  variant: '3897',
  headsign: 'ΒΑΡΚΙΖΑ',
  vehicleId: 'V1',
  etaS: 300,
  stopsLeft: null,
  delayS: 0,
  positionAt: positionAt,
  estimate: estimate,
);

StopBoardState _state({
  bool offline = false,
  bool failed = false,
  bool loading = false,
  List<Arrival> first = const [],
  bool scheduled = false,
  bool gps = true,
  bool cached = false,
}) => stopBoardState(
  offline: offline,
  failed: failed,
  loading: loading,
  first: first,
  scheduled: scheduled,
  nowS: _now,
  gps: gps,
  cached: cached,
);

void main() {
  test('a cached board is an estimate even with a fresh fix', () {
    expect(
      _state(first: [_arrival(positionAt: _now - 20)], cached: true),
      StopBoardState.estimate,
    );
    expect(
      _state(first: [_arrival(positionAt: _now - 20)]),
      StopBoardState.live,
    );
  });

  test('covers all seven board states', () {
    expect(_state(offline: true), StopBoardState.offline);
    expect(_state(failed: true), StopBoardState.failed);
    expect(_state(loading: true), StopBoardState.loading);
    expect(_state(first: [_arrival()]), StopBoardState.live);
    expect(
      _state(first: [_arrival(positionAt: _now - 91)]),
      StopBoardState.estimate,
    );
    expect(_state(scheduled: true), StopBoardState.timetable);
    expect(_state(), StopBoardState.empty);
  });

  test(
    'precedence: offline > failed > loading > live > estimate > timetable',
    () {
      final fresh = [_arrival(positionAt: _now - 20)];
      final aged = [_arrival(positionAt: _now - 120)];

      expect(
        _state(
          offline: true,
          failed: true,
          loading: true,
          first: fresh,
          scheduled: true,
        ),
        StopBoardState.offline,
      );
      expect(
        _state(failed: true, loading: true, first: fresh, scheduled: true),
        StopBoardState.failed,
      );
      expect(
        _state(loading: true, first: fresh, scheduled: true),
        StopBoardState.loading,
      );
      expect(_state(first: fresh, scheduled: true), StopBoardState.live);
      expect(_state(first: aged, scheduled: true), StopBoardState.estimate);
    },
  );

  test('a saved/estimated row does not make the board live', () {
    expect(
      _state(first: [_arrival(positionAt: _now - 20, estimate: true)]),
      StopBoardState.estimate,
    );
    expect(
      _state(
        first: [
          _arrival(positionAt: _now - 20, estimate: true, line: '171'),
          _arrival(positionAt: _now - 20, line: '124'),
        ],
      ),
      StopBoardState.live,
    );
  });

  test('one fresh row keeps the board live; all rows aged is estimate', () {
    expect(
      _state(
        first: [
          _arrival(positionAt: _now - 200),
          _arrival(positionAt: _now - 90),
        ],
      ),
      StopBoardState.live,
    );
    expect(
      _state(
        first: [
          _arrival(positionAt: _now - 91),
          _arrival(positionAt: _now - 200),
        ],
      ),
      StopBoardState.estimate,
    );
  });

  test('a 90 s fix is fresh and a 91 s fix is aged (strict >)', () {
    expect(
      _state(first: [_arrival(positionAt: _now - 90)]),
      StopBoardState.live,
    );
    expect(
      _state(first: [_arrival(positionAt: _now - 91)]),
      StopBoardState.estimate,
    );
  });

  test('no GPS time or gps false never ages a row', () {
    expect(
      _state(first: [_arrival(positionAt: _now - 500)], gps: false),
      StopBoardState.live,
    );
    expect(_state(first: [_arrival(positionAt: 0)]), StopBoardState.live);
    expect(_state(first: [_arrival(positionAt: -10)]), StopBoardState.live);
  });
}
