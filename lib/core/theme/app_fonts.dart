import 'package:flutter/material.dart';

/// Applies the user's menu and panel fonts to a theme.
///
/// The size is the body text size in points; every other style scales with
/// it, so headings keep their proportions. [defaultSize] is Material's own
/// body size, so the default leaves the type scale unchanged.
abstract final class AppFonts {
  static const double defaultSize = 14;
  static const double minSize = 10;
  static const double maxSize = 20;

  static double clampSize(double size) =>
      size.clamp(minSize, maxSize).toDouble();

  /// The whole app: menus, dialogs, sidebar, toolbars. A null [family] keeps
  /// the platform's system font.
  static ThemeData applyMenu(
    ThemeData base, {
    required String? family,
    required double size,
  }) {
    final textTheme = _scaled(base, base.textTheme, family, size);
    final menuStyle = (base.popupMenuTheme.textStyle ?? const TextStyle())
        .copyWith(fontFamily: family, fontSize: clampSize(size) - 1);
    return base.copyWith(
      textTheme: textTheme,
      primaryTextTheme: _scaled(base, base.primaryTextTheme, family, size),
      popupMenuTheme: base.popupMenuTheme.copyWith(textStyle: menuStyle),
    );
  }

  /// The file lists inside the panels. Sizes are set from scratch rather
  /// than on top of the menu size, and digits are tabular so sizes and dates
  /// line up. A null [family] keeps the menu font.
  static ThemeData applyPanel(
    ThemeData menuTheme, {
    required String? family,
    required double size,
  }) {
    final scaled = _scaled(menuTheme, menuTheme.textTheme, family, size);
    TextStyle? tabular(TextStyle? style) =>
        style?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    return menuTheme.copyWith(
      textTheme: scaled.copyWith(
        bodyLarge: tabular(scaled.bodyLarge),
        bodyMedium: tabular(scaled.bodyMedium),
        bodySmall: tabular(scaled.bodySmall),
        labelLarge: tabular(scaled.labelLarge),
        labelMedium: tabular(scaled.labelMedium),
        labelSmall: tabular(scaled.labelSmall),
      ),
    );
  }

  /// [textTheme] with Material's sizes times `size / defaultSize`, and
  /// [family] when given. Colours and weights of [textTheme] are kept.
  static TextTheme _scaled(
    ThemeData theme,
    TextTheme textTheme,
    String? family,
    double size,
  ) {
    final g = theme.typography.englishLike.apply(
      fontSizeFactor: clampSize(size) / defaultSize,
    );
    // Copy only the geometry: Material's geometry styles are not inheriting,
    // so TextTheme.merge would drop the theme's colours.
    TextStyle? sized(TextStyle? style, TextStyle? geometry) =>
        style == null || geometry == null
        ? style ?? geometry
        : style.copyWith(
            fontSize: geometry.fontSize,
            height: geometry.height,
            letterSpacing: geometry.letterSpacing,
          );
    final result = TextTheme(
      displayLarge: sized(textTheme.displayLarge, g.displayLarge),
      displayMedium: sized(textTheme.displayMedium, g.displayMedium),
      displaySmall: sized(textTheme.displaySmall, g.displaySmall),
      headlineLarge: sized(textTheme.headlineLarge, g.headlineLarge),
      headlineMedium: sized(textTheme.headlineMedium, g.headlineMedium),
      headlineSmall: sized(textTheme.headlineSmall, g.headlineSmall),
      titleLarge: sized(textTheme.titleLarge, g.titleLarge),
      titleMedium: sized(textTheme.titleMedium, g.titleMedium),
      titleSmall: sized(textTheme.titleSmall, g.titleSmall),
      bodyLarge: sized(textTheme.bodyLarge, g.bodyLarge),
      bodyMedium: sized(textTheme.bodyMedium, g.bodyMedium),
      bodySmall: sized(textTheme.bodySmall, g.bodySmall),
      labelLarge: sized(textTheme.labelLarge, g.labelLarge),
      labelMedium: sized(textTheme.labelMedium, g.labelMedium),
      labelSmall: sized(textTheme.labelSmall, g.labelSmall),
    );
    return family == null ? result : result.apply(fontFamily: family);
  }
}
