// The launch update prompt: a newer Play version shows the bottom sheet with the release notes; «Ενημέρωση»
// starts the immediate flow and leaves the map usable.
import 'package:athens_transit/core/city.dart';
import 'package:athens_transit/data/app_update.dart';
import 'package:athens_transit/main.dart' show apiOf;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'backends.dart';
import 'harness.dart';

class _UpdatePlatform implements UpdatePlatform {
  final calls = <String>[];
  final _flexible = Stream<void>.empty();

  @override
  Future<PlayUpdateInfo?> checkPlayUpdate() async {
    calls.add('checkPlayUpdate');
    return const PlayUpdateInfo(availableVersionCode: 10, immediateAllowed: true, flexibleAllowed: true);
  }

  @override
  Future<UpdateFlowResult> startImmediateUpdate() async {
    calls.add('startImmediateUpdate');
    return UpdateFlowResult.ok;
  }

  @override
  Future<UpdateFlowResult> startFlexibleUpdate() async {
    calls.add('startFlexibleUpdate');
    return UpdateFlowResult.ok;
  }

  @override
  Future<UpdateFlowResult> completeFlexibleUpdate() async {
    calls.add('completeFlexibleUpdate');
    return UpdateFlowResult.ok;
  }

  @override
  Future<bool> openUrl(String url) async {
    calls.add('openUrl');
    return true;
  }

  @override
  Stream<void> get flexibleDownloaded => _flexible;
  @override
  void dispose() {}
}

String _daysAgo(int d) => DateTime.now().toUtc().subtract(Duration(days: d)).toIso8601String();

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('launch shows the new-version sheet with notes and starts the Play update', (t) async {
    final net = athens()
      ..on(r'api\.github\.com/repos/angelospk/athens-transit-app/releases', (_) => json([
            {'tag_name': 'dev-71', 'name': 'Στάσεις dev dev-71', 'published_at': _daysAgo(0), 'draft': false, 'prerelease': true, 'body': 'Build of main'},
            {'tag_name': 'v0.4.0', 'name': 'Στάσεις v0.4.0', 'published_at': _daysAgo(1), 'draft': false, 'body': '- Γνώμη με screenshot στα «Σχετικά»\n- Νέα εικονίδια'},
          ]));
    final platform = _UpdatePlatform();
    final service = AppUpdateService(
      platform: platform,
      packageInfo: () async => PackageInfo(
        appName: 'Στάσεις',
        packageName: 'gr.staseis.app',
        version: '0.3.0',
        buildNumber: '9',
        buildSignature: '',
        installerStore: 'com.android.vending',
      ),
      releases: () => apiOf(City.athens).releases(),
      appStoreLookup: () async => null,
      target: TargetPlatform.android,
    );
    await startApp(t, net, () async {
      await waitFor(t, find.text('Νέα έκδοση διαθέσιμη'));
      expect(find.text('Έκδοση 0.3.0 (9) → 10'), findsOneWidget);
      expect(find.text('Τι νέο'), findsOneWidget);
      expect(find.text('Γνώμη με screenshot στα «Σχετικά»'), findsOneWidget);
      expect(find.text('Νέα εικονίδια'), findsOneWidget);
      expect(find.textContaining('dev-71'), findsNothing);
      await waitFor(t, find.text('Ενημέρωση').hitTestable());
      await beat(t);
      await t.tap(find.text('Ενημέρωση').hitTestable());
      await waitGone(t, find.text('Νέα έκδοση διαθέσιμη'));
      expect(platform.calls, containsAllInOrder(['checkPlayUpdate', 'startImmediateUpdate']));
      await waitFor(t, find.byTooltip('Μενού'));
      await beat(t);
    }, updates: service);
  });
}
