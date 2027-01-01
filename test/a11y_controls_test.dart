import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show SemanticsAction, Tristate;

import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/alerts_screen.dart';
import 'package:athens_transit/ui/map_screen.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/menu.dart';
import 'package:athens_transit/ui/search.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

double _contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final lighter = math.max(la, lb);
  final darker = math.min(la, lb);
  return (lighter + 0.05) / (darker + 0.05);
}

Future<(AppStore, Api, LiveHub)> _deps({
  Future<http.Response> Function(http.Request)? onRequest,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final client = MockClient((r) async {
    if (onRequest != null) {
      return onRequest(r);
    }
    if (r.url.path.endsWith('lines.json')) {
      return http.Response(
        jsonEncode({
          'lines': [
            {'id': '040', 'name': 'ΣΥΝΤΑΓΜΑ - ΠΕΙΡΑΙΑΣ'},
          ],
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }
    if (r.url.path.endsWith('/v2/alerts')) {
      return http.Response(
        jsonEncode({
          'alerts': [
            {
              'id': 'a1',
              'title': 'Τροποποίηση 040',
              'body': 'Προσωρινή παράκαμψη λόγω έργων.',
              'lines': ['040'],
              'stops': <String>[],
              'effect': 'detour',
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }
    return http.Response('{"features": []}', 200);
  });
  final api = Api(
    client: client,
    cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
  );
  return (AppStore(prefs), api, LiveHub(api));
}

Widget _app({
  required Widget child,
  AppStore? store,
  Api? api,
  LiveHub? live,
  Brightness brightness = Brightness.light,
  Locale locale = const Locale('en'),
}) {
  final material = MaterialApp(
    theme: buildTheme(brightness),
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    home: Scaffold(body: child),
  );
  if (store != null && api != null && live != null) {
    return Deps(store: store, api: api, live: live, child: material);
  }
  return material;
}

void main() {
  setUp(() {
    mapSel.value = null;
    activeTrip.value = null;
    homeTab.value = 0;
    homeOpen.value = false;
    searchOpen.value = false;
  });

  group('Shared accessible primitives', () {
    test('focus ring accent contrast is at least 3.0:1 in light and dark', () {
      expect(
        _contrastRatio(Tones.light.accent, Tones.light.ground),
        greaterThanOrEqualTo(3.0),
      );
      expect(
        _contrastRatio(Tones.light.accent, Tones.light.card),
        greaterThanOrEqualTo(3.0),
      );
      expect(
        _contrastRatio(Tones.dark.accent, Tones.dark.ground),
        greaterThanOrEqualTo(3.0),
      );
      expect(
        _contrastRatio(Tones.dark.accent, Tones.dark.card),
        greaterThanOrEqualTo(3.0),
      );
    });

    testWidgets(
      'AccessibleTap exposes button, selected, expanded, toggled semantics and keyboard focus ring',
      (t) async {
        final sem = t.ensureSemantics();
        final focus = FocusNode();
        addTearDown(focus.dispose);
        var tapped = 0;
        var longPressed = 0;

        await t.pumpWidget(
          _app(
            child: Center(
              child: AccessibleTap(
                key: const ValueKey('testTap'),
                focusNode: focus,
                selected: true,
                expanded: false,
                toggled: true,
                label: 'Direction A',
                excludeSemantics: true,
                onTap: () => tapped++,
                onLongPress: () => longPressed++,
                child: const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('Ignored inner text'),
                ),
              ),
            ),
          ),
        );

        final node = t.getSemantics(find.byKey(const ValueKey('testTap')));
        expect(node.label, 'Direction A');
        expect(node.flagsCollection.isButton, isTrue);
        expect(node.flagsCollection.isSelected, Tristate.isTrue);
        expect(node.flagsCollection.isExpanded, Tristate.isFalse);
        expect(node.flagsCollection.isToggled, Tristate.isTrue);
        expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        expect(
          node.getSemanticsData().hasAction(SemanticsAction.longPress),
          isTrue,
        );

        // Screen-reader semantics actions invoke onTap/onLongPress even when excludeSemantics is true.
        final owner = t.binding.pipelineOwner.semanticsOwner!;
        owner.performAction(node.id, SemanticsAction.tap);
        await t.pump();
        expect(tapped, 1);
        owner.performAction(node.id, SemanticsAction.longPress);
        await t.pump();
        expect(longPressed, 1);

        // Focus via keyboard strategy shows a visible 2px accent border.
        FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.alwaysTraditional;
        addTearDown(
          () => FocusManager.instance.highlightStrategy =
              FocusHighlightStrategy.automatic,
        );
        focus.requestFocus();
        await t.pump();

        final box = t.widget<DecoratedBox>(
          find.descendant(
            of: find.byKey(const ValueKey('testTap')),
            matching: find.byType(DecoratedBox),
          ),
        );
        expect(box.decoration, isA<ShapeDecoration>());
        final shape =
            (box.decoration as ShapeDecoration).shape as RoundedRectangleBorder;
        expect(shape.side.color, Tones.light.accent);
        expect(shape.side.width, 2);

        // Touch-only mode renders no extra focus ring chrome.
        FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.alwaysTouch;
        await t.pump();
        final touchBox = t.widget<DecoratedBox>(
          find.descendant(
            of: find.byKey(const ValueKey('testTap')),
            matching: find.byType(DecoratedBox),
          ),
        );
        expect(touchBox.decoration, const BoxDecoration());

        await t.tap(find.byKey(const ValueKey('testTap')));
        expect(tapped, 2);
        sem.dispose();
      },
    );

    testWidgets(
      'AccessibleTap exposes tap/longPress semantics without duplicating child nodes when excludeSemantics is false',
      (t) async {
        final sem = t.ensureSemantics();
        var tapped = 0;
        var longPressed = 0;

        await t.pumpWidget(
          _app(
            child: Center(
              child: AccessibleTap(
                key: const ValueKey('testTapIncluded'),
                onTap: () => tapped++,
                onLongPress: () => longPressed++,
                child: const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('Visible child text'),
                ),
              ),
            ),
          ),
        );

        final node = t.getSemantics(
          find.byKey(const ValueKey('testTapIncluded')),
        );
        expect(node.label, 'Visible child text');
        expect(node.flagsCollection.isButton, isTrue);
        expect(node.childrenCount, 0);
        expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        expect(
          node.getSemanticsData().hasAction(SemanticsAction.longPress),
          isTrue,
        );

        final owner = t.binding.pipelineOwner.semanticsOwner!;
        owner.performAction(node.id, SemanticsAction.tap);
        await t.pump();
        expect(tapped, 1);
        owner.performAction(node.id, SemanticsAction.longPress);
        await t.pump();
        expect(longPressed, 1);
        sem.dispose();
      },
    );

    testWidgets(
      'AccessibleTap without actions is not announced as a disabled button',
      (t) async {
        final sem = t.ensureSemantics();

        await t.pumpWidget(
          _app(
            child: const Center(
              child: AccessibleTap(
                key: ValueKey('testTapStatic'),
                child: Text('Plain row'),
              ),
            ),
          ),
        );

        final node = t.getSemantics(
          find.byKey(const ValueKey('testTapStatic')),
        );
        expect(node.label, 'Plain row');
        expect(node.flagsCollection.isButton, isFalse);
        expect(node.flagsCollection.isEnabled, Tristate.none);
        sem.dispose();
      },
    );

    testWidgets('a translucent handle taps but lets the sheet drag', (t) async {
      var taps = 0;
      var distance = 0.0;
      await t.pumpWidget(
        _app(
          child: Stack(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onVerticalDragUpdate: (d) => distance += d.delta.dy,
                child: const SizedBox.expand(),
              ),
              AccessibleHandle(
                label: 'Expand',
                behavior: HitTestBehavior.translucent,
                onActivate: () => taps++,
                child: const SizedBox(width: 120, height: 28),
              ),
            ],
          ),
        ),
      );
      final handle = find.byType(AccessibleHandle);
      await t.tap(handle);
      await t.drag(handle, const Offset(0, 100));
      expect(taps, 1);
      expect(distance, greaterThan(0));
    });

    testWidgets(
      'AccessibleHandle activates on Enter and Space, exposes button semantics and focus ring',
      (t) async {
        final sem = t.ensureSemantics();
        final focus = FocusNode();
        addTearDown(focus.dispose);
        var count = 0;

        FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.alwaysTraditional;
        addTearDown(
          () => FocusManager.instance.highlightStrategy =
              FocusHighlightStrategy.automatic,
        );

        await t.pumpWidget(
          _app(
            child: Center(
              child: AccessibleHandle(
                key: const ValueKey('testHandle'),
                focusNode: focus,
                label: 'Expand',
                onActivate: () => count++,
                child: const SizedBox(width: 120, height: 28),
              ),
            ),
          ),
        );

        final node = t.getSemantics(find.byKey(const ValueKey('testHandle')));
        expect(node.flagsCollection.isButton, isTrue);
        expect(node.label, 'Expand');

        focus.requestFocus();
        await t.pump();

        final box = t.widget<DecoratedBox>(
          find.descendant(
            of: find.byKey(const ValueKey('testHandle')),
            matching: find.byType(DecoratedBox),
          ),
        );
        final dec = box.decoration as BoxDecoration;
        expect(dec.border, isNotNull);
        expect((dec.border! as Border).top.color, Tones.light.accent);
        expect((dec.border! as Border).top.width, 2);

        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pump();
        expect(count, 1);

        await t.sendKeyEvent(LogicalKeyboardKey.space);
        await t.pump();
        expect(count, 2);
        sem.dispose();
      },
    );

    testWidgets(
      'AccessibleToggleIconButton exposes isSelected and isToggled transitions and preserves IconButton',
      (t) async {
        final sem = t.ensureSemantics();
        var toggled = false;
        var taps = 0;

        await t.pumpWidget(
          _app(
            child: StatefulBuilder(
              builder: (context, setState) => Center(
                child: AccessibleToggleIconButton(
                  key: const ValueKey('testToggleIcon'),
                  isToggled: toggled,
                  tooltip: toggled ? 'Reminder on' : 'Set reminder',
                  icon: const Icon(Icons.notifications_none),
                  selectedIcon: const Icon(Icons.notifications_active),
                  onPressed: () => setState(() {
                    taps++;
                    toggled = !toggled;
                  }),
                ),
              ),
            ),
          ),
        );

        final toggleFinder = find.byKey(const ValueKey('testToggleIcon'));
        final iconBtnFinder = find.descendant(
          of: toggleFinder,
          matching: find.byType(IconButton),
        );
        expect(iconBtnFinder, findsOneWidget);
        expect(find.byIcon(Icons.notifications_none), findsOneWidget);
        expect(find.byIcon(Icons.notifications_active), findsNothing);
        expect(t.widget<IconButton>(iconBtnFinder).isSelected, isFalse);

        var node = t.getSemantics(toggleFinder);
        expect(node.flagsCollection.isButton, isTrue);
        expect(node.flagsCollection.isSelected, Tristate.isFalse);
        expect(node.flagsCollection.isToggled, Tristate.isFalse);
        expect(node.tooltip, 'Set reminder');

        await t.tap(toggleFinder);
        await t.pump();

        expect(taps, 1);
        expect(find.byIcon(Icons.notifications_active), findsOneWidget);
        expect(find.byIcon(Icons.notifications_none), findsNothing);
        expect(t.widget<IconButton>(iconBtnFinder).isSelected, isTrue);

        node = t.getSemantics(toggleFinder);
        expect(node.flagsCollection.isButton, isTrue);
        expect(node.flagsCollection.isSelected, Tristate.isTrue);
        expect(node.flagsCollection.isToggled, Tristate.isTrue);
        expect(node.tooltip, 'Reminder on');

        sem.dispose();
      },
    );
  });

  group('Migrated controls semantics and keyboard access', () {
    testWidgets(
      'placeEmoji announces localized button label instead of raw emoji',
      (t) async {
        final sem = t.ensureSemantics();
        final (store, api, live) = await _deps();
        store.setHome(
          const SavedPlace(
            name: homeName,
            label: 'Syntagma',
            lat: 37.975,
            lon: 23.735,
            emoji: '🏠',
          ),
        );

        await t.pumpWidget(
          _app(store: store, api: api, live: live, child: const PlacesScreen()),
        );
        await t.pumpAndSettle();

        final emojiBtn = find.byKey(const ValueKey('placeEmoji-$homeName'));
        expect(emojiBtn, findsOneWidget);
        final node = t.getSemantics(emojiBtn);
        expect(node.flagsCollection.isButton, isTrue);
        expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        expect(node.label, 'Place icon: Home');
        expect(node.label.contains('🏠'), isFalse);
        sem.dispose();
      },
    );

    testWidgets(
      'alert card exposes button role and toggles expanded semantics',
      (t) async {
        final sem = t.ensureSemantics();
        final (store, api, live) = await _deps();

        await t.pumpWidget(
          _app(store: store, api: api, live: live, child: const AlertsScreen()),
        );
        await t.pumpAndSettle();

        final tapFinder = find.byType(AccessibleTap).first;
        expect(tapFinder, findsOneWidget);
        var node = t.getSemantics(tapFinder);
        expect(node.flagsCollection.isButton, isTrue);
        expect(node.flagsCollection.isExpanded, Tristate.isFalse);

        await t.tap(tapFinder);
        await t.pumpAndSettle();

        node = t.getSemantics(tapFinder);
        expect(node.flagsCollection.isExpanded, Tristate.isTrue);
        sem.dispose();
      },
    );

    testWidgets(
      'homeBarHandle activates via Enter and Space to expand HomeBar',
      (t) async {
        final sem = t.ensureSemantics();
        await t.pumpWidget(
          _app(
            child: const Align(
              alignment: Alignment.bottomCenter,
              child: HomeBar(),
            ),
          ),
        );
        await t.pumpAndSettle();

        final handle = find.byKey(const ValueKey('homeBarHandle'));
        expect(handle, findsOneWidget);
        final node = t.getSemantics(handle);
        expect(node.flagsCollection.isButton, isTrue);
        expect(node.label, 'Expand');

        final target = find.descendant(
          of: handle,
          matching: find.byType(GestureDetector),
        );
        Focus.of(t.element(target)).requestFocus();
        await t.pump();
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pumpAndSettle();
        expect(homeOpen.value, isTrue);
        sem.dispose();
      },
    );

    testWidgets(
      'search TextField shows focus border, searchDragHandle closes on Space, and line star IconButton exposes isSelected',
      (t) async {
        final sem = t.ensureSemantics();
        final (store, api, live) = await _deps();
        await t.runAsync(() => api.lines());

        await t.pumpWidget(
          _app(
            store: store,
            api: api,
            live: live,
            child: SafeArea(
              child: Column(
                children: [
                  Flexible(
                    child: SearchField(
                      ix: null,
                      leading: IconButton(
                        icon: const Icon(Icons.menu),
                        onPressed: () {},
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await t.pump();

        // Unfocused: no focus border.
        final surfaceFinder = find.byKey(const ValueKey('searchFieldSurface'));
        var shape =
            t.widget<Material>(surfaceFinder).shape! as RoundedRectangleBorder;
        expect(shape.side, BorderSide.none);

        // Focused: explicit 2px accent focus border.
        await t.tap(find.byType(TextField));
        await t.enterText(find.byType(TextField), '040');
        await t.pump();

        shape =
            t.widget<Material>(surfaceFinder).shape! as RoundedRectangleBorder;
        expect(shape.side.color, Tones.light.accent);
        expect(shape.side.width, 2);

        // Toggle star IconButton exposes isSelected = false -> true.
        final starBtn = find.widgetWithIcon(IconButton, Icons.star_outline);
        expect(starBtn, findsOneWidget);
        expect(t.widget<IconButton>(starBtn).isSelected, isFalse);
        expect(
          t.getSemantics(starBtn).flagsCollection.isSelected,
          Tristate.isFalse,
        );

        await t.tap(starBtn);
        await t.pump();

        final starredBtn = find.widgetWithIcon(IconButton, Icons.star);
        expect(starredBtn, findsOneWidget);
        expect(t.widget<IconButton>(starredBtn).isSelected, isTrue);
        expect(
          t.getSemantics(starredBtn).flagsCollection.isSelected,
          Tristate.isTrue,
        );

        // searchDragHandle activates via Space and closes search.
        final dragHandle = find.byKey(const ValueKey('searchDragHandle'));
        expect(dragHandle, findsOneWidget);
        expect(t.getSemantics(dragHandle).flagsCollection.isButton, isTrue);

        final handleTarget = find.descendant(
          of: dragHandle,
          matching: find.byType(GestureDetector),
        );
        Focus.of(t.element(handleTarget)).requestFocus();
        await t.pump();
        await t.sendKeyEvent(LogicalKeyboardKey.space);
        await t.pump();
        expect(searchOpen.value, isFalse);

        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 500)),
        );
        sem.dispose();
      },
    );

    testWidgets(
      'search overlay FocusScope confines Tab traversal and Escape returns focus to trigger',
      (t) async {
        final (store, api, live) = await _deps();
        await t.runAsync(() => api.lines());

        final searchScope = FocusScopeNode(debugLabel: 'searchOverlay');
        final triggerFocus = FocusNode(debugLabel: 'searchTrigger');
        final bgButtonFocus = FocusNode(debugLabel: 'bgMapButton');
        addTearDown(() {
          searchScope.dispose();
          triggerFocus.dispose();
          bgButtonFocus.dispose();
        });

        await t.pumpWidget(
          _app(
            store: store,
            api: api,
            live: live,
            child: ValueListenableBuilder<bool>(
              valueListenable: searchOpen,
              builder: (context, open, _) => Stack(
                children: [
                  Positioned(
                    right: 16,
                    bottom: 16,
                    child: ExcludeFocus(
                      excluding: open,
                      child: ElevatedButton(
                        key: const ValueKey('bgMapBtn'),
                        focusNode: bgButtonFocus,
                        onPressed: () {},
                        child: const Text('Background map control'),
                      ),
                    ),
                  ),
                  if (open)
                    Positioned.fill(
                      child: ModalBarrier(
                        key: const ValueKey('searchDismissScrim'),
                        color: context.tones.ink.withValues(alpha: .10),
                        dismissible: true,
                        onDismiss: closeSearchIfOpen,
                        semanticsLabel: context.l10n.commonClose,
                      ),
                    ),
                  SafeArea(
                    child: CallbackShortcuts(
                      bindings: {
                        const SingleActivator(LogicalKeyboardKey.escape): () {
                          if (closeSearchIfOpen()) {
                            triggerFocus.requestFocus();
                          }
                        },
                      },
                      child: FocusScope(
                        node: searchScope,
                        child: FocusTraversalGroup(
                          child: Focus(
                            focusNode: triggerFocus,
                            skipTraversal: true,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: SearchField(
                                    ix: null,
                                    leading: IconButton(
                                      icon: const Icon(Icons.menu),
                                      onPressed: () {},
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await t.pump();

        // Open search overlay and type a query.
        await t.tap(find.byType(TextField));
        await t.enterText(find.byType(TextField), '040');
        await t.pump();
        expect(searchOpen.value, isTrue);
        expect(
          find.byKey(const ValueKey('searchDismissScrim')),
          findsOneWidget,
        );

        // Repeatedly press Tab: focus stays inside searchScope and NEVER reaches background button.
        for (var i = 0; i < 12; i++) {
          await t.sendKeyEvent(LogicalKeyboardKey.tab);
          await t.pump();
          expect(bgButtonFocus.hasFocus, isFalse);
          expect(searchScope.hasFocus, isTrue);
        }

        // Pressing Escape closes the search overlay and returns focus to the search trigger.
        await t.sendKeyEvent(LogicalKeyboardKey.escape);
        await t.pump();
        expect(searchOpen.value, isFalse);
        expect(triggerFocus.hasFocus, isTrue);

        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 500)),
        );
      },
    );
  });
}
