import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../core/storage/inventory/file_tree_inventory.dart';
import '../../core/storage/inventory/file_tree_inventory_service.dart';
import '../../core/storage/models/file_entry.dart';
import '../../core/storage/models/transfer_progress.dart';
import '../../core/storage/providers/local_provider.dart';
import '../../core/storage/storage_provider.dart';
import 'archive_compression_engine.dart';
import 'archive_models.dart';

export 'archive_models.dart';

part 'archive_service.g.dart';

/// Service for compressing and extracting archives.
///
/// Supports:
/// - ZIP (create + extract)
/// - TAR (create + extract)
/// - TAR.GZ (create + extract)
@Riverpod(keepAlive: true)
class ArchiveService extends _$ArchiveService {
  final ArchiveCompressionEngine _compressionEngine =
      ArchiveCompressionEngine();
  static const FileTreeInventoryService _inventoryService =
      FileTreeInventoryService();
  final Set<CancelToken> _activeExtractTokens = <CancelToken>{};

  @override
  void build() {
    ref.onDispose(_compressionEngine.cancel);
  }

  /// Compress files/directories into an archive
  Stream<TransferProgress> compress({
    required List<FileEntry> entries,
    required StorageProvider sourceProvider,
    required String destDir,
    required String archiveName,
    required ArchiveFormat format,
    String? password,
    CancelToken? cancelToken,
  }) async* {
    final manifest = await createManifest(
      entries: entries,
      sourceProvider: sourceProvider,
      cancelToken: cancelToken,
    );
    await checkManifestAvailableSpace(
      manifest: manifest,
      destinationDirectories: [destDir],
      format: format,
    );
    yield* _compressionEngine.compressManifest(
      manifest: manifest,
      destinationDirectory: destDir,
      archiveName: archiveName,
      format: format,
      password: password,
      cancelToken: cancelToken,
    );
  }

  Future<int> checkAvailableSpace({
    required List<FileEntry> entries,
    required StorageProvider sourceProvider,
    required Iterable<String> destinationDirectories,
    required ArchiveFormat format,
  }) async {
    final manifest = await createManifest(
      entries: entries,
      sourceProvider: sourceProvider,
    );
    await checkManifestAvailableSpace(
      manifest: manifest,
      destinationDirectories: destinationDirectories,
      format: format,
    );
    return manifest.totalBytes;
  }

  /// Builds the immutable archive input from the canonical local inventory.
  ///
  /// The compression isolate receives only this finished manifest and never
  /// performs another directory walk.
  Future<ArchiveManifest> createManifest({
    required List<FileEntry> entries,
    required StorageProvider sourceProvider,
    CancelToken? cancelToken,
    void Function(FileTreeInventoryProgress progress)? onProgress,
    ArchiveExclusion? exclusion,
  }) async {
    final excluded = exclusion ?? ArchiveExclusion.none;
    if (sourceProvider is! LocalProvider) {
      throw ArchiveSourceNotSupportedException(sourceProvider.displayName);
    }

    final items = <ArchiveManifestItem>[];
    for (final entry in entries) {
      if (excluded.matches(entry.name)) continue;
      final inventory = await _inventoryService.scan(
        sourceProvider,
        entry.path,
        options: const FileTreeInventoryOptions(followSymbolicLinks: false),
        cancelToken: cancelToken,
        onProgress: onProgress,
      );
      if (!inventory.isComplete) {
        throw ArchiveInventoryIncompleteException(inventory.issues.length);
      }
      if (entry.isDirectory) {
        items.add(
          ArchiveManifestItem(
            filePath: entry.path,
            archivePath: _archivePath(entry.name),
            size: 0,
            type: ArchiveManifestItemType.directory,
          ),
        );
      }
      for (final item in inventory.items) {
        if (!excluded.isEmpty &&
            excluded.excludesPath(
              p.relative(item.sourcePath, from: inventory.rootPath),
            )) {
          continue;
        }
        if (item.type == FileTreeEntryType.symbolicLink) {
          final linkTarget = item.symbolicLinkTarget;
          if (linkTarget == null || linkTarget.isEmpty) continue;
          items.add(
            ArchiveManifestItem(
              filePath: item.sourcePath,
              archivePath: _archivePath(
                entry.isDirectory
                    ? p.join(entry.name, item.relativePath)
                    : entry.name,
              ),
              size: 0,
              type: ArchiveManifestItemType.symbolicLink,
              symbolicLink: linkTarget,
            ),
          );
          continue;
        }
        final isDirectory = item.type == FileTreeEntryType.directory;
        if (!isDirectory && item.type != FileTreeEntryType.file) continue;
        items.add(
          ArchiveManifestItem(
            filePath: item.sourcePath,
            archivePath: _archivePath(
              entry.isDirectory
                  ? p.join(
                      entry.name,
                      p.relative(item.sourcePath, from: inventory.rootPath),
                    )
                  : entry.name,
            ),
            size: item.size,
            type: isDirectory
                ? ArchiveManifestItemType.directory
                : ArchiveManifestItemType.file,
          ),
        );
      }
    }
    return ArchiveManifest(items);
  }

