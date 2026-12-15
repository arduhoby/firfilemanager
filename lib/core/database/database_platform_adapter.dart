import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Owns platform-specific database factory and portable-data choices.
class DatabasePlatformAdapter {
  const DatabasePlatformAdapter();

  DatabaseFactory createFactory() {
    sqfliteFfiInit();
    return databaseFactoryFfi;
  }

  String? portableDataPath() {
    var path = Platform.environment['FIR_FILE_MANAGER_PORTABLE_DATA'];
    if ((path == null || path.trim().isEmpty) && Platform.isWindows) {
      final executableDirectory = File(Platform.resolvedExecutable).parent;
      if (File(
        p.join(executableDirectory.path, 'portable.flag'),
      ).existsSync()) {
        path = p.join(executableDirectory.path, 'UserData');
      }
    }
    return path?.trim().isEmpty ?? true ? null : path;
  }
}
