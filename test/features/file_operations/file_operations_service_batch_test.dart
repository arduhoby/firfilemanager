import 'dart:async';

import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/storage_provider_service.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_state.dart';
import 'package:fir_file_manager/features/file_operations/operation_manager/operation_job.dart';
import 'package:fir_file_manager/features/file_operations/sync_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/storage/mock_storage_provider.dart';

class _StaticSettings extends Settings {
  _StaticSettings(this.verifyCopies);

  final bool verifyCopies;

  @override
  SettingsState build() =>
      SettingsState(loaded: true, verifyCopies: verifyCopies);
}

class _VerificationCountingProvider extends MockStorageProvider {
  int listCalls = 0;
  int statCalls = 0;

  @override
  Future<List<FileEntry>> list(String path, [ListOptions? options]) {
    listCalls++;
    return super.list(path, options);
  }

  @override
  Future<FileEntry> stat(String path) {
    statCalls++;
    return super.stat(path);
  }
}

class _BlockingCopyProvider extends MockStorageProvider {
  final started = Completer<void>();
  final secondStarted = Completer<void>();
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
    if (copyCalls == 2 && !secondStarted.isCompleted) secondStarted.complete();
    while (!(cancelToken?.isCancelled ?? false)) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    yield TransferProgress(
      operation: TransferOperation.copy,
      state: TransferState.cancelled,
    );
  }
}

ProviderContainer _containerWithVerification(bool value) => ProviderContainer(
  overrides: [settingsProvider.overrideWith(() => _StaticSettings(value))],
);

