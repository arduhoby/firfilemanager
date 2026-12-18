// AGENTS.md §3A, Faz 3: a synchronization copies each file through the same
// leaf transfer and the same target transaction (backup -> transfer ->
// verify -> commit or roll back) as Copy. These tests pin the sync-specific
// behaviour that must survive the move and the places where sync now follows
// Copy's rules instead of its own.
import 'dart:io';

import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:fir_file_manager/features/file_operations/sync_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../core/storage/mock_storage_provider.dart';

class _StaticSettings extends Settings {
  @override
  SettingsState build() =>
      const SettingsState(loaded: true, verifyCopies: true);
}

/// Local provider whose transfers always fail after touching the target.
class _FailingLocalProvider extends LocalProvider {
  @override
  Stream<TransferProgress> copy(
    String sourcePath,
    StorageProvider destProvider,
    String destPath, {
    CopyOptions options = const CopyOptions(),
    CancelToken? cancelToken,
  }) async* {
    await File(destPath).writeAsString('partial');
    yield TransferProgress(
      operation: TransferOperation.copy,
      state: TransferState.failed,
      error: 'simulated transfer failure',
    );
  }
}

/// Local provider that cannot remove the backup of an overwritten target.
class _StuckBackupLocalProvider extends LocalProvider {
  @override
  Future<void> delete(String path) async {
    if (p.basename(path).contains('.fir-backup-')) {
      throw StorageException(
        'backup is locked',
        code: StorageException.accessDenied,
        path: path,
      );
    }
    return super.delete(path);
  }
}

class _CountingMockProvider extends MockStorageProvider {
  var copyCalls = 0;

  @override
  Stream<TransferProgress> copy(
    String sourcePath,
    StorageProvider destProvider,
    String destPath, {
    CopyOptions options = const CopyOptions(),
    CancelToken? cancelToken,
  }) {
    copyCalls++;
    return super.copy(
      sourcePath,
      destProvider,
      destPath,
      options: options,
      cancelToken: cancelToken,
    );
  }
}

FileEntry _entryFor(File file) {
  final stat = file.statSync();
  return FileEntry(
    name: p.basename(file.path),
    path: file.path,
    isDirectory: false,
    size: stat.size,
    modified: stat.modified,
  );
}

SyncItem _item(FileEntry entry, SyncStatus status) => SyncItem(
  sourceEntry: entry,
  relativePath: entry.name,
  depth: 0,
  status: status,
  isSelected: true,
);

