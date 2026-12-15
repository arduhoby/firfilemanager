import 'dart:convert';

import 'package:fir_file_manager/features/settings/api_keys_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'legacy OneDrive secret is removed without changing other providers',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'api_keys': jsonEncode({
          'onedrive': {
            'clientId': 'onedrive-client-id',
            'clientSecret': 'legacy-secret',
          },
          'dropbox': {
            'clientId': 'dropbox-client-id',
            'clientSecret': 'dropbox-secret',
          },
        }),
      });
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final repository = container.read(apiKeysRepositoryProvider.notifier);
      await repository.loaded;

      final state = container.read(apiKeysRepositoryProvider);
      expect(state['onedrive']?.clientId, 'onedrive-client-id');
      expect(state['onedrive']?.clientSecret, isEmpty);
      expect(state['dropbox']?.clientSecret, 'dropbox-secret');

      final persisted =
          jsonDecode(
                (await const FlutterSecureStorage().read(key: 'api_keys'))!,
              )
              as Map<String, dynamic>;
      expect(
        (persisted['onedrive'] as Map<String, dynamic>)['clientSecret'],
        isEmpty,
      );
      expect(
        (persisted['dropbox'] as Map<String, dynamic>)['clientSecret'],
        'dropbox-secret',
      );
    },
  );

  test('saving OneDrive credentials discards a supplied secret', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final repository = container.read(apiKeysRepositoryProvider.notifier);

    await repository.saveKeys(
      'onedrive',
      'onedrive-client-id',
      'must-not-be-stored',
    );

    expect(
      container.read(apiKeysRepositoryProvider)['onedrive']?.clientSecret,
      isEmpty,
    );
  });
}
