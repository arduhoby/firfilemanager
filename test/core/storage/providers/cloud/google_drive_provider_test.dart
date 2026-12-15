import 'package:fir_file_manager/core/storage/models/connection_profile.dart';
import 'package:fir_file_manager/core/storage/providers/cloud/google_drive_provider.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Google Drive credential resolution', () {
    test('uses the fallback when the override is null or blank', () {
      const fallback = 'configured-client-id.apps.googleusercontent.com';

      expect(
        GoogleDriveProvider.resolveCredential(
          override: null,
          fallback: fallback,
        ),
        fallback,
      );
      expect(
        GoogleDriveProvider.resolveCredential(override: '', fallback: fallback),
        fallback,
      );
      expect(
        GoogleDriveProvider.resolveCredential(
          override: '   ',
          fallback: fallback,
        ),
        fallback,
      );
    });

    test('uses a non-blank explicit override', () {
      expect(
        GoogleDriveProvider.resolveCredential(
          override: '  custom-client-id.apps.googleusercontent.com  ',
          fallback: 'configured-client-id.apps.googleusercontent.com',
        ),
        'custom-client-id.apps.googleusercontent.com',
      );
    });

    test(
      'keeps an explicit placeholder so configuration errors remain visible',
      () {
        expect(
          GoogleDriveProvider.resolveCredential(
            override: 'YOUR_GOOGLE_DRIVE_CLIENT_ID',
            fallback: 'configured-client-id.apps.googleusercontent.com',
          ),
          'YOUR_GOOGLE_DRIVE_CLIENT_ID',
        );
      },
    );
  });

  test(
    'placeholder OAuth client ID is rejected before browser launch',
    () async {
      final provider = GoogleDriveProvider(
        profile: ConnectionProfile(
          type: ConnectionType.gdrive,
          name: 'Google Drive',
          authMethod: AuthMethod.oauth2,
        ),
        clientId: 'YOUR_GOOGLE_DRIVE_CLIENT_ID',
        clientSecret: 'YOUR_GOOGLE_DRIVE_CLIENT_SECRET',
      );

      await expectLater(
        provider.connect(),
        throwsA(
          isA<StorageException>().having(
            (error) => error.message,
            'message',
            contains('Google Drive OAuth yapılandırılmamış'),
          ),
        ),
      );
    },
  );
}
