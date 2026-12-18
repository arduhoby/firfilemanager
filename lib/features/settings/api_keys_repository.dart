import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'api_keys_repository.g.dart';

class ApiKeyCredentials {
  final String clientId;
  final String clientSecret;

  const ApiKeyCredentials({required this.clientId, required this.clientSecret});

  Map<String, dynamic> toJson() => {
    'clientId': clientId,
    'clientSecret': clientSecret,
  };

  factory ApiKeyCredentials.fromJson(Map<String, dynamic> json) =>
      ApiKeyCredentials(
        clientId: json['clientId'] as String? ?? '',
        clientSecret: json['clientSecret'] as String? ?? '',
      );
}

/// Repository for managing cloud OAuth2 Client IDs and Secrets
@Riverpod(keepAlive: true)
class ApiKeysRepository extends _$ApiKeysRepository {
  final _secureStorage = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    // The macOS target is ad-hoc signed for local/portable builds. The modern
    // Data Protection Keychain requires a provisioned Keychain Sharing
    // entitlement, while the legacy macOS Keychain remains encrypted and
    // works without an Apple development certificate.
    mOptions: MacOsOptions(useDataProtectionKeyChain: false),
  );
  late final Future<void> _loaded;

  /// Completes after the encrypted credentials have been restored.
  ///
  /// Consumers that may write credentials must await this first, otherwise an
  /// empty initial state could overwrite values restored from secure storage.
  Future<void> get loaded => _loaded;

  @override
  Map<String, ApiKeyCredentials> build() {
    _loaded = _loadKeys();
    unawaited(_loaded);
    return {};
  }

  Future<void> _loadKeys() async {
    try {
      final json = await _secureStorage.read(key: 'api_keys');
      if (json != null) {
        final map = jsonDecode(json) as Map<String, dynamic>;
        final restored = map.map(
          (key, value) => MapEntry(
            key,
            ApiKeyCredentials.fromJson(value as Map<String, dynamic>),
          ),
        );
        final oneDrive = restored['onedrive'];
        if (oneDrive != null && oneDrive.clientSecret.isNotEmpty) {
          // OneDrive desktop OAuth uses PKCE as a public client. A legacy
          // secret must never be retained or sent after this migration.
          restored['onedrive'] = ApiKeyCredentials(
            clientId: oneDrive.clientId,
            clientSecret: '',
          );
          await _writeKeys(restored);
        }
        state = restored;
      }
    } catch (e, st) {
      debugPrint('Secure Storage Read Error: $e\n$st');
    }
  }

  Future<void> saveKeys(
    String providerKey,
    String clientId,
    String clientSecret,
  ) async {
    await loaded;
    final newCreds = ApiKeyCredentials(
      clientId: clientId,
      // OneDrive is a public desktop OAuth client and must never retain a
      // secret. PKCE protects its authorization-code exchange instead.
      clientSecret: providerKey == 'onedrive' ? '' : clientSecret,
    );
    final newState = Map<String, ApiKeyCredentials>.from(state);
    newState[providerKey] = newCreds;
    state = newState;

    try {
      await _writeKeys(state);
    } catch (e, st) {
      debugPrint('Secure Storage Write Error: $e\n$st');
    }
  }

  Future<void> _writeKeys(Map<String, ApiKeyCredentials> keys) {
    final json = jsonEncode(keys.map((k, v) => MapEntry(k, v.toJson())));
    return _secureStorage.write(key: 'api_keys', value: json);
  }

  ApiKeyCredentials? getKeys(String providerKey) {
    return state[providerKey];
  }
}
