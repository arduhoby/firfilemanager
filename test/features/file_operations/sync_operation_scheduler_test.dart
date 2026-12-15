// AGENTS.md §3A, Faz 2: synchronization runs through the single
// OperationScheduler, like copy/move/delete. It takes resource locks, waits
// for conflicting work, shows up in the operation snapshot, and is cancelled
// through the same gateway. Its final state keeps failed and cancelled apart.
import 'dart:async';

import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:fir_file_manager/features/file_operations/operation_manager/operation_job.dart';
import 'package:fir_file_manager/features/file_operations/sync_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/storage/mock_storage_provider.dart';

class _StaticSettings extends Settings {
  @override
  SettingsState build() => SettingsState(loaded: true, verifyCopies: false);
}

/// Copy blocks until its cancel token fires, then reports cancellation.
class _BlockingCopyProvider extends MockStorageProvider {
  final started = Completer<void>();
  var copyCalls = 0;

  @override
  Stream<TransferProgress> copy(
    String sourcePath,
    StorageProvider destProvider,
    String destPath, {
    CopyOptions options = const CopyOptions(),
    CancelToken? cancelToken,
  }) async* {
    copyCalls++;
    if (!started.isCompleted) started.complete();
    while (!(cancelToken?.isCancelled ?? false)) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    yield TransferProgress(
      operation: TransferOperation.copy,
      state: TransferState.cancelled,
    );
  }
}

/// Copy reports a provider failure for every file.
class _FailingCopyProvider extends MockStorageProvider {
  @override
  Stream<TransferProgress> copy(
    String sourcePath,
    StorageProvider destProvider,
    String destPath, {
    CopyOptions options = const CopyOptions(),
    CancelToken? cancelToken,
  }) async* {
    yield TransferProgress(
      operation: TransferOperation.copy,
      state: TransferState.failed,
      error: 'simulated provider failure',
    );
  }
}

FileEntry _file(String path) => FileEntry(
  name: path.split('/').last,
  path: path,
  isDirectory: false,
  size: 1,
);

SyncItem _missing(FileEntry entry) => SyncItem(
  sourceEntry: entry,
  relativePath: entry.name,
  depth: 0,
  status: SyncStatus.missing,
  isSelected: true,
);

MockStorageProvider _destinationWith(String directory) => MockStorageProvider()
  ..addEntry(
    FileEntry(name: directory.substring(1), path: directory, isDirectory: true),
  );

