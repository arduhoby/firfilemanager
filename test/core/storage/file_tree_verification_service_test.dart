import 'package:fir_file_manager/core/storage/inventory/file_tree_inventory.dart';
import 'package:fir_file_manager/core/storage/inventory/file_tree_verification_service.dart';
import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import 'mock_storage_provider.dart';

void main() {
  const service = FileTreeVerificationService();

  test('accepts equal-count target with different content and size', () async {
    final source = MockStorageProvider(displayName: 'Source');
    final target = _NoReadbackProvider(displayName: 'Target');
    source.addEntry(
      FileEntry(
        name: 'report.txt',
        path: '/report.txt',
        isDirectory: false,
        size: 3,
      ),
      content: [1, 2, 3],
    );
    target.addEntry(
      FileEntry(
        name: 'report.txt',
        path: '/target/report.txt',
        isDirectory: false,
        size: 99,
      ),
      content: List<int>.filled(99, 7),
    );

    final prepared = await service.prepareSources([
      FileVerificationExpectation(
        sourceProvider: source,
        sourcePath: '/report.txt',
        targetProvider: target,
        targetPath: '/target/report.txt',
        expectedSize: 3,
      ),
    ]);
    final report = await service.verifyTargets(prepared);

    expect(report.isVerified, isTrue);
    expect(report.verifiedFiles, 1);
  });

  test('stops count preparation when cancelled', () async {
    final source = MockStorageProvider(displayName: 'Source');
    final target = MockStorageProvider(displayName: 'Target');
    final token = CancelToken()..cancel();

    await expectLater(
      service.prepareSources([
        FileVerificationExpectation(
          sourceProvider: source,
          sourcePath: '/report.txt',
          targetProvider: target,
          targetPath: '/target/report.txt',
          expectedSize: 3,
        ),
      ], cancelToken: token),
      throwsA(isA<StateError>()),
    );
  });

  test('rejects a target tree with a different logical file count', () async {
    final source = MockStorageProvider(displayName: 'Source');
    final target = MockStorageProvider(displayName: 'Target');
    target.addEntry(
      FileEntry(name: 'target', path: '/target', isDirectory: true),
    );
    target.addEntry(
      FileEntry(
        name: 'first.txt',
        path: '/target/first.txt',
        isDirectory: false,
        size: 1,
      ),
      content: [1],
    );

    final report = await service.verifyEntryTree(
      targetProvider: target,
      targetRootPath: '/target',
      expectedRootIsDirectory: true,
      expectedItems: [_file(source, 'first.txt'), _file(source, 'second.txt')],
      preparedFiles: const [],
    );

    expect(report.isVerified, isFalse);
    expect(report.verifiedFiles, 1);
    expect(report.failures.single.kind, FileVerificationFailureKind.missing);
    expect(report.failures.single.reason, contains('beklenen 2'));
  });

  test(
    'counts hidden files and links as logical files but excludes folders',
    () async {
      final source = MockStorageProvider(displayName: 'Source');
      final target = MockStorageProvider(displayName: 'Target');
      target.addEntry(
        FileEntry(name: 'target', path: '/target', isDirectory: true),
      );
      target.addEntry(
        FileEntry(
          name: '.hidden',
          path: '/target/.hidden',
          isDirectory: false,
          size: 1,
          hidden: true,
        ),
        content: [1],
      );
      target.addEntry(
        FileEntry(
          name: 'link-placeholder',
          path: '/target/link-placeholder',
          isDirectory: false,
          size: 0,
        ),
        content: const [],
      );
      target.addEntry(
        FileEntry(name: 'empty', path: '/target/empty', isDirectory: true),
      );

      final report = await service.verifyEntryTree(
        targetProvider: target,
        targetRootPath: '/target',
        expectedRootIsDirectory: true,
        expectedItems: [
          _file(source, '.hidden', hidden: true),
          FileTreeInventoryItem(
            provider: source,
            sourcePath: '/source/link',
            relativePath: 'link',
            type: FileTreeEntryType.symbolicLink,
            size: 0,
            modified: null,
            hidden: false,
            symbolicLinkTarget: '../elsewhere',
          ),
          FileTreeInventoryItem(
            provider: source,
            sourcePath: '/source/empty',
            relativePath: 'empty',
            type: FileTreeEntryType.directory,
            size: 0,
            modified: null,
            hidden: false,
          ),
        ],
        preparedFiles: const [],
      );

      expect(report.isVerified, isTrue);
      expect(report.verifiedFiles, 2);
    },
  );

  test(
    'remote target verification lists each parent once instead of '
    'one stat per file',
    () async {
      final source = MockStorageProvider(displayName: 'Source');
      final target = _CountingRemoteProvider();
      target.addEntry(
        FileEntry(name: 'dst', path: '/dst', isDirectory: true),
      );
      final expectations = <FileVerificationExpectation>[];
      for (var i = 0; i < 5; i++) {
        target.addEntry(
          FileEntry(
            name: 'f$i.txt',
            path: '/dst/f$i.txt',
            isDirectory: false,
            size: 2,
          ),
          content: [1, 2],
        );
        expectations.add(
          FileVerificationExpectation(
            sourceProvider: source,
            sourcePath: '/src/f$i.txt',
            targetProvider: target,
            targetPath: '/dst/f$i.txt',
            expectedSize: 2,
          ),
        );
      }

      final prepared = await service.prepareSources(expectations);
      final report = await service.verifyTargets(prepared);

      expect(report.isVerified, isTrue);
      expect(report.verifiedFiles, 5);
      expect(target.listCalls, 1, reason: 'one listing verifies the siblings');
      expect(target.statCalls, 0, reason: 'no per-file remote stat remains');
    },
  );

  test(
    'missing remote target is reported and a failed listing falls back '
    'to per-file checks',
    () async {
      final source = MockStorageProvider(displayName: 'Source');
      final target = _CountingRemoteProvider();
      target.addEntry(FileEntry(name: 'dst', path: '/dst', isDirectory: true));
      target.addEntry(
        FileEntry(
          name: 'present.txt',
          path: '/dst/present.txt',
          isDirectory: false,
          size: 2,
        ),
        content: [1, 2],
      );
      final expectations = [
        FileVerificationExpectation(
          sourceProvider: source,
          sourcePath: '/src/present.txt',
          targetProvider: target,
          targetPath: '/dst/present.txt',
          expectedSize: 2,
        ),
        FileVerificationExpectation(
          sourceProvider: source,
          sourcePath: '/src/gone.txt',
          targetProvider: target,
          targetPath: '/dst/gone.txt',
          expectedSize: 2,
        ),
      ];

      final report = await service.verifyTargets(
        await service.prepareSources(expectations),
      );
      expect(report.isVerified, isFalse);
      expect(report.verifiedFiles, 1);
      expect(report.failures.single.kind, FileVerificationFailureKind.missing);

      // When the batched listing itself fails, verification must still run
      // the per-file path (stat) rather than silently passing.
      final failingTarget = _CountingRemoteProvider(failList: true);
      failingTarget.addEntry(
        FileEntry(
          name: 'present.txt',
          path: '/dst/present.txt',
          isDirectory: false,
          size: 2,
        ),
        content: [1, 2],
      );
      final fallbackReport = await service.verifyTargets(
        await service.prepareSources([
          FileVerificationExpectation(
            sourceProvider: source,
            sourcePath: '/src/present.txt',
            targetProvider: failingTarget,
            targetPath: '/dst/present.txt',
            expectedSize: 2,
          ),
        ]),
      );
      expect(fallbackReport.isVerified, isTrue);
      expect(failingTarget.statCalls, 1, reason: 'fallback used stat');
    },
  );
}

