import 'package:athens_transit/ui/vehicle_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

// The header scrolls out of the viewport, so locate the list by its panel.
final vehicleList = find.descendant(
  of: find.byType(VehiclePanel),
  matching: find.byType(Scrollable),
);

Future<Finder> openVehicleDetails(WidgetTester t, Finder content) async {
  final list = vehicleList;
  final details = find.byKey(const ValueKey('vehicleDetailsTile'));
  if (details.evaluate().isEmpty) {
    await t.tap(find.byKey(const ValueKey('sheetGrip')));
    await idle(t, const Duration(milliseconds: 600));
  }
  await t.scrollUntilVisible(details, 150, scrollable: list);
  await waitFor(t, details.hitTestable());
  expect(content, findsNothing);
  await t.tap(details);
  await waitFor(t, content);
  return list;
}