void main() {
  late ProviderContainer container;
  late FileOperationsService service;

  setUp(() {
    container = ProviderContainer(
      overrides: [settingsProvider.overrideWith(_StaticSettings.new)],
    );
    service = container.read(fileOperationsServiceProvider.notifier);
  });
  tearDown(() => container.dispose());

  OperationJobSnapshot syncSnapshot() => service.operationSnapshot.singleWhere(
    (job) => job.type == OperationType.synchronize,
  );

  test('a running sync is a synchronize job in the scheduler', () async {
    final source = _BlockingCopyProvider();
    final entry = _file('/source/a.txt');
    source.addEntry(entry, content: [1]);

    final sync = service.executeSync(
      sourceProvider: source,
      destProvider: _destinationWith('/target'),
      destPath: '/target',
      selectedItems: [_missing(entry)],
    );
    await source.started.future;

    expect(syncSnapshot().state, OperationJobState.running);
    expect(syncSnapshot().target, '/target');

    service.cancelOperation();
    expect((await sync).cancelled, isTrue);
  });

  test('sync waits for a copy writing to the same target, then runs', () async {
    final copySource = _BlockingCopyProvider();
    final copied = _file('/elsewhere/b.txt');
    copySource.addEntry(copied, content: [2]);
    final destination = _destinationWith('/target');

    final copy = service.copy(
      sourceProvider: copySource,
      entries: [copied],
      destProvider: destination,
      destPath: '/target',
    );
    await copySource.started.future;
    final copyId = service.operationSnapshot.single.id;

    final syncSource = MockStorageProvider();
    final entry = _file('/source/a.txt');
    syncSource.addEntry(entry, content: [1]);
    final sync = service.executeSync(
      sourceProvider: syncSource,
      destProvider: destination,
      destPath: '/target',
      selectedItems: [_missing(entry)],
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(syncSnapshot().state, OperationJobState.waitingForResources);
    expect(syncSnapshot().waitingForJobId, copyId);
    expect(await destination.exists('/target/a.txt'), isFalse);

    expect(service.cancelScheduledOperation(copyId), isTrue);
    expect((await copy).state, TransferState.cancelled);

    final result = await sync;
    expect(result.createdFiles, 1);
    expect(result.failedFiles, 0);
    expect(await destination.exists('/target/a.txt'), isTrue);
    expect(syncSnapshot().state, OperationJobState.completed);
  });

  test('sync to an unrelated target is not blocked by a copy', () async {
    final copySource = _BlockingCopyProvider();
    final copied = _file('/elsewhere/b.txt');
    copySource.addEntry(copied, content: [2]);
    final copy = service.copy(
      sourceProvider: copySource,
      entries: [copied],
      destProvider: _destinationWith('/copy-target'),
      destPath: '/copy-target',
    );
    await copySource.started.future;

    final syncSource = MockStorageProvider();
    final entry = _file('/source/a.txt');
    syncSource.addEntry(entry, content: [1]);
    final result = await service.executeSync(
      sourceProvider: syncSource,
      destProvider: _destinationWith('/sync-target'),
      destPath: '/sync-target',
      selectedItems: [_missing(entry)],
    );

    expect(result.createdFiles, 1);
    expect(syncSnapshot().state, OperationJobState.completed);

    service.cancelOperation();
    expect((await copy).state, TransferState.cancelled);
  });

  test('single cancellation stops a running sync', () async {
    final source = _BlockingCopyProvider();
    final entry = _file('/source/a.txt');
    source.addEntry(entry, content: [1]);

    final sync = service.executeSync(
      sourceProvider: source,
      destProvider: _destinationWith('/target'),
      destPath: '/target',
      selectedItems: [_missing(entry)],
    );
    await source.started.future;

    expect(service.cancelScheduledOperation(syncSnapshot().id), isTrue);
    final result = await sync;

    expect(result.cancelled, isTrue);
    expect(syncSnapshot().state, OperationJobState.cancelled);
  });

  test('cancel all drops a queued sync before it starts', () async {
    final copySource = _BlockingCopyProvider();
    final copied = _file('/elsewhere/b.txt');
    copySource.addEntry(copied, content: [2]);
    final destination = _destinationWith('/target');
    final copy = service.copy(
      sourceProvider: copySource,
      entries: [copied],
      destProvider: destination,
      destPath: '/target',
    );
    await copySource.started.future;

    final syncSource = _BlockingCopyProvider();
    final entry = _file('/source/a.txt');
    syncSource.addEntry(entry, content: [1]);
    final sync = service.executeSync(
      sourceProvider: syncSource,
      destProvider: destination,
      destPath: '/target',
      selectedItems: [_missing(entry)],
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));

    service.cancelOperation();

    expect((await copy).state, TransferState.cancelled);
    final result = await sync;
    expect(result.cancelled, isTrue);
    expect(result.createdFiles, 0);
    expect(syncSource.copyCalls, 0);
    expect(syncSnapshot().state, OperationJobState.cancelled);
  });

  test('a sync with failed files ends as failed, not completed', () async {
    final source = _FailingCopyProvider();
    final entry = _file('/source/a.txt');
    source.addEntry(entry, content: [1]);

    final result = await service.executeSync(
      sourceProvider: source,
      destProvider: _destinationWith('/target'),
      destPath: '/target',
      selectedItems: [_missing(entry)],
    );

    expect(result.cancelled, isFalse);
    expect(result.failedFiles, 1);
    expect(syncSnapshot().state, OperationJobState.failed);
  });
}
