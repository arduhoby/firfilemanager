import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'credential_cipher.dart';

/// Holds the single key that seals credentials in the database.
///
/// Only this one short value goes through the platform keychain, so macOS asks
/// for permission at most once instead of once per saved password. When the
/// keychain is unavailable - which is the normal case for an ad-hoc signed
/// macOS build, because such a build has no stable identity the keychain can
/// remember - the key is kept in memory for the session and credentials are
/// re-entered by the user instead of being silently forgotten.
class CredentialKeyStore {
  CredentialKeyStore({
    FlutterSecureStorage? secureStorage,
    this.keychainKey = 'credential_key',
  }) : _secureStorage =
           secureStorage ??
           const FlutterSecureStorage(
             aOptions: AndroidOptions(encryptedSharedPreferences: true),
             mOptions: MacOsOptions(useDataProtectionKeyChain: false),
           );

  final FlutterSecureStorage _secureStorage;
  final String keychainKey;

  CredentialCipher? _cipher;
  Future<CredentialCipher?>? _pending;

  /// The cipher when one is available, without touching the keychain.
  CredentialCipher? get cachedCipher => _cipher;

  /// Resolves the cipher, creating and storing a key on first use.
  ///
  /// Returns `null` when no key can be read or written, so callers must ask
  /// the user for credentials rather than pretending they have none.
  Future<CredentialCipher?> cipher() {
    final cached = _cipher;
    if (cached != null) return Future.value(cached);
    return _pending ??= _resolve();
  }

  Future<CredentialCipher?> _resolve() async {
    try {
      final existing = await _secureStorage.read(key: keychainKey);
      if (existing != null && existing.isNotEmpty) {
        final cipher = CredentialCipher.fromBase64(existing);
        _cipher = cipher;
        return cipher;
      }
      final created = CredentialCipher.generateKeyBase64();
      await _secureStorage.write(key: keychainKey, value: created);
      final cipher = CredentialCipher.fromBase64(created);
      _cipher = cipher;
      return cipher;
    } catch (_) {
      // The keychain refused the request. This is expected for ad-hoc signed
      // builds; the caller falls back to asking the user for the password.
      _pending = null;
      return null;
    }
  }

  /// Drops the cached key, e.g. after the keychain was reset.
  void reset() {
    _cipher = null;
    _pending = null;
  }
}
