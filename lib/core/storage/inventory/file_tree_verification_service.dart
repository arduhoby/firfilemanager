import '../models/file_entry.dart';
import '../models/transfer_progress.dart';
import '../providers/local_provider.dart';
import '../storage_provider.dart';
import 'file_tree_inventory.dart';
import 'file_tree_inventory_service.dart';

/// A logical file expected at the target when an operation is complete.
///
/// The source fields are retained for call-site compatibility. Verification
/// intentionally uses no file content, file size, or remote download.
class FileVerificationExpectation {
  const FileVerificationExpectation({
    required this.sourceProvider,
    required this.sourcePath,
    required this.targetProvider,
    required this.targetPath,
    required this.expectedSize,
    this.expectedSymlink = false,
    this.expectedSymlinkTarget,
  });

  final StorageProvider sourceProvider;
  final String sourcePath;
  final StorageProvider targetProvider;
  final String targetPath;

  /// Retained for API compatibility; logical-count verification does not use
  /// file sizes.
  final int expectedSize;
  final bool expectedSymlink;
  final String? expectedSymlinkTarget;
}

/// A prepared logical target. Preparation performs no source read or hash.
class PreparedFileVerification {
  const PreparedFileVerification({required this.expectation});

  final FileVerificationExpectation expectation;
}

class FileVerificationFailure {
  const FileVerificationFailure({
    required this.path,
    required this.reason,
    this.kind = FileVerificationFailureKind.verification,
  });

  final String path;
  final String reason;
  final FileVerificationFailureKind kind;
}

/// The precise class of a logical file-count discrepancy.
enum FileVerificationFailureKind {
  missing,
  unexpected,
  inaccessible,
  verification,
}

class FileVerificationReport {
  const FileVerificationReport({
    required this.verifiedFiles,
    required this.failures,
  });

  final int verifiedFiles;
  final List<FileVerificationFailure> failures;

  bool get isVerified => failures.isEmpty;

  TransferVerificationResult toTransferResult({required int expectedFiles}) =>
      TransferVerificationResult(
        status: isVerified
            ? TransferVerificationStatus.verified
            : switch (failures.first.kind) {
                FileVerificationFailureKind.missing =>
                  TransferVerificationStatus.missingFiles,
                FileVerificationFailureKind.unexpected =>
                  TransferVerificationStatus.unexpectedFiles,
                FileVerificationFailureKind.inaccessible =>
                  TransferVerificationStatus.inaccessible,
                FileVerificationFailureKind.verification =>
                  TransferVerificationStatus.failed,
              },
        expectedFiles: expectedFiles,
        verifiedFiles: verifiedFiles,
        detail: failures.isEmpty ? null : failures.first.reason,
      );
}

/// Canonical owner of logical file-count verification for every provider.
///
/// The only completion criterion is the number of visible logical files:
/// hidden files are included, symbolic links are one item, directories are
/// excluded, and links are never followed. Remote providers are never copied
/// back or hashed as part of verification.
class FileTreeVerificationService {
  const FileTreeVerificationService();

  static const _inventoryService = FileTreeInventoryService();

  Future<List<PreparedFileVerification>> prepareSources(
    Iterable<FileVerificationExpectation> expectations, {
    CancelToken? cancelToken,
  }) async {
    final prepared = <PreparedFileVerification>[];
    for (final expectation in expectations) {
      _throwIfCancelled(cancelToken);
      prepared.add(PreparedFileVerification(expectation: expectation));
    }
    return prepared;
  }

