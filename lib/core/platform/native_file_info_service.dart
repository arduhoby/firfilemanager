import 'dart:io';

/// Opens the operating system's native file information UI when available.
class NativeFileInfoService {
  const NativeFileInfoService._();

  static Future<bool> show(String path) async {
    if (!Platform.isMacOS) return false;
    final file = File(path);
    if (!file.existsSync() && !Directory(path).existsSync()) return false;

    try {
      final result = await Process.run('/usr/bin/osascript', [
        '-e',
        'on run argv',
        '-e',
        'tell application "Finder" to open information window of '
            '(POSIX file (item 1 of argv) as alias)',
        '-e',
        'end run',
        path,
      ]).timeout(const Duration(seconds: 10));
      return result.exitCode == 0;
    } on Object {
      return false;
    }
  }
}