  Future<void> checkManifestAvailableSpace({
    required ArchiveManifest manifest,
    required Iterable<String> destinationDirectories,
    required ArchiveFormat format,
  }) => _compressionEngine.checkManifestAvailableSpace(
    manifest: manifest,
    destinationDirectories: destinationDirectories,
    format: format,
  );

  Stream<TransferProgress> compressManifest({
    required ArchiveManifest manifest,
    required String destDir,
    required String archiveName,
    required ArchiveFormat format,
    String? password,
    CancelToken? cancelToken,
  }) => _compressionEngine.compressManifest(
    manifest: manifest,
    destinationDirectory: destDir,
    archiveName: archiveName,
    format: format,
    password: password,
    cancelToken: cancelToken,
  );

  String archivePath({
    required String destinationDirectory,
    required String archiveName,
    required ArchiveFormat format,
  }) => _compressionEngine.archivePath(
    destinationDirectory: destinationDirectory,
    archiveName: archiveName,
    format: format,
  );

  Stream<TransferProgress> copyArchiveTo({
    required ArchiveManifest manifest,
    required String sourceArchivePath,
    required String destDir,
    required String archiveName,
    required ArchiveFormat format,
    CancelToken? cancelToken,
  }) => _compressionEngine.copyArchiveTo(
    manifest: manifest,
    sourceArchivePath: sourceArchivePath,
    destinationDirectory: destDir,
    archiveName: archiveName,
    format: format,
    cancelToken: cancelToken,
  );

  void cancelCurrentOperation() {
    _compressionEngine.cancel();
    for (final token in _activeExtractTokens) {
      token.cancel();
    }
  }

  static String _archivePath(String path) => path.replaceAll('\\', '/');

