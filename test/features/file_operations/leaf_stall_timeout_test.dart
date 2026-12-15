// AGENTS.md §3A, Faz 6a: the shared leaf transfer fails a file whose
// transfer stops reporting progress, instead of hanging forever. It applies
// only when both endpoints declare ContinuousProgressReporting (§7): a
// provider that legitimately stays silent (whole-file cloud upload, FTP
// upload, WebDAV waiting for the server) is never timed out by it.
import 'dart:async';

import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/continuous_progress_reporting.dart';
import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:fir_file_manager/features/file_operations/sync_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/storage/mock_storage_provider.dart';

class _StaticSettings extends Settings {
  @override
  SettingsState build() =>
      const SettingsState(loaded: true, verifyCopies: false);
}

enum _Behaviour { hangIgnoringCancel, hangHonoringCancel, steady, pausable }

/// Source whose copy behaves as [behaviour]; it completes by writing the
/// file through the normal mock copy.
class _ScriptedSource extends MockStorageProvider
    implements ContinuousProgressReporting {
  _ScriptedSource(this.behaviour);

  final _Behaviour behaviour;
  final started = Completer<void>();
  var sawCancel = false;

  @override
  Stream<TransferProgress> copy(
    String sourcePath,
    StorageProvider destProvider,
    String destPath, {
    CopyOptions options = const CopyOptions(),
    CancelToken? cancelToken,
  }) async* {
    TransferProgress step(int bytes) => TransferProgress(
      operation: TransferOperation.copy,
      state: TransferState.inProgress,
      bytesTransferred: bytes,
      totalBytes: 100,
    );
    yield step(1);
    if (!started.isCompleted) started.complete();
    switch (behaviour) {
      case _Behaviour.hangIgnoringCancel:
        // A blocked socket read: nothing ever arrives, cancel is ignored.
        await Completer<void>().future;
      case _Behaviour.hangHonoringCancel:
        while (!(cancelToken?.isCancelled ?? false)) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
        sawCancel = true;
        yield TransferProgress(
          operation: TransferOperation.copy,
          state: TransferState.cancelled,
        );
        return;
      case _Behaviour.steady:
        // Slow but alive: total time is well past the stall timeout.
        for (var i = 2; i <= 20; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 30));
          yield step(i);
        }
      case _Behaviour.pausable:
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await cancelToken?.waitWhilePaused();
    }
    yield* super.copy(
      sourcePath,
      destProvider,
      destPath,
      options: options,
      cancelToken: cancelToken,
    );
  }
}

class _ContinuousDestination extends MockStorageProvider
    implements ContinuousProgressReporting {}

/// A source that stays silent longer than the stall timeout and is NOT
/// declared continuous, like a whole-file cloud upload.
class _SilentButHealthySource extends MockStorageProvider {
  @override
  Stream<TransferProgress> copy(
    String sourcePath,
    StorageProvider destProvider,
    String destPath, {
    CopyOptions options = const CopyOptions(),
    CancelToken? cancelToken,
  }) async* {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    yield* super.copy(
      sourcePath,
      destProvider,
      destPath,
      options: options,
      cancelToken: cancelToken,
    );
  }
}

final _entry = FileEntry(
  name: 'a.bin',
  path: '/source/a.bin',
  isDirectory: false,
  size: 100,
);