void main() {
  late Directory root;
  late Directory sourceDir;
  late Directory targetDir;
  late ProviderContainer container;
  late FileOperationsService service;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('fir_sync_leaf_');
    sourceDir = await Directory(p.join(root.path, 'source')).create();
    targetDir = await Directory(p.join(root.path, 'target')).create();
    container = ProviderContainer(
      overrides: [settingsProvider.overrideWith(_StaticSettings.new)],
    );
    service = container.read(fileOperationsServiceProvider.notifier);
  });

  tearDown(() async {
    container.dispose();
    if (await root.exists()) await root.delete(recursive: true);
  });

  List<String> backupLeftovers() => targetDir
      .listSync()
      .map((entity) => p.basename(entity.path))
      .where((name) => name.contains('.fir-backup-'))
      .toList();

  test('a new local file keeps the source modification time', () async {
    final source = File(p.join(sourceDir.path, 'a.txt'));
    await source.writeAsString('new');
    final modified = DateTime(2020, 1, 2, 3, 4, 5);
    await source.setLastModified(modified);

    final result = await service.executeSync(
      sourceProvider: LocalProvider(),
      destProvider: LocalProvider(),
      destPath: targetDir.path,
      selectedItems: [_item(_entryFor(source), SyncStatus.missing)],
    );

    final target = File(p.join(targetDir.path, 'a.txt'));
    expect(result.createdFiles, 1);
    expect(await target.readAsString(), 'new');
    expect((await target.lastModified()).difference(modified).inSeconds, 0);
  });

  test(
    'an updated local file replaces the target and leaves no backup',
    () async {
      final source = File(p.join(sourceDir.path, 'a.txt'));
      await source.writeAsString('new');
      await File(p.join(targetDir.path, 'a.txt')).writeAsString('old');

      final result = await service.executeSync(
        sourceProvider: LocalProvider(),
        destProvider: LocalProvider(),
        destPath: targetDir.path,
        selectedItems: [_item(_entryFor(source), SyncStatus.modified)],
      );

      expect(result.updatedFiles, 1);
      expect(result.failedFiles, 0);
      expect(await File(p.join(targetDir.path, 'a.txt')).readAsString(), 'new');
      expect(backupLeftovers(), isEmpty);
    },
  );

  test('a failed update restores the previous target content', () async {
    final source = File(p.join(sourceDir.path, 'a.txt'));
    await source.writeAsString('new');
    await File(p.join(targetDir.path, 'a.txt')).writeAsString('old');

    final result = await service.executeSync(
      sourceProvider: _FailingLocalProvider(),
      destProvider: LocalProvider(),
      destPath: targetDir.path,
      selectedItems: [_item(_entryFor(source), SyncStatus.modified)],
    );

    expect(result.failedFiles, 1);
    expect(await File(p.join(targetDir.path, 'a.txt')).readAsString(), 'old');
    expect(backupLeftovers(), isEmpty);
  });

  test('a failed new file leaves nothing behind', () async {
    final source = File(p.join(sourceDir.path, 'a.txt'));
    await source.writeAsString('new');

    final result = await service.executeSync(
      sourceProvider: _FailingLocalProvider(),
      destProvider: LocalProvider(),
      destPath: targetDir.path,
      selectedItems: [_item(_entryFor(source), SyncStatus.missing)],
    );

    expect(result.failedFiles, 1);
    expect(await File(p.join(targetDir.path, 'a.txt')).exists(), isFalse);
  });

  // Copy's rule: once the new target is verified, a backup that cannot be
  // removed is a warning. Sync used to treat it as a failure and restore the
  // OLD content over the verified new file.
  test('a verified update survives a backup that cannot be removed', () async {
    final source = File(p.join(sourceDir.path, 'a.txt'));
    await source.writeAsString('new');
    await File(p.join(targetDir.path, 'a.txt')).writeAsString('old');

    final result = await service.executeSync(
      sourceProvider: LocalProvider(),
      destProvider: _StuckBackupLocalProvider(),
      destPath: targetDir.path,
      selectedItems: [_item(_entryFor(source), SyncStatus.modified)],
    );

    expect(result.failedFiles, 0);
    expect(result.updatedFiles, 1);
    expect(await File(p.join(targetDir.path, 'a.txt')).readAsString(), 'new');
    expect(result.verification?.detail, contains('yedeği silinemedi'));
  });

  // Copy's rule: a paused operation does not start its next file.
  test('a paused sync does not start a file until it is resumed', () async {
    final source = _CountingMockProvider();
    final entry = FileEntry(
      name: 'a.txt',
      path: '/source/a.txt',
      isDirectory: false,
      size: 1,
    );
    source.addEntry(entry, content: [1]);
    final destination = MockStorageProvider()
      ..addEntry(FileEntry(name: 'target', path: '/target', isDirectory: true));
    final pause = PauseToken()..pause();
    final token = CancelToken()..pauseToken = pause;

    final sync = service.executeSync(
      sourceProvider: source,
      destProvider: destination,
      destPath: '/target',
      selectedItems: [_item(entry, SyncStatus.missing)],
      operationCancelToken: token,
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(source.copyCalls, 0);

    pause.resume();
    final result = await sync;
    expect(source.copyCalls, 1);
    expect(result.createdFiles, 1);
  });
}
