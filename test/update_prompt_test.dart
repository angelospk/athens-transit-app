// The launch update prompt: one check after the first frame, deferred by the welcome or another modal, no
// prompt on failure/current, dismissible without suppression, and update actions per platform.
import 'dart:async';

import 'package:athens_transit/data/app_update.dart';
import 'package:athens_transit/data/releases.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/update_prompt.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

class _Platform implements UpdatePlatform {
  _Platform({this.play, this.error});

  PlayUpdateInfo? play;
  Object? error;
  Completer<PlayUpdateInfo?>? pending;
  bool downloadedOnCheck = false;
  UpdateFlowResult immediate = UpdateFlowResult.ok;
  UpdateFlowResult flexible = UpdateFlowResult.ok;
  UpdateFlowResult complete = UpdateFlowResult.ok;
  bool urlResult = true;
  final calls = <String>[];
  final urls = <String>[];
  final _flexible = StreamController<void>.broadcast();

  @override
  Future<PlayUpdateInfo?> checkPlayUpdate() async {
    calls.add('checkPlayUpdate');
    if (error != null) throw error!;
    final result = await (pending?.future ?? Future.value(play));
    if (downloadedOnCheck) {
      downloadedOnCheck = false;
      _flexible.add(null);
      return result?.copyWithDownloaded();
    }
    return result;
  }

  @override
  Future<UpdateFlowResult> startImmediateUpdate() async {
    calls.add('startImmediateUpdate');
    return immediate;
  }

  @override
  Future<UpdateFlowResult> startFlexibleUpdate() async {
    calls.add('startFlexibleUpdate');
    return flexible;
  }

  @override
  Future<UpdateFlowResult> completeFlexibleUpdate() async {
    calls.add('completeFlexibleUpdate');
    return complete;
  }

  @override
  Future<bool> openUrl(String url) async {
    calls.add('openUrl');
    urls.add(url);
    return urlResult;
  }

  @override
  Stream<void> get flexibleDownloaded => _flexible.stream;

  void downloaded() => _flexible.add(null);

  @override
  void dispose() => _flexible.close();
}

AppUpdateService _service(_Platform p) => AppUpdateService(
      platform: p,
      packageInfo: () async => PackageInfo(
        appName: 'Στάσεις',
        packageName: 'gr.staseis.app',
        version: '0.3.0',
        buildNumber: '9',
        buildSignature: '',
        installerStore: 'com.android.vending',
      ),
      releases: () async => [
        Release(
          tag: 'v0.4.0',
          title: 'Στάσεις v0.4.0',
          date: DateTime.utc(2026, 12, 12),
          url: 'https://github.com/angelospk/athens-transit-app/releases/tag/v0.4.0',
          notes: const ['Νέα αρχική οθόνη', 'Γνώμη με screenshot'],
        ),
      ],
      appStoreLookup: () async => null,
      target: TargetPlatform.android,
    );

const _newer = PlayUpdateInfo(availableVersionCode: 10, immediateAllowed: true, flexibleAllowed: true);

extension on PlayUpdateInfo {
  PlayUpdateInfo copyWithDownloaded() =>
      PlayUpdateInfo(availableVersionCode: availableVersionCode, immediateAllowed: immediateAllowed, flexibleAllowed: flexibleAllowed, downloaded: true);
}

Future<void> _settleFlexible(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 100));
  await t.pump(const Duration(milliseconds: 700));
  await t.pump();
}

Future<void> _pumpGate(WidgetTester t, AppUpdateService service,
    {ValueListenable<bool>? welcome, Widget? child, GlobalKey<NavigatorState>? navKey}) async {
  await t.pumpWidget(MaterialApp(
    navigatorKey: navKey,
    theme: buildTheme(Brightness.light),
    home: UpdateGate(
      updates: service,
      welcome: welcome ?? ValueNotifier(false),
      child: child ?? const Scaffold(body: Text('ΧΑΡΤΗΣ')),
    ),
  ));
  await t.pumpAndSettle();
}

