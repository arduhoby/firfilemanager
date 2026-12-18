import 'dart:async';

import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/storage/mock_storage_provider.dart';

class _StaticSettings extends Settings {
  @override
  SettingsState build() =>
      const SettingsState(loaded: true, verifyCopies: false);
}

/// Records the bytes streamed into [write] so a wipe can be verified without
/// relying on the mock's internal state.
class _RecordingProvider extends MockStorageProvider {
  final chunks = <List<int>>[];
  int totalWritten = 0;

  @override
  Stream<TransferProgress> write(
    String path,
    Stream<List<int>> data, {
    CancelToken? cancelToken,
  }) async* {
    var received = 0;
    await for (final chunk in data) {
      if (cancelToken?.isCancelled ?? false) {
        yield TransferProgress(
          operation: TransferOperation.write,
          state: TransferState.cancelled,
        );
        return;
      }
      chunks.add(chunk);
      received += chunk.length;
      totalWritten = received;
      yield TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.inProgress,
        bytesTransferred: received,
      );
    }
    yield TransferProgress(
      operation: TransferOperation.write,
      state: TransferState.completed,
      bytesTransferred: received,
    );
  }
}

void main() {
  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer(
      overrides: [settingsProvider.overrideWith(() => _StaticSettings())],
    );
    addTearDown(container.dispose);
  });

  test('wipe=true zero-fills every file before deleting it', () async {
    final provider = _RecordingProvider();
    final entry = FileEntry(
      name: 'secret.txt',
      path: '/folder/secret.txt',
      isDirectory: false,
      size: 200 * 1024,
    );
    provider.addEntry(entry, content: List<int>.filled(200 * 1024, 0x5A));
    final service = container.read(fileOperationsServiceProvider.notifier);

    await service.delete(provider: provider, entries: [entry], wipe: true);

    expect(provider.totalWritten, 200 * 1024);
    expect(provider.chunks, isNotEmpty);
    final allZero = provider.chunks.every(
      (chunk) => chunk.every((byte) => byte == 0),
    );
    expect(allZero, isTrue);

    StorageException? missing;
    try {
      await provider.stat('/folder/secret.txt');
    } on StorageException catch (e) {
      missing = e;
    }
    expect(missing?.code, StorageException.notFound);
  });

  test(
    'wipe=true on a directory wipes all files inside before deleting',
    () async {
      final provider = _RecordingProvider();
      final dir = FileEntry(name: 'folder', path: '/folder', isDirectory: true);
      final child = FileEntry(
        name: 'inside.bin',
        path: '/folder/inside.bin',
        isDirectory: false,
        size: 4096,
      );
      provider.addEntry(dir);
      provider.addEntry(child, content: List<int>.filled(4096, 0x77));
      final service = container.read(fileOperationsServiceProvider.notifier);

      await service.delete(provider: provider, entries: [dir], wipe: true);

      expect(provider.totalWritten, 4096);
      expect(
        provider.chunks.every((chunk) => chunk.every((byte) => byte == 0)),
        isTrue,
      );
      StorageException? missing;
      try {
        await provider.stat('/folder/inside.bin');
      } on StorageException catch (e) {
        missing = e;
      }
      expect(missing?.code, StorageException.notFound);
    },
  );
}
