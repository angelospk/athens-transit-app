// The map's legend explains the live levels (web v0.2.38): the ring round a vehicle and the halo under a slow route
// compare with the usual service, not with the timetable. The delay legend is gone.
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/help.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(WidgetTester t, Locale locale) async {
  debugLocale = locale;
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(Brightness.light),
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    home: const Scaffold(body: LevelLegend()),
  ));
  await t.pumpAndSettle();
}

void main() {
  tearDown(() => debugLocale = null);

  testWidgets('four levels against the usual, in Greek', (t) async {
    await _pump(t, greek);
    expect(find.text('Σε σύγκριση με το συνηθισμένο'), findsOneWidget);
    for (final s in ['κανονικά', 'λίγο χειρότερα', 'πολύ χειρότερα', 'άγνωστο']) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
    expect(find.textContaining('Καθυστέρηση'), findsNothing);
  });

  testWidgets('and in English, with no Greek left', (t) async {
    await _pump(t, english);
    expect(find.text('Compared with the usual'), findsOneWidget);
    for (final s in ['normal', 'a little worse', 'much worse', 'unknown']) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
    expect(find.textContaining(RegExp('[α-ωΑ-Ω]')), findsNothing);
  });
}
