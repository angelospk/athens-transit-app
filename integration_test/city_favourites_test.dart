// #64 item 12: city-specific search, stop service notes and favourites.
import 'dart:convert';

import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/core/names.dart';
import 'package:athens_transit/ui/map_draggable_sheet.dart';
import 'package:athens_transit/ui/stop_screen.dart';
import 'package:athens_transit/ui/widgets.dart' show CloseSel, LineButton;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'backends.dart';
import 'fixtures.g.dart';
import 'harness.dart';

const _patrasLine = '609';
const _patrasLineName = 'ΝΟΣΟΚΟΜΕΙΟ-ΠΑΝΕΠΙΣΤΗΜΙΟ-ΚΕΝΤΡΟ';
const _patrasStop = 'ΙΑΤΡΙΚΗ';
const _dramaLine = '3';
const _dramaLineName = 'ΚΕΝΤΡΟ - ΝΕΑ ΑΜΙΣΟΣ';
const _dramaStop = 'ΝΕΑ ΑΜΙΣΟΣ';
const _dramaNote =
    'Στη Δράμα τα λεωφορεία δεν στέλνουν θέση. Βλέπεις μόνο τις ώρες του προγράμματος.';

FakeNet _backend() {
  final patrasStatic = jsonDecode(fixtures['pat-lines-609']!) as Map;
  final patrasStops = patrasStatic['stops'] as Map;
  const dramaStops = {
    '301': {'name': 'ΠΛΑΤΕΙΑ ΕΛΕΥΘΕΡΙΑΣ', 'lat': 41.1495, 'lon': 24.1462},
    '302': {'name': _dramaStop, 'lat': 41.1255, 'lon': 24.1330},
  };
  List<Object?> indexedStop(Map stop, String id) => [
    stop['name'],
    stop['lat'],
    stop['lon'],
    id,
  ];
  return patras()
    ..on(
      r'/trips-patras\.json$',
      (_) => json({
        'v': 'e2e',
        's': [
          for (final id in ['534', '536'])
            indexedStop(patrasStops[id] as Map, id),
        ],
        'l': {
          _patrasLine: {
            '6091': [0, 1],
          },
        },
      }),
    )
    ..on(
      r'/trips-drama\.json$',
      (_) => json({
        'v': 'e2e',
        's': [for (final e in dramaStops.entries) indexedStop(e.value, e.key)],
        'l': {
          _dramaLine: {
            'out': [0, 1],
          },
        },
      }),
    )
    ..on(
      r'/dra/static/v1/lines\.json$',
      (_) => json({
        'lines': [
          {'id': _dramaLine, 'name': _dramaLineName},
        ],
      }),
    )
    ..on(
      r'/dra/static/v1/lines/3\.json$',
      (_) => json({
        'id': _dramaLine,
        'stops': dramaStops,
        'variants': {
          'out': {
            'headsign': _dramaStop,
            'stops': dramaStops.keys.toList(),
            'shape': [
              for (final stop in dramaStops.values) [stop['lat'], stop['lon']],
            ],
          },
        },
      }),
    )
    ..on(r'/(?:pat|dra)/v1/(?:vehicles/tiles/\d+/\d+/\d+|lines/3)$', (_) {
      final now = nowS();
      return json({
        'updated_at': now,
        'next_update_at': now + 30,
        'vehicles': [],
      });
    })
    ..on(
      r'/(?:pat|dra)/v1/lines/(?:609|3)/schedule(?:\?|$)',
      (_) => json({'directions': []}),
    )
    ..on(
      r'/(?:pat|dra)/v1/stops/(?:536|302)$',
      (_) => json({'arrivals': [], 'updated_at': nowS()}),
    )
    ..on(
      r'/(?:pat|dra)/v2/stops/',
      (_) => json({
        'stop': {'code': ''},
      }),
    )
    ..on(
      r'geocode\.haroldpoi\.dev/api',
      (_) => json({'type': 'FeatureCollection', 'features': []}),
    );
}

Finder _mapSearch(String city) => find.byWidgetPredicate(
  (w) =>
      w is TextField &&
      w.decoration?.hintText == 'Στάση, γραμμή ή μέρος · $city',
);

Future<void> _switchCity(WidgetTester t, String city) async {
  final filter = await openCityPicker(t);
  await t.enterText(filter, city);
  final list = find.ancestor(of: filter, matching: find.byType(ListView));
  final row = find.descendant(
    of: list,
    matching: find.widgetWithText(ListTile, city),
  );
  await waitFor(t, row);
  await t.ensureVisible(row);
  await waitFor(t, row.hitTestable());
  await t.tap(row.hitTestable());
  await waitGone(t, filter);
  await waitFor(t, _mapSearch(city).hitTestable());
}

