import 'dart:async';

import 'models/transfer_progress.dart';

/// Optional capability for providers that can overwrite a file's contents
/// in place (no temp files, no re-upload) before deletion.
///
/// Providers that only expose streaming writes keep using the generic
/// zero-fill fallback in the operation service.
abstract interface class SecureEraseCapable {
  /// Overwrites every byte of the file at [path] with zeros in place,
  /// preserving the file's size, so the previous contents can no longer be
  /// recovered from the freed blocks.
  ///
  /// Emits [TransferProgress] updates and honours [cancelToken]. Directory
  /// recursion is handled by the operation service, which calls this method
  /// per file.
  Stream<TransferProgress> secureErase(
    String path, {
    CancelToken? cancelToken,
  });
}