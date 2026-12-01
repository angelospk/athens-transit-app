// #59: without a network, one line at the bottom; the screens under it keep their state.
import 'dart:io';

import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/main.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Count extends StatefulWidget {
  const _Count();
  @override
  State<_Count> createState() => _CountState();
}

class _CountState extends State<_Count> {
  int n = 0;
  @override
  Widget build(BuildContext context) => TextButton(onPressed: () => setState(() => n++), child: Text('n=$n'));
}

void main() {
  testWidgets('no network: one line at the bottom, the app under it keeps its state', (t) async {
    SharedPreferences.setMockInitialValues({});
    final api = Api(client: MockClient((_) async => http.Response('{}', 404)), cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
    await t.pumpWidget(Deps(
      store: AppStore(await SharedPreferences.getInstance()),
      live: LiveHub(api),
      api: api,
      child: MaterialApp(theme: buildTheme(Brightness.light), builder: (c, child) => NetBar(child: child!), home: const Scaffold(body: _Count())),
    ));
    await t.tap(find.text('n=0'));
    await t.pump();
    expect(find.textContaining('Χωρίς δίκτυο'), findsNothing);

    api.net.value = false;
    await t.pump();
    expect(find.text('Χωρίς δίκτυο · ενημέρωση μόλις επανέλθει'), findsOneWidget);
    expect(find.text('n=1'), findsOneWidget); // not rebuilt from scratch

    api.net.value = true;
    await t.pump();
    expect(find.textContaining('Χωρίς δίκτυο'), findsNothing);
    expect(find.text('n=1'), findsOneWidget);
  });
}