Future<void> _saveLineAndStop(
  WidgetTester t, {
  required String city,
  required String line,
  required String lineName,
  required String stop,
  String? serviceNotice,
}) async {
  final search = _mapSearch(city);
  await waitFor(t, search.hitTestable());
  await t.enterText(search, line);
  final lineRow = find.widgetWithText(ListTile, titleCase(lineName));
  final starLine = find
      .descendant(of: lineRow, matching: find.byTooltip('Στις γραμμές μου'))
      .hitTestable();
  await waitFor(t, starLine);
  expect(
    find.descendant(of: lineRow, matching: find.text(line)),
    findsOneWidget,
  );
  await t.tap(starLine);
  await waitFor(
    t,
    find.descendant(
      of: lineRow,
      matching: find.byTooltip('Βγάλε από τις γραμμές μου'),
    ),
  );

  await t.enterText(search, stop);
  final stopRow = find.widgetWithText(ListTile, titleCase(stop)).hitTestable();
  await waitFor(t, stopRow);
  await t.tap(stopRow);
  final panel = find.byType(StopPanel);
  Finder onStop(Finder child) => find.descendant(of: panel, matching: child);
  await waitFor(t, onStop(find.text(titleCase(stop))).hitTestable());
  if (serviceNotice != null) {
    await waitFor(t, onStop(find.text(serviceNotice)).hitTestable());
  } else {
    expect(
      onStop(
        find.textContaining(
          RegExp(
            'λεωφορεία (δεν )?στέλνουν θέση|πρόγραμμα του citybus.gr είναι ελλιπές',
          ),
        ),
      ),
      findsNothing,
    );
  }
  final starStop = onStop(find.byTooltip('Αποθήκευση στάσης')).hitTestable();
  await waitFor(t, starStop);
  await t.tap(starStop);
  final chip = find.widgetWithText(FilterChip, line).hitTestable();
  await waitFor(t, chip);
  expect(t.widget<FilterChip>(chip).selected, isTrue);
  final save = find.widgetWithText(FilledButton, 'Αποθήκευση').hitTestable();
  await waitFor(t, save);
  await t.tap(save);
  await waitFor(t, onStop(find.byTooltip('Αποθηκευμένη στάση')).hitTestable());
  await t.tap(onStop(find.byType(CloseSel)).hitTestable());
  await waitGone(t, panel);
}

Future<void> _checkFavourites(
  WidgetTester t, {
  String? stop,
  String? line,
  required String otherStop,
  required String otherLine,
}) async {
  final tab = find.byKey(const ValueKey('homeTab|Αγαπημένα')).hitTestable();
  final fold = find.byKey(const ValueKey('homeCollapseBtn'));
  await waitFor(t, tab);
  await t.tap(tab);
  await waitFor(t, fold.hitTestable());
  final list = find.ancestor(of: fold, matching: find.byType(ListView));
  Finder inFavourites(Finder child) =>
      find.descendant(of: list, matching: child);
  Finder savedLine(String code) => inFavourites(
    find.byWidgetPredicate(
      (w) => w is LineButton && w.line == code && w.stop == null,
      description: 'saved line $code',
    ),
  );
  if (stop != null && line != null) {
    final sheet = t.state<MapDraggableSheetState>(
      find.byType(MapDraggableSheet),
    );
    await waitUntil(
      t,
      () => sheet.size == sheet.widget.restExtent,
      'the favourites sheet to finish opening',
    );
    // At full height, upward drags scroll the list instead of resizing it.
    sheet.moveTo(
      sheet.widget.maxExtent,
      duration: Duration.zero,
      curve: Curves.linear,
    );
    await waitFor(t, inFavourites(find.text(titleCase(stop))));
    final controller = t.widget<ListView>(list).controller;
    final scroll = inFavourites(
      find.byWidgetPredicate(
        (w) => w is Scrollable && w.controller == controller,
        description: 'favourites list scrollable',
      ),
    );
    final lineButton = savedLine(line);
    await t.scrollUntilVisible(lineButton, 100, scrollable: scroll);
    await waitFor(t, lineButton.hitTestable());
    expect(lineButton, findsOneWidget);
  } else {
    await waitFor(
      t,
      inFavourites(find.textContaining('Καμία αποθηκευμένη στάση ακόμη.')),
    );
  }
  expect(inFavourites(find.text(titleCase(otherStop))), findsNothing);
  expect(savedLine(otherLine), findsNothing);
  await t.tap(tab);
  await waitGone(t, fold);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Patras and Drama keep their saved stops and lines separate', (
    t,
  ) async {
    await startApp(t, _backend(), city: City.patras, () async {
      await _saveLineAndStop(
        t,
        city: 'Πάτρα',
        line: _patrasLine,
        lineName: _patrasLineName,
        stop: _patrasStop,
      );
      await _checkFavourites(
        t,
        stop: _patrasStop,
        line: _patrasLine,
        otherStop: _dramaStop,
        otherLine: _dramaLine,
      );

      await _switchCity(t, 'Δράμα');
      await _checkFavourites(t, otherStop: _patrasStop, otherLine: _patrasLine);
      await _saveLineAndStop(
        t,
        city: 'Δράμα',
        line: _dramaLine,
        lineName: _dramaLineName,
        stop: _dramaStop,
        serviceNotice: _dramaNote,
      );
      await _checkFavourites(
        t,
        stop: _dramaStop,
        line: _dramaLine,
        otherStop: _patrasStop,
        otherLine: _patrasLine,
      );

      await _switchCity(t, 'Πάτρα');
      await _checkFavourites(
        t,
        stop: _patrasStop,
        line: _patrasLine,
        otherStop: _dramaStop,
        otherLine: _dramaLine,
      );
      await _switchCity(t, 'Δράμα');
      await _checkFavourites(
        t,
        stop: _dramaStop,
        line: _dramaLine,
        otherStop: _patrasStop,
        otherLine: _patrasLine,
      );
    });
  });
}