void main() {

  testWidgets('one launch prompt shows the versions and notes; dismissal closes it and the next launch shows it again', (t) async {
    final p = _Platform(play: _newer);
    final s = _service(p);
    await _pumpGate(t, s);
    expect(find.text('Νέα έκδοση διαθέσιμη'), findsOneWidget);
    expect(find.text('Έκδοση 0.3.0 (9) → 10'), findsOneWidget);
    expect(find.text('Τι νέο'), findsOneWidget);
    expect(find.text('Νέα αρχική οθόνη'), findsOneWidget);
    expect(find.text('Γνώμη με screenshot'), findsOneWidget);
    expect(find.text('Ενημέρωση'), findsOneWidget);
    expect(find.text('Αργότερα'), findsOneWidget);
    expect(p.calls.where((c) => c == 'checkPlayUpdate'), hasLength(1));

    await t.tap(find.text('Αργότερα'));
    await t.pumpAndSettle();
    expect(find.text('Νέα έκδοση διαθέσιμη'), findsNothing);
    expect(find.text('ΧΑΡΤΗΣ'), findsOneWidget);

    // A later process launch: a fresh gate with the same newer version prompts again.
    await t.pumpWidget(const SizedBox());
    final p2 = _Platform(play: _newer);
    await _pumpGate(t, _service(p2));
    expect(find.text('Νέα έκδοση διαθέσιμη'), findsOneWidget);
    expect(p2.calls.where((c) => c == 'checkPlayUpdate'), hasLength(1));
  });

  testWidgets('a failed, unavailable or current check shows no prompt and leaves the app usable', (t) async {
    for (final play in <PlayUpdateInfo?>[
      null,
      const PlayUpdateInfo(availableVersionCode: 9, immediateAllowed: true, flexibleAllowed: true),
    ]) {
      final p = _Platform(play: play);
      await _pumpGate(t, _service(p));
      expect(find.text('Νέα έκδοση διαθέσιμη'), findsNothing);
      expect(find.text('ΧΑΡΤΗΣ'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    }
    final offline = _Platform(error: Exception('offline'));
    await _pumpGate(t, _service(offline));
    expect(find.text('Νέα έκδοση διαθέσιμη'), findsNothing);
    expect(find.text('ΧΑΡΤΗΣ'), findsOneWidget);
  });

  testWidgets('a pending check never blocks the first frame; the prompt appears when it answers', (t) async {
    final p = _Platform()..pending = Completer<PlayUpdateInfo?>();
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.light),
      home: UpdateGate(
        updates: _service(p),
        welcome: ValueNotifier(false),
        child: const Scaffold(body: Text('ΧΑΡΤΗΣ')),
      ),
    ));
    await t.pump();
    expect(find.text('ΧΑΡΤΗΣ'), findsOneWidget);
    expect(find.text('Νέα έκδοση διαθέσιμη'), findsNothing);
    p.pending!.complete(_newer);
    await t.pumpAndSettle();
    expect(find.text('Νέα έκδοση διαθέσιμη'), findsOneWidget);
  });

  testWidgets('the welcome defers the check until it closes', (t) async {
    final welcome = ValueNotifier(true);
    final p = _Platform(play: _newer);
    await _pumpGate(t, _service(p), welcome: welcome);
    expect(find.text('Νέα έκδοση διαθέσιμη'), findsNothing);
    expect(p.calls, isEmpty);
    welcome.value = false;
    await t.pumpAndSettle();
    expect(find.text('Νέα έκδοση διαθέσιμη'), findsOneWidget);
    expect(p.calls.where((c) => c == 'checkPlayUpdate'), hasLength(1));
    welcome.dispose();
  });

  testWidgets('another modal defers the prompt; it shows after the modal closes', (t) async {
    final p = _Platform()..pending = Completer<PlayUpdateInfo?>();
    final nav = GlobalKey<NavigatorState>();
    await _pumpGate(t, _service(p), navKey: nav);
    // A dialog is over the shell while the check answers.
    showDialog<void>(context: nav.currentContext!, builder: (_) => const AlertDialog(content: Text('Άλλο παράθυρο')));
    await t.pumpAndSettle();
    expect(find.text('Άλλο παράθυρο'), findsOneWidget);
    p.pending!.complete(_newer);
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Νέα έκδοση διαθέσιμη'), findsNothing);
    nav.currentState!.pop();
    await t.pump(const Duration(milliseconds: 500));
    await t.pumpAndSettle();
    expect(find.text('Νέα έκδοση διαθέσιμη'), findsOneWidget);
  });

  testWidgets('Ενημέρωση starts the immediate Play update; a failure shows a SnackBar and keeps the map', (t) async {
    // No flexible fallback for this case: a failed immediate falls to the store link, which also fails.
    final p2 = _Platform(play: const PlayUpdateInfo(availableVersionCode: 10, immediateAllowed: true, flexibleAllowed: false))
      ..immediate = UpdateFlowResult.failed
      ..urlResult = false;
    await _pumpGate(t, _service(p2));
    await t.tap(find.text('Ενημέρωση'));
    await t.pumpAndSettle();
    expect(p2.calls, containsAllInOrder(['checkPlayUpdate', 'startImmediateUpdate', 'openUrl']));
    expect(find.text('Νέα έκδοση διαθέσιμη'), findsNothing);
    expect(find.text('Η ενημέρωση δεν ξεκίνησε. Άνοιξε το κατάστημα για να δοκιμάσεις ξανά.'), findsOneWidget);
    expect(find.text('ΧΑΡΤΗΣ'), findsOneWidget);
  });

  testWidgets('flexible update: completion feedback and completeUpdate', (t) async {
    final p = _Platform(play: const PlayUpdateInfo(availableVersionCode: 10, immediateAllowed: false, flexibleAllowed: true));
    await _pumpGate(t, _service(p));
    await t.tap(find.text('Ενημέρωση'));
    await t.pumpAndSettle();
    expect(p.calls, containsAllInOrder(['checkPlayUpdate', 'startFlexibleUpdate']));
    expect(find.text('Νέα έκδοση διαθέσιμη'), findsNothing);
    p.downloaded();
    await _settleFlexible(t);
    expect(p.calls, contains('completeFlexibleUpdate'));
    expect(find.text('Η ενημέρωση κατέβηκε. Γίνεται επανεκκίνηση…'), findsOneWidget);
  });

  testWidgets('flexible completion waits for the app to resume and renders feedback first', (t) async {
    final p = _Platform(play: const PlayUpdateInfo(availableVersionCode: 10, immediateAllowed: false, flexibleAllowed: true));
    await _pumpGate(t, _service(p));
    await t.tap(find.text('Ενημέρωση'));
    await t.pumpAndSettle();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    p.downloaded();
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(p.calls, isNot(contains('completeFlexibleUpdate')));
    expect(find.text('Η ενημέρωση κατέβηκε. Γίνεται επανεκκίνηση…'), findsNothing);

    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    expect(find.text('Η ενημέρωση κατέβηκε. Γίνεται επανεκκίνηση…'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 700));
    await t.pump();
    expect(p.calls, contains('completeFlexibleUpdate'));
  });

  testWidgets('a failed flexible completion offers a retry and can succeed', (t) async {
    final p = _Platform(play: const PlayUpdateInfo(availableVersionCode: 10, immediateAllowed: false, flexibleAllowed: true))
      ..complete = UpdateFlowResult.failed;
    await _pumpGate(t, _service(p));
    await t.tap(find.text('Ενημέρωση'));
    await t.pumpAndSettle();
    p.downloaded();
    await _settleFlexible(t);
    await t.pumpAndSettle();
    expect(p.calls.where((c) => c == 'completeFlexibleUpdate'), hasLength(1));
    expect(find.text('Η εγκατάσταση δεν ολοκληρώθηκε. Δοκίμασε ξανά.'), findsOneWidget);
    expect(find.text('Δοκίμασε ξανά'), findsOneWidget);

    p.complete = UpdateFlowResult.ok;
    await t.tap(find.text('Δοκίμασε ξανά'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 700));
    await t.pump();
    expect(p.calls.where((c) => c == 'completeFlexibleUpdate'), hasLength(2));
    expect(find.text('Η ενημέρωση κατέβηκε. Γίνεται επανεκκίνηση…'), findsOneWidget);
  });

  testWidgets('a downloaded update delivered without a prompt still completes (recovery)', (t) async {
    final p = _Platform(play: const PlayUpdateInfo(availableVersionCode: 10, immediateAllowed: true, flexibleAllowed: true))
      ..downloadedOnCheck = true;
    await _pumpGate(t, _service(p));
    expect(find.text('Νέα έκδοση διαθέσιμη'), findsNothing);
    expect(p.calls, contains('checkPlayUpdate'));
    await _settleFlexible(t);
    expect(p.calls, contains('completeFlexibleUpdate'));
    expect(find.text('Η ενημέρωση κατέβηκε. Γίνεται επανεκκίνηση…'), findsOneWidget);
  });

  testWidgets('missing notes show the short fallback, not an empty section', (t) async {
    final p = _Platform(play: _newer);
    final s = AppUpdateService(
      platform: p,
      packageInfo: () async => PackageInfo(
        appName: 'Στάσεις',
        packageName: 'gr.staseis.app',
        version: '0.3.0',
        buildNumber: '9',
        buildSignature: '',
        installerStore: 'com.android.vending',
      ),
      releases: () async => const [],
      appStoreLookup: () async => null,
      target: TargetPlatform.android,
    );
    await _pumpGate(t, s);
    expect(find.text('Νέα έκδοση διαθέσιμη'), findsOneWidget);
    expect(find.text('Τι νέο'), findsNothing);
    expect(find.text('Διορθώσεις και βελτιώσεις. Δες όλα όσα άλλαξαν στο κατάστημα.'), findsOneWidget);
  });
}
