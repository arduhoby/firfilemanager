import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;

import '../../core/storage/models/file_entry.dart';
import '../../core/storage/models/transfer_progress.dart';
import '../../core/storage/providers/local_provider.dart';
import 'archive_models.dart';

class ArchiveCompressionEngine {
  final Set<Isolate> _activeIsolates = <Isolate>{};
  final Set<CancelToken> _activeTokens = <CancelToken>{};

  Future<void> checkManifestAvailableSpace({
    required ArchiveManifest manifest,
    required Iterable<String> destinationDirectories,
    required ArchiveFormat format,
  }) async {
    if (manifest.items.isEmpty) {
      throw StateError('Sıkıştırılacak dosya bulunamadı.');
    }
    final sourceBytes = manifest.totalBytes;
    final required = ArchiveSpacePolicy.requiredBytes(
      sourceBytes,
      format: format,
    );
    final provider = LocalProvider();

    for (final path in destinationDirectories.toSet()) {
      final info = await provider.getDiskSpaceInfo(path);
      if (info == null) throw ArchiveSpaceUnavailableException(path);
      if (required > info.freeBytes) {
        throw ArchiveInsufficientSpaceException(
          path: path,
          requiredBytes: required,
          availableBytes: info.freeBytes,
        );
      }
    }
  }

  Stream<TransferProgress> compressManifest({
    required ArchiveManifest manifest,
    required String destinationDirectory,
    required String archiveName,
    required ArchiveFormat format,
    String? password,
    CancelToken? cancelToken,
  }) async* {
    if (manifest.items.isEmpty) {
      throw StateError('Sıkıştırılacak dosya bulunamadı.');
    }

    final extension = _archiveExtension(format);
    final nonce = '${DateTime.now().microsecondsSinceEpoch}-$pid';
    final outputPath = p.join(destinationDirectory, '$archiveName$extension');
    final partialPath = p.join(
      destinationDirectory,
      '$archiveName.partial-$nonce$extension',
    );
    final temporaryTarPath = '$partialPath.tar-work';
    final totalFiles = manifest.totalFiles;
    final sourceBytes = manifest.totalBytes;
    final displayTotalBytes = sourceBytes == 0 ? 1 : sourceBytes;
    final token = cancelToken ?? CancelToken();
    _activeTokens.add(token);
    Isolate? operationIsolate;

    yield TransferProgress(
      operation: TransferOperation.zip,
      state: TransferState.inProgress,
      totalFiles: totalFiles,
      totalBytes: displayTotalBytes,
      overallTotalBytes: displayTotalBytes,
    );

    final receivePort = ReceivePort();
    try {
      operationIsolate = await Isolate.spawn(
        _compressIsolate,
        _CompressConfig(
          items: manifest.items,
          partialPath: partialPath,
          temporaryTarPath: temporaryTarPath,
          format: format,
          password: password,
          sendPort: receivePort.sendPort,
        ),
      );
      _activeIsolates.add(operationIsolate);
      token.onCancel(() {
        operationIsolate?.kill(priority: Isolate.immediate);
        receivePort.sendPort.send(const {'type': 'cancelled'});
      });

      await for (final message in receivePort) {
        if (message is! Map) continue;
        final type = message['type'] as String?;
        if (type == 'progress') {
          final filePath = message['filePath'] as String;
          final size = message['size'] as int;
          final transferred = message['transferredBytes'] as int;
          yield TransferProgress(
            operation: TransferOperation.zip,
            state: TransferState.inProgress,
            currentFile: FileEntry(
              name: p.basename(filePath),
              path: filePath,
              isDirectory: false,
              size: size,
              modified: DateTime.now(),
            ),
            totalFiles: totalFiles,
            filesTransferred: message['filesTransferred'] as int,
            totalBytes: displayTotalBytes,
            bytesTransferred: transferred,
            overallTotalBytes: displayTotalBytes,
            overallBytesTransferred: transferred,
          );
          continue;
        }
        if (type == 'finalizing') {
          yield TransferProgress(
            operation: TransferOperation.zip,
            state: TransferState.inProgress,
            currentFile: FileEntry(
              name: 'Arşiv sonlandırılıyor…',
              path: partialPath,
              isDirectory: false,
              size: 0,
              modified: DateTime.now(),
            ),
            totalFiles: totalFiles,
            filesTransferred: totalFiles,
            totalBytes: displayTotalBytes,
            bytesTransferred: displayTotalBytes,
            overallTotalBytes: displayTotalBytes,
            overallBytesTransferred: displayTotalBytes,
          );
          continue;
        }
        if (type == 'error') {
          throw StateError(
            message['error']?.toString() ?? 'Arşivleme başarısız oldu.',
          );
        }
        if (type == 'cancelled') {
          yield TransferProgress(
            operation: TransferOperation.zip,
            state: TransferState.cancelled,
            totalFiles: totalFiles,
            totalBytes: displayTotalBytes,
            overallTotalBytes: displayTotalBytes,
          );
          return;
        }
        if (type == 'completed') break;
      }

      if (token.isCancelled) {
        yield _cancelledProgress(totalFiles, displayTotalBytes);
        return;
      }
      await _verifyPartialArchive(
        partialPath,
        format,
        manifest: manifest,
        password: password,
        cancelToken: token,
      );
      if (token.isCancelled) {
        yield _cancelledProgress(totalFiles, displayTotalBytes);
        return;
      }
      await _replaceAtomically(partialPath, outputPath, nonce);
      yield TransferProgress(
        operation: TransferOperation.zip,
        state: TransferState.completed,
        totalFiles: totalFiles,
        filesTransferred: totalFiles,
        totalBytes: displayTotalBytes,
        bytesTransferred: displayTotalBytes,
        overallTotalBytes: displayTotalBytes,
        overallBytesTransferred: displayTotalBytes,
        verification: TransferVerificationResult(
          status: TransferVerificationStatus.verified,
          expectedFiles: totalFiles,
          verifiedFiles: totalFiles,
        ),
      );
    } finally {
      receivePort.close();
      await _stopIsolate(operationIsolate);
      if (operationIsolate != null) _activeIsolates.remove(operationIsolate);
      _activeTokens.remove(token);
      await _deleteIfExists(partialPath);
      await _deleteIfExists(temporaryTarPath);
    }
  }

