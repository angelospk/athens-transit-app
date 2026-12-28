// #141: the app reads /v1/status and shows the GTFS expiry state on the existing About surface,
// matching the web's notice when the published timetable day is past (Athens time).
import 'dart:async';
import 'dart:convert';

import 'package:athens_transit/core/server_status.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/menu.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_cache.dart';

const _jsonHeaders = {'content-type': 'application/json; charset=utf-8'};

http.Response _statusResponse(Map<String, Object?> body) =>
    http.Response(jsonEncode(body), 200, headers: _jsonHeaders);

Future<int> _pumpAbout(
  WidgetTester t, {
  required http.Response Function() status,
  required DateTime now,
}) async {
  debugLocale = greek;
  PackageInfo.setMockInitialValues(
    appName: 'Στάσεις',
    packageName: 'gr.staseis.app',
    version: '0.3.0',
    buildNumber: '9',
    buildSignature: '',
  );
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  var statusHits = 0;
  final client = MockClient((r) async {
    if (r.url.path.endsWith('/v1/status')) {
      statusHits++;
      return status();
    }
    if (r.url.host == 'api.github.com') {
      return http.Response('[]', 200, headers: _jsonHeaders);
    }
    return http.Response('', 404, headers: _jsonHeaders);
  });
  final api = Api(
    client: client,
    cache: MemoryCache(),
    clockMs: () => now.millisecondsSinceEpoch,
  );
  await t.pumpWidget(
    Deps(
      store: AppStore(prefs),
      live: LiveHub(api),
      api: api,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        locale: greek,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(body: AboutScreen(pickImage: () async => null)),
      ),
    ),
  );
  for (var i = 0; i < 30; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await t.pump(const Duration(milliseconds: 10));
  }
  return statusHits;
}

