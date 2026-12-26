import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/geo.dart';
import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/core/rules.dart';
import 'package:athens_transit/core/trip_run.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/l10n/l10n.dart';
import 'package:athens_transit/ui/line_panel.dart';
import 'package:athens_transit/ui/quality_pill.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/vehicle_screen.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Pt _north(double m) => (38.0 + m / 111195.0, 23.7);

Future<void> _settle(WidgetTester t, bool Function() done) async {
  for (var i = 0; i < 200 && !done(); i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
    await t.pump();
  }
}

void main() {
  tearDown(() => debugLocale = null);

  group('Pack 1: EtaTier and range formatting', () {
    Widget host(Widget child) => MaterialApp(
          theme: buildTheme(Brightness.light),
          locale: greek,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(body: Center(child: child)),
        );

    testWidgets('EtaText renders all 3 tiers and range text', (t) async {
      await t.pumpWidget(host(const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          EtaText('4′', tier: EtaTier.live),
          EtaText('', tier: EtaTier.estimate, lowMin: 8, highMin: 11),
          EtaText('08:45', tier: EtaTier.scheduled),
        ],
      )));
      expect(find.byType(BoardPlate), findsOneWidget);
      expect(find.text('8–11′'), findsOneWidget);
      expect(find.byIcon(Icons.schedule), findsOneWidget);
      expect(find.text('08:45'), findsOneWidget);
      // Estimate chip uses neutral outline and muted text (no amber plate).
      final estText = t.widget<Text>(find.text('8–11′'));
      expect(estText.style!.color, Tones.light.muted);
    });

    testWidgets('EtaChip renders all 3 tiers and range text', (t) async {
      await t.pumpWidget(host(const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          EtaChip('3′', tier: EtaTier.live),
          EtaChip('', tier: EtaTier.estimate, lowMin: 5, highMin: 8),
          EtaChip('12:30', tier: EtaTier.scheduled),
        ],
      )));
      final liveBox = t.widget<Container>(
        find.ancestor(of: find.text('3′'), matching: find.byType(Container)).first,
      );
      expect((liveBox.decoration! as BoxDecoration).color, Tones.light.plate);
      final estBox = t.widget<Container>(
        find.ancestor(of: find.text('5–8′'), matching: find.byType(Container)).first,
      );
      final estDec = estBox.decoration! as BoxDecoration;
      expect(estDec.color, Tones.light.surface);
      expect(estDec.border, isNotNull);
      expect(find.byIcon(Icons.schedule), findsOneWidget);
      expect(find.text('12:30'), findsOneWidget);
    });

    testWidgets('LinePanel demotes stale (>90s) vehicle ETA from live plate to estimate chip', (t) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      const now = 1791187847 + 100; // 100s after fixture's position_at -> stale (>90s)
      final client = MockClient((r) async {
        final f = r.url.host == 'transit.haroldpoi.dev' ? 'line-040.json' : 'lines-040.json';
        return http.Response(
          File('test/fixtures/$f').readAsStringSync(),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final api = Api(client: client, cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
      final store = AppStore(prefs);
      final hub = LiveHub(api, clockMs: () => now * 1000);
      addTearDown(hub.dispose);

      await t.pumpWidget(Deps(
        store: store,
        live: hub,
        api: api,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(body: LinePanel(line: '040', scroll: ScrollController())),
        ),
      ));
      await _settle(t, () => find.byType(EtaChip).evaluate().isNotEmpty);

      // Every ETA chip on stale >90s positions must use the muted estimate style, never the dark live plate.
      for (final el in find.byType(EtaChip).evaluate()) {
        final chip = el.widget as EtaChip;
        expect(chip.tier, EtaTier.estimate);
        expect(chip.text, startsWith('~'));
      }
      await t.pumpWidget(const SizedBox());
    });
  });

  group('Pack 2: Rule fields, evaluateDynamicLeave, and TripWalk', () {
    const leaveRule = Rule(
      id: 'l1',
      line: '040',
      variant: 'v1',
      stopIndex: 2,
      stopId: 's1',
      stopName: 'ΣΥΝΤΑΓΜΑ',
      mode: AlertMode.minutes,
      n: 10,
      days: 0,
      startMin: 0,
      endMin: 0,
      untilS: 9999999999,
      kind: RuleKind.leave,
    );

    test('Rule serializes marginMin, dynamicWalk, fallbackWalkMin backward-compatibly', () {
      expect(leaveRule.marginMin, 3);
      expect(leaveRule.dynamicWalk, isTrue);
      expect(leaveRule.fallbackWalkMin, isNull);
      expect(leaveRule.toJson().containsKey('marginMin'), isFalse);
      expect(leaveRule.toJson().containsKey('dynamicWalk'), isFalse);

      final oldArrive = Rule.fromJson(const {
        'id': 'a1',
        'line': '040',
        'variant': 'v1',
        'stopIndex': 1,
        'stopId': 's1',
        'stopName': 'S',
        'mode': 'minutes',
        'n': 5,
      });
      expect(oldArrive.marginMin, 3);
      expect(oldArrive.dynamicWalk, isFalse);
      expect(oldArrive.fallbackWalkMin, isNull);

      final custom = leaveRule.copyWith(marginMin: 4, dynamicWalk: false, fallbackWalkMin: 6);
      final restored = Rule.fromJson(custom.toJson());
      expect(restored.marginMin, 4);
      expect(restored.dynamicWalk, isFalse);
      expect(restored.fallbackWalkMin, 6);
      expect(restored, custom);
    });

    test('evaluateDynamicLeave transitions from timetable range -> stale range -> fresh exact GPS', () {
      debugLocale = greek;
      final stopPt = _north(300);
      final mePt = _north(0); // 300 m straight -> ceil(300*1.3/75) = 6 min walk, +3 min margin = 9 min (540s)

      // 3. Timetable fallback (+60s observed delay): 900 + 60 - 540 = 420s ±120s -> 5–9′
      final sched = evaluateDynamicLeave(
        rule: leaveRule,
        nowS: 1000,
        me: mePt,
        stopPt: stopPt,
        timetableEtaS: 900,
        observedDelayS: 60,
      )!;
      expect(sched.confidence, LeaveConfidence.scheduled);
      expect(sched.walkMin, 6);
      expect(sched.lowS, 300);
      expect(sched.midS, 420);
      expect(sched.highS, 540);
      expect(leaveCountdownText(sched), 'Φύγε σε 5–9′');

      // 2. Stale/projected GPS (age 195s -> between 90s and 300s): widened range
      final proj = evaluateDynamicLeave(
        rule: leaveRule,
        nowS: 1000,
        me: mePt,
        stopPt: stopPt,
        vehicleEtaS: 780,
        vehiclePositionAt: 1000 - 195,
      )!;
      expect(proj.confidence, LeaveConfidence.estimated);
      expect(proj.midS, 240);
      expect(proj.lowS, lessThan(proj.midS));
      expect(proj.highS, greaterThan(proj.midS));
      expect(leaveCountdownText(proj), contains('–'));

      // 1. Fresh GPS (age 20s <= 90s): exact
      final fresh = evaluateDynamicLeave(
        rule: leaveRule,
        nowS: 1000,
        me: mePt,
        stopPt: stopPt,
        vehicleEtaS: 780,
        vehiclePositionAt: 1000 - 20,
      )!;
      expect(fresh.confidence, LeaveConfidence.live);
      expect(fresh.lowS, 240);
      expect(fresh.midS, 240);
      expect(fresh.highS, 240);
      expect(leaveCountdownText(fresh), 'Φύγε σε 4′');

      // Already at the stop (<= 50m)
      final here = evaluateDynamicLeave(
        rule: leaveRule,
        nowS: 1000,
        me: _north(270),
        stopPt: stopPt,
        vehicleEtaS: 300,
        vehiclePositionAt: 990,
      )!;
      expect(here.atStop, isTrue);
      expect(here.walkMin, 0);
    });

    test('leaveDelaySlipS fires once at >= 3 min delay after leaveNow', () {
      expect(
        leaveDelaySlipS(initialEtaS: 600, initialAtS: 1000, currentEtaS: 660, nowS: 1060, alreadyNotified: false),
        isNull, // +120s (< 180s)
      );
      expect(
        leaveDelaySlipS(initialEtaS: 600, initialAtS: 1000, currentEtaS: 720, nowS: 1060, alreadyNotified: false),
        180, // +180s (>= 180s)
      );
      expect(
        leaveDelaySlipS(initialEtaS: 600, initialAtS: 1000, currentEtaS: 900, nowS: 1060, alreadyNotified: true),
        isNull, // already sent once
      );
    });

    test('TripWalk uses live GPS distance for walkS and live busEtaS for busS', () {
      final trip = Itinerary(departAt: 0, arriveAt: 1000, legs: [
        PlanLeg(kind: 'walk', departAt: 0, arriveAt: 600, toStop: 'ΣΥΝΤΑΓΜΑ', fromAt: _north(0), toAt: _north(300)),
        PlanLeg(kind: 'ride', line: '040', mode: 'bus', departAt: 700, arriveAt: 1000, fromStop: 'ΣΥΝΤΑΓΜΑ', toStop: 'ΟΜΟΝΟΙΑ', fromAt: _north(300), toAt: _north(2000)),
      ]);
      const run = TripRun(leg: 0, phase: TripPhase.walk);
      final card = tripCard(trip, run, TripTick(now: 0, me: _north(150), busEtaS: 420)) as TripWalk;
      // 150m * 1.3 / 75 m/min * 60s = 156s
      expect(card.walkS, closeTo(156, 2));
      expect(card.busS, 420);
    });
  });

  group('Pack 4: VehiclePanel stale warning & QualityPill inline summary', () {
    testWidgets('VehiclePanel shows stale warning when GPS age > 90s', (t) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final client = MockClient((r) async {
        final f = r.url.host == 'transit.haroldpoi.dev' ? 'line-040.json' : 'lines-040.json';
        return http.Response(
          File('test/fixtures/$f').readAsStringSync(),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final api = Api(client: client, cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
      final hub = LiveHub(api, clockMs: () => (1791187847 + 100) * 1000); // >90s stale
      addTearDown(hub.dispose);

      await t.pumpWidget(Deps(
        store: AppStore(prefs),
        live: hub,
        api: api,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(body: VehiclePanel(line: '040', vehicleId: '44548', scroll: ScrollController())),
        ),
      ));
      await _settle(t, () => find.byKey(const ValueKey('vehicleStaleWarning')).evaluate().isNotEmpty);
      expect(find.byKey(const ValueKey('vehicleStaleWarning')), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('QualityPill shows compact inline summary figure next to title and animates size', (t) async {
      debugLocale = greek;
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final dayRe = RegExp(r'/days/(\d{4}-\d{2}-\d{2})\.json$');
      final client = MockClient((r) async {
        final dayMatch = dayRe.firstMatch(r.url.path);
        if (dayMatch != null) {
          return http.Response(
            jsonEncode({
              'version': 1,
              'date': dayMatch[1],
              'headways': {
                'from_h': 7,
                'to_h': 21,
                'by_line': [
                  {'line': '040', 'dir': 0, 'n': 90, 'mean_headway_s': 540, 'median_headway_s': 450, 'cv_h': 0.5, 'wait_min': 6.0, 'ewt_min': 1, 'off_headway_share': 0.2, 'los': 'C'},
                ],
              },
              'origin_otp': {
                'early_s': 60,
                'late_s': 300,
                'by_line': [
                  {'line': '601', 'runs': 25, 'measured': 25, 'on_time': 21, 'early': 1, 'late': 3, 'share': 0.84},
                ],
              },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (r.url.path.endsWith('/schedule')) {
          return http.Response(
            jsonEncode({
              'directions': [
                {'direction': 0, 'headsign': 'ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ', 'departures': []},
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('', 404);
      });
      final api = Api(client: client, cache: DiskCache(dir: Directory.systemTemp.createTempSync()));
      final hub = LiveHub(api);
      addTearDown(hub.dispose);

      // Frequent line -> '~6′'
      await t.pumpWidget(Deps(
        store: AppStore(prefs),
        live: hub,
        api: api,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          locale: greek,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const Scaffold(body: QualityPill(line: '040', headsign: 'ΠΕΙΡΑΙΑΣ - ΣΥΝΤΑΓΜΑ')),
        ),
      ));
      await _settle(t, () => find.byKey(const ValueKey('qualityInlineSummary')).evaluate().isNotEmpty);
      expect(find.byType(AnimatedSize), findsOneWidget);
      expect(find.text('~6′'), findsOneWidget);

      // Sparse OTP line -> '84%'
      await t.pumpWidget(Deps(
        store: AppStore(prefs),
        live: hub,
        api: api,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          locale: greek,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const Scaffold(body: QualityPill(line: '601')),
        ),
      ));
      await _settle(t, () => find.text('84%').evaluate().isNotEmpty);
      expect(find.text('84%'), findsOneWidget);
    });
  });
}
