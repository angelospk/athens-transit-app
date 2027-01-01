// WCAG 2.2 Level AA contrast regression suite:
// - SC 1.4.3 (>= 4.5:1) for all normal text pairs across Tones.light and Tones.dark, badges, and level labels.
// - SC 1.4.11 (>= 3.0:1) for all non-text UI boundaries, grabbers, dots, and chart bars.
// - Live board plate (t.amber on t.plate) stays at WCAG AAA (>= 9.0:1).

import 'dart:convert';
import 'dart:io';

import 'package:athens_transit/core/live_quality.dart';
import 'package:athens_transit/core/models.dart';
import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/data/api.dart';
import 'package:athens_transit/data/cache.dart';
import 'package:athens_transit/data/live.dart';
import 'package:athens_transit/data/store.dart';
import 'package:athens_transit/ui/connection_indicator.dart';
import 'package:athens_transit/ui/levels.dart';
import 'package:athens_transit/ui/map_screen.dart'
    show nearStationPillBadgeForTest;
import 'package:athens_transit/ui/map_sel.dart';
import 'package:athens_transit/ui/muni_panel.dart';
import 'package:athens_transit/ui/plan_rows.dart';
import 'package:athens_transit/ui/quality_pill.dart';
import 'package:athens_transit/ui/station_panel.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/trip_focus.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const double _aaText = 4.5;
const double _aaNonText = 3.0;

void _expectContrast(Color fg, Color bg, double minRatio, String label) {
  final ratio = contrastRatio(fg, bg);
  expect(
    ratio,
    greaterThanOrEqualTo(minRatio),
    reason:
        '$label: ${hex(fg)} on ${hex(bg)} measured ${ratio.toStringAsFixed(2)}:1 (expected >= ${minRatio.toStringAsFixed(1)}:1)',
  );
}

