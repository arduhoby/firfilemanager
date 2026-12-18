import 'dart:io';

import 'package:disk_usage/disk_usage.dart';

import '../storage/storage_provider.dart';

enum DiskSpacePlatform { windows, macOS, linux, android, other }

class DiskSpaceProcessResult {
  const DiskSpaceProcessResult({required this.exitCode, required this.stdout});

  final int exitCode;
  final Object stdout;
}

typedef DiskSpaceProcessRunner = Future<DiskSpaceProcessResult> Function(
  String executable,
  List<String> arguments,
);

/// Owns the platform-specific disk-space lookup used by [LocalProvider].
class DiskSpaceInfoAdapter {
  DiskSpaceInfoAdapter({
    DiskSpacePlatform? platform,
    Future<int?> Function(String)? totalSpace,
    Future<int?> Function(String)? freeSpace,
    DiskSpaceProcessRunner? runProcess,
  }) : _platform = platform ?? _currentPlatform(),
       _totalSpace = totalSpace ?? DiskUsage.totalSpace,
       _freeSpace = freeSpace ?? DiskUsage.freeSpace,
       _runProcess = runProcess ?? _systemRun;

  final DiskSpacePlatform _platform;
  final Future<int?> Function(String) _totalSpace;
  final Future<int?> Function(String) _freeSpace;
  final DiskSpaceProcessRunner _runProcess;

  Future<DiskSpaceInfo?> getDiskSpaceInfo(String path) async {
    try {
      final totalBytes = await _totalSpace(path);
      final freeBytes = await _freeSpace(path);
      if (totalBytes != null && freeBytes != null && totalBytes > 0) {
        return _fromBytes(totalBytes, freeBytes);
      }
    } catch (_) {
      // Older builds and unit tests can lack the native disk_usage plugin.
    }

    try {
      switch (_platform) {
        case DiskSpacePlatform.windows:
          return await _readWindowsFallback(path);
        case DiskSpacePlatform.macOS:
        case DiskSpacePlatform.linux:
        case DiskSpacePlatform.android:
          return await _readDfFallback(path);
        case DiskSpacePlatform.other:
          return null;
      }
    } catch (_) {
      return null;
    }
  }

  Future<DiskSpaceInfo?> _readWindowsFallback(String path) async {
    final result = await _runProcess('powershell.exe', [
      '-NoProfile',
      '-NonInteractive',
      '-Command',
      r'& { param([string]$targetPath) $root = [IO.Path]::GetPathRoot([IO.Path]::GetFullPath($targetPath)); $drive = [IO.DriveInfo]::new($root); Write-Output "$($drive.TotalSize) $($drive.AvailableFreeSpace)" }',
      path,
    ]);
    if (result.exitCode != 0) return null;
    final values = result.stdout.toString().trim().split(RegExp(r'\s+'));
    if (values.length < 2) return null;
    final totalBytes = int.tryParse(values[values.length - 2]);
    final freeBytes = int.tryParse(values.last);
    if (totalBytes == null || freeBytes == null || totalBytes <= 0) return null;
    return _fromBytes(totalBytes, freeBytes);
  }

  Future<DiskSpaceInfo?> _readDfFallback(String path) async {
    final executable = _platform == DiskSpacePlatform.android
        ? '/system/bin/df'
        : 'df';
    final result = await _runProcess(executable, ['-Pk', path]);
    if (result.exitCode != 0) return null;
    final lines = result.stdout.toString().trim().split(RegExp(r'\r?\n'));
    final parts = lines.last.trim().split(RegExp(r'\s+'));
    if (parts.length < 4) return null;
    final totalKb = int.tryParse(parts[1]);
    final usedKb = int.tryParse(parts[2]);
    final freeKb = int.tryParse(parts[3]);
    if (totalKb == null || usedKb == null || freeKb == null || totalKb <= 0) {
      return null;
    }
    return DiskSpaceInfo(
      totalBytes: totalKb * 1024,
      freeBytes: freeKb * 1024,
      usedBytes: usedKb * 1024,
    );
  }

  DiskSpaceInfo _fromBytes(int totalBytes, int freeBytes) => DiskSpaceInfo(
    totalBytes: totalBytes,
    freeBytes: freeBytes,
    usedBytes: (totalBytes - freeBytes).clamp(0, totalBytes),
  );

  static DiskSpacePlatform _currentPlatform() {
    if (Platform.isWindows) return DiskSpacePlatform.windows;
    if (Platform.isMacOS) return DiskSpacePlatform.macOS;
    if (Platform.isLinux) return DiskSpacePlatform.linux;
    if (Platform.isAndroid) return DiskSpacePlatform.android;
    return DiskSpacePlatform.other;
  }

  static Future<DiskSpaceProcessResult> _systemRun(
    String executable,
    List<String> arguments,
  ) async {
    final result = await Process.run(executable, arguments);
    return DiskSpaceProcessResult(
      exitCode: result.exitCode,
      stdout: result.stdout as Object,
    );
  }
}
