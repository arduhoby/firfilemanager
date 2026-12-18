import 'dart:async';

import 'package:fir_file_manager/core/storage/providers/cloud/dropbox_provider.dart';
import 'package:fir_file_manager/core/storage/providers/cloud/google_drive_provider.dart';
import 'package:fir_file_manager/core/storage/providers/cloud/onedrive_provider.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:googleapis/drive/v3.dart' as drive;

/// AGENTS.md §2.6/§4: cloud adapters must never leak raw API exceptions
/// outside layer 6. These tests pin the HTTP-status-to-StorageException-code
/// mapping of every cloud provider.
void main() {
  group('GoogleDriveProvider error mapping', () {
    test('DetailedApiRequestError status codes map to standard codes', () {
      drive.DetailedApiRequestError error(int status) =>
          drive.DetailedApiRequestError(status, 'raw google detail');

      expect(
        GoogleDriveProvider.guardApiCallError(error(404)).code,
        StorageException.notFound,
      );
      expect(
        GoogleDriveProvider.guardApiCallError(error(403)).code,
        StorageException.accessDenied,
      );
      expect(
        GoogleDriveProvider.guardApiCallError(error(401)).code,
        StorageException.authenticationFailed,
      );
      expect(
        GoogleDriveProvider.guardApiCallError(error(503)).code,
        StorageException.networkError,
      );
    });

    test('timeout maps to TIMEOUT and keeps the raw error as cause', () {
      final timeout = TimeoutException('upload timed out', Duration(seconds: 30));
      final mapped = GoogleDriveProvider.guardApiCallError(timeout);
      expect(mapped.code, StorageException.timeout);
      expect(mapped.cause, same(timeout));
    });

    test('existing StorageException passes through unchanged', () {
      final original = StorageException('mine', code: StorageException.notFound);
      expect(GoogleDriveProvider.guardApiCallError(original), same(original));
    });

    test('guardApiCall rethrows the mapped exception, not the raw one', () {
      expect(
        GoogleDriveProvider.guardApiCall<int>(
          () => throw drive.DetailedApiRequestError(404, 'not found body'),
        ),
        throwsA(
          isA<StorageException>().having(
            (e) => e.code,
            'code',
            StorageException.notFound,
          ),
        ),
      );
    });
  });

  group('OneDriveProvider error mapping', () {
    test('Graph status codes map to standard codes; body kept as cause', () {
      final notFound = OneDriveProvider.graphError(404, '{"error":"itemNotFound"}', 'list');
      expect(notFound.code, StorageException.notFound);
      expect(notFound.cause, contains('itemNotFound'));
      expect(notFound.message, isNot(contains('itemNotFound')));

      expect(
        OneDriveProvider.graphError(401, 'token expired', 'stat').code,
        StorageException.authenticationFailed,
      );
      expect(
        OneDriveProvider.graphError(403, 'access denied', 'delete').code,
        StorageException.accessDenied,
      );
      expect(
        OneDriveProvider.graphError(500, 'server error', 'upload').code,
        StorageException.networkError,
      );
    });
  });

  group('DropboxProvider error mapping', () {
    test('status codes map to standard codes', () {
      expect(
        DropboxProvider.dropboxError(401, 'expired token', 'list').code,
        StorageException.authenticationFailed,
      );
      expect(
        DropboxProvider.dropboxError(403, 'no permission', 'delete').code,
        StorageException.accessDenied,
      );
      expect(
        DropboxProvider.dropboxError(
          409,
          '{"error_summary": "path/notFound/.tag"}',
          'stat',
        ).code,
        StorageException.notFound,
      );
      expect(
        DropboxProvider.dropboxError(
          409,
          '{"error_summary": "path/conflict"}',
          'create folder',
        ).code,
        StorageException.alreadyExists,
      );
      expect(
        DropboxProvider.dropboxError(507, 'over quota', 'upload').code,
        StorageException.networkError,
      );
    });
  });
}
