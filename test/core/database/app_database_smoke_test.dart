import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fir_file_manager/core/database/app_database.dart';
import 'package:fir_file_manager/core/database/database_platform_adapter.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  test(
    'uses the injected platform adapter for portable database paths',
    () async {
      final path = await AppDatabase.resolveDatabasePath(
        _TestDatabasePlatform(),
      );

      expect(path, endsWith('fir_file_manager.sqlite'));
      expect(path, contains('fir-database-platform-test'));
    },
  );

  test('default database factory preserves settings after reopening', () async {
    final directory = await Directory.systemTemp.createTemp(
      'fir_database_test_',
    );
    AppDatabase? database;
    try {
      final path = '${directory.path}/test.sqlite';
      database = await AppDatabase.open(databasePath: path);
      await database.setSetting('smoke', '"saved"');
      await database.close();
      database = await AppDatabase.open(databasePath: path);
      expect((await database.getSetting('smoke'))?.valueJson, '"saved"');
    } finally {
      await database?.close();
      await directory.delete(recursive: true);
    }
  });

  // A build with schema 1 that opens a schema 2 file sets user_version back to
  // 1 but leaves the version 2 table in place.
  test('reopens a database that an older build marked as schema 1', () async {
    final directory = await Directory.systemTemp.createTemp(
      'fir_database_test_',
    );
    AppDatabase? database;
    try {
      final path = '${directory.path}/test.sqlite';
      database = await AppDatabase.open(databasePath: path);
      await database.setSetting('smoke', '"saved"');
      await database.upsertSealedCredential('conn', 'sealed');
      await database.close();

      final older = await const DatabasePlatformAdapter()
          .createFactory()
          .openDatabase(path, options: OpenDatabaseOptions(version: 1));
      expect(await older.getVersion(), 1);
      await older.close();

      database = await AppDatabase.open(databasePath: path);
      expect((await database.getSetting('smoke'))?.valueJson, '"saved"');
      expect(await database.getSealedCredential('conn'), 'sealed');
    } finally {
      await database?.close();
      await directory.delete(recursive: true);
    }
  });
}

class _TestDatabasePlatform extends DatabasePlatformAdapter {
  @override
  String? portableDataPath() =>
      '${Directory.systemTemp.path}${Platform.pathSeparator}fir-database-platform-test';
}