  Future<void> _stopIsolate(Isolate? isolate) async {
    if (isolate == null) return;
    final exitPort = ReceivePort();
    isolate.addOnExitListener(exitPort.sendPort);
    isolate.kill(priority: Isolate.immediate);
    try {
      await exitPort.first.timeout(const Duration(seconds: 2));
    } on TimeoutException {
      // Cleanup below still retries; never leave the operation running.
    } finally {
      exitPort.close();
    }
  }

  String archivePath({
    required String destinationDirectory,
    required String archiveName,
    required ArchiveFormat format,
  }) =>
      p.join(destinationDirectory, '$archiveName${_archiveExtension(format)}');

  Stream<TransferProgress> copyArchiveTo({
    required ArchiveManifest manifest,
    required String sourceArchivePath,
    required String destinationDirectory,
    required String archiveName,
    required ArchiveFormat format,
    CancelToken? cancelToken,
  }) async* {
    final source = File(sourceArchivePath);
    if (!await source.exists()) {
      throw StateError('Kaynak arşiv bulunamadı: $sourceArchivePath');
    }

    final nonce = '${DateTime.now().microsecondsSinceEpoch}-$pid';
    final outputPath = archivePath(
      destinationDirectory: destinationDirectory,
      archiveName: archiveName,
      format: format,
    );
    final partialPath = p.join(
      destinationDirectory,
      '$archiveName.partial-$nonce${_archiveExtension(format)}',
    );
    final totalBytes = await source.length();
    final displayTotalBytes = totalBytes == 0 ? 1 : totalBytes;
    final token = cancelToken ?? CancelToken();
    _activeTokens.add(token);

    yield TransferProgress(
      operation: TransferOperation.zip,
      state: TransferState.inProgress,
      totalFiles: manifest.totalFiles,
      totalBytes: displayTotalBytes,
      overallTotalBytes: displayTotalBytes,
    );

    final sink = File(partialPath).openWrite();
    var sinkClosed = false;
    var transferred = 0;
    try {
      await for (final chunk in source.openRead()) {
        if (token.isCancelled) {
          yield TransferProgress(
            operation: TransferOperation.zip,
            state: TransferState.cancelled,
            totalFiles: manifest.totalFiles,
            totalBytes: displayTotalBytes,
            overallTotalBytes: displayTotalBytes,
          );
          return;
        }
        sink.add(chunk);
        transferred += chunk.length;
        yield TransferProgress(
          operation: TransferOperation.zip,
          state: TransferState.inProgress,
          currentFile: FileEntry(
            name: p.basename(sourceArchivePath),
            path: sourceArchivePath,
            isDirectory: false,
            size: totalBytes,
            modified: DateTime.now(),
          ),
          totalFiles: manifest.totalFiles,
          filesTransferred: manifest.totalFiles,
          totalBytes: displayTotalBytes,
          bytesTransferred: transferred,
          overallTotalBytes: displayTotalBytes,
          overallBytesTransferred: transferred,
        );
      }
      await sink.flush();
      await sink.close();
      sinkClosed = true;
      await _verifyPartialArchive(
        partialPath,
        format,
        manifest: manifest,
        cancelToken: token,
      );
      if (token.isCancelled) {
        yield _cancelledProgress(manifest.totalFiles, displayTotalBytes);
        return;
      }
      await _replaceAtomically(partialPath, outputPath, nonce);
      yield TransferProgress(
        operation: TransferOperation.zip,
        state: TransferState.completed,
        totalFiles: manifest.totalFiles,
        filesTransferred: manifest.totalFiles,
        totalBytes: displayTotalBytes,
        bytesTransferred: displayTotalBytes,
        overallTotalBytes: displayTotalBytes,
        overallBytesTransferred: displayTotalBytes,
        verification: TransferVerificationResult(
          status: TransferVerificationStatus.verified,
          expectedFiles: manifest.totalFiles,
          verifiedFiles: manifest.totalFiles,
        ),
      );
    } finally {
      if (!sinkClosed) await sink.close();
      _activeTokens.remove(token);
      await _deleteIfExists(partialPath);
    }
  }

