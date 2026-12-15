import 'package:fir_file_manager/core/storage/permissions/permission_recovery.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import 'mock_storage_provider.dart';

void main() {
  test('offers system elevation only for a local access-denied error', () {
    final advice = PermissionRecoveryPolicy.classify(
      provider: LocalProvider(),
      error: StorageException(
        'Access denied',
        code: StorageException.accessDenied,
        path: '/protected/file',
      ),
    );

    expect(advice.kind, PermissionRecoveryKind.localElevationAvailable);
    expect(advice.path, '/protected/file');
    expect(advice.canRequestElevation, isTrue);
  });

  test('does not offer local elevation for a remote access-denied error', () {
    final advice = PermissionRecoveryPolicy.classify(
      provider: MockStorageProvider(displayName: 'SFTP'),
      error: StorageException(
        'Permission denied',
        code: StorageException.accessDenied,
        path: '/remote/private',
      ),
    );

    expect(advice.kind, PermissionRecoveryKind.remotePermissionDenied);
    expect(advice.canRequestElevation, isFalse);
  });
}
