import 'dart:async';
import 'dart:io';

import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/storage/mock_storage_provider.dart';

class _NoVerification extends Settings {
  @override
  SettingsState build() =>
      const SettingsState(loaded: true, verifyCopies: false);
}

/// A target that is slow to create one folder, as a FAT USB stick is slow to
/// create each of thousands: `mkdir` of [slowFolder] waits for [release].
class _SlowFolderTarget extends MockStorageProvider {
  _SlowFolderTarget(this.slowFolder);

  final String slowFolder;
  final release = Completer<void>();
  final firstWrite = Completer<String>();

  @override
  Future<void> mkdir(String path) async {
    if (path == slowFolder) await release.future;
    await super.mkdir(path);
  }

  @override
  Stream<TransferProgress> write(
    String path,
    Stream<List<int>> data, {
    CancelToken? cancelToken,
  }) {
    if (!firstWrite.isCompleted) firstWrite.complete(path);
    return super.write(path, data, cancelToken: cancelToken);
  }
}

void main() {
  late Directory temporary;

  setUp(() async {
    temporary = await Directory.systemTemp.createTemp('fir-slow-folder-');
    Directory('${temporary.path}/klasor/a').createSync(recursive: true);
    Directory('${temporary.path}/klasor/z').createSync(recursive: true);
    File('${temporary.path}/klasor/a/1.bin').writeAsBytesSync([1, 2, 3]);
    File('${temporary.path}/klasor/z/2.bin').writeAsBytesSync([4, 5, 6]);
  });

  tearDown(() async {
    await temporary.delete(recursive: true);
  });

  test('a file starts once its own folder exists, not every folder', () async {
    final target = _SlowFolderTarget('/hedef/klasor/z');
    final container = ProviderContainer(
      overrides: [settingsProvider.overrideWith(_NoVerification.new)],
    );
    addTearDown(container.dispose);

    final copy = container
        .read(fileOperationsServiceProvider.notifier)
        .copy(
          sourceProvider: LocalProvider(),
          entries: [
            FileEntry(
              name: 'klasor',
              path: '${temporary.path}/klasor',
              isDirectory: true,
            ),
          ],
          destProvider: target,
          destPath: '/hedef',
        );

    // Folder `z` is still being created; the file in `a` must not wait.
    final first = await target.firstWrite.future.timeout(
      const Duration(seconds: 5),
      onTimeout: () => 'nothing was written',
    );
    expect(first, '/hedef/klasor/a/1.bin');

    target.release.complete();
    final result = await copy;
    expect(result.state, TransferState.completed, reason: result.error);
    expect(await target.exists('/hedef/klasor/z/2.bin'), isTrue);
  });
}
