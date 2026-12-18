import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../core/database/app_database.dart';
import '../../core/security/credential_cipher.dart';
import '../../core/security/credential_key_store.dart';
import '../../core/database/database_models.dart';
import '../../core/storage/models/connection_profile.dart';
import '../../core/storage/storage_provider_service.dart';

part 'connection_repository.g.dart';

/// Repository for managing saved connection profiles.
///
/// Connection metadata (name, host, port, type) is stored in memory.
/// Credentials (passwords, private keys) are stored in [FlutterSecureStorage]
/// using the platform keychain/keystore.
@Riverpod(keepAlive: true)
class ConnectionRepository extends _$ConnectionRepository {
  final _secureStorage = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    // Keep ad-hoc signed macOS builds compatible with Keychain. Enabling the
    // Data Protection Keychain requires a provisioned Keychain Sharing
    // entitlement and a development/distribution certificate.
    mOptions: MacOsOptions(useDataProtectionKeyChain: false),
  );
  final Completer<void> _loaded = Completer<void>();

  @override
  List<ConnectionProfile> build() {
    unawaited(_loadConnections());
    return [];
  }

  Future<void> get loaded => _loaded.future;

  Future<void> _loadConnections() async {
    try {
      try {
        final database = await AppDatabase.getInstance();
        final storedProfiles = await database.listConnectionProfiles();
        if (storedProfiles.isNotEmpty) {
          state = storedProfiles.map(_profileFromDatabase).toList();
          _startAutoConnect();
          return;
        }
      } catch (_) {
        // First-run migration can still recover from the secure-store backup.
      }

      final json = await _secureStorage.read(key: 'connections');
      if (json != null) {
        final list = (jsonDecode(json) as List)
            .whereType<Map<Object?, Object?>>()
            .map(Map<String, dynamic>.from);
        state = list
            .map(
              (e) => ConnectionProfile(
                id: e['id'] as String,
                name: e['name'] as String,
                type: ConnectionType.values.firstWhere(
                  (t) => t.name == e['type'],
                  orElse: () => ConnectionType.sftp,
                ),
                host: e['host'] as String?,
                port: e['port'] as int?,
                username: e['username'] as String?,
                authMethod: AuthMethod.values.firstWhere(
                  (a) => a.name == e['authMethod'],
                  orElse: () => AuthMethod.password,
                ),
                defaultPath: e['defaultPath'] as String? ?? '/',
                autoConnect: e['autoConnect'] as bool? ?? false,
                color: e['color'] as String?,
                icon: e['icon'] as String?,
              ),
            )
            .toList();

        try {
          await _persistProfilesToDatabase();
        } catch (_) {
          // Keep the legacy copy intact until the database can be opened.
        }

        _startAutoConnect();
      }
    } catch (_) {
      state = const [];
    } finally {
      if (!_loaded.isCompleted) _loaded.complete();
    }
  }

  Future<void> saveConnections() async {
    try {
      try {
        await _persistProfilesToDatabase();
      } catch (_) {
        // Keep the secure-store copy as a migration/recovery fallback.
      }
      final json = jsonEncode(
        state
            .map(
              (p) => {
                'id': p.id,
                'name': p.name,
                'type': p.type.name,
                'host': p.host,
                'port': p.port,
                'username': p.username,
                'authMethod': p.authMethod.name,
                'defaultPath': p.defaultPath,
                'autoConnect': p.autoConnect,
                'color': p.color,
                'icon': p.icon,
              },
            )
            .toList(),
      );
      await _secureStorage.write(key: 'connections', value: json);
    } catch (e) {
      // Ignore storage errors — connections stay in memory
    }
  }

  // Credentials live in the SQLite database, sealed with a key held by the
  // platform keychain. The plain-text fallback file is only read once, to
  // migrate it, and is then deleted: it held passwords in clear text
  // (AGENTS.md §4).
  final CredentialKeyStore _keyStore = CredentialKeyStore();
  Future<void>? _migration;

  Future<File> _getLegacyFallbackFile() async {
    final dir = await getApplicationSupportDirectory();
    return File(p.join(dir.path, 'credentials_fallback.json'));
  }

  Future<CredentialCipher?> _cipher() async {
    final cipher = await _keyStore.cipher();
    if (cipher != null) await _migrateLegacyCredentials(cipher);
    return cipher;
  }

  /// Moves anything the old build left in the plain-text file into the sealed
  /// table, then removes the file. Runs at most once per session.
  Future<void> _migrateLegacyCredentials(CredentialCipher cipher) async {
    final inFlight = _migration;
    if (inFlight != null) return inFlight;
    _migration = () async {
      final file = await _getLegacyFallbackFile();
      if (!file.existsSync()) return;
      Map<String, dynamic> data;
      try {
        data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      } catch (error) {
        // A corrupt file is reported and left in place rather than deleted, so
        // nothing is lost silently.
        debugPrint('Legacy credential file could not be read: $error');
        return;
      }
      final database = await AppDatabase.getInstance();
      for (final entry in data.entries) {
        final value = entry.value;
        if (value is! String || value.isEmpty) continue;
        try {
          await database.upsertSealedCredential(
            entry.key,
            cipher.seal(value),
          );
        } catch (error) {
          debugPrint('Legacy credential ${entry.key} could not be migrated: '
              '$error');
        }
      }
      try {
        await file.delete();
      } catch (error) {
        debugPrint('Legacy credential file could not be deleted: $error');
      }
    }();
    return _migration!;
  }

  Future<void> _writeCredential(String key, String value) async {
    final cipher = await _cipher();
    if (cipher == null) {
      // No key means no safe place to write. Say so instead of falling back to
      // a clear-text file, which is what this method used to do.
      throw StateError(
        'Kimlik bilgisi güvenli biçimde saklanamıyor: anahtar zincirine '
        'erişilemedi.',
      );
    }
    final database = await AppDatabase.getInstance();
    await database.upsertSealedCredential(key, cipher.seal(value));
  }

  Future<String?> _readCredential(String key) async {
    final cipher = await _cipher();
    if (cipher == null) return null;
    final database = await AppDatabase.getInstance();
    final sealed = await database.getSealedCredential(key);
    if (sealed == null) return null;
    try {
      return cipher.open(sealed);
    } on FormatException catch (error) {
      // A row that fails its integrity check or was sealed with a key we no
      // longer have is unusable; report it so the user can re-enter the
      // password instead of connecting with an empty one.
      debugPrint('Credential $key could not be opened: ${error.message}');
      return null;
    }
  }

  Future<void> _deleteCredential(String key) async {
    final database = await AppDatabase.getInstance();
    await database.deleteSealedCredential(key);
    // Best-effort cleanup of the legacy store, so an old clear-text copy does
    // not outlive the credential it belongs to.
    try {
      await _secureStorage.delete(key: key);
    } catch (_) {
      // The keychain may be unavailable; the sealed row is already gone.
    }
  }

  /// Add a new connection profile
  Future<void> addConnection(
    ConnectionProfile profile, {
    String? password,
    String? privateKey,
    String? clientId,
    String? clientSecret,
  }) async {
    state = [...state, profile];
    await saveConnections();

    if (password != null) {
      await _writeCredential(profile.credentialKey, password);
    }
    if (privateKey != null) {
      await _writeCredential('${profile.credentialKey}_key', privateKey);
    }
    if (clientId != null && clientId.isNotEmpty) {
      await _writeCredential('${profile.credentialKey}_client_id', clientId);
    }
    if (clientSecret != null && clientSecret.isNotEmpty) {
      await _writeCredential(
        '${profile.credentialKey}_client_secret',
        clientSecret,
      );
    }
  }

  /// Update an existing connection profile
  Future<void> updateConnection(
    ConnectionProfile profile, {
    String? password,
    String? privateKey,
    String? clientId,
    String? clientSecret,
  }) async {
    state = state.map((p) => p.id == profile.id ? profile : p).toList();
    await saveConnections();

    if (password != null) {
      await _writeCredential(profile.credentialKey, password);
    }
    if (privateKey != null) {
      await _writeCredential('${profile.credentialKey}_key', privateKey);
    }
    if (clientId != null) {
      await _writeCredential('${profile.credentialKey}_client_id', clientId);
    }
    if (clientSecret != null) {
      await _writeCredential(
        '${profile.credentialKey}_client_secret',
        clientSecret,
      );
    }
  }

  /// Delete a connection profile
  Future<void> deleteConnection(String id) async {
    final profile = state.where((p) => p.id == id).firstOrNull;
    state = state.where((p) => p.id != id).toList();
    await saveConnections();
    try {
      await (await AppDatabase.getInstance()).deleteConnectionProfile(id);
    } catch (_) {
      // The secure-store backup remains available when the database is absent.
    }

    if (profile != null) {
      await _deleteCredential(profile.credentialKey);
      await _deleteCredential('${profile.credentialKey}_key');
      await _deleteCredential('${profile.credentialKey}_client_id');
      await _deleteCredential('${profile.credentialKey}_client_secret');
    }
  }

  /// Get saved password for a connection
  Future<String?> getPassword(String connectionId) async {
    return await _readCredential('connection_$connectionId');
  }

  /// Get saved private key for a connection
  Future<String?> getPrivateKey(String connectionId) async {
    return await _readCredential('connection_${connectionId}_key');
  }

  /// Get saved Client ID for a connection
  Future<String?> getClientId(String connectionId) async {
    return await _readCredential('connection_${connectionId}_client_id');
  }

  /// Get saved Client Secret for a connection
  Future<String?> getClientSecret(String connectionId) async {
    return await _readCredential('connection_${connectionId}_client_secret');
  }

  /// Get a connection by ID
  ConnectionProfile? getById(String id) {
    return state.where((p) => p.id == id).firstOrNull;
  }

  void _startAutoConnect() {
    unawaited(
      Future.microtask(() async {
        final registry = ref.read(storageProviderRegistryProvider.notifier);
        for (final profile in state) {
          if (!profile.autoConnect) continue;
          try {
            final password = await getPassword(profile.id);
            if (profile.requiresPassword && password == null) {
              // The saved password could not be recovered (for example the
              // keychain refused this build's signature). Connecting with an
              // empty password only produced a misleading "access denied", so
              // the profile waits for the user to enter it.
              debugPrint(
                'Auto-connect skipped for ${profile.name}: no saved password.',
              );
              continue;
            }
            await registry.getOrCreate(
              profile,
              password: password,
              privateKey: await getPrivateKey(profile.id),
              clientId: await getClientId(profile.id),
              clientSecret: await getClientSecret(profile.id),
            );
          } catch (_) {
            // A saved profile stays available when auto-connect fails.
          }
        }
      }),
    );
  }

  Future<void> _persistProfilesToDatabase() async {
    final database = await AppDatabase.getInstance();
    final now = DateTime.now();
    for (final profile in state) {
      final existing = await database.getConnectionProfile(profile.id);
      await database.upsertConnectionProfile(
        StoredConnectionProfile(
          id: profile.id,
          name: profile.name,
          type: profile.type.name,
          host: profile.host,
          port: profile.port,
          username: profile.username,
          authMethod: profile.authMethod.name,
          defaultPath: profile.defaultPath,
          autoConnect: profile.autoConnect,
          color: profile.color,
          icon: profile.icon,
          createdAt: existing?.createdAt ?? now,
          updatedAt: now,
        ),
      );
    }
  }

  ConnectionProfile _profileFromDatabase(StoredConnectionProfile value) =>
      ConnectionProfile(
        id: value.id,
        name: value.name,
        type: ConnectionType.values.firstWhere(
          (type) => type.name == value.type,
          orElse: () => ConnectionType.sftp,
        ),
        host: value.host,
        port: value.port,
        username: value.username,
        authMethod: AuthMethod.values.firstWhere(
          (method) => method.name == value.authMethod,
          orElse: () => AuthMethod.password,
        ),
        defaultPath: value.defaultPath,
        autoConnect: value.autoConnect,
        color: value.color,
        icon: value.icon,
      );
}
