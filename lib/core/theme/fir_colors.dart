import 'package:flutter/material.dart';

/// The Fir palette the theme is built from: turquoise on snow and bark.
abstract final class FirPalette {
  /// Turkuaz: Fir's brand colour, primary in light mode.
  static const turquoise = Color(0xFF00838F);

  /// Bright turquoise, primary on dark surfaces.
  static const turquoiseBright = Color(0xFF00E5FF);

  /// Köpük: soft turquoise foam; the dark secondary and progress track.
  static const foam = Color(0xFF8FD3D8);

  /// Reçine: archive work (zip/unzip) and warnings on dark surfaces.
  static const resin = Color(0xFFC98A2B);

  /// Resin one step deeper, readable on light surfaces.
  static const resinDeep = Color(0xFFA86F1A);

  /// Kar: the light surface.
  static const snow = Color(0xFFF6F7F4);

  /// Kabuk: bark, the dark surface.
  static const bark = Color(0xFF3B3A36);
}

/// Colours with a meaning that ColorScheme has no slot for.
///
/// Read them with [FirColors.of]; shell and progress code never writes a
/// literal colour (see test/quality/theme_colour_guard_test.dart).
@immutable
class FirColors extends ThemeExtension<FirColors> {
  const FirColors({
    required this.archive,
    required this.success,
    required this.fileProgress,
    required this.progressTrack,
    required this.floatingSurface,
    required this.hairline,
    required this.subtleFill,
    required this.raisedFill,
    required this.shadow,
  });

  /// Zip, unzip and other archive work.
  final Color archive;

  /// Finished, resumed, verified.
  final Color success;

  /// The current-file bar, next to the overall bar in [ColorScheme.primary].
  final Color fileProgress;

  /// The unfilled part of a progress bar.
  final Color progressTrack;

  /// Panels that float over the file lists: progress panel, mini box,
  /// function bar.
  final Color floatingSurface;

  /// Dividers and thin outlines.
  final Color hairline;

  /// Quiet background of a toolbar or tab strip.
  final Color subtleFill;

  /// A selected chip or tab on top of [subtleFill].
  final Color raisedFill;

  /// Drop shadow under floating panels.
  final Color shadow;

  static const light = FirColors(
    archive: FirPalette.resinDeep,
    success: Color(0xFF2F7D46),
    fileProgress: Color(0xFF2F6FB0),
    progressTrack: Color(0x408FD3D8),
    floatingSurface: Color(0xF4FBFCFA),
    hairline: Color(0x1F1B1D1A),
    subtleFill: Color(0x0D1B1D1A),
    raisedFill: Color(0xFFFFFFFF),
    shadow: Color(0x331B1D1A),
  );

  static const dark = FirColors(
    archive: FirPalette.resin,
    success: Color(0xFF7CC79A),
    fileProgress: Color(0xFF8AB4F8),
    progressTrack: Color(0x4D8FD3D8),
    floatingSurface: Color(0xF42C2B28),
    hairline: Color(0x2EF1F0EA),
    subtleFill: Color(0x1AF1F0EA),
    raisedFill: Color(0xFF4A4944),
    shadow: Color(0x66000000),
  );

  /// The theme's colours, or the matching default for a theme built
  /// without them (tests, previews).
  static FirColors of(ThemeData theme) =>
      theme.extension<FirColors>() ??
      (theme.brightness == Brightness.dark ? dark : light);

  @override
  FirColors copyWith({
    Color? archive,
    Color? success,
    Color? fileProgress,
    Color? progressTrack,
    Color? floatingSurface,
    Color? hairline,
    Color? subtleFill,
    Color? raisedFill,
    Color? shadow,
  }) => FirColors(
    archive: archive ?? this.archive,
    success: success ?? this.success,
    fileProgress: fileProgress ?? this.fileProgress,
    progressTrack: progressTrack ?? this.progressTrack,
    floatingSurface: floatingSurface ?? this.floatingSurface,
    hairline: hairline ?? this.hairline,
    subtleFill: subtleFill ?? this.subtleFill,
    raisedFill: raisedFill ?? this.raisedFill,
    shadow: shadow ?? this.shadow,
  );

  @override
  FirColors lerp(ThemeExtension<FirColors>? other, double t) {
    if (other is! FirColors) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return FirColors(
      archive: mix(archive, other.archive),
      success: mix(success, other.success),
      fileProgress: mix(fileProgress, other.fileProgress),
      progressTrack: mix(progressTrack, other.progressTrack),
      floatingSurface: mix(floatingSurface, other.floatingSurface),
      hairline: mix(hairline, other.hairline),
      subtleFill: mix(subtleFill, other.subtleFill),
      raisedFill: mix(raisedFill, other.raisedFill),
      shadow: mix(shadow, other.shadow),
    );
  }
}
