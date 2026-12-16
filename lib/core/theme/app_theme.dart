import 'dart:ui';

import 'package:flutter/material.dart';

import 'fir_colors.dart';

/// Theme mode preference
enum AppThemeMode { light, dark, system }

/// Material 3 theme built on the Fir palette ([FirPalette]).
///
/// Fir's brand colour is turquoise (Turkuaz): deep turquoise on snow (Kar) in
/// light mode, bright turquoise on bark (Kabuk) in dark mode. Archive work
/// uses resin (Reçine), progress tracks soft turquoise (Köpük). Colours with
/// a meaning ColorScheme has no slot for live in [FirColors].
class AppTheme {
  AppTheme._();

  // ─── Colour schemes ─────────────────────────────────────────────

  static final ColorScheme _lightScheme = ColorScheme.fromSeed(
    seedColor: FirPalette.turquoise,
    brightness: Brightness.light,
    primary: FirPalette.turquoise,
    onPrimary: Colors.white,
    tertiary: FirPalette.resinDeep,
    surface: FirPalette.snow,
    onSurface: const Color(0xFF1B1D1A),
    surfaceContainerLowest: Colors.white,
    surfaceContainerLow: const Color(0xFFF0F2EE),
    surfaceContainer: const Color(0xFFEAEDE8),
    surfaceContainerHigh: const Color(0xFFE4E8E2),
    surfaceContainerHighest: const Color(0xFFDEE3DC),
  );

  static final ColorScheme _darkScheme = ColorScheme.fromSeed(
    seedColor: FirPalette.turquoise,
    brightness: Brightness.dark,
    primary: FirPalette.turquoiseBright,
    onPrimary: const Color(0xFF00363D),
    secondary: FirPalette.foam,
    tertiary: FirPalette.resin,
    surface: FirPalette.bark,
    onSurface: const Color(0xFFF1F0EA),
    surfaceContainerLowest: const Color(0xFF282724),
    surfaceContainerLow: const Color(0xFF33322E),
    surfaceContainer: const Color(0xFF42413C),
    surfaceContainerHigh: const Color(0xFF4A4944),
    surfaceContainerHighest: const Color(0xFF53524C),
  );

  static ThemeData get light =>
      _build(_lightScheme, FirColors.light, scaffold: const Color(0xFFECEFEA));

  static ThemeData get dark =>
      _build(_darkScheme, FirColors.dark, scaffold: const Color(0xFF2E2D2A));

  // ─── Shared component styling ──────────────────────────────────

  static ThemeData _build(
    ColorScheme scheme,
    FirColors fir, {
    required Color scaffold,
  }) {
    final isDark = scheme.brightness == Brightness.dark;
    final hairline = BorderSide(color: fir.hairline, width: 0.5);
    final inverseText = TextStyle(color: scheme.onInverseSurface);

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      extensions: [fir],
      scaffoldBackgroundColor: scaffold,
      canvasColor: scheme.surface,
      dividerColor: fir.hairline,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      visualDensity: VisualDensity.adaptivePlatformDensity,
      fontFamily: 'SF Pro',
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
          letterSpacing: -0.2,
        ),
        iconTheme: IconThemeData(color: scheme.onSurface),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: hairline,
        ),
        color: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shadowColor: fir.shadow,
      ),
      listTileTheme: const ListTileThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(10)),
        ),
        minVerticalPadding: 4,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerLowest,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: hairline,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: hairline,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: fir.hairline,
        thickness: 0.5,
        space: 1,
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(8)),
          ),
          padding: const EdgeInsets.all(6),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(8)),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(10)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          elevation: 0,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: fir.progressTrack,
        circularTrackColor: Colors.transparent,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: inverseText.copyWith(fontSize: 13),
        actionTextColor: scheme.inversePrimary,
        elevation: 8,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: scheme.inverseSurface.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(7),
        ),
        textStyle: inverseText.copyWith(fontSize: 11.5),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        waitDuration: const Duration(milliseconds: 400),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbVisibility: WidgetStateProperty.all(true),
        interactive: true,
        thickness: WidgetStateProperty.all(8),
        radius: const Radius.circular(4),
        thumbColor: WidgetStateProperty.all(
          scheme.onSurface.withValues(alpha: 0.35),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: scheme.surfaceContainerLowest.withValues(alpha: 0.97),
        elevation: isDark ? 12 : 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: hairline,
        ),
        textStyle: TextStyle(fontSize: 13, color: scheme.onSurface),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: isDark
            ? scheme.surfaceContainerLow
            : scheme.surfaceContainerLowest,
        elevation: isDark ? 20 : 16,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: hairline,
        ),
        titleTextStyle: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
        ),
      ),
    );
  }

  // ─── Glass Effect Helpers ───────────────────────────────────────

  /// Blur sigma for glass effect
  static const double glassBlurSigma = 28.0;

  /// Glass effect colour for light mode: snow, translucent
  static const Color glassLight = Color(0xC8F6F7F4);

  /// Glass effect colour for dark mode: bark, translucent
  static const Color glassDark = Color(0xC83B3A36);

  /// Border colour for glass surfaces in light mode
  static const Color glassBorderLight = Color(0x281B1D1A);

  /// Border colour for glass surfaces in dark mode
  static const Color glassBorderDark = Color(0x30F1F0EA);

  /// Get the appropriate glass colour for the given brightness
  static Color glassColor(Brightness brightness) =>
      brightness == Brightness.light ? glassLight : glassDark;

  /// Get the appropriate glass border colour for the given brightness
  static Color glassBorderColor(Brightness brightness) =>
      brightness == Brightness.light ? glassBorderLight : glassBorderDark;

  /// Create a glass blur filter
  static ImageFilter glassFilter({double? sigma}) => ImageFilter.blur(
    sigmaX: sigma ?? glassBlurSigma,
    sigmaY: sigma ?? glassBlurSigma,
  );

  // ─── Glass surface gradients ───────────────────────────────────

  /// Subtle gradient for glass cards/panels in light mode
  static const Gradient glassGradientLight = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xF8FBFCFA), Color(0xECF0F2EE)],
  );

  /// Subtle gradient for glass cards/panels in dark mode
  static const Gradient glassGradientDark = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xE842413C), Color(0xE033322E)],
  );

  static Gradient glassGradient(Brightness brightness) =>
      brightness == Brightness.light ? glassGradientLight : glassGradientDark;
}
