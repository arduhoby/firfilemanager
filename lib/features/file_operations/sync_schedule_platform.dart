import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The sole platform-dispatch boundary for persisted synchronization schedules.
abstract class SyncSchedulePlatform {
  Future<void> apply({
    required Future<void> Function() linux,
    required Future<void> Function() windows,
    required Future<void> Function() android,
    required Future<void> Function() macos,
    required Future<void> Function() unsupported,
  });

  Future<void> remove({
    required Future<void> Function() linux,
    required Future<void> Function() windows,
    required Future<void> Function() android,
    required Future<void> Function() macos,
  });
}

final syncSchedulePlatformProvider = Provider<SyncSchedulePlatform>(
  (ref) => const NativeSyncSchedulePlatform(),
);

class NativeSyncSchedulePlatform implements SyncSchedulePlatform {
  const NativeSyncSchedulePlatform();

  @override
  Future<void> apply({
    required Future<void> Function() linux,
    required Future<void> Function() windows,
    required Future<void> Function() android,
    required Future<void> Function() macos,
    required Future<void> Function() unsupported,
  }) {
    if (Platform.isLinux) return linux();
    if (Platform.isWindows) return windows();
    if (Platform.isAndroid) return android();
    if (Platform.isMacOS) return macos();
    return unsupported();
  }

  @override
  Future<void> remove({
    required Future<void> Function() linux,
    required Future<void> Function() windows,
    required Future<void> Function() android,
    required Future<void> Function() macos,
  }) {
    if (Platform.isLinux) return linux();
    if (Platform.isWindows) return windows();
    if (Platform.isAndroid) return android();
    if (Platform.isMacOS) return macos();
    return Future.value();
  }
}
