/// A normalized remote-transfer failure that the UI can act on without parsing
/// provider-specific text in multiple screens.
enum RemoteTransferFailureKind { fileTooLarge }

class RemoteTransferFailure {
  const RemoteTransferFailure({
    required this.kind,
    required this.message,
    this.protocolStatus,
  });

  final RemoteTransferFailureKind kind;
  final String message;
  final int? protocolStatus;
}

/// Converts only unambiguous provider responses to user-actionable failures.
///
/// Quota, disk-full, permission and generic FTP 552 failures deliberately do
/// not match here: suggesting file splitting for those conditions would be
/// misleading and can create unnecessary part families.
class RemoteTransferFailureClassifier {
  const RemoteTransferFailureClassifier._();

  static RemoteTransferFailure? classify(Object error) {
    final message = error.toString();
    final normalized = message.toLowerCase();

    if (_containsHttp413(normalized) ||
        normalized.contains('request entity too large') ||
        normalized.contains('payload too large')) {
      return RemoteTransferFailure(
        kind: RemoteTransferFailureKind.fileTooLarge,
        message: message,
        protocolStatus: 413,
      );
    }

    // FTP 552 is also used for quota failures.  Treat it as a size limit only
    // when the server's explanatory text is explicit.
    if (RegExp(r'\b552\b').hasMatch(normalized) &&
        (normalized.contains('file size') ||
            normalized.contains('too large') ||
            normalized.contains('maximum size') ||
            normalized.contains('size limit'))) {
      return RemoteTransferFailure(
        kind: RemoteTransferFailureKind.fileTooLarge,
        message: message,
        protocolStatus: 552,
      );
    }

    if (normalized.contains('maxfilesizeexceeded') ||
        normalized.contains('status_file_too_large') ||
        normalized.contains('efbig') ||
        normalized.contains('file too large') ||
        normalized.contains('maximum file size')) {
      return RemoteTransferFailure(
        kind: RemoteTransferFailureKind.fileTooLarge,
        message: message,
      );
    }

    return null;
  }

  static bool _containsHttp413(String text) =>
      RegExp(r'(^|[^0-9])413([^0-9]|$)').hasMatch(text);
}