void main() {
  test('cancel all stops a running copy and its queued successor', () async {
    final container = _containerWithVerification(false);
    addTearDown(container.dispose);
    final source = _BlockingCopyProvider();
    final destination = MockStorageProvider();
    final entry = FileEntry(
      name: 'file.txt',
      path: '/file.txt',
      isDirectory: false,
      size: 1,
    );
    source.addEntry(entry, content: [1]);
    final service = container.read(fileOperationsServiceProvider.notifier);

    final running = service.copy(
      sourceProvider: source,
      entries: [entry],
      destProvider: destination,
      destPath: '/target',
    );
    await source.started.future;
    final queued = service.copy(
      sourceProvider: source,
      entries: [entry],
      destProvider: destination,
      destPath: '/target',
    );
    await Future<void>.delayed(Duration.zero);

    service.cancelOperation();

    expect((await running).state, TransferState.cancelled);
    expect((await queued).state, TransferState.cancelled);
    expect(source.copyCalls, 1);
  });

  test('single cancellation gateway rejects terminal operations', () async {
    final container = _containerWithVerification(false);
    addTearDown(container.dispose);
    final source = _BlockingCopyProvider();
    final destination = MockStorageProvider();
    final entry = FileEntry(
      name: 'file.txt',
      path: '/file.txt',
      isDirectory: false,
      size: 1,
    );
    source.addEntry(entry, content: [1]);
    final service = container.read(fileOperationsServiceProvider.notifier);

    final running = service.copy(
      sourceProvider: source,
      entries: [entry],
      destProvider: destination,
      destPath: '/target',
    );
    await source.started.future;
    final operationId = service.operationSnapshot.single.id;

    expect(service.cancelScheduledOperation(operationId), isTrue);
    service.cancelOperation();
    expect((await running).state, TransferState.cancelled);
    expect(service.cancelScheduledOperation(operationId), isFalse);
  });

  test(
    'single cancellation moves only the selected running copy to cancelled',
    () async {
      final container = _containerWithVerification(false);
      addTearDown(container.dispose);
      final source = _BlockingCopyProvider();
      final destination = MockStorageProvider();
      final entry = FileEntry(
        name: 'file.txt',
        path: '/file.txt',
        isDirectory: false,
        size: 1,
      );
      source.addEntry(entry, content: [1]);
      final service = container.read(fileOperationsServiceProvider.notifier);

      final running = service.copy(
        sourceProvider: source,
        entries: [entry],
        destProvider: destination,
        destPath: '/target',
      );
      await source.started.future;
      final operationId = service.operationSnapshot.single.id;

      expect(service.cancelScheduledOperation(operationId), isTrue);
      expect(
        service.operationSnapshot.single.state,
        OperationJobState.cancelling,
      );
      expect(service.cancelScheduledOperation(operationId), isFalse);
      expect((await running).state, TransferState.cancelled);
      expect(
        service.operationSnapshot.single.state,
        OperationJobState.cancelled,
      );
      expect(service.cancelScheduledOperation(operationId), isFalse);
    },
  );

  test(
    'single cancellation leaves other active and queued copies alone',
    () async {
      final container = _containerWithVerification(false);
      addTearDown(container.dispose);
      final source = _BlockingCopyProvider();
      final otherSource = _BlockingCopyProvider();
      final destination = MockStorageProvider();
      final otherDestination = MockStorageProvider();
      final entry = FileEntry(
        name: 'file.txt',
        path: '/file.txt',
        isDirectory: false,
        size: 1,
      );
      source.addEntry(entry, content: [1]);
      otherSource.addEntry(entry, content: [1]);
      final service = container.read(fileOperationsServiceProvider.notifier);

      final selected = service.copy(
        sourceProvider: source,
        entries: [entry],
        destProvider: destination,
        destPath: '/target',
      );
      await source.started.future;
      final selectedId = service.operationSnapshot.single.id;
      final active = service.copy(
        sourceProvider: otherSource,
        entries: [entry],
        destProvider: otherDestination,
        destPath: '/other-target',
      );
      await otherSource.started.future;
      final queued = service.copy(
        sourceProvider: source,
        entries: [entry],
        destProvider: destination,
        destPath: '/target',
      );

      expect(service.cancelScheduledOperation(selectedId), isTrue);
      expect((await selected).state, TransferState.cancelled);
      await source.secondStarted.future;
      expect(
        service.operationSnapshot
            .singleWhere(
              (item) => item.id != selectedId && item.target == '/other-target',
            )
            .state,
        OperationJobState.running,
      );
      expect(source.copyCalls, 2);

      service.cancelOperation();
      expect((await active).state, TransferState.cancelled);
      expect((await queued).state, TransferState.cancelled);
    },
  );

  test('copy skips the optional target-tree scan when disabled', () async {
    final container = _containerWithVerification(false);
    addTearDown(container.dispose);
    final source = MockStorageProvider();
    final destination = _VerificationCountingProvider();
    final entry = FileEntry(
      name: 'file.txt',
      path: '/file.txt',
      isDirectory: false,
      size: 1,
    );
    source.addEntry(entry, content: [1]);

    final result = await container
        .read(fileOperationsServiceProvider.notifier)
        .copy(
          sourceProvider: source,
          entries: [entry],
          destProvider: destination,
          destPath: '/target',
        );

    expect(result.state, TransferState.completed);
    expect(
      result.verification?.status,
      TransferVerificationStatus.notRequested,
    );
    expect(destination.listCalls, 0);
  });

  test(
    'move keeps target verification when optional verification is disabled',
    () async {
      final container = _containerWithVerification(false);
      addTearDown(container.dispose);
      final source = MockStorageProvider();
      final destination = _VerificationCountingProvider();
      final entry = FileEntry(
        name: 'file.txt',
        path: '/file.txt',
        isDirectory: false,
        size: 1,
      );
      source.addEntry(entry, content: [1]);

      final result = await container
          .read(fileOperationsServiceProvider.notifier)
          .move(
            sourceProvider: source,
            entries: [entry],
            destProvider: destination,
            destPath: '/target',
          );

      expect(result.state, TransferState.completed);
      expect(result.verification?.isVerified, isTrue);
      // Target verification still runs for moves even when verifyCopies is
      // off. The remote mechanism is now ONE batched parent listing instead
      // of a per-file stat (WebDAV stat() re-lists the whole parent, which
      // made post-transfer verification N full PROPFINDs — P4 in
      // TC-ISLETIM-UYGULAMA-PLANI.md). The pinned invariant is that the
      // target is verified, not which primitive does it.
      expect(destination.listCalls, 1);
      expect(destination.statCalls, 0);
      expect(await source.exists(entry.path), isFalse);
    },
  );

  test('sync skips optional target checks when disabled', () async {
    final container = _containerWithVerification(false);
    addTearDown(container.dispose);
    final source = MockStorageProvider();
    final destination = _VerificationCountingProvider();
    final entry = FileEntry(
      name: 'file.txt',
      path: '/source/file.txt',
      isDirectory: false,
      size: 1,
    );
    source.addEntry(entry, content: [1]);

    final result = await container
        .read(fileOperationsServiceProvider.notifier)
        .executeSync(
          sourceProvider: source,
          destProvider: destination,
          destPath: '/target',
          selectedItems: [
            SyncItem(
              sourceEntry: entry,
              relativePath: entry.name,
              depth: 0,
              status: SyncStatus.missing,
              isSelected: true,
            ),
          ],
        );

    expect(result.failedFiles, 0);
    expect(
      result.verification?.status,
      TransferVerificationStatus.notRequested,
    );
    expect(destination.statCalls, 0);
  });

  test(
    'batch copy returns completion without publishing an intermediate completion',
    () async {
      final container = _containerWithVerification(true);
      addTearDown(container.dispose);
      final source = MockStorageProvider(displayName: 'Source');
      final destination = MockStorageProvider(displayName: 'Destination');
      final entry = FileEntry(
        name: 'file.txt',
        path: '/file.txt',
        isDirectory: false,
        size: 4,
      );
      source.addEntry(entry, content: [1, 2, 3, 4]);

      final result = await container
          .read(fileOperationsServiceProvider.notifier)
          .copy(
            sourceProvider: source,
            entries: [entry],
            destProvider: destination,
            destPath: '/target',
            publishCompletion: false,
          );

      expect(result.state, TransferState.completed);
      expect(
        container.read(operationProgressProvider)?.state,
        TransferState.inProgress,
      );
      expect(await destination.exists('/target/file.txt'), isTrue);
    },
  );

  test(
    'directory copy uses one manifest including nested hidden files',
    () async {
      final container = _containerWithVerification(true);
      addTearDown(container.dispose);
      final source = MockStorageProvider(displayName: 'Source');
      final destination = MockStorageProvider(displayName: 'Destination');
      final root = FileEntry(
        name: 'source',
        path: '/source',
        isDirectory: true,
      );
      source.seed(
        {
          '/source': root,
          '/source/.env': FileEntry(
            name: '.env',
            path: '/source/.env',
            isDirectory: false,
            size: 1,
          ),
          '/source/nested': FileEntry(
            name: 'nested',
            path: '/source/nested',
            isDirectory: true,
          ),
          '/source/nested/secret.txt': FileEntry(
            name: 'secret.txt',
            path: '/source/nested/secret.txt',
            isDirectory: false,
            size: 2,
          ),
        },
        contents: {
          '/source/.env': [1],
          '/source/nested/secret.txt': [2, 3],
        },
      );

      final result = await container
          .read(fileOperationsServiceProvider.notifier)
          .copy(
            sourceProvider: source,
            entries: [root],
            destProvider: destination,
            destPath: '/target',
          );

      expect(result.state, TransferState.completed);
      expect(await destination.exists('/target/source/.env'), isTrue);
      expect(
        await destination.exists('/target/source/nested/secret.txt'),
        isTrue,
      );
    },
  );

  test(
    'move copy reports failure when a conflicting entry is skipped',
    () async {
      final container = _containerWithVerification(true);
      addTearDown(container.dispose);
      final source = MockStorageProvider(displayName: 'Source');
      final destination = MockStorageProvider(displayName: 'Destination');
      final entry = FileEntry(
        name: 'file.txt',
        path: '/file.txt',
        isDirectory: false,
        size: 4,
      );
      source.addEntry(entry, content: [1, 2, 3, 4]);
      destination.addEntry(
        entry.copyWith(path: '/target/file.txt'),
        content: [9],
      );

      final result = await container
          .read(fileOperationsServiceProvider.notifier)
          .copy(
            sourceProvider: source,
            entries: [entry],
            destProvider: destination,
            destPath: '/target',
            isMove: true,
            publishCompletion: false,
            overwriteCallback: (_) async => 'skip',
          );

      expect(result.state, TransferState.failed);
      expect(result.error, contains('skipped'));
      expect(await source.exists('/file.txt'), isTrue);
    },
  );

  test('directory copy rejects an unresolved provider symbolic link', () async {
    final container = _containerWithVerification(true);
    addTearDown(container.dispose);
    final source = MockStorageProvider(displayName: 'Source');
    final destination = MockStorageProvider(displayName: 'Destination');
    final root = FileEntry(name: 'source', path: '/source', isDirectory: true);
    source.seed({
      '/source': root,
      '/source/link': FileEntry(
        name: 'link',
        path: '/source/link',
        isDirectory: false,
        symlink: true,
        symlinkTarget: '/outside',
      ),
    });

    final result = await container
        .read(fileOperationsServiceProvider.notifier)
        .copy(
          sourceProvider: source,
          entries: [root],
          destProvider: destination,
          destPath: '/target',
        );

    expect(result.state, TransferState.failed);
    expect(result.error, contains('Symbolic link'));
    expect(result.error, contains('/source/link'));
    expect(await destination.exists('/target/source/link'), isFalse);
  });

  test(
    'single unresolved provider symbolic link fails before creating a destination item',
    () async {
      final container = _containerWithVerification(true);
      addTearDown(container.dispose);
      final source = MockStorageProvider(displayName: 'Source');
      final destination = MockStorageProvider(displayName: 'Destination');
      final link = FileEntry(
        name: 'link',
        path: '/link',
        isDirectory: false,
        symlink: true,
        symlinkTarget: '/outside',
      );
      source.addEntry(link);

      final result = await container
          .read(fileOperationsServiceProvider.notifier)
          .copy(
            sourceProvider: source,
            entries: [link],
            destProvider: destination,
            destPath: '/target',
          );

      expect(result.state, TransferState.failed);
      expect(result.error, contains('Symbolic link'));
      expect(await destination.exists('/target/link'), isFalse);
    },
  );

  test('batch sync suppresses its intermediate completion', () async {
    final container = _containerWithVerification(true);
    addTearDown(container.dispose);
    final source = MockStorageProvider(displayName: 'Source');
    final destination = MockStorageProvider(displayName: 'Destination');
    final entry = FileEntry(
      name: 'file.txt',
      path: '/source/file.txt',
      isDirectory: false,
      size: 4,
    );
    source.addEntry(entry, content: [1, 2, 3, 4]);
    destination.addEntry(
      FileEntry(name: 'target', path: '/target', isDirectory: true),
    );

    final result = await container
        .read(fileOperationsServiceProvider.notifier)
        .executeSync(
          sourceProvider: source,
          destProvider: destination,
          destPath: '/target',
          selectedItems: [
            SyncItem(
              sourceEntry: entry,
              relativePath: entry.name,
              depth: 0,
              status: SyncStatus.missing,
              isSelected: true,
            ),
          ],
          publishCompletion: false,
        );

    expect(result.createdFiles, 1);
    expect(result.failedFiles, 0);
    expect(
      container.read(operationProgressProvider)?.state,
      TransferState.inProgress,
    );
    expect(
      container.read(operationProgressProvider)?.operation,
      TransferOperation.sync,
    );
  });
  test(
    'cut paste preserves clipboard when any move source is missing',
    () async {
      final container = _containerWithVerification(true);
      addTearDown(container.dispose);
      final source = MockStorageProvider();
      final destination = MockStorageProvider();
      source.addEntry(
        FileEntry(
          name: 'kept.txt',
          path: '/kept.txt',
          isDirectory: false,
          size: 1,
        ),
        content: [1],
      );
      container
          .read(storageProviderRegistryProvider.notifier)
          .register('source', source);
      container
          .read(fileClipboardProvider.notifier)
          .cut(['/kept.txt', '/missing.txt'], PanelId.a, 'source');

      await container
          .read(fileOperationsServiceProvider.notifier)
          .paste(destProvider: destination, destPath: '/target');

      expect(await source.exists('/kept.txt'), isTrue);
      expect(container.read(fileClipboardProvider), isNotNull);
      expect(
        container.read(operationProgressProvider)?.state,
        TransferState.failed,
      );
    },
  );

  test(
    'Teslimat 4 kritik test: WebDAV kopyalama calisirken ayni klasore silme kuyruga alinir, iptal edilir ve kopyalama bittikten sonra silme asla baslamaz',
    () async {
      final container = _containerWithVerification(false);
      addTearDown(container.dispose);

      final webdavTarget = _TrackingDeleteWebdavProvider();
      final controllableSource = _ControllableCopyProvider();

      final sourceFile = FileEntry(
        name: 'document.pdf',
        path: '/source/document.pdf',
        isDirectory: false,
        size: 100,
      );
      controllableSource.addEntry(sourceFile, content: List.filled(100, 1));

      final targetFolder = FileEntry(
        name: 'docs',
        path: '/webdav/docs',
        isDirectory: true,
      );
      webdavTarget.addEntry(targetFolder);

      final service = container.read(fileOperationsServiceProvider.notifier);

      // 1. Start copy into /webdav/docs (source will pause at copyGate)
      final copyFuture = service.copy(
        sourceProvider: controllableSource,
        entries: [sourceFile],
        destProvider: webdavTarget,
        destPath: '/webdav/docs',
      );

      await controllableSource.started.future;

      // 2. Queue delete of the same target folder /webdav/docs
      final deleteFuture = service.delete(
        provider: webdavTarget,
        entries: [targetFolder],
      );

      await Future<void>.delayed(Duration.zero);

      // 3. Verify in snapshots: copy is running, delete is waitingForResources
      final snapshots = service.operationSnapshot;
      expect(snapshots.length, 2);

      final copySnapshot = snapshots.firstWhere(
        (s) => s.type == OperationType.copy,
      );
      final deleteSnapshot = snapshots.firstWhere(
        (s) => s.type == OperationType.delete,
      );

      expect(copySnapshot.state, OperationJobState.running);
      expect(deleteSnapshot.state, OperationJobState.waitingForResources);
      expect(deleteSnapshot.waitingForJobId, copySnapshot.id);

      // 4. Cancel the waiting delete operation individually
      final cancelResult = service.cancelScheduledOperation(deleteSnapshot.id);
      expect(cancelResult, isTrue);

      final postCancelDeleteSnap = service.operationSnapshot.firstWhere(
        (s) => s.id == deleteSnapshot.id,
      );
      expect(postCancelDeleteSnap.state, OperationJobState.cancelled);

      // 5. Complete copy operation
      controllableSource.gate.complete();
      final copyResult = await copyFuture;
      expect(copyResult.state, TransferState.completed);

      await deleteFuture;

      // 6. Verify delete NEVER called the provider!
      expect(webdavTarget.deleteCalls, 0);

      // 7. Verify final states: copy completed, delete cancelled
      final finalSnapshots = service.operationSnapshot;
      expect(
        finalSnapshots.firstWhere((s) => s.id == copySnapshot.id).state,
        OperationJobState.completed,
      );
      expect(
        finalSnapshots.firstWhere((s) => s.id == deleteSnapshot.id).state,
        OperationJobState.cancelled,
      );
    },
  );
}

class _ControllableCopyProvider extends MockStorageProvider {
  final started = Completer<void>();
  final gate = Completer<void>();

  @override
  Stream<TransferProgress> copy(
    String sourcePath,
    StorageProvider destProvider,
    String destPath, {
    CopyOptions options = const CopyOptions(),
    CancelToken? cancelToken,
  }) async* {
    if (!started.isCompleted) started.complete();
    yield TransferProgress(
      operation: TransferOperation.copy,
      state: TransferState.inProgress,
      bytesTransferred: 50,
      totalBytes: 100,
    );
    await gate.future;
    yield TransferProgress(
      operation: TransferOperation.copy,
      state: TransferState.completed,
      bytesTransferred: 100,
      totalBytes: 100,
    );
  }
}

class _TrackingDeleteWebdavProvider extends MockStorageProvider {
  _TrackingDeleteWebdavProvider() : super(displayName: 'WebDAV');

  var deleteCalls = 0;

  @override
  Future<void> delete(String path) async {
    deleteCalls++;
    return super.delete(path);
  }
}
