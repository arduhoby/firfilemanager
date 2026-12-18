// AGENTS.md §3A, Faz 4: compress, extract, split and merge run as jobs of
// the single OperationScheduler. They take resource locks, wait for
// conflicting work, appear in the operation snapshot and are cancelled
// through the same gateway as copy/move/delete/sync.
import 'dart:async';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:fir_file_manager/features/file_operations/archive_models.dart';
import 'package:fir_file_manager/features/file_operations/file_chunk_service.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_state.dart';
import 'package:fir_file_manager/features/file_operations/operation_manager/operation_job.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../core/storage/mock_storage_provider.dart';

class _StaticSettings extends Settings {
  @override
  SettingsState build() =>
      const SettingsState(loaded: true, verifyCopies: false);
}

/// Copy blocks until its cancel token fires; holds a write lock on a folder.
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

FileEntry _fileEntry(File file) => FileEntry(
  name: p.basename(file.path),
  path: file.path,
  isDirectory: false,
  size: file.lengthSync(),
);

void main() {
  late Directory root;
  late Directory work;
  late ProviderContainer container;
  late FileOperationsService service;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('fir_archive_jobs_');
    work = await Directory(p.join(root.path, 'work')).create();
    container = ProviderContainer(
      overrides: [settingsProvider.overrideWith(_StaticSettings.new)],
    );
    service = container.read(fileOperationsServiceProvider.notifier);
  });

  tearDown(() async {
    service.cancelOperation();
    container.dispose();
    if (await root.exists()) await root.delete(recursive: true);
  });

  OperationJobSnapshot jobOf(OperationType type) =>
      service.operationSnapshot.lastWhere((job) => job.type == type);

  /// Starts a copy that holds a write lock on [folder] until cancelled.
  Future<(Future<TransferProgress>, String)> holdWriteLock(
    String folder,
  ) async {
    final source = _BlockingCopyProvider();
    final entry = FileEntry(
      name: 'blocker.bin',
      path: '/elsewhere/blocker.bin',
      isDirectory: false,
      size: 1,
    );
    source.addEntry(entry, content: [1]);
    final copy = service.copy(
      sourceProvider: source,
      entries: [entry],
      destProvider: MockStorageProvider(),
      destPath: folder,
    );
    await source.started.future;
    return (copy, jobOf(OperationType.copy).id);
  }

  Future<File> writeZip(String name, Map<String, String> files) async {
    final archive = Archive();
    for (final entry in files.entries) {
      archive.addFile(ArchiveFile.string(entry.key, entry.value));
    }
    final file = File(p.join(root.path, name));
    await file.writeAsBytes(ZipEncoder().encode(archive));
    return file;
  }

  test('compress waits for a copy into the same folder, then runs', () async {
    final source = File(p.join(root.path, 'a.txt'))..writeAsStringSync('A');
    final (copy, copyId) = await holdWriteLock(work.path);

    final compress = service.compressToPanels(
      entries: [_fileEntry(source)],
      sourceProvider: LocalProvider(),
      destinationPanelIds: const [PanelId.b],
      destinationPaths: {PanelId.b: work.path},
      archiveName: 'out',
      format: ArchiveFormat.zip,
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(
      jobOf(OperationType.compress).state,
      OperationJobState.waitingForResources,
    );
    expect(jobOf(OperationType.compress).waitingForJobId, copyId);
    expect(File(p.join(work.path, 'out.zip')).existsSync(), isFalse);

    expect(service.cancelScheduledOperation(copyId), isTrue);
    expect((await copy).state, TransferState.cancelled);

    final result = await compress;
    expect(result.isSuccessful, isTrue);
    expect(File(p.join(work.path, 'out.zip')).existsSync(), isTrue);
    expect(jobOf(OperationType.compress).state, OperationJobState.completed);
  });

  test('extract runs as a job and writes the archive content', () async {
    final zip = await writeZip('in.zip', {'x.txt': 'X'});

    final result = await service.extractArchive(
      archivePath: zip.path,
      destDir: work.path,
    );

    expect(result.state, TransferState.completed);
    // Extraction goes into a folder named after the archive.
    expect(File(p.join(work.path, 'in', 'x.txt')).readAsStringSync(), 'X');
    expect(jobOf(OperationType.extract).state, OperationJobState.completed);
  });

  test('single cancel drops a queued extract before it starts', () async {
    final zip = await writeZip('in.zip', {'x.txt': 'X'});
    final (copy, _) = await holdWriteLock(work.path);

    final extract = service.extractArchive(
      archivePath: zip.path,
      destDir: work.path,
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final extractJob = jobOf(OperationType.extract);
    expect(extractJob.state, OperationJobState.waitingForResources);

    expect(service.cancelScheduledOperation(extractJob.id), isTrue);
    final result = await extract;

    expect(result.state, TransferState.cancelled);
    expect(Directory(p.join(work.path, 'in')).existsSync(), isFalse);
    expect(jobOf(OperationType.extract).state, OperationJobState.cancelled);

    service.cancelOperation();
    await copy;
  });

  test('split and merge run as jobs and round-trip the file', () async {
    final original = File(p.join(work.path, 'data.bin'))
      ..writeAsBytesSync(List<int>.generate(2500, (i) => i % 251));
    final bytes = original.readAsBytesSync();

    final parts = await service.splitFile(
      entry: _fileEntry(original),
      partSizeBytes: 1000,
    );
    expect(parts, 3);
    expect(jobOf(OperationType.split).state, OperationJobState.completed);

    await original.delete();
    final partEntries =
        work
            .listSync()
            .whereType<File>()
            .map(_fileEntry)
            .where((entry) => FilePartInfo.parse(entry.name) != null)
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name));
    expect(partEntries, hasLength(3));

    final output = await service.mergeFileParts(entries: partEntries);
    expect(File(output).readAsBytesSync(), bytes);
    expect(jobOf(OperationType.merge).state, OperationJobState.completed);
  });

  test('cancel all drops a queued split and leaves no parts', () async {
    final original = File(p.join(work.path, 'data.bin'))
      ..writeAsBytesSync(List<int>.filled(2500, 7));
    final (copy, _) = await holdWriteLock(work.path);

    final split = service.splitFile(
      entry: _fileEntry(original),
      partSizeBytes: 1000,
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(
      jobOf(OperationType.split).state,
      OperationJobState.waitingForResources,
    );

    service.cancelOperation();

    await expectLater(split, throwsA(isA<FileChunkCancelled>()));
    await copy;
    expect(jobOf(OperationType.split).state, OperationJobState.cancelled);
    expect(work.listSync().map((entity) => p.basename(entity.path)), [
      'data.bin',
    ]);
  });
}
