import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Where installed font families are read from.
enum FontPlatform { macos, windows, linux, other }

const nativeFontsChannel = MethodChannel('fir_file_manager/fonts');

/// Lists the font families installed on this computer, for the font picker.
///
/// Flutter's desktop engines resolve installed families by name, so any name
/// returned here can be used as `TextStyle.fontFamily`.
class SystemFontService {
  SystemFontService({
    FontPlatform? platform,
    MethodChannel channel = nativeFontsChannel,
  }) : _platform = platform ?? _currentPlatform(),
       _channel = channel;

  final FontPlatform _platform;
  final MethodChannel _channel;

  static FontPlatform _currentPlatform() {
    if (kIsWeb) return FontPlatform.other;
    if (Platform.isMacOS) return FontPlatform.macos;
    if (Platform.isWindows) return FontPlatform.windows;
    if (Platform.isLinux) return FontPlatform.linux;
    return FontPlatform.other;
  }

  /// Installed families, sorted; empty when they cannot be read. The picker
  /// still offers the system default then, so a failure only shortens the
  /// list.
  Future<List<String>> families() async {
    try {
      switch (_platform) {
        case FontPlatform.macos:
          final names = await _channel.invokeListMethod<String>('families');
          return clean(names ?? const []);
        case FontPlatform.windows:
          // System.Drawing reports family names exactly as GDI resolves them.
          final result = await Process.run('powershell', [
            '-NoProfile',
            '-NonInteractive',
            '-Command',
            'Add-Type -AssemblyName System.Drawing; '
                '(New-Object System.Drawing.Text.InstalledFontCollection)'
                '.Families | ForEach-Object { \$_.Name }',
          ]);
          if (result.exitCode != 0) {
            debugPrint('Font list: powershell exited ${result.exitCode}');
            return const [];
          }
          return parseLines(result.stdout as String);
        case FontPlatform.linux:
          final result = await Process.run('fc-list', [':', 'family']);
          if (result.exitCode != 0) {
            debugPrint('Font list: fc-list exited ${result.exitCode}');
            return const [];
          }
          return parseFcList(result.stdout as String);
        case FontPlatform.other:
          return const [];
      }
    } on PlatformException catch (e) {
      debugPrint('Font list unavailable: ${e.code}');
      return const [];
    } on MissingPluginException {
      debugPrint('Font list unavailable: no native handler');
      return const [];
    } on ProcessException catch (e) {
      debugPrint('Font list unavailable: ${e.executable} not found');
      return const [];
    }
  }

  /// `fc-list : family` prints `Name,Localised name` per line; the first
  /// name is the one fontconfig matches on.
  static List<String> parseFcList(String output) =>
      clean([for (final line in output.split('\n')) line.split(',').first]);

  static List<String> parseLines(String output) =>
      clean(output.split(RegExp(r'\r?\n')));

  /// Trims, drops hidden system families (leading dot) and duplicates
  /// (case ignored), and sorts.
  static List<String> clean(Iterable<String> names) {
    final seen = <String>{};
    final result = <String>[];
    for (final raw in names) {
      final name = raw.trim();
      if (name.isEmpty || name.startsWith('.')) continue;
      if (seen.add(name.toLowerCase())) result.add(name);
    }
    result.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return result;
  }
}

final systemFontServiceProvider = Provider<SystemFontService>(
  (ref) => SystemFontService(),
);

/// Read once per run; installing a font needs an app restart to show up.
final systemFontFamiliesProvider = FutureProvider<List<String>>(
  (ref) => ref.watch(systemFontServiceProvider).families(),
);