  /// Verifies individually copied logical files without reading their content.
  ///
  /// Remote providers are checked parent-directory by parent-directory: a
  /// remote `stat()` on WebDAV lists the whole parent, so verifying N sibling
  /// files one-by-one triggered N full directory listings after the last byte
  /// had already transferred (the visible "waiting after 100%" on remote
  /// moves). One `list()` per parent verifies every sibling with a single
  /// round-trip; the check keeps identical semantics (existence, type,
  /// symlink target). A failed batched listing falls back to the per-file
  /// path. Local targets keep the per-file `stat()` path (cheap syscalls plus
  /// platform hidden-attribute semantics).
  Future<FileVerificationReport> verifyTargets(
    Iterable<PreparedFileVerification> prepared, {
    CancelToken? cancelToken,
  }) async {
    var verifiedFiles = 0;
    final failures = <FileVerificationFailure>[];

    final localItems = <PreparedFileVerification>[];
    final remoteByParent =
        <StorageProvider, Map<String, List<PreparedFileVerification>>>{};
    for (final item in prepared) {
      final provider = item.expectation.targetProvider;
      if (provider is LocalProvider) {
        localItems.add(item);
        continue;
      }
      final parent = provider.dirname(
        provider.normalizePath(item.expectation.targetPath),
      );
      remoteByParent
          .putIfAbsent(
            provider,
            () => <String, List<PreparedFileVerification>>{},
          )
          .putIfAbsent(parent, () => <PreparedFileVerification>[])
          .add(item);
    }

    for (final item in localItems) {
      _throwIfCancelled(cancelToken);
      final result = await _verifySingleTarget(item, cancelToken);
      if (result == null) {
        verifiedFiles++;
      } else {
        failures.add(result);
      }
    }

    for (final byParent in remoteByParent.entries) {
      final provider = byParent.key;
      for (final group in byParent.value.entries) {
        _throwIfCancelled(cancelToken);
        Map<String, FileEntry>? listed;
        try {
          final children = await provider.list(
            group.key,
            const ListOptions(showHidden: true),
          );
          listed = {
            for (final child in children)
              provider.normalizePath(child.path): child,
          };
        } catch (error) {
          if (cancelToken?.isCancelled ?? false) rethrow;
          listed = null;
        }
        if (listed == null) {
          // The batched listing failed; fall back to the per-file path so
          // the report keeps the exact per-file failure semantics.
          for (final item in group.value) {
            _throwIfCancelled(cancelToken);
            final result = await _verifySingleTarget(item, cancelToken);
            if (result == null) {
              verifiedFiles++;
            } else {
              failures.add(result);
            }
          }
          continue;
        }
        for (final item in group.value) {
          _throwIfCancelled(cancelToken);
          final expectation = item.expectation;
          final target = listed[provider.normalizePath(expectation.targetPath)];
          if (target == null ||
              (!expectation.expectedSymlink && target.isDirectory) ||
              target.symlink != expectation.expectedSymlink ||
              (expectation.expectedSymlink &&
                  target.symlinkTarget != expectation.expectedSymlinkTarget)) {
            failures.add(
              FileVerificationFailure(
                path: expectation.targetPath,
                kind: FileVerificationFailureKind.missing,
                reason: 'Hedefte mantıksal dosya bulunamadı.',
              ),
            );
          } else {
            verifiedFiles++;
          }
        }
      }
    }

    return FileVerificationReport(
      verifiedFiles: verifiedFiles,
      failures: List.unmodifiable(failures),
    );
  }

  /// The original per-target check. Returns null when the target verifies.
  Future<FileVerificationFailure?> _verifySingleTarget(
    PreparedFileVerification item,
    CancelToken? cancelToken,
  ) async {
    final expectation = item.expectation;
    try {
      final target = await expectation.targetProvider.stat(
        expectation.targetPath,
      );
      final localMismatch =
          expectation.targetProvider is LocalProvider &&
          (!expectation.expectedSymlink &&
              (target.symlink ||
                  target.isDirectory ||
                  target.size != expectation.expectedSize));
      if ((!expectation.expectedSymlink && target.isDirectory) ||
          target.symlink != expectation.expectedSymlink ||
          (expectation.expectedSymlink &&
              target.symlinkTarget != expectation.expectedSymlinkTarget) ||
          localMismatch) {
        return FileVerificationFailure(
          path: expectation.targetPath,
          kind: FileVerificationFailureKind.missing,
          reason: 'Hedefte mantıksal dosya bulunamadı.',
        );
      }
      return null;
    } catch (error) {
      if (cancelToken?.isCancelled ?? false) rethrow;
      return FileVerificationFailure(
        path: expectation.targetPath,
        kind: _failureKindFor(error),
        reason: error.toString().split('\n').first,
      );
    }
  }

