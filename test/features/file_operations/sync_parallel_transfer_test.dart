import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:fir_file_manager/features/file_operations/sync_models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/storage/mock_storage_provider.dart';
import '_sync_parallel_harness.dart';

void main() {
  group('executeSync parallel leaves', () {
    test('copies every leaf and reports them all as transferred', () async {
      final source = MockStorageProvider();
      final destination = MockStorageProvider();
      final entries = <FileEntry>[];
      for (var i = 0; i < 12; i++) {
        final entry = FileEntry(
          name: 'f$i.txt',
          path: '/src/f$i.txt',
          isDirectory: false,
          size: 2,
        );
        source.addEntry(entry, content: [i, i]);
        entries.add(entry);
      }

      final result = await runExecuteSync(
        sourceProvider: source,
        destProvider: destination,
        destPath: '/dst',
        items: [
          for (final entry in entries)
            SyncItem(
              sourceEntry: entry,
              relativePath: entry.name,
              depth: 0,
              status: SyncStatus.missing,
              isSelected: true,
            ),
        ],
      );

      expect(result.cancelled, isFalse);
      expect(result.failedFiles, 0);
      expect(result.createdFiles, entries.length);
      for (final entry in entries) {
        expect(await destination.exists('/dst/${entry.name}'), isTrue);
      }
    });

    test('reaches the destination through the shared folder first', () async {
      // A leaf two levels deep must find its folders created before it is
      // written, even though leaves now run concurrently.
      final source = MockStorageProvider();
      final destination = MockStorageProvider();
      final entry = FileEntry(
        name: 'deep.txt',
        path: '/src/a/b/deep.txt',
        isDirectory: false,
        size: 1,
      );
      source.addEntry(entry, content: [1]);

      final result = await runExecuteSync(
        sourceProvider: source,
        destProvider: destination,
        destPath: '/dst',
        items: [
          SyncItem(
            sourceEntry: entry,
            relativePath: 'a/b/deep.txt',
            depth: 2,
            status: SyncStatus.missing,
            isSelected: true,
          ),
        ],
      );

      expect(result.failedFiles, 0);
      expect(await destination.exists('/dst/a/b/deep.txt'), isTrue);
    });

    test('stops starting new leaves once cancelled', () async {
      final source = CancellableCopyProvider();
      final destination = MockStorageProvider();
      final items = <SyncItem>[];
      for (var i = 0; i < 20; i++) {
        final entry = FileEntry(
          name: 'c$i.txt',
          path: '/src/c$i.txt',
          isDirectory: false,
          size: 1,
        );
        source.addEntry(entry, content: [i]);
        items.add(
          SyncItem(
            sourceEntry: entry,
            relativePath: entry.name,
            depth: 0,
            status: SyncStatus.missing,
            isSelected: true,
          ),
        );
      }
      source.onFirstCopy = (cancelToken) => cancelToken?.cancel();

      final result = await runExecuteSync(
        sourceProvider: source,
        destProvider: destination,
        destPath: '/dst',
        items: items,
      );

      expect(result.cancelled, isTrue);
      // The pool must not have walked the whole list after the cancel.
      expect(source.copiesStarted, lessThan(items.length));
    });
  });
}

/// A provider that cancels the operation as soon as the first leaf starts,
/// which is how a user pressing cancel mid-transfer looks to the pool.
class CancellableCopyProvider extends MockStorageProvider {
  int copiesStarted = 0;
  void Function(CancelToken? cancelToken)? onFirstCopy;

  @override
  Stream<TransferProgress> copy(
    String sourcePath,
    StorageProvider destProvider,
    String destPath, {
    CopyOptions options = const CopyOptions(),
    CancelToken? cancelToken,
  }) {
    copiesStarted++;
    if (copiesStarted == 1) onFirstCopy?.call(cancelToken);
    return super.copy(
      sourcePath,
      destProvider,
      destPath,
      options: options,
      cancelToken: cancelToken,
    );
  }
}
