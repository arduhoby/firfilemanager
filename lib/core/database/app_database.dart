import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'database_platform_adapter.dart';
import 'database_models.dart';

/// Canonical database for non-secret Fir File Manager state.
///
/// This service deliberately does not store passwords, keys, OAuth tokens or
/// client secrets. Those remain the responsibility of FlutterSecureStorage.
class AppDatabase {
  AppDatabase._(this._database, this.path);

  static const int schemaVersion = 2;
  static const String fileName = 'fir_file_manager.sqlite';

  static AppDatabase? _instance;
  static Future<AppDatabase>? _opening;

  final Database _database;
  final String path;

  static Future<AppDatabase> getInstance() {
    if (_instance != null) return Future.value(_instance);
    _opening ??= open();
    return _opening!;
  }

  /// Opens the database at [databasePath], or at the platform/portable path.
  ///
  /// [factory] and [databasePath] are intentionally injectable for isolated
  /// tests; application callers should use [getInstance].
  static Future<AppDatabase> open({
    DatabaseFactory? databaseFactory,
    String? databasePath,
    DatabasePlatformAdapter platform = const DatabasePlatformAdapter(),
  }) async {
    final resolvedFactory = databaseFactory ?? platform.createFactory();
    final resolvedPath = databasePath ?? await resolveDatabasePath(platform);
    final database = await resolvedFactory.openDatabase(
      resolvedPath,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) => _migrate(db, 0, version),
        onUpgrade: _migrate,
      ),
    );
    return AppDatabase._(database, resolvedPath);
  }

  /// Resolves the one database path used by all non-secret persisted state.
  static Future<String> resolveDatabasePath([
    DatabasePlatformAdapter platform = const DatabasePlatformAdapter(),
  ]) async {
    final portablePath = platform.portableDataPath();
    final directory = portablePath != null && portablePath.trim().isNotEmpty
        ? Directory(portablePath)
        : await getApplicationSupportDirectory();
    await directory.create(recursive: true);
    return p.join(directory.path, fileName);
  }

  static Future<void> _migrate(
    DatabaseExecutor database,
    int oldVersion,
    int newVersion,
  ) async {
    // Every schema step runs in the openDatabase transaction supplied by
    // sqflite, so a failed migration cannot leave a partial schema behind.
    if (oldVersion < 1) {
      await database.execute('''
        CREATE TABLE schema_migrations (
          version INTEGER PRIMARY KEY,
          applied_at INTEGER NOT NULL
        )
      ''');
      await database.execute('''
        CREATE TABLE app_settings (
          key TEXT PRIMARY KEY,
          value_json TEXT NOT NULL,
          updated_at INTEGER NOT NULL
        )
      ''');
      await database.execute('''
        CREATE TABLE connection_profiles (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          type TEXT NOT NULL,
          host TEXT,
          port INTEGER,
          username TEXT,
          auth_method TEXT NOT NULL,
          default_path TEXT NOT NULL,
          auto_connect INTEGER NOT NULL DEFAULT 0,
          color TEXT,
          icon TEXT,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL
        )
      ''');
      await database.execute('''
        CREATE TABLE connection_transfer_policies (
          connection_id TEXT PRIMARY KEY,
          splitting_enabled INTEGER NOT NULL DEFAULT 0,
          part_size_mb INTEGER NOT NULL DEFAULT 95
            CHECK (part_size_mb BETWEEN 1 AND 99),
          last_size_limit_error TEXT,
          updated_at INTEGER NOT NULL,
          FOREIGN KEY (connection_id) REFERENCES connection_profiles(id)
            ON DELETE CASCADE
        )
      ''');
      await database.execute('''
        CREATE TABLE operation_jobs (
          id TEXT PRIMARY KEY,
          type TEXT NOT NULL,
          state TEXT NOT NULL,
          source_json TEXT NOT NULL,
          destination_json TEXT NOT NULL,
          progress_json TEXT NOT NULL,
          priority INTEGER NOT NULL DEFAULT 0,
          waiting_reason TEXT,
          created_at INTEGER NOT NULL,
          started_at INTEGER,
          completed_at INTEGER,
          error TEXT
        )
      ''');
      await database.execute('''
        CREATE TABLE operation_history (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          operation_id TEXT NOT NULL,
          event_type TEXT NOT NULL,
          detail_json TEXT NOT NULL,
          created_at INTEGER NOT NULL,
          FOREIGN KEY (operation_id) REFERENCES operation_jobs(id)
            ON DELETE CASCADE
        )
      ''');
      await database.execute(
        'CREATE INDEX operation_history_operation_idx '
        'ON operation_history(operation_id, created_at)',
      );
      await database.insert('schema_migrations', {
        'version': 1,
        'applied_at': _milliseconds(DateTime.now()),
      });
    }

    if (oldVersion < 2) {
      // Credentials sealed by CredentialCipher. The key lives in the platform
      // keychain, so this table alone never reveals a password (AGENTS.md §4).
      // The table can already exist: an older build that opens this file sets
      // its version back to 1 without removing anything.
      await database.execute('''
        CREATE TABLE IF NOT EXISTS connection_credentials (
          key TEXT PRIMARY KEY,
          sealed_value TEXT NOT NULL,
          updated_at INTEGER NOT NULL
        )
      ''');
      await database.insert('schema_migrations', {
        'version': 2,
        'applied_at': _milliseconds(DateTime.now()),
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }

  Future<void> close() async {
    await _database.close();
    if (identical(_instance, this)) {
      _instance = null;
      _opening = null;
    }
  }

  /// Test-only helper that drops the shared instance so the next
  /// [getInstance] reopens from the configured path.
  @visibleForTesting
  static Future<void> resetForTesting() async {
    final inFlight = _opening;
    if (inFlight != null) {
      try {
        final instance = await inFlight;
        await instance.close();
      } catch (_) {
        // A failed open must not block re-opening in the next test.
      }
    }
    _instance = null;
    _opening = null;
  }

  Future<void> setSetting(String key, String valueJson) async {
    await _database.insert('app_settings', {
      'key': key,
      'value_json': valueJson,
      'updated_at': _milliseconds(DateTime.now()),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<AppSettingRecord?> getSetting(String key) async {
    final rows = await _database.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? null : _settingFromRow(rows.single);
  }

  Future<List<AppSettingRecord>> listSettings() async => (await _database.query(
    'app_settings',
    orderBy: 'key ASC',
  )).map(_settingFromRow).toList(growable: false);

  Future<void> deleteSetting(String key) =>
      _database.delete('app_settings', where: 'key = ?', whereArgs: [key]);

  /// Stores an already sealed credential value.
  Future<void> upsertSealedCredential(String key, String sealedValue) async {
    await _database.insert('connection_credentials', {
      'key': key,
      'sealed_value': sealedValue,
      'updated_at': _milliseconds(DateTime.now()),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<String?> getSealedCredential(String key) async {
    final rows = await _database.query(
      'connection_credentials',
      columns: ['sealed_value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.single['sealed_value'] as String?;
  }

  Future<void> deleteSealedCredential(String key) =>
      _database.delete('connection_credentials', where: 'key = ?', whereArgs: [key]);

  /// Every stored credential key, used by the one-time migration off the
  /// plain-text fallback file.
  Future<List<String>> listSealedCredentialKeys() async =>
      (await _database.query('connection_credentials', columns: ['key']))
          .map((row) => row['key']! as String)
          .toList(growable: false);

  Future<void> upsertConnectionProfile(StoredConnectionProfile profile) async {
    await _database.insert(
      'connection_profiles',
      _profileValues(profile),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<StoredConnectionProfile?> getConnectionProfile(String id) async {
    final rows = await _database.query(
      'connection_profiles',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : _profileFromRow(rows.single);
  }

  Future<List<StoredConnectionProfile>> listConnectionProfiles() async =>
      (await _database.query(
        'connection_profiles',
        orderBy: 'name COLLATE NOCASE',
      )).map(_profileFromRow).toList(growable: false);

  Future<void> deleteConnectionProfile(String id) =>
      _database.delete('connection_profiles', where: 'id = ?', whereArgs: [id]);

  Future<ConnectionTransferPolicy> getConnectionTransferPolicy(
    String connectionId,
  ) async {
    final rows = await _database.query(
      'connection_transfer_policies',
      where: 'connection_id = ?',
      whereArgs: [connectionId],
      limit: 1,
    );
    return rows.isEmpty
        ? ConnectionTransferPolicy(connectionId: connectionId)
        : _policyFromRow(rows.single);
  }

  Future<void> upsertConnectionTransferPolicy(
    ConnectionTransferPolicy policy,
  ) async {
    await _database.insert('connection_transfer_policies', {
      'connection_id': policy.connectionId,
      'splitting_enabled': policy.splittingEnabled ? 1 : 0,
      'part_size_mb': policy.partSizeMb,
      'last_size_limit_error': policy.lastSizeLimitError,
      'updated_at': _milliseconds(DateTime.now()),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> upsertOperationJob(OperationJobRecord job) async {
    await _database.insert(
      'operation_jobs',
      _jobValues(job),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<OperationJobRecord?> getOperationJob(String id) async {
    final rows = await _database.query(
      'operation_jobs',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : _jobFromRow(rows.single);
  }

  Future<List<OperationJobRecord>> listOperationJobs() async =>
      (await _database.query(
        'operation_jobs',
        orderBy: 'created_at DESC',
      )).map(_jobFromRow).toList(growable: false);

  Future<void> deleteOperationJob(String id) =>
      _database.delete('operation_jobs', where: 'id = ?', whereArgs: [id]);

  Future<int> addOperationHistory(OperationHistoryRecord record) async =>
      _database.insert('operation_history', _historyValues(record));

  Future<List<OperationHistoryRecord>> listOperationHistory(
    String operationId,
  ) async => (await _database.query(
    'operation_history',
    where: 'operation_id = ?',
    whereArgs: [operationId],
    orderBy: 'created_at ASC, id ASC',
  )).map(_historyFromRow).toList(growable: false);

  static int _milliseconds(DateTime value) => value.millisecondsSinceEpoch;
  static DateTime _date(Object? value) =>
      DateTime.fromMillisecondsSinceEpoch(value as int);
  static DateTime? _nullableDate(Object? value) =>
      value == null ? null : _date(value);
  static bool _bool(Object? value) => (value as int) != 0;

  static AppSettingRecord _settingFromRow(Map<String, Object?> row) =>
      AppSettingRecord(
        key: row['key']! as String,
        valueJson: row['value_json']! as String,
        updatedAt: _date(row['updated_at']),
      );

  static Map<String, Object?> _profileValues(StoredConnectionProfile value) => {
    'id': value.id,
    'name': value.name,
    'type': value.type,
    'host': value.host,
    'port': value.port,
    'username': value.username,
    'auth_method': value.authMethod,
    'default_path': value.defaultPath,
    'auto_connect': value.autoConnect ? 1 : 0,
    'color': value.color,
    'icon': value.icon,
    'created_at': _milliseconds(value.createdAt),
    'updated_at': _milliseconds(value.updatedAt),
  };

  static StoredConnectionProfile _profileFromRow(Map<String, Object?> row) =>
      StoredConnectionProfile(
        id: row['id']! as String,
        name: row['name']! as String,
        type: row['type']! as String,
        host: row['host'] as String?,
        port: row['port'] as int?,
        username: row['username'] as String?,
        authMethod: row['auth_method']! as String,
        defaultPath: row['default_path']! as String,
        autoConnect: _bool(row['auto_connect']),
        color: row['color'] as String?,
        icon: row['icon'] as String?,
        createdAt: _date(row['created_at']),
        updatedAt: _date(row['updated_at']),
      );

  static ConnectionTransferPolicy _policyFromRow(Map<String, Object?> row) =>
      ConnectionTransferPolicy(
        connectionId: row['connection_id']! as String,
        splittingEnabled: _bool(row['splitting_enabled']),
        partSizeMb: row['part_size_mb']! as int,
        lastSizeLimitError: row['last_size_limit_error'] as String?,
        updatedAt: _date(row['updated_at']),
      );

  static Map<String, Object?> _jobValues(OperationJobRecord value) => {
    'id': value.id,
    'type': value.type,
    'state': value.state,
    'source_json': value.sourceJson,
    'destination_json': value.destinationJson,
    'progress_json': value.progressJson,
    'priority': value.priority,
    'waiting_reason': value.waitingReason,
    'created_at': _milliseconds(value.createdAt),
    'started_at': value.startedAt == null
        ? null
        : _milliseconds(value.startedAt!),
    'completed_at': value.completedAt == null
        ? null
        : _milliseconds(value.completedAt!),
    'error': value.error,
  };

  static OperationJobRecord _jobFromRow(Map<String, Object?> row) =>
      OperationJobRecord(
        id: row['id']! as String,
        type: row['type']! as String,
        state: row['state']! as String,
        sourceJson: row['source_json']! as String,
        destinationJson: row['destination_json']! as String,
        progressJson: row['progress_json']! as String,
        priority: row['priority']! as int,
        waitingReason: row['waiting_reason'] as String?,
        createdAt: _date(row['created_at']),
        startedAt: _nullableDate(row['started_at']),
        completedAt: _nullableDate(row['completed_at']),
        error: row['error'] as String?,
      );

  static Map<String, Object?> _historyValues(OperationHistoryRecord value) => {
    if (value.id != null) 'id': value.id,
    'operation_id': value.operationId,
    'event_type': value.eventType,
    'detail_json': value.detailJson,
    'created_at': _milliseconds(value.createdAt),
  };

  static OperationHistoryRecord _historyFromRow(Map<String, Object?> row) =>
      OperationHistoryRecord(
        id: row['id']! as int,
        operationId: row['operation_id']! as String,
        eventType: row['event_type']! as String,
        detailJson: row['detail_json']! as String,
        createdAt: _date(row['created_at']),
      );
}
