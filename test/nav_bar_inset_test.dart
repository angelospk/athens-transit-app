// Android draws the app under its navigation bar (edge to edge, Android 15): 3 buttons (48 dp), the gesture
// handle (~24 dp) or nothing. The iPhone home indicator is the same. A page's or a sheet's last row must end
// above it, whichever the phone uses.
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/help.dart';
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _bars = {'3 buttons': 48.0, 'gestures': 24.0, 'no bar': 0.0};

Future<void> _app(WidgetTester t, double bar, {Widget home = const Scaffold(body: SizedBox.expand())}) async {
  debugLocale = greek;
  await t.pumpWidget(MaterialApp(
    navigatorKey: navKey,
    theme: buildTheme(Brightness.light),
    locale: greek,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    builder: (context, child) {
      final m = MediaQuery.of(context);
      final inset = EdgeInsets.only(top: 24, bottom: bar);
      return MediaQuery(data: m.copyWith(padding: inset, viewPadding: inset), child: child!);
    },
    home: home,
  ));
}

void main() {
  tearDown(() => debugLocale = null);

  for (final MapEntry(key: name, value: bar) in _bars.entries) {
    testWidgets('a page over the map ends above the navigation bar: $name', (t) async {
      await _app(t, bar);
      openPage('Σελίδα', ListView(padding: const EdgeInsets.only(bottom: 8), children: [
        for (var i = 0; i < 40; i++) ListTile(key: ValueKey(i), title: Text('$i')),
      ]));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.byKey(const ValueKey(39)), 400);
      await t.pumpAndSettle();
      final screen = t.view.physicalSize.height / t.view.devicePixelRatio;
      expect(t.getRect(find.byKey(const ValueKey(39))).bottom, lessThanOrEqualTo(screen - bar));
    });

    testWidgets('the map help sheet ends above the navigation bar: $name', (t) async {
      await _app(t, bar, home: Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () => showMapHelp(c), child: const Text('?')))));
      await t.tap(find.text('?'));
      await t.pumpAndSettle();
      expect((t.widget<ListView>(find.byType(ListView)).padding! as EdgeInsets).bottom, 24 + bar);
    });
  }
}