  /// Extract an archive to a directory
  ///
  /// [archivePath] — path to the archive file
  /// [destDir] — destination directory
  /// Extract an archive to a directory asynchronously without blocking RAM.
  Stream<TransferProgress> extract({
    required String archivePath,
    required String destDir,
    String? password,
    CancelToken? cancelToken,
  }) async* {
    final inputFile = File(archivePath);
    if (!await inputFile.exists()) {
      throw Exception('Archive not found: $archivePath');
    }
    final token = cancelToken ?? CancelToken();
    _activeExtractTokens.add(token);
    final compressedBytes = await inputFile.length();
    final lowerName = p.basename(archivePath).toLowerCase();
    final isTarGz = lowerName.endsWith('.tar.gz') || lowerName.endsWith('.tgz');
    final isTar = lowerName.endsWith('.tar');
    final isZip = lowerName.endsWith('.zip');
    final isPlainGzip = lowerName.endsWith('.gz') && !isTarGz;
    if (!isZip && !isTar && !isTarGz && !isPlainGzip) {
      _activeExtractTokens.remove(token);
      throw Exception(
        'Unsupported archive format: ${p.extension(archivePath)}',
      );
    }

    var archiveName = p.basenameWithoutExtension(archivePath);
    if (isTarGz && archiveName.toLowerCase().endsWith('.tar')) {
      archiveName = p.basenameWithoutExtension(archiveName);
    }
    // Never replace what is already there: an existing file or folder with the
    // archive's name stays, and the archive goes to "name (2)", "name (3)", ...
    var smartDestDir = p.join(destDir, archiveName);
    for (var n = 2; await _pathTaken(smartDestDir); n++) {
      smartDestDir = p.join(destDir, '$archiveName ($n)');
    }
    final nonce = '${DateTime.now().microsecondsSinceEpoch}-$pid';
    final stagingPath = p.join(destDir, '.$archiveName.fir-extract-$nonce');
    final stagingDirectory = Directory(stagingPath);
    Directory? decoderTempDirectory;
    InputFileStream? archiveInput;

    try {
      await stagingDirectory.create(recursive: true);
      var expectedFileCount = 0;
      var totalUncompressedBytes = 0;
      var filesProcessed = 0;

      if (isPlainGzip) {
        final outputName = p.basenameWithoutExtension(archivePath);
        final outputPath = p.join(stagingPath, outputName);
        final gzipInput = InputFileStream(archivePath);
        final gzipOutput = OutputFileStream(outputPath);
        try {
          const GZipDecoder().decodeStream(
            gzipInput,
            gzipOutput,
            verify: false,
          );
        } finally {
          await gzipInput.close();
          await gzipOutput.close();
        }
        if (token.isCancelled) {
          yield TransferProgress(
            operation: TransferOperation.unzip,
            state: TransferState.cancelled,
          );
          return;
        }
        final outputFile = File(outputPath);
        final size = await outputFile.length();
        expectedFileCount = 1;
        totalUncompressedBytes = size;
        filesProcessed = 1;
      } else {
        String decodedArchivePath = archivePath;
        if (isTarGz) {
          decoderTempDirectory = await Directory.systemTemp.createTemp(
            'fir-archive-decode-',
          );
          decodedArchivePath = p.join(decoderTempDirectory.path, 'archive.tar');
          final gzipInput = InputFileStream(archivePath);
          final tarOutput = OutputFileStream(decodedArchivePath);
          try {
            const GZipDecoder().decodeStream(
              gzipInput,
              tarOutput,
              verify: false,
            );
          } finally {
            await gzipInput.close();
            await tarOutput.close();
          }
          if (token.isCancelled) {
            yield TransferProgress(
              operation: TransferOperation.unzip,
              state: TransferState.cancelled,
            );
            return;
          }
        }
        archiveInput = InputFileStream(decodedArchivePath);
        final decoded = isZip
            ? ZipDecoder().decodeStream(
                archiveInput,
                password: password,
                verify: false,
              )
            : TarDecoder().decodeStream(archiveInput);
        if (decoded.length > 100000) {
          throw StateError(
            'Arşiv güvenlik sınırını aşıyor: 100000 öğeden fazla.',
          );
        }
        totalUncompressedBytes = decoded.files
            .where((entry) => entry.isFile)
            .fold<int>(0, (sum, entry) => sum + entry.size);
        final disk = await LocalProvider().getDiskSpaceInfo(destDir);
        if (disk != null &&
            totalUncompressedBytes + ArchiveSpacePolicy.minimumSafetyBytes >
                disk.freeBytes) {
          throw ArchiveInsufficientSpaceException(
            path: destDir,
            requiredBytes:
                totalUncompressedBytes + ArchiveSpacePolicy.minimumSafetyBytes,
            availableBytes: disk.freeBytes,
          );
        }
        if (compressedBytes > 0 &&
            totalUncompressedBytes > compressedBytes * 1000 &&
            totalUncompressedBytes > 1024 * 1024 * 1024) {
          throw StateError(
            'Arşiv güvenlik sınırını aşıyor: şüpheli sıkıştırma oranı.',
          );
        }

        for (final entry in decoded.files) {
          if (token.isCancelled) {
            yield TransferProgress(
              operation: TransferOperation.unzip,
              state: TransferState.cancelled,
            );
            return;
          }
          var relative = entry.name.replaceAll('\\', '/');
          while (relative.startsWith('./')) {
            relative = relative.substring(2);
          }
          relative = p.posix.normalize(relative);
          final components = relative.split('/');
          final metadataEntry =
              components.contains('__MACOSX') ||
              components.any((component) => component.startsWith('._'));
          if (metadataEntry) continue;
          if (relative.isEmpty ||
              relative == '.' ||
              relative.startsWith('/') ||
              RegExp(r'^[A-Za-z]:').hasMatch(relative) ||
              components.contains('..')) {
            throw StateError('Arşivde güvenli olmayan yol var: ${entry.name}');
          }
          if (entry.isSymbolicLink) {
            throw StateError(
              'Arşivde sembolik bağlantı var; güvenlik nedeniyle çıkarılmadı: '
              '$relative',
            );
          }
          final outputPath = p.joinAll([stagingPath, ...components]);
          if (entry.isDirectory) {
            await Directory(outputPath).create(recursive: true);
            continue;
          }
          await Directory(p.dirname(outputPath)).create(recursive: true);
          final output = OutputFileStream(outputPath);
          try {
            entry.writeContent(output);
          } finally {
            await output.close();
          }
          final size = await File(outputPath).length();
          expectedFileCount++;
          filesProcessed++;
          yield TransferProgress(
            operation: TransferOperation.unzip,
            state: TransferState.inProgress,
            currentFile: FileEntry(
              name: p.posix.basename(relative),
              path: outputPath,
              isDirectory: false,
              size: size,
            ),
            totalFiles: expectedFileCount,
            filesTransferred: filesProcessed,
            totalBytes: totalUncompressedBytes,
          );
        }
      }

      var actualFileCount = 0;
      await for (final entity in stagingDirectory.list(
        recursive: true,
        followLinks: false,
      )) {
        if (token.isCancelled) {
          yield TransferProgress(
            operation: TransferOperation.unzip,
            state: TransferState.cancelled,
          );
          return;
        }
        final type = await FileSystemEntity.type(
          entity.path,
          followLinks: false,
        );
        if (type == FileSystemEntityType.link) {
          throw StateError('Çıkarma hedefinde beklenmeyen bağlantı oluştu.');
        }
        if (type != FileSystemEntityType.file) continue;
        actualFileCount++;
      }
      if (actualFileCount != expectedFileCount) {
        throw StateError(
          'Çıkarma dosya sayısı uyuşmuyor: arşivde $expectedFileCount, '
          'hedefte $actualFileCount.',
        );
      }

      // Something appeared at the chosen name while extracting: fail instead
      // of renaming onto it (an empty folder would be silently replaced).
      if (await _pathTaken(smartDestDir)) {
        throw StorageException(
          'Çıkarma hedefi işlem sırasında oluştu; üzerine yazılmadı.',
          code: StorageException.alreadyExists,
          path: smartDestDir,
        );
      }
      await stagingDirectory.rename(smartDestDir);
      yield TransferProgress(
        operation: TransferOperation.unzip,
        state: TransferState.completed,
        totalFiles: expectedFileCount,
        filesTransferred: expectedFileCount,
        totalBytes: totalUncompressedBytes,
        bytesTransferred: totalUncompressedBytes,
        verification: TransferVerificationResult(
          status: TransferVerificationStatus.verified,
          expectedFiles: expectedFileCount,
          verifiedFiles: actualFileCount,
        ),
      );
    } finally {
      _activeExtractTokens.remove(token);
      await archiveInput?.close();
      if (await stagingDirectory.exists()) {
        await stagingDirectory.delete(recursive: true);
      }
      if (decoderTempDirectory != null && await decoderTempDirectory.exists()) {
        await decoderTempDirectory.delete(recursive: true);
      }
    }
  }

