import 'dart:ui';

import 'package:fir_file_manager/core/theme/app_fonts.dart';
import 'package:fir_file_manager/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the theme no longer forces a font the Mac may not have', () {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      expect(theme.textTheme.bodyMedium?.fontFamily, isNot('SF Pro'));
    }
  });

  test('default size keeps the Material type scale unchanged', () {
    final themed = AppFonts.applyMenu(
      AppTheme.light,
      family: null,
      size: AppFonts.defaultSize,
    );
    expect(themed.textTheme.bodyMedium?.fontSize, 14);
    expect(themed.textTheme.titleLarge?.fontSize, 22);
  });

  test('menu font sets family and scales every text style', () {
    final themed = AppFonts.applyMenu(
      AppTheme.light,
      family: 'Menlo',
      size: 16,
    );
    expect(themed.textTheme.bodyMedium?.fontFamily, 'Menlo');
    expect(themed.textTheme.bodyMedium?.fontSize, 16);
    expect(themed.textTheme.titleLarge?.fontSize, closeTo(22 * 16 / 14, 1e-9));
    expect(themed.popupMenuTheme.textStyle?.fontFamily, 'Menlo');
    // Colours from the base theme survive.
    expect(
      themed.textTheme.bodyMedium?.color,
      AppTheme.light.textTheme.bodyMedium?.color,
    );
  });

  test('panel font uses its own size, not the menu size on top', () {
    final menu = AppFonts.applyMenu(AppTheme.light, family: 'Menlo', size: 18);
    final panel = AppFonts.applyPanel(menu, family: 'Courier', size: 12);
    expect(panel.textTheme.bodyMedium?.fontSize, 12);
    expect(panel.textTheme.bodyMedium?.fontFamily, 'Courier');
  });

  test('panel without its own family keeps the menu family', () {
    final menu = AppFonts.applyMenu(AppTheme.light, family: 'Menlo', size: 14);
    final panel = AppFonts.applyPanel(menu, family: null, size: 14);
    expect(panel.textTheme.bodyMedium?.fontFamily, 'Menlo');
  });

  test('panel digits are tabular so sizes and dates line up', () {
    final panel = AppFonts.applyPanel(AppTheme.dark, family: null, size: 14);
    for (final style in [
      panel.textTheme.bodyMedium,
      panel.textTheme.bodySmall,
      panel.textTheme.labelSmall,
    ]) {
      expect(style?.fontFeatures, contains(const FontFeature.tabularFigures()));
    }
  });

  test('sizes outside the supported range are clamped', () {
    expect(AppFonts.clampSize(4), AppFonts.minSize);
    expect(AppFonts.clampSize(99), AppFonts.maxSize);
    expect(AppFonts.clampSize(15), 15);
  });
}
