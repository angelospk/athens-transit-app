import 'package:athens_transit/ui/map_draggable_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _list = ValueKey('rows');

Future<void> _showSheet(
  WidgetTester t, {
  bool reducedMotion = false,
  ScrollPhysics? physics,
}) async {
  await t.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reducedMotion),
        child: Stack(
          children: [
            MapDraggableSheet(
              minExtent: .15,
              restExtent: .5,
              maxExtent: .92,
              builder: (context, scroll) => ListView.builder(
                key: _list,
                controller: scroll,
                physics: physics,
                itemExtent: 50,
                itemCount: 40,
                itemBuilder: (_, index) => Text('Row $index'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  t
      .state<MapDraggableSheetState>(find.byType(MapDraggableSheet))
      .moveTo(.5, duration: Duration.zero, curve: Curves.linear);
  await t.pump();
}

Future<double> _releaseFromAboveMiddle(WidgetTester t) async {
  final drag = await t.startGesture(t.getCenter(find.byKey(_list)));
  await drag.moveBy(const Offset(0, -20));
  await drag.moveBy(const Offset(0, -70));
  await t.pump(const Duration(milliseconds: 150));
  final releaseHeight = t.getSize(find.byKey(_list)).height;
  await drag.up();
  await t.pump();
  return releaseHeight;
}

double _height(WidgetTester t) => t.getSize(find.byKey(_list)).height;

void main() {
  testWidgets('a tap during a programmatic move settles at a stop', (t) async {
    await _showSheet(t);
    final middle = _height(t);
    final full = middle / .5 * .92;
    t
        .state<MapDraggableSheetState>(find.byType(MapDraggableSheet))
        .moveTo(
          .92,
          duration: const Duration(milliseconds: 300),
          curve: Curves.linear,
        );
    await t.pump();
    await t.pump(const Duration(milliseconds: 70));
    final touch = await t.startGesture(t.getCenter(find.byKey(_list)));
    final held = _height(t);
    expect(held, inExclusiveRange(middle, (middle + full) / 2));
    await t.pump(const Duration(milliseconds: 300));
    expect(_height(t), held);
    await touch.up();
    await t.pumpAndSettle();
    expect(_height(t), full);
  });

  testWidgets('reversing a bounce at minimum resizes without a list gap', (
    t,
  ) async {
    await _showSheet(t, physics: const BouncingScrollPhysics());
    final sheet = t.state<MapDraggableSheetState>(
      find.byType(MapDraggableSheet),
    );
    sheet.moveTo(.15, duration: Duration.zero, curve: Curves.linear);
    await t.pump();
    final scroll = t.state<ScrollableState>(find.byType(Scrollable)).position;
    final drag = await t.startGesture(t.getCenter(find.byKey(_list)));
    await drag.moveBy(const Offset(0, 30));
    await drag.moveBy(const Offset(0, 40));
    expect(scroll.pixels, lessThan(0));
    await drag.moveBy(const Offset(0, -190));
    await t.pump(const Duration(milliseconds: 150));
    expect(sheet.size, greaterThan(.15));
    expect(scroll.pixels, 0);
    await drag.up();
    await t.pumpAndSettle();
    expect(sheet.size, .5);
    expect(scroll.pixels, 0);
  });

  testWidgets('one update takes a bouncing list through zero into resize', (
    t,
  ) async {
    await _showSheet(t, physics: const BouncingScrollPhysics());
    final sheet = t.state<MapDraggableSheetState>(
      find.byType(MapDraggableSheet),
    );
    sheet.moveTo(.92, duration: Duration.zero, curve: Curves.linear);
    await t.pump();
    final scroll = t.state<ScrollableState>(find.byType(Scrollable)).position;
    scroll.jumpTo(80);
    final drag = await t.startGesture(t.getCenter(find.byKey(_list)));
    await drag.moveBy(const Offset(0, 30));
    final before = scroll.pixels;
    expect(before, inExclusiveRange(0, 81));
    await drag.moveBy(const Offset(0, 200));
    await t.pump(const Duration(milliseconds: 150));
    expect(sheet.size, lessThan(.92));
    expect(scroll.pixels, 0);
    await drag.up();
    await t.pumpAndSettle();
    expect(sheet.size, .5);
    expect(scroll.pixels, 0);
  });

  testWidgets(
    'a slow release springs back to the middle and decelerates near it',
    (t) async {
      await _showSheet(t);
      final middle = _height(t);
      expect(
        t.getBottomLeft(find.byKey(_list)).dy,
        t.getSize(find.byType(MapDraggableSheet)).height,
      );
      final released = await _releaseFromAboveMiddle(t);
      expect(released, greaterThan(middle + 40));
      await t.pump(const Duration(milliseconds: 100));
      final after100 = _height(t);
      await t.pump(const Duration(milliseconds: 50));
      final after150 = _height(t);
      await t.pump(const Duration(milliseconds: 50));
      final after200 = _height(t);
      expect(after100, lessThan(released));
      expect(after150, greaterThan(after200));
      expect(after200, greaterThan(middle));
      expect(after150 - after200, lessThan(after100 - after150));
      await t.pumpAndSettle();
      expect(_height(t), middle);
    },
  );

  testWidgets(
    'a fling picks the next stop and the list can then scroll at full height',
    (t) async {
      await _showSheet(t);
      final middle = _height(t);
      final full = middle / .5 * .92;
      final scroll = t.state<ScrollableState>(find.byType(Scrollable)).position;

      // The nearest stop after this short drag is still the middle. Fling
      // velocity selects the next stop in the drag direction.
      await t.fling(find.byKey(_list), const Offset(0, -60), 1000);
      await t.pumpAndSettle();
      expect(_height(t), full);
      expect(scroll.pixels, 0);

      await t.fling(find.byKey(_list), const Offset(0, -120), 1000);
      await t.pumpAndSettle();
      expect(scroll.pixels, greaterThan(120));
      expect(_height(t), full);

      scroll.jumpTo(0);
      await t.pump();
      await t.fling(find.byKey(_list), const Offset(0, 60), 1000);
      await t.pumpAndSettle();
      expect(_height(t), middle);

      await t.fling(find.byKey(_list), const Offset(0, 60), 1000);
      await t.pumpAndSettle();
      expect(_height(t), middle / .5 * .15);
    },
  );

  testWidgets(
    'a programmatic move interrupts a spring and keeps its requested extent',
    (t) async {
      await _showSheet(t);
      final viewport = _height(t) / .5;
      await _releaseFromAboveMiddle(t);
      await t.pump(const Duration(milliseconds: 60));
      expect(_height(t), greaterThan(viewport * .5));

      t
          .state<MapDraggableSheetState>(find.byType(MapDraggableSheet))
          .moveTo(
            .7,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
          );
      await t.pumpAndSettle();
      expect(_height(t), closeTo(viewport * .7, .001));
    },
  );

  testWidgets('reduced motion goes straight to the same target on release', (
    t,
  ) async {
    await _showSheet(t, reducedMotion: true);
    final middle = _height(t);
    expect(await _releaseFromAboveMiddle(t), greaterThan(middle + 40));
    expect(_height(t), middle);
  });
  testWidgets('enabling iOS Reduce Motion finishes an active spring', (
    t,
  ) async {
    await _showSheet(t);
    final middle = _height(t);
    await _releaseFromAboveMiddle(t);
    await t.pump(const Duration(milliseconds: 60));
    expect(_height(t), greaterThan(middle));

    final platform = t.binding.platformDispatcher;
    addTearDown(platform.clearAccessibilityFeaturesTestValue);
    platform.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      reduceMotion: true,
    );
    await t.pump();
    await t.pump();
    expect(_height(t), middle);
  });
}
