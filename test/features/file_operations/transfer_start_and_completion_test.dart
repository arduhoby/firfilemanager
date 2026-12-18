import 'dart:async';

import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_state.dart';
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

/// A source whose directory listing blocks until the test opens [walkGate].
///
/// The streaming pipeline must copy the first file while this listing is still
/// pending; that is the behaviour this file exists to protect.
class _SlowWalkProvider extends MockStorageProvider {
  _SlowWalkProvider({required this.walkGate}) : super(displayName: 'Slow');

  final Completer<void> walkGate;

  /// Every source path the transfer asked this provider to copy.
  final List<String> copiedPaths = [];

  @override
  Future<List<FileEntry>> list(String path, [ListOptions? options]) async {
    // The root listing answers at once so the walk can descend; the nested
    // listing blocks, which is what keeps the walk unfinished.
    if (normalizePath(path) != '/folder') await walkGate.future;
    return super.list(path, options);
  }

  @override
  Stream<TransferProgress> copy(
    String sourcePath,
    StorageProvider destProvider,
    String destPath, {
    CopyOptions options = const CopyOptions(),
    CancelToken? cancelToken,
  }) {
    copiedPaths.add(sourcePath);
    return super.copy(
      sourcePath,
      destProvider,
      destPath,
      options: options,
      cancelToken: cancelToken,
    );
  }
}

void main() {
  test('first file is copied before the source walk finishes', () async {
    final walkGate = Completer<void>();
    final source = _SlowWalkProvider(walkGate: walkGate);
    final destination = MockStorageProvider(displayName: 'Destination');
    final folder = FileEntry(
      name: 'folder',
      path: '/folder',
      isDirectory: true,
      size: 0,
    );
    source.addEntry(folder);
    final first = FileEntry(
      name: 'a.txt',
      path: '/folder/a.txt',
      isDirectory: false,
      size: 1,
    );
    source.addEntry(first, content: [1]);

    final container = ProviderContainer(
      overrides: [settingsProvider.overrideWith(() => _StaticSettings(false))],
    );
    addTearDown(container.dispose);

    final transfer = container
        .read(fileOperationsServiceProvider.notifier)
        .copy(
          sourceProvider: source,
          entries: [folder],
          destProvider: destination,
          destPath: '/target',
        );

    // The walk is blocked, so nothing has been listed yet. The first leaf must
    // still reach the destination.
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(
      source.copiedPaths,
      contains('/folder/a.txt'),
      reason: 'the first file must be copied while the walk is still running',
    );

    walkGate.complete();
    final result = await transfer;
    expect(result.state, TransferState.completed, reason: result.error);
    expect(await destination.exists('/target/folder/a.txt'), isTrue);
  });

  test('completion is the last event: no state change after it', () async {
    final source = MockStorageProvider(displayName: 'Source');
    final destination = MockStorageProvider(displayName: 'Destination');
    final file = FileEntry(
      name: 'a.txt',
      path: '/a.txt',
      isDirectory: false,
      size: 1,
    );
    source.addEntry(file, content: [1]);

    final container = ProviderContainer(
      overrides: [settingsProvider.overrideWith(() => _StaticSettings(false))],
    );
    addTearDown(container.dispose);
    final states = <TransferState>[];
    final subscription = container.listen<TransferProgress?>(
      operationProgressProvider,
      (_, next) {
        if (next != null) states.add(next.state);
      },
      fireImmediately: true,
    );
    addTearDown(subscription.close);

    final result = await container
        .read(fileOperationsServiceProvider.notifier)
        .copy(
          sourceProvider: source,
          entries: [file],
          destProvider: destination,
          destPath: '/target',
        );
    expect(result.state, TransferState.completed, reason: result.error);

    final lastTerminal = states.lastIndexWhere(
      (state) =>
          state == TransferState.completed ||
          state == TransferState.failed ||
          state == TransferState.cancelled,
    );
    expect(lastTerminal, isNot(-1));
    // Nothing may republish a non-terminal state after the transfer finished.
    expect(
      states
          .sublist(lastTerminal)
          .where((state) => state == TransferState.inProgress),
      isEmpty,
    );
    expect(states.last, TransferState.completed);
  });
}
