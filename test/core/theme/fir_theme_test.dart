import 'dart:math' as math;

import 'package:fir_file_manager/core/theme/app_theme.dart';
import 'package:fir_file_manager/core/theme/fir_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// WCAG contrast ratio between two opaque colours.
double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  for (final (name, theme) in [
    ('light', AppTheme.light),
    ('dark', AppTheme.dark),
  ]) {
    group('$name theme', () {
      final scheme = theme.colorScheme;
      final fir = theme.extension<FirColors>();

      test('carries the semantic colours', () {
        expect(fir, isNotNull);
      });

      test('text is readable on every surface it sits on', () {
        expect(contrast(scheme.onSurface, scheme.surface), greaterThan(7));
        expect(contrast(scheme.onPrimary, scheme.primary), greaterThan(4.5));
        expect(
          contrast(scheme.onSurfaceVariant, scheme.surface),
          greaterThan(4.5),
        );
        expect(
          contrast(scheme.onSurface, fir!.floatingSurface.withAlpha(255)),
          greaterThan(7),
        );
      });

      test('status colours stand out from the panel they are drawn on', () {
        final panel = fir!.floatingSurface.withAlpha(255);
        for (final (label, color) in [
          ('archive', fir.archive),
          ('success', fir.success),
          ('file progress', fir.fileProgress),
          ('primary', scheme.primary),
        ]) {
          expect(contrast(color, panel), greaterThan(3), reason: label);
        }
      });

      test('archive work and success are told apart from the accent', () {
        expect(fir!.archive, isNot(scheme.primary));
        expect(fir.success, isNot(scheme.primary));
        expect(fir.archive, isNot(fir.success));
        // The current-file bar sits next to the overall bar in primary.
        expect(fir.fileProgress, isNot(scheme.primary));
      });
    });
  }

  // Fir's brand colour is turquoise: deep in light mode, bright in dark.
  test('light theme is built on the fir palette', () {
    final scheme = AppTheme.light.colorScheme;
    expect(scheme.primary, FirPalette.turquoise);
    expect(scheme.surface, FirPalette.snow);
    // Resin itself is too light for icons on a light panel (2.9:1), so light
    // mode draws archive work one step deeper.
    expect(
      AppTheme.light.extension<FirColors>()!.archive,
      FirPalette.resinDeep,
    );
    expect(AppTheme.dark.extension<FirColors>()!.archive, FirPalette.resin);
  });

  test('dark theme sits on the bark surface', () {
    expect(AppTheme.dark.colorScheme.surface, FirPalette.bark);
    expect(AppTheme.dark.colorScheme.primary, FirPalette.turquoiseBright);
    expect(AppTheme.dark.colorScheme.brightness, Brightness.dark);
  });

  test('semantic colours interpolate for animated theme changes', () {
    final light = AppTheme.light.extension<FirColors>()!;
    final dark = AppTheme.dark.extension<FirColors>()!;
    expect(light.lerp(dark, 0).archive, light.archive);
    expect(light.lerp(dark, 1).archive, dark.archive);
    expect(FirColors.of(ThemeData()), isA<FirColors>());
  });
}