  void cancel() {
    for (final token in List<CancelToken>.of(_activeTokens)) {
      token.cancel();
    }
    for (final isolate in List<Isolate>.of(_activeIsolates)) {
      isolate.kill(priority: Isolate.immediate);
    }
  }

  Future<void> _verifyPartialArchive(
    String path,
    ArchiveFormat format, {
    required ArchiveManifest manifest,
    String? password,
    required CancelToken cancelToken,
  }) async {
    final file = File(path);
    if (!await file.exists() || await file.length() == 0) {
      throw StateError('Arşiv doğrulanamadı: çıktı dosyası boş.');
    }
    final header = await file
        .openRead(0, 8)
        .fold<List<int>>(<int>[], (bytes, chunk) => bytes..addAll(chunk));
    final valid = switch (format) {
      ArchiveFormat.zip =>
        header.length >= 4 && header[0] == 0x50 && header[1] == 0x4b,
      ArchiveFormat.tar => await file.length() >= 512,
      ArchiveFormat.tarGz =>
        header.length >= 2 && header[0] == 0x1f && header[1] == 0x8b,
    };
    if (!valid) {
      throw StateError('Arşiv doğrulanamadı: geçersiz dosya başlığı.');
    }

    final verificationDirectory = await Directory.systemTemp.createTemp(
      'fir-archive-verify-',
    );
    String? temporaryTarPath;
    final archiveInputs = <InputFileStream>[];
    InputFileStream trackedInput(String inputPath) {
      final input = InputFileStream(inputPath);
      archiveInputs.add(input);
      return input;
    }

    try {
      late final Archive archive;
      switch (format) {
        case ArchiveFormat.zip:
          archive = ZipDecoder().decodeStream(
            trackedInput(path),
            password: password,
            verify: false,
          );
        case ArchiveFormat.tar:
          archive = TarDecoder().decodeStream(trackedInput(path));
        case ArchiveFormat.tarGz:
          temporaryTarPath = p.join(verificationDirectory.path, 'archive.tar');
          final gzipInput = InputFileStream(path);
          final tarPath = temporaryTarPath;
          final tarOutput = OutputFileStream(tarPath);
          try {
            const GZipDecoder().decodeStream(
              gzipInput,
              tarOutput,
              verify: false,
            );
          } finally {
            await gzipInput.close();
            tarOutput.closeSync();
          }
          archive = TarDecoder().decodeStream(trackedInput(tarPath));
      }
      if (cancelToken.isCancelled) return;
      final actualFileCount = archive.files
          .where((entry) => !entry.isDirectory)
          .length;
      if (actualFileCount != manifest.totalFiles) {
        throw StateError(
          'Arşiv dosya sayısı uyuşmuyor: kaynakta ${manifest.totalFiles}, '
          'arşivde $actualFileCount.',
        );
      }
    } finally {
      for (final input in archiveInputs.reversed) {
        await input.close();
      }
      await verificationDirectory.delete(recursive: true);
    }
  }