  /// Check if a file is a supported archive format
  bool isArchive(String path) {
    final ext = p.extension(path).toLowerCase();
    final ext2 = p.extension(p.basenameWithoutExtension(path)).toLowerCase();
    return ext == '.zip' ||
        ext == '.tar' ||
        ext == '.gz' ||
        (ext2 == '.tar' && ext == '.gz');
  }

  /// Check if the zip file is encrypted.
  ///
  /// Uses pure Dart to inspect the ZIP central directory header flags:
  /// bit 0 of `generalPurposeBitFlag` indicates encryption.
  /// Falls back to native `unzip` if central directory parsing fails.
  Future<bool> isEncryptedZip(String archivePath) async {
    final ext = p.extension(archivePath).toLowerCase();
    if (ext != '.zip') return false;

    final file = File(archivePath);
    if (!await file.exists()) return false;

    // 1. Pure Dart examination of ZIP central directory headers
    try {
      final input = InputFileStream(archivePath);
      try {
        final zipDir = ZipDirectory()..read(input);
        if (zipDir.fileHeaders.isNotEmpty) {
          for (final header in zipDir.fileHeaders) {
            if ((header.generalPurposeBitFlag & 0x1) != 0) {
              return true;
            }
          }
          return false;
        }
      } finally {
        await input.close();
      }
    } catch (_) {}

    // 2. Fallback: native unzip -Z -v check (looking specifically for "encrypted" NOT "not encrypted")
    try {
      final result = await Process.run('unzip', ['-Z', '-v', archivePath]);
      if (result.exitCode == 0) {
        final stdout = result.stdout.toString();
        return RegExp(
          r'file security status:\s+(?!not\b)encrypted',
          caseSensitive: false,
        ).hasMatch(stdout);
      }
    } catch (_) {}

    return false;
  }

  /// Whether anything (file, folder or link) already exists at [path].
  static Future<bool> _pathTaken(String path) async =>
      await FileSystemEntity.type(path, followLinks: false) !=
      FileSystemEntityType.notFound;
}