void main() {
  tearDown(() => debugLocale = null);

  testWidgets('a past GTFS expiry shows the same notice meaning as the web', (
    t,
  ) async {
    final hits = await _pumpAbout(
      t,
      now: DateTime.utc(2026, 12, 28, 10),
      status: () => http.Response(
        jsonEncode({
          'ok': true,
          'gtfs_version': '2026-11-18',
          'gtfs_expires': '2026-11-30',
        }),
        200,
        headers: _jsonHeaders,
      ),
    );
    expect(hits, 1);
    expect(
      find.text('Το πρόγραμμα του ΟΑΣΑ έληξε στις 30/11.'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Οι θέσεις των οχημάτων είναι ζωντανές'),
      findsOneWidget,
    );
    expect(find.textContaining('από την έκδοση'), findsNothing);
  });

  testWidgets('a future GTFS expiry shows no expired notice', (t) async {
    final hits = await _pumpAbout(
      t,
      now: DateTime.utc(2026, 12, 28, 10),
      status: () => http.Response(
        jsonEncode({
          'ok': true,
          'gtfs_version': '2026-12-11',
          'gtfs_expires': '2027-06-10',
        }),
        200,
        headers: _jsonHeaders,
      ),
    );
    expect(hits, 1);
    expect(find.textContaining('Το πρόγραμμα του ΟΑΣΑ έληξε'), findsNothing);
  });

  testWidgets(
    'a failed status call does not show expiry and does not break the page',
    (t) async {
      await _pumpAbout(
        t,
        now: DateTime.utc(2026, 12, 28, 10),
        status: () => throw http.ClientException(
          'offline',
          Uri.parse('https://x/v1/status'),
        ),
      );
      expect(find.textContaining('έληξε'), findsNothing);
      expect(find.text('Γνώμη ή πρόβλημα;'), findsOneWidget);
    },
  );

  test('GTFS expiry counts Athens days and the end day still counts', () {
    expect(gtfsExpired(null, DateTime.utc(2026, 12, 28)), isFalse);
    expect(gtfsExpired('not-a-date', DateTime.utc(2026, 12, 28)), isFalse);
    // 21:00 UTC on 6 Oct is 00:00 on 7 Oct in Athens (EEST): expired then.
    expect(
      gtfsExpired('2026-10-06', DateTime.utc(2026, 10, 6, 20, 59)),
      isFalse,
    );
    expect(gtfsExpired('2026-10-06', DateTime.utc(2026, 10, 6, 21)), isTrue);
    // Winter (EET): 22:00 UTC is 00:00 the next day in Athens.
    expect(
      gtfsExpired('2026-12-01', DateTime.utc(2026, 12, 1, 21, 59)),
      isFalse,
    );
    expect(gtfsExpired('2026-12-01', DateTime.utc(2026, 12, 1, 22)), isTrue);
    expect(expiryDayMonth('2026-10-06'), '6/10');
    expect(expiryDayMonth('2026-11-30'), '30/11');
  });

  test('a failed poll keeps the last good status', () async {
    var fail = false;
    final api = Api(
      cache: MemoryCache(),
      client: MockClient((r) async {
        if (r.url.path.endsWith('/v1/status')) {
          if (fail) {
            throw http.ClientException('offline', r.url);
          }
          return _statusResponse({
            'ok': true,
            'gtfs_version': '2026-11-18',
            'gtfs_expires': '2026-11-30',
          });
        }
        return http.Response('', 404, headers: _jsonHeaders);
      }),
    );
    await api.refreshStatus();
    expect(api.serverStatus.value?.ok, isTrue);
    expect(api.serverStatus.value?.gtfsVersion, '2026-11-18');
    expect(api.serverStatus.value?.gtfsExpires, '2026-11-30');

    fail = true;
    await api.refreshStatus();
    expect(api.serverStatus.value?.gtfsExpires, '2026-11-30');
    expect(api.serverStatus.value?.ok, isTrue);
  });

  test(
    'static revalidation and the status poll share one status flight',
    () async {
      final cache = MemoryCache();
      var now = 1000000;
      await cache.write('lines', {
        'gtfs_version': 'old',
        'lines': [
          {'id': '001', 'name': '001'},
        ],
      });
      await cache.writeMeta('lines', {'fetchedAt': now});
      final status = Completer<http.Response>();
      var statusHits = 0, linesHits = 0;
      final api = Api(
        cache: cache,
        clockMs: () => now,
        client: MockClient((r) async {
          if (r.url.path == '/v1/status') {
            statusHits++;
            return status.future;
          }
          if (r.url.path.endsWith('/lines.json')) {
            linesHits++;
            return _statusResponse({
              'gtfs_version': 'new',
              'lines': [
                {'id': '002', 'name': '002'},
              ],
            });
          }
          return http.Response('', 404, headers: _jsonHeaders);
        }),
      );
      now += staticTtlMs + 1;
      final lines = api.lines();
      await Future<void>.delayed(Duration.zero);
      final poll = api.refreshStatus();
      await Future<void>.delayed(Duration.zero);
      status.complete(
        _statusResponse({
          'ok': true,
          'gtfs_version': 'new',
          'gtfs_expires': '2026-11-30',
        }),
      );
      expect((await lines).single.id, '002');
      await poll;
      expect(statusHits, 1);
      expect(linesHits, 1);
      expect(api.serverStatus.value?.gtfsVersion, 'new');
      expect(api.serverStatus.value?.gtfsExpires, '2026-11-30');
    },
  );

  test('a status poll feeds the static GTFS version and freshness', () async {
    final cache = MemoryCache();
    var now = 1000000;
    await cache.write('line_040', {
      'id': '040',
      'variants': {
        'v': {'headsign': 'OLD', 'direction': 0, 'shape': [], 'stops': []},
      },
      'stops': <String, Object>{},
    });
    await cache.writeMeta('line_040', {'fetchedAt': now});
    var statusHits = 0;
    final api = Api(
      cache: cache,
      clockMs: () => now,
      client: MockClient((r) async {
        if (r.url.path == '/v1/status') {
          statusHits++;
          return _statusResponse({
            'ok': true,
            'gtfs_version': 'new',
            'gtfs_expires': '2027-06-10',
          });
        }
        if (r.url.path.endsWith('/lines/040.json')) {
          return _statusResponse({
            'id': '040',
            'variants': {
              'v': {
                'headsign': 'NEW',
                'direction': 0,
                'shape': [],
                'stops': [],
              },
            },
            'stops': <String, Object>{},
          });
        }
        return http.Response('', 404, headers: _jsonHeaders);
      }),
    );
    now += staticTtlMs + 1;
    await api.refreshStatus();
    expect((await api.lineStatic('040')).variants['v']!.headsign, 'NEW');
    expect(statusHits, 1);
  });

  testWidgets('status is polled every 60 s and stops when polling stops', (
    t,
  ) async {
    var hits = 0;
    final api = Api(
      cache: MemoryCache(),
      client: MockClient((r) async {
        if (r.url.path.endsWith('/v1/status')) {
          hits++;
          return _statusResponse({
            'ok': true,
            'gtfs_version': '2026-12-11',
            'gtfs_expires': '2027-06-10',
          });
        }
        return http.Response('', 404, headers: _jsonHeaders);
      }),
    );
    addTearDown(api.stopStatusPolling);
    expect(statusPollEvery, const Duration(seconds: 60));
    api.startStatusPolling();
    await t.pump();
    expect(hits, 1);
    await t.pump(const Duration(seconds: 59));
    expect(hits, 1);
    await t.pump(const Duration(seconds: 1));
    await t.pump();
    expect(hits, 2);
    await t.pump(const Duration(seconds: 120));
    await t.pump();
    expect(hits, 4);
    api.stopStatusPolling();
    await t.pump(const Duration(minutes: 5));
    expect(hits, 4);
  });
}
