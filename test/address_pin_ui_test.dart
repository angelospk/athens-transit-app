// The place card for an unconfirmed address: no route until the user picks and confirms a map point.
import 'dart:io';

import 'package:athens_transit/core/address_rules.dart';
import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/map_screen.dart' show PlacePanel;
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

// The app's Deps, offline.
Future<Widget> _deps(Widget home) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final api = Api(client: MockClient((_) async => throw const SocketException('offline')), cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
  return Deps(
    store: AppStore(prefs),
    live: LiveHub(api),
    api: api,
    child: MaterialApp(
      theme: buildTheme(Brightness.light),
      locale: greek,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(body: home),
    ),
  );
}

Future<void> _panel(WidgetTester t, Pt at) async {
  await t.pumpWidget(await _deps(
    SizedBox(
      width: 360,
      child: ValueListenableBuilder<MapSel?>(
        valueListenable: mapSel,
        builder: (context, sel, _) => sel is PlaceSel
            ? PlacePanel(
                name: sel.name,
                at: sel.at,
                me: null,
                ix: null,
                stations: const [],
                corridorNames: const {},
                scroll: ScrollController(),
                detail: sel.detail,
                address: sel.address,
                number: sel.number,
                requested: sel.requested,
                place: sel,
              )
            : const SizedBox.shrink(),
      ),
    ),
  ));
  await t.pumpAndSettle();
}

void main() {
  tearDown(() {
    mapSel.value = null;
    addressPin.value = null;
  });

  testWidgets('unconfirmed number: warning, no route or save, pin starts at the result and confirm keeps the query', (t) async {
    const at = (37.98367, 23.72989);
    const moved = (37.98391, 23.73012);
    mapSel.value = const PlaceSel(
      'Πανεπιστημίου',
      at,
      detail: 'Πανεπιστήμιο',
      address: AddressCheck.unconfirmed,
      number: '30',
      requested: 'Πανεπιστημίου 30',
    );
    final draft = mapSel.value as PlaceSel;
    await _panel(t, at);

    expect(find.byKey(const ValueKey('placeAddressWarning')), findsOneWidget);
    expect(find.text('Δεν επιβεβαιώθηκε ο αριθμός 30'), findsOneWidget);
    expect(find.byKey(const ValueKey('placePlanTo')), findsNothing);
    expect(find.byKey(const ValueKey('placePlanFrom')), findsNothing);
    expect(find.byKey(const ValueKey('placeSave')), findsNothing);
    expect(find.text('Στάσεις κοντά'), findsNothing);
    expect(find.byKey(const ValueKey('placePickPin')), findsOneWidget);
    expect(find.text('Επιλογή σημείου στον χάρτη'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('placePickPin')));
    await t.pump();
    expect(addressPin.value?.place, same(draft));
    expect(addressPin.value?.at, at);
    expect(find.byKey(const ValueKey('placePinHint')), findsOneWidget);
    expect(find.byKey(const ValueKey('placeConfirmPin')), findsOneWidget);
    expect(find.byKey(const ValueKey('placePickPin')), findsNothing);
    expect(find.byKey(const ValueKey('placePlanTo')), findsNothing);

    // Cancel leaves the result unconfirmed.
    await t.tap(find.byKey(const ValueKey('placeCancelPin')));
    await t.pump();
    expect(addressPin.value, isNull);
    expect(find.byKey(const ValueKey('placePickPin')), findsOneWidget);

    // Pick again, move the pin (as the map does), then confirm.
    await t.tap(find.byKey(const ValueKey('placePickPin')));
    await t.pump();
    addressPin.value = (place: draft, at: moved);
    await t.pump();
    await t.tap(find.byKey(const ValueKey('placeConfirmPin')));
    await t.pumpAndSettle();

    expect(addressPin.value, isNull);
    final confirmed = mapSel.value as PlaceSel;
    expect(confirmed.name, 'Πανεπιστημίου 30');
    expect(confirmed.at, moved);
    expect(confirmed.detail, 'Πανεπιστήμιο · Επιλεγμένο σημείο');
    expect(confirmed.address, isNull);
    expect(confirmed.needsPin, isFalse);
    expect(find.byKey(const ValueKey('placeAddressWarning')), findsNothing);
    expect(find.textContaining('Δεν επιβεβαιώθηκε'), findsNothing);
    expect(find.text('Πανεπιστήμιο · Επιλεγμένο σημείο'), findsOneWidget);
    expect(find.byKey(const ValueKey('placePickPin')), findsNothing);
    expect(find.byKey(const ValueKey('placePlanTo')), findsOneWidget);
    expect(find.byKey(const ValueKey('placePlanFrom')), findsOneWidget);
    expect(find.byKey(const ValueKey('placeSave')), findsOneWidget);
  });

  testWidgets('ambiguous match: «Έλεγξε το σημείο» and a confirmed point without detail text', (t) async {
    const at = (37.98, 23.74);
    const moved = (37.9801, 23.7402);
    mapSel.value = const PlaceSel('Ριζάρη 2', at, address: AddressCheck.ambiguous, requested: 'Ριζάρη 2');
    final draft = mapSel.value as PlaceSel;
    await _panel(t, at);

    expect(find.text('Έλεγξε το σημείο'), findsOneWidget);
    expect(find.byKey(const ValueKey('placePlanTo')), findsNothing);
    expect(find.byKey(const ValueKey('placeSave')), findsNothing);

    await t.tap(find.byKey(const ValueKey('placePickPin')));
    await t.pump();
    addressPin.value = (place: draft, at: moved);
    await t.pump();
    await t.tap(find.byKey(const ValueKey('placeConfirmPin')));
    await t.pumpAndSettle();

    final confirmed = mapSel.value as PlaceSel;
    expect(confirmed.name, 'Ριζάρη 2');
    expect(confirmed.at, moved);
    expect(confirmed.detail, 'Επιλεγμένο σημείο');
    expect(confirmed.needsPin, isFalse);
    expect(find.byKey(const ValueKey('placeAddressWarning')), findsNothing);
    expect(find.byKey(const ValueKey('placePlanTo')), findsOneWidget);
  });

  testWidgets('unconfirmed point without a known number names no number and keeps the result name when it is untyped', (t) async {
    const at = (37.961782, 23.726719);
    const moved = (37.9619, 23.7268);
    mapSel.value = const PlaceSel('Φωτομάρα', at, detail: 'Αθήνα', address: AddressCheck.unconfirmed);
    final draft = mapSel.value as PlaceSel;
    await _panel(t, at);

    expect(find.text('Δεν επιβεβαιώθηκε ο αριθμός'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('placePickPin')));
    await t.pump();
    addressPin.value = (place: draft, at: moved);
    await t.pump();
    await t.tap(find.byKey(const ValueKey('placeConfirmPin')));
    await t.pumpAndSettle();

    final confirmed = mapSel.value as PlaceSel;
    expect(confirmed.name, 'Φωτομάρα');
    expect(confirmed.at, moved);
    expect(confirmed.detail, 'Αθήνα · Επιλεγμένο σημείο');
    expect(confirmed.needsPin, isFalse);
  });
}