class _CountingRemoteProvider extends MockStorageProvider {
  _CountingRemoteProvider({this.failList = false});

  int listCalls = 0;
  int statCalls = 0;
  final bool failList;

  @override
  Future<List<FileEntry>> list(String path, [ListOptions? options]) {
    listCalls++;
    if (failList) {
      throw StorageException(
        'simulated listing failure',
        code: StorageException.networkError,
      );
    }
    return super.list(path, options);
  }

  @override
  Future<FileEntry> stat(String path) {
    statCalls++;
    return super.stat(path);
  }
}

FileTreeInventoryItem _file(
  MockStorageProvider provider,
  String relativePath, {
  bool hidden = false,
}) => FileTreeInventoryItem(
  provider: provider,
  sourcePath: '/source/$relativePath',
  relativePath: relativePath,
  type: FileTreeEntryType.file,
  size: 1,
  modified: null,
  hidden: hidden,
);

class _NoReadbackProvider extends MockStorageProvider {
  _NoReadbackProvider({required super.displayName});

  @override
  Stream<TransferProgress> copy(
    String sourcePath,
    StorageProvider destProvider,
    String destPath, {
    CopyOptions options = const CopyOptions(),
    CancelToken? cancelToken,
  }) async* {
    throw StateError('Doğrulama hedefi geri indirmeye çalıştı.');
  }
}
