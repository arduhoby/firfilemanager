// A folder copy to WebDAV stopped with "server error, HTTP 404" on files in
// sub-folders. Two engine faults lay behind it: leaf copies did not wait for
// the creation of the folders they live in (a local target hides this, as
// its write creates parents), and a failed folder creation was swallowed, so
// the user only ever saw the misleading 404 of the files inside it.
import 'dart:async';

import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/storage/mock_storage_provider.dart';

/// A remote-like target: creating a folder takes a round trip, and folders
/// whose name starts with [rejectedPrefix] are refused.
class _RemoteLikeTarget extends MockStorageProvider {
  _RemoteLikeTarget({this.rejectedPrefix});

  final String? rejectedPrefix;

  @override
  Future<void> mkdir(String path) async {
    await Future<void>.delayed(const Duration(milliseconds: 30));
    final prefix = rejectedPrefix;
    if (prefix != null && basename(path).startsWith(prefix)) {
      throw StorageException(
        'Klasör oluşturma reddedildi',
        code: StorageException.accessDenied,
        path: path,
      );
    }
    await super.mkdir(path);
  }
}

/// A source whose copies behave like an upload: the target folder must
/// already exist, as on a WebDAV server (which answers 404 otherwise).
class _UploadingSource extends MockStorageProvider {
  @override
  Stream<TransferProgress> copy(
    String sourcePath,
    StorageProvider destProvider,
    String destPath, {
    CopyOptions options = const CopyOptions(),
    CancelToken? cancelToken,
  }) async* {
    if (!await destProvider.exists(dirname(normalizePath(destPath)))) {
      yield TransferProgress(
        operation: TransferOperation.copy,
        state: TransferState.failed,
        error: 'Üst klasör yok (HTTP 404)',
      );
      return;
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

FileEntry _dir(String path) =>
    FileEntry(name: path.split('/').last, path: path, isDirectory: true);

FileEntry _file(String path) => FileEntry(
  name: path.split('/').last,
  path: path,
  isDirectory: false,
  size: 3,
);

void main() {
  late ProviderContainer container;
  late _UploadingSource source;

  setUp(() {
    container = ProviderContainer();
    source = _UploadingSource()
      ..seed(
        {
          '/src': _dir('/src'),
          '/src/top.txt': _file('/src/top.txt'),
          '/src/sub': _dir('/src/sub'),
          '/src/sub/deep': _dir('/src/sub/deep'),
          '/src/sub/deep/a.txt': _file('/src/sub/deep/a.txt'),
          '/src/.hidden': _dir('/src/.hidden'),
          '/src/.hidden/b.txt': _file('/src/.hidden/b.txt'),
        },
        contents: {
          '/src/top.txt': [1, 2, 3],
          '/src/sub/deep/a.txt': [1, 2, 3],
          '/src/.hidden/b.txt': [1, 2, 3],
        },
      );
  });

  tearDown(() => container.dispose());

  Future<TransferProgress> copyTo(MockStorageProvider target) {
    target.seed({'/dst': _dir('/dst')});
    return container
        .read(fileOperationsServiceProvider.notifier)
        .copy(
          sourceProvider: source,
          entries: [_dir('/src')],
          destProvider: target,
          destPath: '/dst',
        );
  }

  test('a file is copied only after the folders it lives in exist', () async {
    final target = _RemoteLikeTarget();

    final result = await copyTo(target);

    expect(result.state, TransferState.completed, reason: result.error);
    expect(await target.exists('/dst/src/sub/deep/a.txt'), isTrue);
    expect(await target.exists('/dst/src/.hidden/b.txt'), isTrue);
  });

  test('a folder that cannot be created fails the copy with its own '
      'reason', () async {
    final target = _RemoteLikeTarget(rejectedPrefix: '.');

    final result = await copyTo(target);

    expect(result.state, TransferState.failed);
    expect(result.error, contains('Klasör oluşturma reddedildi'));
    expect(result.error, isNot(contains('Üst klasör yok')));
  });
}
