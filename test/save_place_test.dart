import 'dart:io';

import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/menu.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FailedSaveStore extends AppStore {
  _FailedSaveStore(super.prefs);
  @override
  Future<bool> putPlace(SavedPlace p) async => false;
}

void main() {
  testWidgets('failed persistence reports failure and keeps the address available', (t) async {
    SharedPreferences.setMockInitialValues({});
    final store = _FailedSaveStore(await SharedPreferences.getInstance());
    final api = Api(client: MockClient((_) async => throw const SocketException('offline')),
      cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
    await t.pumpWidget(Deps(store: store, api: api, live: LiveHub(api), child: MaterialApp(
      locale: greek, supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(body: Builder(builder: (context) => TextButton(
        onPressed: () => savePlaceAt(context, label: 'Πλατεία', lat: 37.98, lon: 23.73),
        child: const Text('Save address'),
      ))),
    )));
    await t.tap(find.text('Save address'));
    await t.pumpAndSettle();
    await t.tap(find.text('Σπίτι'));
    await t.pumpAndSettle();
    expect(find.text('Η αποθήκευση απέτυχε'), findsOneWidget);
    expect(find.text('Save address'), findsOneWidget);
    expect(find.textContaining('Αποθηκεύτηκε ως'), findsNothing);
  });

  testWidgets('Places excludes a saved Athens address in Volos', (t) async {
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(await SharedPreferences.getInstance(), city: City.volos);
    for (final p in [
      SavedPlace(name: homeName, label: 'Αθήνα σπίτι', lat: 37.98, lon: 23.73, approx: false),
      SavedPlace(name: 'Άλλο', label: 'Αθήνα άλλο', lat: 37.98, lon: 23.73, approx: false),
      SavedPlace(name: 'Λιμάνι', label: 'Βόλος λιμάνι', lat: 39.36, lon: 22.95, approx: false),
    ]) {
      store.putPlace(p);
    }
    final api = Api(
      city: City.volos,
      client: MockClient((_) async => throw const SocketException('offline')),
      cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
    );
    await t.pumpWidget(
      Deps(
        store: store,
        api: api,
        live: LiveHub(api),
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: const Scaffold(body: PlacesScreen()),
        ),
      ),
    );
    expect(find.text('Αθήνα σπίτι'), findsNothing);
    expect(find.text('Αθήνα άλλο'), findsNothing);
    expect(find.textContaining('Βόλος λιμάνι'), findsOneWidget);
  });

  testWidgets('a searched address saves directly; replacing Home needs confirmation', (t) async {
    SharedPreferences.setMockInitialValues({});
    final store = AppStore(await SharedPreferences.getInstance());
    final api = Api(
      client: MockClient((_) async => throw const SocketException('offline')),
      cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
    );
    await t.pumpWidget(
      Deps(
        store: store,
        api: api,
        live: LiveHub(api),
        child: MaterialApp(
          locale: greek,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => savePlaceAt(context, label: 'Πλατεία', lat: 37.98, lon: 23.73),
                child: const Text('Save'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    await t.tap(find.text('Σπίτι'));
    await t.pumpAndSettle();
    expect(store.home!.label, 'Πλατεία');
    expect(store.home!.lat, 37.98);
    expect(store.home!.approx, isFalse);
    store.putPlace(SavedPlace(name: homeName, label: 'Παλιά διεύθυνση', lat: 37.97, lon: 23.72, approx: false));
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    await t.tap(find.text('Σπίτι'));
    await t.pumpAndSettle();
    expect(find.text('Αντικατάσταση του μέρους «Σπίτι»;'), findsOneWidget);
    await t.tap(find.text('Άκυρο'));
    await t.pumpAndSettle();
    expect(store.home!.label, 'Παλιά διεύθυνση');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    await t.tap(find.text('Σπίτι'));
    await t.pumpAndSettle();
    await t.tap(find.text('Αντικατάσταση'));
    await t.pumpAndSettle();
    expect(store.home!.label, 'Πλατεία');
  });
}