  TransferProgress _cancelledProgress(int totalFiles, int totalBytes) =>
      TransferProgress(
        operation: TransferOperation.zip,
        state: TransferState.cancelled,
        totalFiles: totalFiles,
        totalBytes: totalBytes,
        overallTotalBytes: totalBytes,
      );

  Future<void> _replaceAtomically(
    String partialPath,
    String outputPath,
    String nonce,
  ) async {
    final output = File(outputPath);
    final backup = File('$outputPath.backup-$nonce');
    var movedExisting = false;
    try {
      if (await output.exists()) {
        await output.rename(backup.path);
        movedExisting = true;
      }
      await File(partialPath).rename(outputPath);
      if (movedExisting) await backup.delete();
    } catch (_) {
      if (!await output.exists() && movedExisting && await backup.exists()) {
        await backup.rename(outputPath);
      }
      rethrow;
    }
  }

  Future<void> _deleteIfExists(String path) async {
    final file = File(path);
    Object? lastError;
    for (var attempt = 0; attempt < 80; attempt++) {
      if (!await file.exists()) return;
      try {
        await file.delete();
        return;
      } catch (error) {
        lastError = error;
        // A cancelled compression isolate can release its Windows file handle
        // after the cancellation event reaches the UI. Retry instead of
        // silently leaving a partial archive behind.
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
    if (await file.exists()) {
      throw FileSystemException(
        'Geçici arşiv dosyası temizlenemedi: $lastError',
        path,
      );
    }
  }

  static String _archiveExtension(ArchiveFormat format) => switch (format) {
    ArchiveFormat.zip => '.zip',
    ArchiveFormat.tar => '.tar',
    ArchiveFormat.tarGz => '.tar.gz',
  };
}

class _CompressConfig {
  const _CompressConfig({
    required this.items,
    required this.partialPath,
    required this.temporaryTarPath,
    required this.format,
    required this.password,
    required this.sendPort,
  });

  final List<ArchiveManifestItem> items;
  final String partialPath;
  final String temporaryTarPath;
  final ArchiveFormat format;
  final String? password;
  final SendPort sendPort;
}

Future<void> _compressIsolate(_CompressConfig config) async {
  try {
    switch (config.format) {
      case ArchiveFormat.zip:
        final encoder = ZipFileEncoder(password: config.password)
          ..create(config.partialPath);
        await _addItems(
          config,
          encoder.addFile,
          (item) async {
            final stat = await Directory(item.filePath).stat();
            final archiveFile =
                ArchiveFile.directory(_directoryArchivePath(item.archivePath))
                  ..mode = stat.mode
                  ..lastModTime = stat.modified.millisecondsSinceEpoch ~/ 1000;
            encoder.addArchiveFile(archiveFile);
          },
          (item) async {
            // The ZIP encoder stores a symbolic link as the target text plus a
            // Unix symlink mode. ArchiveFile.symlink has no raw content, which
            // makes ZipEncoder treat it as an ordinary empty-content file.
            final archiveFile = ArchiveFile.string(
              item.archivePath,
              item.symbolicLink!,
            )..mode = 0xA1FF;
            encoder.addArchiveFile(archiveFile);
          },
        );
        config.sendPort.send(const {'type': 'finalizing'});
        await encoder.close();
      case ArchiveFormat.tar:
        final encoder = _ManifestTarEncoder()..create(config.partialPath);
        await _addItems(
          config,
          encoder.addFile,
          encoder.addDirectory,
          (item) async => encoder.addSymlink(item),
        );
        config.sendPort.send(const {'type': 'finalizing'});
        await encoder.close();
      case ArchiveFormat.tarGz:
        final encoder = _ManifestTarEncoder()..create(config.temporaryTarPath);
        await _addItems(
          config,
          encoder.addFile,
          encoder.addDirectory,
          (item) async => encoder.addSymlink(item),
        );
        await encoder.close();
        config.sendPort.send(const {'type': 'finalizing'});
        await File(config.temporaryTarPath)
            .openRead()
            .transform(gzip.encoder)
            .pipe(File(config.partialPath).openWrite());
    }
    config.sendPort.send(const {'type': 'completed'});
  } catch (error, stackTrace) {
    config.sendPort.send({'type': 'error', 'error': '$error\n$stackTrace'});
  }
}

typedef _ArchiveFileAdder = Future<void> Function(File file, [String? name]);
typedef _ArchiveDirectoryAdder =
    Future<void> Function(ArchiveManifestItem item);
typedef _ArchiveSymlinkAdder = Future<void> Function(ArchiveManifestItem item);

Future<void> _addItems(
  _CompressConfig config,
  _ArchiveFileAdder addFile,
  _ArchiveDirectoryAdder addDirectory,
  _ArchiveSymlinkAdder addSymlink,
) async {
  var transferred = 0;
  var filesTransferred = 0;
  for (var index = 0; index < config.items.length; index++) {
    final item = config.items[index];
    if (item.isSymbolicLink) {
      await addSymlink(item);
    } else if (item.isDirectory) {
      await addDirectory(item);
    } else {
      await addFile(File(item.filePath), item.archivePath);
      filesTransferred++;
    }
    transferred += item.size;
    config.sendPort.send({
      'type': 'progress',
      'filePath': item.filePath,
      'size': item.size,
      'filesTransferred': filesTransferred,
      'transferredBytes': transferred,
    });
  }
}

String _directoryArchivePath(String path) =>
    path.endsWith('/') ? path : '$path/';

/// Streaming TAR writer with explicit directory entries. [TarFileEncoder]'s
/// `addDirectory` walks the source again and cannot represent an empty root.
class _ManifestTarEncoder {
  late final OutputFileStream _output;
  late final TarEncoder _encoder;

  void create(String path) {
    _output = OutputFileStream(path);
    _encoder = TarEncoder()..start(_output);
  }

  Future<void> addFile(File file, [String? name]) async {
    final input = InputFileStream(file.path);
    final stat = await file.stat();
    final archiveFile = ArchiveFile.stream(name ?? p.basename(file.path), input)
      ..lastModTime = stat.modified.millisecondsSinceEpoch ~/ 1000
      ..mode = stat.mode;
    _encoder.add(archiveFile);
    await input.close();
  }

  Future<void> addDirectory(ArchiveManifestItem item) async {
    final stat = await Directory(item.filePath).stat();
    final archiveFile =
        ArchiveFile.directory(_directoryArchivePath(item.archivePath))
          ..mode = stat.mode
          ..lastModTime = stat.modified.millisecondsSinceEpoch ~/ 1000;
    _encoder.add(archiveFile);
  }

  Future<void> addSymlink(ArchiveManifestItem item) async {
    _encoder.add(ArchiveFile.symlink(item.archivePath, item.symbolicLink!));
  }

  Future<void> close() async {
    _encoder.finish();
    await _output.close();
  }
}
