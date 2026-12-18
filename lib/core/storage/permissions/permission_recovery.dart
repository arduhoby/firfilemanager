import 'dart:io';

import '../storage_provider.dart';
import '../models/transfer_progress.dart';

/// A safe, user-visible diagnosis for an operation that could not access one
/// or more paths.  No password, token or arbitrary shell command is carried.
enum PermissionRecoveryKind {
  localElevationAvailable,
  remotePermissionDenied,
  notPermissionRelated,
}

class PermissionRecoveryAdvice {
  const PermissionRecoveryAdvice({
    required this.kind,
    required this.path,
    required this.message,
  });

  final PermissionRecoveryKind kind;
  final String? path;
  final String message;

  bool get canRequestElevation =>
      kind == PermissionRecoveryKind.localElevationAvailable;
}

/// Canonical permission classifier. Platform authentication is intentionally
/// separate: the application never asks for, receives or stores an admin/root
/// password. The native helper may act only on a typed
/// [PermissionRecoveryRequest] after this policy permits it.
class PermissionRecoveryPolicy {
  const PermissionRecoveryPolicy._();

  static PermissionRecoveryAdvice classify({
    required StorageProvider provider,
    required Object error,
    String? fallbackPath,
  }) {
    final path = switch (error) {
      StorageException exception => exception.path ?? fallbackPath,
      FileSystemException exception => exception.path ?? fallbackPath,
      _ => fallbackPath,
    };
    final denied = switch (error) {
      StorageException exception =>
        exception.code == StorageException.accessDenied,
      FileSystemException exception => _isAccessDeniedOsError(
        exception.osError,
      ),
      _ => false,
    };
    if (!denied) {
      return PermissionRecoveryAdvice(
        kind: PermissionRecoveryKind.notPermissionRelated,
        path: path,
        message: error.toString().split('\n').first,
      );
    }
    if (provider is! LocalProviderMarker) {
      return PermissionRecoveryAdvice(
        kind: PermissionRecoveryKind.remotePermissionDenied,
        path: path,
        message:
            'Uzak bağlantı erişimi reddetti. Bağlantı hesabının ve '
            'sunucu izinlerinin kontrol edilmesi gerekiyor.',
      );
    }
    return PermissionRecoveryAdvice(
      kind: PermissionRecoveryKind.localElevationAvailable,
      path: path,
      message:
          'Yerel dosya sistemi erişimi reddetti. İşlem yalnız seçili '
          'yollar için sistem yetkisiyle yeniden denenebilir.',
    );
  }

  static bool _isAccessDeniedOsError(OSError? error) {
    // Windows: ERROR_ACCESS_DENIED (5), macOS/POSIX: EACCES (13), EPERM (1).
    return switch (error?.errorCode) {
      1 || 5 || 13 => true,
      _ => false,
    };
  }

  static PermissionRecoveryRequest? recoveryRequest({
    required StorageProvider provider,
    required Object error,
    required PermissionRecoveryOperation operation,
    required List<String> sourcePaths,
    String? destinationPath,
    List<String> targetPaths = const [],
  }) {
    final advice = classify(
      provider: provider,
      error: error,
      fallbackPath: sourcePaths.isEmpty ? destinationPath : sourcePaths.first,
    );
    if (!advice.canRequestElevation) return null;
    return PermissionRecoveryRequest(
      operation: operation,
      sourcePaths: List.unmodifiable(sourcePaths),
      inaccessiblePaths: [if (advice.path != null) advice.path!],
      destinationPath: destinationPath,
      targetPaths: List.unmodifiable(targetPaths),
    );
  }
}

/// Avoids importing a concrete provider into generic policy code. The local
/// provider implements this marker; all network/cloud providers remain remote.
abstract interface class LocalProviderMarker {}
