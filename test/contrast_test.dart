// WCAG 2.2 Level AA contrast regression suite:
// - SC 1.4.3 (>= 4.5:1) for all normal text pairs across Tones.light and Tones.dark, badges, and level labels.
// - SC 1.4.11 (>= 3.0:1) for all non-text UI boundaries, grabbers, dots, and chart bars.
// - Live board plate (t.amber on t.plate) stays at WCAG AAA (>= 9.0:1).

import 'package:athens_transit/core/live_quality.dart';
import 'package:athens_transit/core/plan.dart';
import 'package:athens_transit/core/route_steps.dart';
import 'package:athens_transit/ui/levels.dart';
import 'package:athens_transit/ui/muni_panel.dart';
import 'package:athens_transit/ui/quality_pill.dart';
import 'package:athens_transit/ui/theme.dart';
import 'package:athens_transit/ui/trip_focus.dart';
import 'package:athens_transit/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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
        // Tight and best badge washes over every surface.
        for (final (bgName, bg) in surfaces) {
          final tightWash = compositeOver(t.late.withValues(alpha: .03), bg);
          _expectContrast(
            t.late,
            tightWash,
            _aaText,
            '$name tightBadge late on $bgName wash',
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
    }
  });
}
