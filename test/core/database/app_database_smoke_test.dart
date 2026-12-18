import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fir_file_manager/core/database/app_database.dart';
import 'package:fir_file_manager/core/database/database_platform_adapter.dart';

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
}

class _TestDatabasePlatform extends DatabasePlatformAdapter {
  @override
  String? portableDataPath() =>
      '${Directory.systemTemp.path}${Platform.pathSeparator}fir-database-platform-test';
}
