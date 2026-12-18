import 'package:fir_file_manager/core/storage/remote_transfer_failure.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('RemoteTransferFailureClassifier', () {
    test('recognizes HTTP 413 as a file-size failure', () {
      final result = RemoteTransferFailureClassifier.classify(
        Exception('DioException: 413 Request Entity Too Large'),
      );

      expect(result?.kind, RemoteTransferFailureKind.fileTooLarge);
      expect(result?.protocolStatus, 413);
    });

    test('recognizes explicit FTP file-size limit response', () {
      final result = RemoteTransferFailureClassifier.classify(
        Exception('552 Requested file action aborted: maximum file size'),
      );

      expect(result?.kind, RemoteTransferFailureKind.fileTooLarge);
      expect(result?.protocolStatus, 552);
    });

    test('does not misclassify generic FTP quota failure', () {
      final result = RemoteTransferFailureClassifier.classify(
        Exception('552 Requested file action aborted: quota exceeded'),
      );

      expect(result, isNull);
    });
  });
}
