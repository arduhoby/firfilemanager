// AGENTS.md §3A, Faz 5.
// - A copy or move to several panels is ONE scheduler job: the source stays
//   locked from the first target to the source deletion, and the per-target
//   copy is the engine's _copyNow. A move deletes its source through the
//   same step as a single-panel move (including the "source still exists"
//   check), not through a separate delete job.
// - Rename, create folder and create file are lightweight scheduler jobs:
//   they wait for conflicting work, but not for a free slot.
import 'dart:async';

import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_state.dart';
import 'package:fir_file_manager/features/file_operations/multi_panel_transfer_coordinator.dart';
import 'package:fir_file_manager/features/file_operations/operation_manager/operation_job.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/storage/mock_storage_provider.dart';

class _StaticSettings extends Settings {
  @override
  SettingsState build() =>
      const SettingsState(loaded: true, verifyCopies: false);
}

/// Copy blocks until its cancel token fires.
class _BlockingCopyProvider extends MockStorageProvider {
  final started = Completer<void>();

  @override
  Stream<TransferProgress> copy(
    String sourcePath,
    StorageProvider destProvider,
    String destPath, {
    CopyOptions options = const CopyOptions(),
    CancelToken? cancelToken,
  }) async* {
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

/// Accepts delete without removing anything, like a server that answers
/// 204 but keeps the file.
class _StickySourceProvider extends MockStorageProvider {
  @override
  Future<void> delete(String path) async {}
}

/// Write reports failure without throwing.
class _FailingWriteProvider extends MockStorageProvider {
  @override
  Stream<TransferProgress> write(
    String path,
    Stream<List<int>> data, {
    CancelToken? cancelToken,
  }) async* {
    yield TransferProgress(
      operation: TransferOperation.write,
      state: TransferState.failed,
      error: 'Disk dolu',
    );
  }
}

const _panelC = PanelId('panel-c');

final _file = FileEntry(
  name: 'a.txt',
  path: '/src/a.txt',
  isDirectory: false,
  size: 3,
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
  tearDown(() {
    service.cancelOperation();
    container.dispose();
  });

  MockStorageProvider folder(String path) => MockStorageProvider()
    ..addEntry(
      FileEntry(name: path.substring(1), path: path, isDirectory: true),
    );

  Future<MultiPanelTransferResult> toPanels(
    TransferOperation operation,
    MockStorageProvider source,
    Map<PanelId, MockStorageProvider> targets,
  ) => service.transferToPanels(
    operation: operation,
    sourceProvider: source,
    entries: [_file],
    destinationPanelIds: targets.keys.toList(),
    destinationProviders: targets,
    destinationPaths: {for (final id in targets.keys) id: '/t'},
  );

  group('multi-panel transfer', () {
    test('copy to two panels is one copy job', () async {
      final source = MockStorageProvider()..addEntry(_file, content: [1, 2, 3]);
      final b = folder('/t');
      final c = folder('/t');
      final jobTypes = <OperationType>{};
      final subscription = service.operationSnapshots.listen(
        (jobs) => jobTypes.addAll(jobs.map((job) => job.type)),
      );
      addTearDown(subscription.cancel);

      final result = await toPanels(TransferOperation.copy, source, {
        PanelId.b: b,
        _panelC: c,
      });

      expect(result.allTargetsSuccessful, isTrue);
      expect(await b.exists('/t/a.txt'), isTrue);
      expect(await c.exists('/t/a.txt'), isTrue);
      expect(service.operationSnapshot.length, 1);
      expect(jobTypes, {OperationType.copy});
    });

    test('the job names its source and target connections for the route '
        'shown in the progress panel', () async {
      final source = MockStorageProvider()..addEntry(_file, content: [1, 2, 3]);

      await toPanels(TransferOperation.copy, source, {PanelId.b: folder('/t')});

      final job = service.operationSnapshot.single;
      expect(job.sourceProviderId, 'local');
      expect(job.targetProviderId, 'local');
    });

    test('move deletes the source once, after every target', () async {
      final source = MockStorageProvider()..addEntry(_file, content: [1, 2, 3]);
      final b = folder('/t');
      final c = folder('/t');

      final result = await toPanels(TransferOperation.move, source, {
        PanelId.b: b,
        _panelC: c,
      });

      expect(result.isSuccessful, isTrue, reason: result.sourceDeleteError);
      expect(await source.exists(_file.path), isFalse);
      expect(await c.exists('/t/a.txt'), isTrue);
      expect(service.operationSnapshot.single.type, OperationType.move);
    });

    test('move keeps the source when a target is unavailable', () async {
      final source = MockStorageProvider()..addEntry(_file, content: [1, 2, 3]);

      final result = await service.transferToPanels(
        operation: TransferOperation.move,
        sourceProvider: source,
        entries: [_file],
        destinationPanelIds: const [PanelId.b, _panelC],
        destinationProviders: {PanelId.b: folder('/t'), _panelC: null},
        destinationPaths: {PanelId.b: '/t', _panelC: '/t'},
      );

      expect(result.isSuccessful, isFalse);
      expect(result.sourceDeleted, isFalse);
      expect(await source.exists(_file.path), isTrue);
    });

    test(
      'move uses the shared source deletion and its existence check',
      () async {
        final source = _StickySourceProvider()
          ..addEntry(_file, content: [1, 2, 3]);

        final result = await toPanels(TransferOperation.move, source, {
          PanelId.b: folder('/t'),
        });

        expect(result.sourceDeleted, isFalse);
        expect(result.sourceDeleteError, contains('kaynak hâlâ mevcut'));
      },
    );
  });

  group('lightweight metadata jobs', () {
    test('rename is a rename job', () async {
      final provider = MockStorageProvider()..addEntry(_file, content: [1]);

      await service.rename(provider: provider, entry: _file, newName: 'b.txt');

      expect(await provider.exists('/src/b.txt'), isTrue);
      expect(service.operationSnapshot.single.type, OperationType.rename);
      expect(
        service.operationSnapshot.single.state,
        OperationJobState.completed,
      );
    });

    test('create folder waits for a copy into the same folder', () async {
      final source = _BlockingCopyProvider()..addEntry(_file, content: [1]);
      final target = folder('/t');
      final copy = service.copy(
        sourceProvider: source,
        entries: [_file],
        destProvider: target,
        destPath: '/t',
      );
      await source.started.future;
      final copyId = service.operationSnapshot.single.id;

      var created = false;
      final mkdir = service
          .mkdir(provider: target, parentPath: '/t', name: 'new')
          .then((_) => created = true);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final waiting = service.operationSnapshot.singleWhere(
        (job) => job.type == OperationType.createFolder,
      );
      expect(waiting.state, OperationJobState.waitingForResources);
      expect(waiting.waitingForJobId, copyId);
      expect(created, isFalse);

      service.cancelScheduledOperation(copyId);
      await copy;
      await mkdir;
      expect(await target.exists('/t/new'), isTrue);
    });

    test('create folder does not wait for a slot behind long copies', () async {
      final sources = [
        for (var i = 0; i < 3; i++)
          _BlockingCopyProvider()..addEntry(_file, content: [1]),
      ];
      final copies = [
        for (var i = 0; i < 3; i++)
          service.copy(
            sourceProvider: sources[i],
            entries: [_file],
            destProvider: folder('/t$i'),
            destPath: '/t$i',
          ),
      ];
      await sources[0].started.future;
      await sources[1].started.future;
      final elsewhere = folder('/other');

      await service
          .mkdir(provider: elsewhere, parentPath: '/other', name: 'new')
          .timeout(const Duration(seconds: 2));

      expect(await elsewhere.exists('/other/new'), isTrue);
      service.cancelOperation();
      await Future.wait(copies);
    });

    test('a failed create file is reported, not swallowed', () async {
      final provider = _FailingWriteProvider();

      await expectLater(
        service.createFile(provider: provider, parentPath: '/', name: 'x'),
        throwsA(
          isA<StorageException>().having(
            (error) => error.message,
            'message',
            contains('Disk dolu'),
          ),
        ),
      );
      expect(service.operationSnapshot.single.type, OperationType.createFile);
      expect(service.operationSnapshot.single.state, OperationJobState.failed);
    });
  });
}