void main() {
  final themes = <(String, Brightness, Tones)>[
    ('light', Brightness.light, Tones.light),
    ('dark', Brightness.dark, Tones.dark),
  ];

  group('WCAG 2.2 helpers', () {
    test('relativeLuminance and contrastRatio match WCAG reference values', () {
      expect(relativeLuminance(Colors.black), closeTo(0.0, 1e-6));
      expect(relativeLuminance(Colors.white), closeTo(1.0, 1e-6));
      expect(contrastRatio(Colors.black, Colors.white), closeTo(21.0, 1e-6));
      expect(
        contrastRatio(Tones.light.amber, Tones.light.plate),
        greaterThanOrEqualTo(9.0),
      );
    });

    test('contrastForeground selects dark ink on light fills and white on dark fills', () {
      expect(
        contrastForeground(const Color(0xFF00A651)),
        const Color(0xFF16181B),
      );
      expect(contrastForeground(Tones.dark.accent), const Color(0xFF16181B));
      expect(contrastForeground(const Color(0xFFE2231A)), Colors.white);
      expect(contrastForeground(const Color(0xFF0075BF)), Colors.white);
      expect(
        contrastForeground(const Color(0xFFFFD54F)),
        const Color(0xFF16181B),
      );
      expect(contrastForeground(const Color(0xFF1A56C4)), Colors.white);
    });
  });

  group('Tones SC 1.4.3 text contrast (>= 4.5:1)', () {
    for (final (name, _, t) in themes) {
      test('$name theme text pairs meet WCAG AA', () {
        final surfaces = [
          ('ground', t.ground),
          ('card', t.card),
          ('surface', t.surface),
        ];
        final textTokens = [
          ('ink', t.ink),
          ('muted', t.muted),
          ('accent', t.accent),
          ('late', t.late),
          ('onTime', t.onTime),
        ];
        for (final (fgName, fg) in textTokens) {
          for (final (bgName, bg) in surfaces) {
            _expectContrast(fg, bg, _aaText, '$name $fgName on $bgName');
          }
        }
        _expectContrast(
          t.onAccent,
          t.accent,
          _aaText,
          '$name onAccent on accent',
        );
        _expectContrast(
          t.problemFg,
          t.problemBg,
          _aaText,
          '$name problemFg on problemBg',
        );
        _expectContrast(
          t.ink,
          t.accentSoft,
          _aaText,
          '$name ink on accentSoft',
        );
        _expectContrast(t.ink, t.indicator, _aaText, '$name ink on indicator');
        // Board plate remains AAA (>= 9.0:1).
        _expectContrast(t.amber, t.plate, 9.0, '$name amber on plate (AAA)');
        // Shared warning wash and best badge washes over every surface.
        for (final (bgName, bg) in surfaces) {
          final warningWash = compositeOver(Ds.warningWash(t), bg);
          _expectContrast(
            t.late,
            warningWash,
            _aaText,
            '$name Ds.warningWash late on $bgName',
          );
          final bestWash = compositeOver(t.onTime.withValues(alpha: .12), bg);
          _expectContrast(
            t.onTime,
            bestWash,
            _aaText,
            '$name bestBadge onTime on $bgName wash',
          );
        }
      });
    }

    test('Okabe-Ito line palette meets WCAG AA', () {
      for (var i = 0; i < palette.length; i++) {
        _expectContrast(palette[i].fg, palette[i].bg, _aaText, 'palette[$i]');
      }
    });
  });

  group('Tones SC 1.4.11 non-text contrast (>= 3.0:1)', () {
    for (final (name, b, t) in themes) {
      test(
        '$name theme control borders, grabbers, and chart bars meet WCAG AA',
        () {
          final surfaces = [
            ('ground', t.ground),
            ('card', t.card),
            ('surface', t.surface),
            ('mapGround', t.mapGround),
          ];
          final nonTextTokens = [
            ('outline', t.outline),
            ('grabber', t.grabber),
            ('chartBar', t.chartBar),
          ];
          for (final (tokName, tok) in nonTextTokens) {
            for (final (bgName, bg) in surfaces) {
              _expectContrast(tok, bg, _aaNonText, '$name $tokName on $bgName');
            }
          }
          // Material 3 control outline uses the calibrated Tones.outline token.
          expect(buildTheme(b).colorScheme.outline, t.outline);
          // Decorative dividers (t.rule) remain intentionally faint and separate from control borders (t.outline).
          expect(t.rule, isNot(t.outline));
          expect(contrastRatio(t.rule, t.ground), lessThan(2.0));
          expect(contrastRatio(t.rule, t.card), lessThan(2.0));
          // Median dot (t.ink) remains visible over t.chartBar.
          _expectContrast(
            t.ink,
            t.chartBar,
            _aaNonText,
            '$name ink dot on chartBar',
          );
        },
      );
    }
  });

  group('Quality pill and live level tokens', () {
    for (final (name, b, t) in themes) {
      test(
        '$name theme qualityLevelColor active (>= 4.5:1) and historical (>= 3.0:1)',
        () {
          final surfaces = [
            ('ground', t.ground),
            ('card', t.card),
            ('surface', t.surface),
          ];
          for (final level in [1, 2, 3]) {
            final active = qualityLevelColor(b, level)!;
            final hist = qualityLevelColor(b, level, historical: true)!;
            for (final (bgName, bg) in surfaces) {
              _expectContrast(
                active,
                bg,
                _aaText,
                '$name quality active L$level on $bgName',
              );
              _expectContrast(
                hist,
                bg,
                _aaNonText,
                '$name quality historical L$level on $bgName',
              );
            }
          }
        },
      );

      testWidgets('$name theme levelText meets WCAG AA on all surfaces', (
        tester,
      ) async {
        late Map<QualityLevel, Color> resolved;
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(b),
            home: Builder(
              builder: (context) {
                resolved = {
                  for (final lv in QualityLevel.values)
                    lv: levelText(context, lv),
                };
                return const SizedBox.shrink();
              },
            ),
          ),
        );
        for (final entry in resolved.entries) {
          for (final (bgName, bg) in [
            ('ground', t.ground),
            ('card', t.card),
            ('surface', t.surface),
          ]) {
            _expectContrast(
              entry.value,
              bg,
              _aaText,
              '$name levelText(${entry.key.name}) on $bgName',
            );
          }
        }
      });
    }
  });

  group('Badge and handle widget contrast', () {
    for (final (name, b, t) in themes) {
      testWidgets('$name theme MuniBadge text meets WCAG AA', (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(b),
            home: const Scaffold(body: MuniBadge('Δ1')),
          ),
        );
        final container = tester.widget<Container>(
          find.descendant(
            of: find.byType(MuniBadge),
            matching: find.byType(Container),
          ),
        );
        final bg = (container.decoration! as BoxDecoration).color!;
        final fg = tester.widget<Text>(find.text('Δ1')).style!.color!;
        _expectContrast(fg, bg, _aaText, '$name MuniBadge');
      });

      testWidgets('$name theme SheetHandle meets WCAG AA non-text contrast', (
        tester,
      ) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(b),
            home: const Scaffold(body: SheetHandle()),
          ),
        );
        final container = tester.widget<Container>(
          find.descendant(
            of: find.byType(SheetHandle),
            matching: find.byType(Container),
          ),
        );
        final fg = (container.decoration! as BoxDecoration).color!;
        expect(fg.a, 1.0);
        for (final (bgName, bg) in [
          ('ground', t.ground),
          ('card', t.card),
          ('surface', t.surface),
        ]) {
          _expectContrast(fg, bg, _aaNonText, '$name SheetHandle on $bgName');
        }
      });

      testWidgets(
        '$name theme rideChip selects high-contrast foreground for static rail, fallback accent, suburban, and dynamic planner colors',
        (tester) async {
          const plan = PlanResponse(
            itineraries: [],
            lines: {
              'oasa:T7': {'label': 'T7', 'color': '#F2C94C'},
              'oasa:T6': {'label': 'T6', 'color': '#1F3A93'},
            },
          );
          final cases = <(String, RouteStep, PlanResponse?)>[
            (
              'M1',
              const RouteStep(
                kind: StepKind.metro,
                line: 'M1',
                from: 'A',
                to: 'B',
                min: 5,
              ),
              null,
            ),
            (
              'M2',
              const RouteStep(
                kind: StepKind.metro,
                line: 'M2',
                from: 'A',
                to: 'B',
                min: 5,
              ),
              null,
            ),
            (
              'M3',
              const RouteStep(
                kind: StepKind.metro,
                line: 'M3',
                from: 'A',
                to: 'B',
                min: 5,
              ),
              null,
            ),
            (
              'fallback accent',
              const RouteStep(
                kind: StepKind.metro,
                line: 'M9',
                from: 'A',
                to: 'B',
                min: 5,
              ),
              null,
            ),
            (
              'suburban',
              const RouteStep(
                kind: StepKind.metro,
                line: 'P1',
                from: 'A',
                to: 'B',
                min: 10,
                suburban: true,
              ),
              null,
            ),
            (
              'planner bright',
              const RouteStep(
                kind: StepKind.metro,
                line: 'T7',
                from: 'A',
                to: 'B',
                min: 6,
              ),
              plan,
            ),
            (
              'planner deep',
              const RouteStep(
                kind: StepKind.metro,
                line: 'T6',
                from: 'A',
                to: 'B',
                min: 6,
              ),
              plan,
            ),
          ];

          for (final (label, step, p) in cases) {
            await tester.pumpWidget(
              MaterialApp(
                theme: buildTheme(b),
                home: Scaffold(
                  body: Builder(
                    builder: (context) => rideChip(context, step, plan: p),
                  ),
                ),
              ),
            );
            final container = tester.widget<Container>(
              find.byType(Container).first,
            );
            final bg = (container.decoration! as BoxDecoration).color!;
            final icon = tester.widget<Icon>(find.byType(Icon).first);
            _expectContrast(
              icon.color!,
              bg,
              _aaText,
              '$name rideChip($label) icon',
            );
            if (!step.suburban) {
              final text = tester.widget<Text>(find.text(step.line!));
              _expectContrast(
                text.style!.color!,
                bg,
                _aaText,
                '$name rideChip($label) text',
              );
              if (label == 'fallback accent') {
                expect(text.style!.color, t.onAccent);
              }
            }
          }
        },
      );

      testWidgets(
        '$name theme StationPanel rail departure badges meet WCAG AA for M1, M2, M3, and fallback',
        (tester) async {
          SharedPreferences.setMockInitialValues({});
          final prefs = await SharedPreferences.getInstance();
          final client = MockClient(
            (_) async => http.Response.bytes(
              utf8.encode(
                jsonEncode({
                  'stop': 'ΟΜΟΝΟΙΑ',
                  'indicative': false,
                  'departures': [
                    {
                      'line': 'M1',
                      'headsign': 'ΚΗΦΙΣΙΑ',
                      't': '10:05',
                      'in_s': 300,
                      'route_color': '#00A651',
                    },
                    {
                      'line': 'M2',
                      'headsign': 'ΕΛΛΗΝΙΚΟ',
                      't': '10:06',
                      'in_s': 360,
                      'route_color': '#E2231A',
                    },
                    {
                      'line': 'M3',
                      'headsign': 'ΑΕΡΟΔΡΟΜΙΟ',
                      't': '10:07',
                      'in_s': 420,
                      'route_color': '#0075BF',
                    },
                    {
                      'line': 'M9',
                      'headsign': 'ΚΕΝΤΡΟ',
                      't': '10:08',
                      'in_s': 480,
                    },
                  ],
                }),
              ),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            ),
          );
          final api = Api(
            client: client,
            cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
          );
          await tester.pumpWidget(
            Deps(
              store: AppStore(prefs),
              live: LiveHub(api),
              api: api,
              child: MaterialApp(
                theme: buildTheme(b),
                home: Scaffold(
                  body: StationPanel(
                    sel: const StationSel(
                      'Ομόνοια',
                      (37.984, 23.728),
                      lines: ['M1', 'M2', 'M3', 'M9'],
                    ),
                    ix: null,
                    scroll: ScrollController(),
                  ),
                ),
              ),
            ),
          );
          for (
            var i = 0;
            i < 30 && find.text('M1').evaluate().length < 2;
            i++
          ) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 30)),
            );
            await tester.pump();
          }
          for (final line in ['M1', 'M2', 'M3', 'M9']) {
            final textFinder = find.text(line).last;
            expect(find.text(line), findsAtLeastNWidgets(2));
            final text = tester.widget<Text>(textFinder);
            final container = tester.widget<Container>(
              find
                  .ancestor(of: textFinder, matching: find.byType(Container))
                  .first,
            );
            final bg = (container.decoration! as BoxDecoration).color!;
            final fg = text.style!.color!;
            _expectContrast(fg, bg, _aaText, '$name StationPanel($line)');
            if (line == 'M1') {
              expect(fg, const Color(0xFF16181B));
            }
            if (line == 'M9' && b == Brightness.dark) {
              expect(bg, t.ink);
              expect(fg, const Color(0xFF16181B));
            }
          }
        },
      );

      testWidgets(
        '$name theme MapScreen _PillBadge meets WCAG AA for M1, M2, M3, and fallback',
        (tester) async {
          SharedPreferences.setMockInitialValues({});
          final prefs = await SharedPreferences.getInstance();
          final api = Api(
            client: MockClient((_) async => http.Response('', 404)),
            cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
          );
          final store = AppStore(prefs);
          final live = LiveHub(api);
          final cases = <(String, String?)>[
            ('M1', '#00A651'),
            ('M2', '#E2231A'),
            ('M3', '#0075BF'),
            ('M9', null),
          ];
          for (final (line, hexColor) in cases) {
            await tester.pumpWidget(
              Deps(
                store: store,
                live: live,
                api: api,
                child: MaterialApp(
                  theme: buildTheme(b),
                  home: Scaffold(
                    body: nearStationPillBadgeForTest(
                      line: line,
                      hexColor: hexColor,
                      tones: t,
                    ),
                  ),
                ),
              ),
            );
            final textFinder = find.text(line);
            final text = tester.widget<Text>(textFinder);
            final container = tester.widget<Container>(
              find
                  .ancestor(of: textFinder, matching: find.byType(Container))
                  .first,
            );
            final bg = (container.decoration! as BoxDecoration).color!;
            final fg = text.style!.color!;
            _expectContrast(fg, bg, _aaText, '$name _PillBadge($line)');
            if (line == 'M1') {
              expect(fg, const Color(0xFF16181B));
            }
            if (line == 'M9' && b == Brightness.dark) {
              expect(bg, t.ink);
              expect(fg, const Color(0xFF16181B));
            }
          }
        },
      );

      test(
        '$name theme _BarPainter planBarColors meets WCAG AA for bus, trolley, and rail',
        () {
          const plan = PlanResponse(
            itineraries: [],
            lines: {
              'oasa:040': {'label': '040', 'mode': 'bus'},
              'oasa:2': {'label': '2', 'mode': 'trolley'},
              'stasy:M1': {'label': 'M1', 'mode': 'metro', 'color': '#00A651'},
              'stasy:M2': {'label': 'M2', 'mode': 'metro', 'color': '#E2231A'},
              'stasy:M9': {'label': 'M9', 'mode': 'metro'},
              'stasy:M1w': {
                'label': 'M1',
                'mode': 'metro',
                'color': '#00A651',
                'text_color': '#ffffff',
              },
              'stasy:Y1': {
                'label': 'Y1',
                'mode': 'metro',
                'color': '#FFDD00',
                'text_color': '#1A237E',
              },
            },
          );
          const pt = (37.98, 23.73);
          final legs = <(String, PlanLeg)>[
            (
              'bus',
              const PlanLeg(
                kind: 'ride',
                departAt: 1000,
                arriveAt: 1600,
                fromAt: pt,
                toAt: pt,
                line: 'oasa:040',
                mode: 'bus',
              ),
            ),
            (
              'trolley',
              const PlanLeg(
                kind: 'ride',
                departAt: 1000,
                arriveAt: 1600,
                fromAt: pt,
                toAt: pt,
                line: 'oasa:2',
                mode: 'trolley',
              ),
            ),
            (
              'metro M1 missing text_color',
              const PlanLeg(
                kind: 'ride',
                departAt: 1000,
                arriveAt: 1600,
                fromAt: pt,
                toAt: pt,
                line: 'stasy:M1',
                mode: 'metro',
              ),
            ),
            (
              'metro M2 missing text_color',
              const PlanLeg(
                kind: 'ride',
                departAt: 1000,
                arriveAt: 1600,
                fromAt: pt,
                toAt: pt,
                line: 'stasy:M2',
                mode: 'metro',
              ),
            ),
            (
              'rail fallback accent',
              const PlanLeg(
                kind: 'ride',
                departAt: 1000,
                arriveAt: 1600,
                fromAt: pt,
                toAt: pt,
                line: 'stasy:M9',
                mode: 'metro',
              ),
            ),
            (
              'metro M1 unreadable white text_color',
              const PlanLeg(
                kind: 'ride',
                departAt: 1000,
                arriveAt: 1600,
                fromAt: pt,
                toAt: pt,
                line: 'stasy:M1w',
                mode: 'metro',
              ),
            ),
            (
              'readable preferred text_color kept',
              const PlanLeg(
                kind: 'ride',
                departAt: 1000,
                arriveAt: 1600,
                fromAt: pt,
                toAt: pt,
                line: 'stasy:Y1',
                mode: 'metro',
              ),
            ),
          ];
          for (final (label, leg) in legs) {
            final (bg, fg) = planBarColors(plan, leg, t, t.accent);
            _expectContrast(fg, bg, _aaText, '$name _BarPainter($label)');
            if (label == 'bus' || label == 'trolley') {
              expect(bg, t.accent);
              expect(fg, t.onAccent);
            }
            if (label == 'metro M1 missing text_color' ||
                label == 'metro M1 unreadable white text_color') {
              expect(fg, Colors.black);
            }
            if (label == 'readable preferred text_color kept') {
              expect(fg, const Color(0xFF1A237E));
            }
          }
        },
      );

      testWidgets(
        '$name theme PlanRow _singleRideChip overrides unreadable feed text_color via badgeTextColor',
        (tester) async {
          SharedPreferences.setMockInitialValues({});
          final store = AppStore(await SharedPreferences.getInstance());
          final api = Api(
            client: MockClient((_) async => http.Response('', 404)),
            cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
          );
          final plan = parsePlan({
            'service_day': '2026-12-10',
            'after': 1000,
            'last': false,
            'walk_only': null,
            'sources': [],
            'stops': {
              'stasy:o': {'id': 'stasy:o', 'name': 'ΟΜΟΝΟΙΑ'},
              'stasy:k': {'id': 'stasy:k', 'name': 'ΚΗΦΙΣΙΑ'},
            },
            'lines': {
              'stasy:M1': {
                'id': 'stasy:M1',
                'label': 'M1',
                'mode': 'metro',
                'color': '#00A651',
                'text_color': '#ffffff',
              },
            },
            'itineraries': [
              {
                'depart_at': 1600,
                'arrive_at': 2400,
                'duration_s': 800,
                'transfers': 0,
                'legs': [
                  {
                    'kind': 'ride',
                    'from': {'stop': 'stasy:o', 'lat': 37.98, 'lon': 23.72},
                    'to': {'stop': 'stasy:k', 'lat': 38.07, 'lon': 23.81},
                    'depart_at': 1600,
                    'arrive_at': 2400,
                    'shape': [
                      [37.98, 23.72],
                      [38.07, 23.81],
                    ],
                    'line': 'stasy:M1',
                    'mode': 'metro',
                    'hops': 5,
                  },
                ],
              },
            ],
          })!;
          await tester.pumpWidget(
            Deps(
              store: store,
              live: LiveHub(api),
              api: api,
              child: MaterialApp(
                theme: buildTheme(b),
                home: Scaffold(
                  body: PlanRow(
                    it: plan.itineraries.first,
                    r: plan,
                    ix: const TripIndex(v: '', s: [], l: {}),
                    now: true,
                    onTap: () {},
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          final textFinder = find.text('M1').first;
          final text = tester.widget<Text>(textFinder);
          final container = tester.widget<Container>(
            find
                .ancestor(of: textFinder, matching: find.byType(Container))
                .first,
          );
          final bg = (container.decoration! as BoxDecoration).color!;
          final fg = text.style!.color!;
          expect(bg, const Color(0xFF00A651));
          expect(fg, Colors.black);
          _expectContrast(fg, bg, _aaText, '$name _singleRideChip(M1)');
        },
      );

      test(
        '$name theme loadLineColors uses badgeTextColor to enforce 4.5:1 on feed colors',
        () async {
          operatorColors.value = const {};
          addTearDown(() => operatorColors.value = const {});
          final api = Api(
            client: MockClient(
              (_) async => http.Response(
                jsonEncode({
                  'lines': [
                    {'id': 'M1', 'color': '#00A651', 'text_color': '#ffffff'},
                    {'id': '17', 'color': '#ff9800', 'text_color': '#ffffff'},
                    {
                      'id': 'readable',
                      'color': '#ffdd00',
                      'text_color': '#1a237e',
                    },
                    {
                      'id': 'dark-bad',
                      'color': '#1a237e',
                      'text_color': '#000000',
                    },
                  ],
                }),
                200,
                headers: {'content-type': 'application/json'},
              ),
            ),
            cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
          );
          await loadLineColors(api);
          final colors = operatorColors.value;
          expect(colors['M1']!.fg, Colors.black);
          expect(colors['17']!.fg, Colors.black);
          expect(colors['readable']!.fg, const Color(0xFF1A237E));
          expect(colors['dark-bad']!.fg, Colors.white);
          for (final entry in colors.entries) {
            _expectContrast(
              entry.value.fg,
              entry.value.bg,
              _aaText,
              '$name loadLineColors(${entry.key})',
            );
          }
        },
      );

      testWidgets(
        '$name theme PlanRow _tightBadge and _unconfirmedBadge use Ds.warningWash and meet WCAG AA on quiet rows',
        (tester) async {
          SharedPreferences.setMockInitialValues({});
          final store = AppStore(await SharedPreferences.getInstance());
          final api = Api(
            client: MockClient((_) async => http.Response('', 404)),
            cache: DiskCache(dir: Directory.systemTemp.createTempSync()),
          );
          final plan = parsePlan({
            'service_day': '2026-12-10',
            'after': 1000,
            'last': false,
            'walk_only': null,
            'sources': [],
            'stops': {
              'oasa:1': {'id': 'oasa:1', 'name': 'ΑΦΕΤΗΡΙΑ'},
              'oasa:2': {'id': 'oasa:2', 'name': 'ΣΤΑΣΗ 2'},
              'stasy:o': {'id': 'stasy:o', 'name': 'ΟΜΟΝΟΙΑ'},
              'stasy:s': {'id': 'stasy:s', 'name': 'ΣΥΝΤΑΓΜΑ'},
            },
            'lines': {
              'oasa:550': {'id': 'oasa:550', 'label': '550', 'mode': 'bus'},
              'stasy:M2': {
                'id': 'stasy:M2',
                'label': 'M2',
                'mode': 'metro',
                'color': '#E2231A',
              },
            },
            'itineraries': [
              {
                'depart_at': 1600,
                'arrive_at': 3100,
                'duration_s': 1500,
                'transfers': 1,
                'legs': [
                  {
                    'kind': 'ride',
                    'from': {'stop': 'oasa:1', 'lat': 37.98, 'lon': 23.73},
                    'to': {'stop': 'oasa:2', 'lat': 37.98, 'lon': 23.74},
                    'depart_at': 1600,
                    'arrive_at': 2600,
                    'shape': [
                      [37.98, 23.73],
                      [37.98, 23.74],
                    ],
                    'line': 'oasa:550',
                    'mode': 'bus',
                    'hops': 9,
                    'source': 'timetable',
                    'service_status': 'unconfirmed',
                  },
                  {
                    'kind': 'walk',
                    'from': {'stop': 'oasa:2', 'lat': 37.98, 'lon': 23.74},
                    'to': {'stop': 'stasy:o', 'lat': 37.98, 'lon': 23.72},
                    'depart_at': 2600,
                    'arrive_at': 2800,
                    'shape': [
                      [37.98, 23.74],
                      [37.98, 23.72],
                    ],
                    'distance_m': 100,
                  },
                  {
                    'kind': 'ride',
                    'from': {'stop': 'stasy:o', 'lat': 37.98, 'lon': 23.72},
                    'to': {'stop': 'stasy:s', 'lat': 37.97, 'lon': 23.73},
                    'depart_at': 2890,
                    'arrive_at': 3100,
                    'shape': [
                      [37.98, 23.72],
                      [37.97, 23.73],
                    ],
                    'line': 'stasy:M2',
                    'mode': 'metro',
                    'hops': 2,
                  },
                ],
              },
            ],
          })!;
          await tester.pumpWidget(
            Deps(
              store: store,
              live: LiveHub(api),
              api: api,
              child: MaterialApp(
                theme: buildTheme(b),
                home: Scaffold(
                  body: PlanRow(
                    it: plan.itineraries.first,
                    r: plan,
                    ix: const TripIndex(v: '', s: [], l: {}),
                    now: true,
                    onTap: () {},
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          for (final key in const [
            ValueKey('planTightBadge'),
            ValueKey('planUnconfirmedBadge'),
          ]) {
            final badge = tester.widget<Container>(find.byKey(key));
            final wash = (badge.decoration! as BoxDecoration).color!;
            expect(wash, Ds.warningWash(t));
            final text = tester.widget<Text>(
              find.descendant(of: find.byKey(key), matching: find.byType(Text)),
            );
            // Quiet row sits on t.surface.
            final composited = compositeOver(wash, t.surface);
            _expectContrast(
              text.style!.color!,
              composited,
              _aaText,
              '$name ${key.value} on quiet t.surface row',
            );
          }
        },
      );

      testWidgets(
        '$name theme ConnectionGlyph offline arcs meet WCAG AA non-text contrast on t.surface',
        (tester) async {
          await tester.pumpWidget(
            MaterialApp(
              theme: buildTheme(b),
              home: const Scaffold(
                body: ConnectionGlyph(phase: ConnectionPhase.offline),
              ),
            ),
          );
          final paint = tester.widget<CustomPaint>(
            find.descendant(
              of: find.byType(ConnectionGlyph),
              matching: find.byType(CustomPaint),
            ),
          );
          final painter = paint.painter! as ConnectionSignalPainter;
          expect(painter.offlineArcColor, t.outline);
          expect(painter.offlineArcColor.a, 1.0);
          _expectContrast(
            painter.offlineArcColor,
            t.surface,
            _aaNonText,
            '$name ConnectionGlyph offline arcs on surface',
          );
          // Diagonal slash preserves t.late and also meets >= 3.0:1.
          expect(painter.color, t.late);
          _expectContrast(
            painter.color,
            t.surface,
            _aaNonText,
            '$name ConnectionGlyph offline slash on surface',
          );
        },
      );
    }
  });
}