void main() {
  late ProviderContainer container;
  late FileOperationsService service;
  late Duration savedTimeout;
  late Duration savedGrace;
  late Duration savedInterval;

  setUp(() {
    savedTimeout = FileOperationsService.leafStallTimeout;
    savedGrace = FileOperationsService.leafStallGrace;
    savedInterval = FileOperationsService.leafStallCheckInterval;
    FileOperationsService.leafStallTimeout = const Duration(milliseconds: 200);
    FileOperationsService.leafStallGrace = const Duration(milliseconds: 100);
    FileOperationsService.leafStallCheckInterval = const Duration(
      milliseconds: 20,
    );
    container = ProviderContainer(
      overrides: [settingsProvider.overrideWith(_StaticSettings.new)],
    );
    service = container.read(fileOperationsServiceProvider.notifier);
  });

  tearDown(() {
    FileOperationsService.leafStallTimeout = savedTimeout;
    FileOperationsService.leafStallGrace = savedGrace;
    FileOperationsService.leafStallCheckInterval = savedInterval;
    container.dispose();
  });

  Future<TransferProgress> copyFrom(
    MockStorageProvider source,
    MockStorageProvider destination,
  ) {
    source.addEntry(_entry, content: List<int>.filled(100, 1));
    return service.copy(
      sourceProvider: source,
      entries: [_entry],
      destProvider: destination,
      destPath: '/target',
    );
  }

  test('a hung transfer that ignores cancel fails with a timeout', () async {
    final destination = _ContinuousDestination();
    final result = await copyFrom(
      _ScriptedSource(_Behaviour.hangIgnoringCancel),
      destination,
    ).timeout(const Duration(seconds: 5));

    expect(result.state, TransferState.failed);
    expect(result.error, contains('zaman aşımı'));
    expect(await destination.exists('/target/a.bin'), isFalse);
  });

  test('a stalled transfer is asked to abort before it is failed', () async {
    final source = _ScriptedSource(_Behaviour.hangHonoringCancel);
    final result = await copyFrom(
      source,
      _ContinuousDestination(),
    ).timeout(const Duration(seconds: 5));

    expect(source.sawCancel, isTrue);
    expect(result.state, TransferState.failed);
    expect(result.error, contains('zaman aşımı'));
  });

  test('a slow transfer that keeps reporting progress completes', () async {
    final destination = _ContinuousDestination();
    final result = await copyFrom(
      _ScriptedSource(_Behaviour.steady),
      destination,
    );

    expect(result.state, TransferState.completed);
    expect(await destination.exists('/target/a.bin'), isTrue);
  });

  test('time spent paused does not count as a stall', () async {
    final source = _ScriptedSource(_Behaviour.pausable);
    final pause = PauseToken();
    final token = CancelToken()..pauseToken = pause;
    source.addEntry(_entry, content: List<int>.filled(100, 1));
    final copy = service.copy(
      sourceProvider: source,
      entries: [_entry],
      destProvider: _ContinuousDestination(),
      destPath: '/target',
      operationCancelToken: token,
    );
    await source.started.future;
    pause.pause();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    pause.resume();

    expect((await copy).state, TransferState.completed);
  });

  test('a provider not declared continuous is never timed out', () async {
    final destination = MockStorageProvider();
    final result = await copyFrom(_SilentButHealthySource(), destination);

    expect(result.state, TransferState.completed);
    expect(await destination.exists('/target/a.bin'), isTrue);
  });

  test('a user cancel during a transfer stays a cancel', () async {
    final source = _ScriptedSource(_Behaviour.hangHonoringCancel);
    source.addEntry(_entry, content: List<int>.filled(100, 1));
    final copy = service.copy(
      sourceProvider: source,
      entries: [_entry],
      destProvider: _ContinuousDestination(),
      destPath: '/target',
    );
    await source.started.future;
    service.cancelOperation();

    expect((await copy).state, TransferState.cancelled);
  });

  test('sync uses the same stall timeout', () async {
    final source = _ScriptedSource(_Behaviour.hangIgnoringCancel);
    source.addEntry(_entry, content: List<int>.filled(100, 1));
    final destination = _ContinuousDestination()
      ..addEntry(FileEntry(name: 'target', path: '/target', isDirectory: true));

    final result = await service
        .executeSync(
          sourceProvider: source,
          destProvider: destination,
          destPath: '/target',
          selectedItems: [
            SyncItem(
              sourceEntry: _entry,
              relativePath: _entry.name,
              depth: 0,
              status: SyncStatus.missing,
              isSelected: true,
            ),
          ],
        )
        .timeout(const Duration(seconds: 5));

    expect(result.failedFiles, 1);
    expect(result.failures.single.message, contains('zaman aşımı'));
    expect(await destination.exists('/target/a.bin'), isFalse);
  });
}