  /// Re-scans one target root and compares only logical file counts.
  ///
  /// `expectedRootIsDirectory` and `preparedFiles` remain in the signature
  /// while callers migrate, but intentionally impose no type, path, size, or
  /// content comparison.
  Future<FileVerificationReport> verifyEntryTree({
    required StorageProvider targetProvider,
    required String targetRootPath,
    required bool expectedRootIsDirectory,
    required Iterable<FileTreeInventoryItem> expectedItems,
    required Iterable<PreparedFileVerification> preparedFiles,
    CancelToken? cancelToken,
  }) async {
    _throwIfCancelled(cancelToken);
    final expectedFiles = expectedItems
        .where((item) => item.type != FileTreeEntryType.directory)
        .length;
    try {
      final targetInventory = await _inventoryService.scan(
        targetProvider,
        targetRootPath,
        options: const FileTreeInventoryOptions(followSymbolicLinks: false),
        cancelToken: cancelToken,
      );
      _throwIfCancelled(cancelToken);
      final failures = <FileVerificationFailure>[
        for (final issue in targetInventory.issues)
          FileVerificationFailure(
            path: issue.relativePath,
            kind: FileVerificationFailureKind.inaccessible,
            reason: issue.message,
          ),
      ];
      final actualFiles = targetInventory.items
          .where((item) => item.type != FileTreeEntryType.directory)
          .length;
      if (targetProvider is LocalProvider) {
        final expectedByRelativePath = {
          for (final item in expectedItems) item.relativePath: item,
        };
        final actualByRelativePath = targetInventory.byRelativePath;
        final expectedRootLink = expectedByRelativePath[''];
        final root = await targetProvider.stat(targetRootPath);
        if (expectedRootLink?.type == FileTreeEntryType.symbolicLink) {
          if (!root.symlink ||
              root.symlinkTarget != expectedRootLink!.symbolicLinkTarget) {
            failures.add(
              FileVerificationFailure(
                path: targetRootPath,
                kind: FileVerificationFailureKind.verification,
                reason: 'Hedef kök symbolic link ile eşleşmiyor.',
              ),
            );
          }
        } else if (expectedRootIsDirectory &&
            (root.symlink || !root.isDirectory)) {
          failures.add(
            FileVerificationFailure(
              path: targetRootPath,
              kind: FileVerificationFailureKind.verification,
              reason: 'Hedef kök dizin türü ile eşleşmiyor.',
            ),
          );
        }
        final expectedPaths = expectedByRelativePath.keys.toSet();
        final actualPaths = actualByRelativePath.keys.toSet();
        if (expectedPaths.length != actualPaths.length ||
            !expectedPaths.containsAll(actualPaths)) {
          failures.add(
            FileVerificationFailure(
              path: targetRootPath,
              kind: FileVerificationFailureKind.verification,
              reason: 'Hedefteki göreli yol kümesi kaynakla eşleşmiyor.',
            ),
          );
        }
        for (final expected in expectedByRelativePath.entries) {
          final actual = actualByRelativePath[expected.key];
          if (actual == null || actual.type != expected.value.type) {
            failures.add(
              FileVerificationFailure(
                path: expected.key,
                kind: FileVerificationFailureKind.verification,
                reason: 'Hedef giriş türü kaynakla eşleşmiyor.',
              ),
            );
            continue;
          }
          if (expected.value.type == FileTreeEntryType.file &&
              actual.size != expected.value.size) {
            failures.add(
              FileVerificationFailure(
                path: expected.key,
                kind: FileVerificationFailureKind.verification,
                reason: 'Hedef dosya boyutu kaynakla eşleşmiyor.',
              ),
            );
          }
          if (expected.value.type == FileTreeEntryType.symbolicLink &&
              actual.symbolicLinkTarget != expected.value.symbolicLinkTarget) {
            failures.add(
              FileVerificationFailure(
                path: expected.key,
                kind: FileVerificationFailureKind.verification,
                reason: 'Symbolic link target does not match the source.',
              ),
            );
          }
        }
      }
      if (actualFiles != expectedFiles) {
        failures.add(
          FileVerificationFailure(
            path: targetRootPath,
            kind: actualFiles < expectedFiles
                ? FileVerificationFailureKind.missing
                : FileVerificationFailureKind.unexpected,
            reason:
                'Mantıksal dosya sayısı uyuşmuyor: beklenen $expectedFiles, '
                'hedefte $actualFiles.',
          ),
        );
      }
      // Count-only verification is retained for remote normal files, but a symbolic
      // link must remain the same logical link. A dereferenced link can have
      // the right count while silently copying the wrong thing.
      if (targetProvider is LocalProvider) {
        final actualByRelativePath = targetInventory.byRelativePath;
        for (final expected in expectedItems.where(
          (item) => item.type == FileTreeEntryType.symbolicLink,
        )) {
          final actual = actualByRelativePath[expected.relativePath];
          if (actual == null ||
              actual.type != FileTreeEntryType.symbolicLink ||
              actual.symbolicLinkTarget != expected.symbolicLinkTarget) {
            failures.add(
              FileVerificationFailure(
                path: expected.relativePath,
                kind: FileVerificationFailureKind.verification,
                reason: 'Symbolic link target does not match the source.',
              ),
            );
          }
        }
      }
      return FileVerificationReport(
        verifiedFiles: actualFiles,
        failures: List.unmodifiable(failures),
      );
    } catch (error) {
      if (cancelToken?.isCancelled ?? false) rethrow;
      return FileVerificationReport(
        verifiedFiles: 0,
        failures: [
          FileVerificationFailure(
            path: targetRootPath,
            kind: _failureKindFor(error),
            reason: error.toString().split('\n').first,
          ),
        ],
      );
    }
  }

  static FileVerificationFailureKind _failureKindFor(Object error) {
    if (error is StorageException && error.code == StorageException.notFound) {
      return FileVerificationFailureKind.missing;
    }
    return FileVerificationFailureKind.inaccessible;
  }

  void _throwIfCancelled(CancelToken? cancelToken) {
    if (cancelToken?.isCancelled ?? false) {
      throw StateError('Dosya doğrulaması iptal edildi.');
    }
  }
}
