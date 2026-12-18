import 'dart:async';
import 'dart:io';

import 'package:mime/mime.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
// ignore: depend_on_referenced_packages

import '../models/connection_profile.dart';
import '../models/file_entry.dart';
import '../models/transfer_progress.dart';
import '../permissions/permission_recovery.dart';
import '../hidden_entry_policy.dart';
import '../manual_multipart_provider.dart';
import '../parallel_transfer_capable.dart';
import '../secure_erase_capable.dart';
import '../storage_provider.dart';
import '../continuous_progress_reporting.dart';
import '../../platform/disk_space_info_adapter.dart';

/// A [StorageProvider] that operates on the local filesystem using `dart:io`.
///
/// This is the primary provider for desktop platforms (Windows, macOS, Linux).
/// On mobile platforms, a SAF-based provider replaces this for scoped storage
/// compliance (Sprint 2).
class LocalProvider
    implements
        StorageProvider,
        LocalProviderMarker,
        SecureEraseCapable,
        ParallelTransferCapable,
        ContinuousProgressReporting {
  LocalProvider({
    this.homePathOverride,
    DiskSpaceInfoAdapter? diskSpaceInfoAdapter,
  }) : _diskSpaceInfoAdapter = diskSpaceInfoAdapter ?? DiskSpaceInfoAdapter();

  /// The local filesystem is stateless per file; a small fan-out keeps the
  /// disk queue busy without thrashing.
  @override
  int get maxConcurrentLeafTransfers => 4;

  /// Override for the home path (useful for testing)
  final String? homePathOverride;
  final DiskSpaceInfoAdapter _diskSpaceInfoAdapter;

  int? _nativeErrorCode(Object error) {
    if (error is FileSystemException) return error.osError?.errorCode;
    if (error is StorageException && error.cause is FileSystemException) {
      return (error.cause as FileSystemException).osError?.errorCode;
    }
    return null;
  }

  String _temporarySiblingPath(String destination, String purpose) {
    final parent = p.dirname(destination);
    final name = p.basename(destination);
    return p.join(
      parent,
      '.$name.fir-$purpose-${DateTime.now().microsecondsSinceEpoch}-$pid',
    );
  }

  FileSystemEntityType _entityType(String path) =>
      FileSystemEntity.typeSync(path, followLinks: false);

  bool _entityExistsSync(String path) =>
      _entityType(path) != FileSystemEntityType.notFound;

  Future<void> _renameEntity(String source, String destination) async {
    switch (_entityType(source)) {
      case FileSystemEntityType.directory:
        await Directory(source).rename(destination);
      case FileSystemEntityType.link:
        await Link(source).rename(destination);
      case FileSystemEntityType.file:
        await File(source).rename(destination);
      case FileSystemEntityType.notFound:
        throw FileSystemException('Source not found', source);
      case FileSystemEntityType.pipe:
      case FileSystemEntityType.unixDomainSock:
        throw UnsupportedError('Unsupported filesystem entity: $source');
    }
  }

  Future<void> _deleteEntity(String path, {bool recursive = false}) async {
    switch (_entityType(path)) {
      case FileSystemEntityType.directory:
        await Directory(path).delete(recursive: recursive);
      case FileSystemEntityType.link:
        await Link(path).delete();
      case FileSystemEntityType.file:
        await File(path).delete();
      case FileSystemEntityType.notFound:
        return;
      case FileSystemEntityType.pipe:
      case FileSystemEntityType.unixDomainSock:
        throw UnsupportedError('Unsupported filesystem entity: $path');
    }
  }

  Future<void> _commitTemporaryEntity(
    String temporary,
    String destination,
  ) async {
    String? backup;
    try {
      if (_entityExistsSync(destination)) {
        backup = _temporarySiblingPath(destination, 'backup');
        await _renameEntity(destination, backup);
      }
      await _renameEntity(temporary, destination);
      if (backup != null && _entityExistsSync(backup)) {
        await _deleteEntity(backup, recursive: true);
      }
    } catch (_) {
      if (!_entityExistsSync(destination) &&
          backup != null &&
          _entityExistsSync(backup)) {
        await _renameEntity(backup, destination);
      }
      rethrow;
    } finally {
      if (_entityExistsSync(temporary)) await _deleteEntity(temporary);
    }
  }

  Future<void> _commitTemporaryFile(File temporary, File destination) =>
      _commitTemporaryEntity(temporary.path, destination.path);

  @override
  ConnectionProfile? get profile => null;

  @override
  String get displayName => 'Local';

  @override
  bool get isConnected => true;

  @override
  Stream<bool> get connectionStateChanges => const Stream.empty();

  @override
  Future<void> connect() async {
    // No-op for local filesystem
  }

  @override
  Future<void> disconnect() async {
    // No-op for local filesystem
  }

  @override
  Future<List<FileEntry>> list(String path, [ListOptions? options]) async {
    var effectivePath = path;
    if (Platform.isWindows && RegExp(r'^[a-zA-Z]:$').hasMatch(effectivePath)) {
      effectivePath = '$effectivePath\\';
    }
    final dir = Directory(effectivePath);
    if (!dir.existsSync()) {
      throw StorageException(
        'Directory not found',
        code: StorageException.notFound,
        path: path,
      );
    }

    // This information is only available on macOS. Avoid spawning a failed
    // process for every directory while recursively scanning on other hosts.
    final sharedPaths = <String>{};
    if (Platform.isMacOS) {
      try {
        final res = await Process.run('sharing', ['-l']);
        if (res.exitCode == 0) {
          final output = res.stdout as String;
          final lines = output.split('\n');
          for (final line in lines) {
            if (line.contains('path:')) {
              final sharePath = line.split('path:')[1].trim();
              if (sharePath.isNotEmpty) {
                sharedPaths.add(sharePath);
              }
            }
          }
        }
      } catch (_) {}
    }

    final showHidden = options?.showHidden ?? false;
    final windowsHiddenPaths = await HiddenEntryPolicy.windowsHiddenPaths(path);
    final result = <FileEntry>[];

    Object? streamError;
    // Never follow links while enumerating. A junction or symlink may point
    // back to an ancestor and make recursive callers scan forever.
    final stream = dir.list(followLinks: false).handleError((e) {
      streamError = e;
      debugPrint('LocalProvider list error for path=$path: $e');
    });

    await for (final entity in stream) {
      final name = p.basename(entity.path);
      final hasPlatformHiddenAttribute = windowsHiddenPaths.contains(
        HiddenEntryPolicy.normalizeWindowsPath(entity.path),
      );
      final hidden = HiddenEntryPolicy.isHidden(
        name,
        hasPlatformHiddenAttribute: hasPlatformHiddenAttribute,
      );

      if (!showHidden && hidden) continue;

      try {
        var entry = await _entityToFileEntry(entity);
        if (entry.hidden != hidden) {
          entry = entry.copyWith(hidden: hidden);
        }
        if (sharedPaths.contains(entity.path)) {
          entry = entry.copyWith(isShared: true);
        }
        result.add(entry);
      } catch (e) {
        throw StorageException(
          'Unable to read directory child: ${entity.path}: $e',
          code: StorageException.accessDenied,
          path: entity.path,
          cause: e,
        );
      }
    }

    if (streamError != null) {
      throw StorageException(
        'Dizin okunamadı veya izin verilmedi: $streamError',
        code: StorageException.accessDenied,
        path: path,
      );
    }

    return result;
  }

  @override
  Future<FileEntry> stat(String path) async {
    final type = await FileSystemEntity.type(path, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      throw StorageException(
        'Not found',
        code: StorageException.notFound,
        path: path,
      );
    }

    return _pathToFileEntry(path);
  }

  @override
  Stream<TransferProgress> read(
    String path, {
    CancelToken? cancelToken,
  }) async* {
    final file = File(path);
    if (!file.existsSync()) {
      yield TransferProgress(
        operation: TransferOperation.read,
        state: TransferState.failed,
        error: 'File not found: $path',
      );
      return;
    }

    final totalBytes = file.lengthSync();
    final entry = await _pathToFileEntry(path);
    var bytesTransferred = 0;

    yield TransferProgress(
      operation: TransferOperation.read,
      state: TransferState.inProgress,
      currentFile: entry,
      bytesTransferred: 0,
      totalBytes: totalBytes,
    );

    final raf = file.openSync();
    try {
      const chunkSize = 64 * 1024; // 64KB chunks
      while (bytesTransferred < totalBytes) {
        if (cancelToken?.isCancelled ?? false) {
          yield TransferProgress(
            operation: TransferOperation.read,
            state: TransferState.cancelled,
          );
          return;
        }

        final remaining = totalBytes - bytesTransferred;
        final readSize = remaining < chunkSize ? remaining : chunkSize;
        final data = raf.readSync(readSize);
        bytesTransferred += data.length;

        yield TransferProgress(
          operation: TransferOperation.read,
          state: TransferState.inProgress,
          currentFile: entry,
          bytesTransferred: bytesTransferred,
          totalBytes: totalBytes,
        );
      }

      yield TransferProgress(
        operation: TransferOperation.read,
        state: TransferState.completed,
        currentFile: entry,
        bytesTransferred: totalBytes,
        totalBytes: totalBytes,
      );
    } finally {
      raf.closeSync();
    }
  }

  @override
  Stream<TransferProgress> write(
    String path,
    Stream<List<int>> data, {
    CancelToken? cancelToken,
  }) async* {
    final file = File(path);
    final temporary = File(_temporarySiblingPath(path, 'partial'));
    final sink = temporary.openWrite();
    var bytesTransferred = 0;

    try {
      await for (final chunk in data) {
        if (cancelToken?.isCancelled ?? false) {
          await sink.close();
          if (temporary.existsSync()) {
            temporary.deleteSync();
          }
          yield TransferProgress(
            operation: TransferOperation.write,
            state: TransferState.cancelled,
          );
          return;
        }

        sink.add(chunk);
        bytesTransferred += chunk.length;

        yield TransferProgress(
          operation: TransferOperation.write,
          state: TransferState.inProgress,
          bytesTransferred: bytesTransferred,
        );
      }

      if (cancelToken?.isCancelled ?? false) {
        await sink.close();
        if (await temporary.exists()) await temporary.delete();
        yield TransferProgress(
          operation: TransferOperation.write,
          state: TransferState.cancelled,
        );
        return;
      }
      await sink.flush();
      await sink.close();
      if (cancelToken?.isCancelled ?? false) {
        if (await temporary.exists()) await temporary.delete();
        yield TransferProgress(
          operation: TransferOperation.write,
          state: TransferState.cancelled,
        );
        return;
      }
      await _commitTemporaryFile(temporary, file);

      yield TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.completed,
        bytesTransferred: bytesTransferred,
      );
    } catch (e) {
      await sink.close();
      if (await temporary.exists()) await temporary.delete();
      yield TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.failed,
        error: e.toString(),
        errorCode: _nativeErrorCode(e),
      );
    }
  }

  @override
  Stream<TransferProgress> secureErase(
    String path, {
    CancelToken? cancelToken,
  }) async* {
    if (cancelToken?.isCancelled ?? false) {
      yield TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.cancelled,
      );
      return;
    }
    if (!File(path).existsSync()) {
      yield TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.failed,
        error: 'File not found: $path',
      );
      return;
    }
    final int size;
    try {
      size = File(path).statSync().size;
    } catch (e) {
      yield TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.failed,
        error: e.toString(),
        errorCode: _nativeErrorCode(e),
      );
      return;
    }
    if (size == 0) {
      yield TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.completed,
      );
      return;
    }
    final raf = File(path).openSync(mode: FileMode.write);
    const bufferSize = 1024 * 1024;
    final zeros = Uint8List(bufferSize);
    var written = 0;
    try {
      while (written < size) {
        if (cancelToken?.isCancelled ?? false) {
          await raf.close();
          yield TransferProgress(
            operation: TransferOperation.write,
            state: TransferState.cancelled,
          );
          return;
        }
        final count = size - written < bufferSize ? size - written : bufferSize;
        await raf.writeFrom(zeros, 0, count);
        written += count;
        yield TransferProgress(
          operation: TransferOperation.write,
          state: TransferState.inProgress,
          bytesTransferred: written,
          totalBytes: size,
        );
      }
      await raf.flush();
      await raf.close();
      yield TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.completed,
        bytesTransferred: written,
        totalBytes: size,
      );
    } catch (e) {
      try {
        await raf.close();
      } catch (_) {
        // Best-effort close after an I/O failure.
      }
      yield TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.failed,
        error: e.toString(),
        errorCode: _nativeErrorCode(e),
      );
    }
  }

  @override
  Stream<TransferProgress> copy(
    String sourcePath,
    StorageProvider destProvider,
    String destPath, {
    CopyOptions options = const CopyOptions(),
    CancelToken? cancelToken,
  }) async* {
    final sourceEntry = await stat(sourcePath);

    // Links are data in their own right. Handle them before inspecting the
    // resolved target type so a directory link is never skipped or recursed.
    if (sourceEntry.symlink) {
      yield* _copySymlink(
        sourcePath,
        destProvider,
        destPath,
        sourceEntry,
        cancelToken,
      );
    } else if (sourceEntry.isDirectory) {
      yield* _copyDirectory(
        sourcePath,
        destProvider,
        destPath,
        options,
        cancelToken,
      );
    } else {
      yield* _copyFile(
        sourcePath,
        destProvider,
        destPath,
        cancelToken,
        sourceEntry,
      );
    }
  }

  /// Stops forwarding a destination provider's progress stream the moment the
  /// token is cancelled, instead of waiting for the chunk already in flight.
  /// A network write can sit inside one `await` for seconds; without this the
  /// user pressed cancel and the transfer only noticed after that write
  /// returned, which is what "cancel does not work" looks like.
  Stream<TransferProgress> _cancelAware(
    Stream<TransferProgress> source,
    CancelToken? cancelToken,
  ) {
    if (cancelToken == null) return source;
    late StreamController<TransferProgress> controller;
    StreamSubscription<TransferProgress>? subscription;
    var closed = false;

    void finish([TransferProgress? last]) {
      if (closed) return;
      closed = true;
      if (last != null) controller.add(last);
      unawaited(subscription?.cancel());
      unawaited(controller.close());
    }

    controller = StreamController<TransferProgress>(
      onListen: () {
        cancelToken.onCancel(() {
          finish(
            TransferProgress(
              operation: TransferOperation.copy,
              state: TransferState.cancelled,
            ),
          );
        });
        subscription = source.listen(
          (progress) {
            if (closed) return;
            if (cancelToken.isCancelled) {
              finish(
                progress.copyWith(state: TransferState.cancelled),
              );
              return;
            }
            controller.add(progress);
          },
          onError: (Object error, StackTrace stackTrace) {
            if (closed) return;
            closed = true;
            controller.addError(error, stackTrace);
            unawaited(controller.close());
          },
          onDone: () => finish(),
        );
      },
      onCancel: () {
        closed = true;
        return subscription?.cancel();
      },
    );
    return controller.stream;
  }

  Stream<TransferProgress> _copySymlink(
    String sourcePath,
    StorageProvider destProvider,
    String destPath,
    FileEntry sourceEntry,
    CancelToken? cancelToken,
  ) async* {
    if (destProvider is! LocalProvider) {
      yield TransferProgress(
        operation: TransferOperation.copy,
        state: TransferState.failed,
        currentFile: sourceEntry,
        error:
            'Symbolic links can only be copied to a local destination without following their target.',
      );
      return;
    }
    if (p.normalize(sourcePath) == p.normalize(destPath)) {
      yield TransferProgress(
        operation: TransferOperation.copy,
        state: TransferState.failed,
        currentFile: sourceEntry,
        error: 'Source and destination are the same file',
      );
      return;
    }

    final temporary = _temporarySiblingPath(destPath, 'partial-link');
    try {
      if (cancelToken?.isCancelled ?? false) {
        yield TransferProgress(
          operation: TransferOperation.copy,
          state: TransferState.cancelled,
          currentFile: sourceEntry,
        );
        return;
      }
      // target() returns the raw link value, including relative targets. This
      // deliberately works for broken links too and never touches their tree.
      final target = await Link(sourcePath).target();
      final destinationDirectory = Directory(p.dirname(destPath));
      if (!await destinationDirectory.exists()) {
        await destinationDirectory.create(recursive: true);
      }
      await Link(temporary).create(target);
      if (cancelToken?.isCancelled ?? false) {
        await _deleteEntity(temporary);
        yield TransferProgress(
          operation: TransferOperation.copy,
          state: TransferState.cancelled,
          currentFile: sourceEntry,
        );
        return;
      }
      await _commitTemporaryEntity(temporary, destPath);
      yield TransferProgress(
        operation: TransferOperation.copy,
        state: TransferState.completed,
        currentFile: sourceEntry,
        bytesTransferred: 0,
        totalBytes: 0,
      );
    } catch (error) {
      if (_entityExistsSync(temporary)) await _deleteEntity(temporary);
      yield TransferProgress(
        operation: TransferOperation.copy,
        state: TransferState.failed,
        currentFile: sourceEntry,
        error: error.toString(),
        errorCode: _nativeErrorCode(error),
      );
    }
  }

  Stream<TransferProgress> _copyFile(
    String sourcePath,
    StorageProvider destProvider,
    String destPath,
    CancelToken? cancelToken,
    FileEntry sourceEntry,
  ) async* {
    // If same provider, use native copy
    if (destProvider is LocalProvider) {
      if (p.normalize(sourcePath) == p.normalize(destPath)) {
        yield TransferProgress(
          operation: TransferOperation.copy,
          state: TransferState.failed,
          currentFile: sourceEntry,
          error: 'Source and destination are the same file',
        );
        return;
      }

      final sourceFile = File(sourcePath);
      final destFile = File(destPath);
      final temporary = File(_temporarySiblingPath(destPath, 'partial'));

      // Ensure dest directory exists
      final destDir = Directory(p.dirname(destPath));
      if (!await destDir.exists()) {
        await destDir.create(recursive: true);
      }

      final sourceBefore = await sourceFile.stat();
      final totalBytes = sourceBefore.size;
      var bytesTransferred = 0;
      var lastYieldedBytes = 0;

      yield TransferProgress(
        operation: TransferOperation.copy,
        state: TransferState.inProgress,
        currentFile: sourceEntry,
        bytesTransferred: 0,
        totalBytes: totalBytes,
      );

      if (cancelToken?.isCancelled ?? false) {
        yield TransferProgress(
          operation: TransferOperation.copy,
          currentFile: sourceEntry,
          state: TransferState.cancelled,
        );
        return;
      }

      // Use stream-based copy for progress
      final sourceRaf = await sourceFile.open();
      final destRaf = await temporary.open(mode: FileMode.write);
      try {
        const chunkSize = 64 * 1024;
        while (bytesTransferred < totalBytes) {
          if (cancelToken?.isCancelled ?? false) {
            await destRaf.close();
            await sourceRaf.close();
            if (await temporary.exists()) await temporary.delete();
            yield TransferProgress(
              operation: TransferOperation.copy,
              currentFile: sourceEntry,
              state: TransferState.cancelled,
            );
            return;
          }

          if (cancelToken?.isPaused ?? false) {
            yield TransferProgress(
              operation: TransferOperation.copy,
              state: TransferState.inProgress,
              currentFile: sourceEntry,
              bytesTransferred: bytesTransferred,
              totalBytes: totalBytes,
              isPaused: true,
            );
            await cancelToken!.waitWhilePaused();
            yield TransferProgress(
              operation: TransferOperation.copy,
              state: TransferState.inProgress,
              currentFile: sourceEntry,
              bytesTransferred: bytesTransferred,
              totalBytes: totalBytes,
              isPaused: false,
            );
          }

          final remaining = totalBytes - bytesTransferred;
          final readSize = remaining < chunkSize ? remaining : chunkSize;
          final data = await sourceRaf.read(readSize);
          if (data.isEmpty) {
            throw StateError(
              'Source file changed while copying (ended before its original size).',
            );
          }
          await destRaf.writeFrom(data);
          bytesTransferred += data.length;

          // Throttle progress updates to avoid flooding UI (update every ~1%)
          if (bytesTransferred == totalBytes ||
              (bytesTransferred - lastYieldedBytes) >
                  (totalBytes / 100).clamp(1024 * 1024, 50 * 1024 * 1024)) {
            lastYieldedBytes = bytesTransferred;
            yield TransferProgress(
              operation: TransferOperation.copy,
              state: TransferState.inProgress,
              currentFile: sourceEntry,
              bytesTransferred: bytesTransferred,
              totalBytes: totalBytes,
            );
            // Add a tiny delay to ensure UI thread gets time to render
            await Future.delayed(const Duration(milliseconds: 1));
          }
        }

        final sourceAfter = await sourceFile.stat();
        if (sourceAfter.size != sourceBefore.size) {
          throw StateError('Source file changed while copying.');
        }
        await destRaf.flush();
        await destRaf.close();
        await sourceRaf.close();
        if (cancelToken?.isCancelled ?? false) {
          if (await temporary.exists()) await temporary.delete();
          yield TransferProgress(
            operation: TransferOperation.copy,
            currentFile: sourceEntry,
            state: TransferState.cancelled,
          );
          return;
        }
        await _commitTemporaryFile(temporary, destFile);

        yield TransferProgress(
          operation: TransferOperation.copy,
          state: TransferState.completed,
          currentFile: sourceEntry,
          bytesTransferred: totalBytes,
          totalBytes: totalBytes,
        );
      } catch (e) {
        await destRaf.close();
        await sourceRaf.close();
        if (await temporary.exists()) await temporary.delete();
        yield TransferProgress(
          operation: TransferOperation.copy,
          currentFile: sourceEntry,
          state: TransferState.failed,
          error: e.toString(),
          errorCode: _nativeErrorCode(e),
        );
      }
    } else {
      // Cross-provider: read from this, write to dest
      final totalBytes = File(sourcePath).lengthSync();

      final stream = destProvider is ManualMultipartProvider
          ? destProvider.writeFromLocalFile(
              sourcePath,
              destPath,
              cancelToken: cancelToken,
            )
          : destProvider.write(
              destPath,
              _readSourceFile(sourcePath),
              cancelToken: cancelToken,
            );
      await for (final progress in _cancelAware(stream, cancelToken)) {
        if (progress.state == TransferState.inProgress) {
          yield progress.copyWith(
            operation: TransferOperation.copy,
            currentFile: sourceEntry,
            bytesTransferred: progress.bytesTransferred,
            totalBytes: totalBytes,
          );
        } else if (progress.state == TransferState.completed) {
          yield progress.copyWith(
            operation: TransferOperation.copy,
            currentFile: sourceEntry,
            bytesTransferred: totalBytes,
            totalBytes: totalBytes,
          );
        } else {
          yield progress.copyWith(
            operation: TransferOperation.copy,
            currentFile: sourceEntry,
          );
        }
      }
    }
  }

  /// Reads a source file for another provider to write. A file another
  /// program deletes or locks during a long copy surfaces as a StorageException
  /// with a plain message, never as a raw FileSystemException.
  Stream<List<int>> _readSourceFile(String sourcePath) =>
      File(sourcePath).openRead().handleError(
        (Object error) {
          final denied = error is FileSystemException &&
              const {1, 5, 13}.contains(error.osError?.errorCode);
          throw StorageException(
            error is PathNotFoundException
                ? 'Dosya kopyalanırken kaynakta bulunamadı; silinmiş ya da '
                      'taşınmış olabilir.'
                : denied
                ? 'Kaynak dosyayı okuma izni yok.'
                : 'Kaynak dosya okunamadı: '
                      '${(error as FileSystemException).message}.',
            code: error is PathNotFoundException
                ? StorageException.notFound
                : denied
                ? StorageException.accessDenied
                : null,
            path: sourcePath,
            cause: error,
          );
        },
        test: (error) => error is FileSystemException,
      );

  Stream<TransferProgress> _copyDirectory(
    String sourcePath,
    StorageProvider destProvider,
    String destPath,
    CopyOptions options,
    CancelToken? cancelToken,
  ) async* {
    // Copy is independent from panel visibility: dotfiles such as .git and
    // Windows Hidden entries must always travel with their parent directory.
    final entries = await list(sourcePath, const ListOptions(showHidden: true));
    var filesTransferred = 0;
    final totalFiles = entries.length;

    // Create dest directory
    await destProvider.mkdir(destPath);

    for (final entry in entries) {
      if (cancelToken?.isCancelled ?? false) {
        yield TransferProgress(
          operation: TransferOperation.copy,
          state: TransferState.cancelled,
          filesTransferred: filesTransferred,
          totalFiles: totalFiles,
        );
        return;
      }

      final sourceEntryPath = joinPath(sourcePath, entry.name);
      final destEntryPath = joinPath(destPath, entry.name);

      final childStream = entry.isDirectory && !entry.symlink
          ? _copyDirectory(
              sourceEntryPath,
              destProvider,
              destEntryPath,
              options,
              cancelToken,
            )
          : copy(
              sourceEntryPath,
              destProvider,
              destEntryPath,
              options: options,
              cancelToken: cancelToken,
            );
      var childFinished = false;
      await for (final update in childStream) {
        if (update.state == TransferState.failed ||
            update.state == TransferState.cancelled) {
          yield update;
          return;
        }
        if (update.state == TransferState.completed) {
          childFinished = true;
          yield update.copyWith(state: TransferState.inProgress);
        } else {
          yield update;
        }
      }
      if (!childFinished) {
        yield TransferProgress(
          operation: TransferOperation.copy,
          state: TransferState.failed,
          currentFile: entry,
          error: 'Child copy ended without a completion state.',
        );
        return;
      }

      filesTransferred++;
      yield TransferProgress(
        operation: TransferOperation.copy,
        state: TransferState.inProgress,
        filesTransferred: filesTransferred,
        totalFiles: totalFiles,
      );
    }

    yield TransferProgress(
      operation: TransferOperation.copy,
      state: TransferState.completed,
      filesTransferred: filesTransferred,
      totalFiles: totalFiles,
    );
  }

  @override
  Future<void> move(String sourcePath, String destPath) async {
    final source = FileSystemEntity.typeSync(sourcePath, followLinks: false);
    if (source == FileSystemEntityType.notFound) {
      throw StorageException(
        'Source not found',
        code: StorageException.notFound,
        path: sourcePath,
      );
    }

    // Ensure dest directory exists
    final destDir = Directory(p.dirname(destPath));
    if (!(await destDir.exists())) {
      await destDir.create(recursive: true);
    }

    try {
      if (source == FileSystemEntityType.directory) {
        await Directory(sourcePath).rename(destPath);
      } else if (source == FileSystemEntityType.link) {
        await Link(sourcePath).rename(destPath);
      } else {
        await File(sourcePath).rename(destPath);
      }
    } catch (e) {
      throw StorageException(
        'Move failed: $e',
        code: StorageException.accessDenied,
        path: sourcePath,
        cause: e,
      );
    }
  }

  @override
  Future<void> rename(String path, String newName) async {
    final parent = p.dirname(path);
    final newPath = p.join(parent, newName);
    await move(path, newPath);
  }

  @override
  Future<void> delete(String path) async {
    final type = FileSystemEntity.typeSync(path, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      throw StorageException(
        'Not found',
        code: StorageException.notFound,
        path: path,
      );
    }

    try {
      await _deleteEntity(
        path,
        recursive: type == FileSystemEntityType.directory,
      );
    } catch (e) {
      throw StorageException(
        'Silme başarısız: $e',
        code: StorageException.accessDenied,
        path: path,
        cause: e,
      );
    }
  }

  /// Removes a directory only when it is empty. Move cleanup uses this instead
  /// of recursive deletion so files created after the copy are never removed.
  Future<void> deleteEmptyDirectory(String path) async {
    if (_entityType(path) == FileSystemEntityType.link) {
      await Link(path).delete();
      return;
    }
    await Directory(path).delete(recursive: false);
  }

  @override
  Future<void> mkdir(String path) async {
    final dir = Directory(path);
    // Async calls: on a slow disk (a FAT USB stick) each one can take long,
    // and a sync call would hold the UI thread for all of it.
    if (await dir.exists()) {
      throw StorageException(
        'Already exists',
        code: StorageException.alreadyExists,
        path: path,
      );
    }

    try {
      await dir.create(recursive: true);
    } catch (e) {
      throw StorageException(
        'Mkdir failed: $e',
        code: StorageException.accessDenied,
        path: path,
        cause: e,
      );
    }
  }

  @override
  Future<bool> exists(String path) async {
    return await FileSystemEntity.type(path, followLinks: false) !=
        FileSystemEntityType.notFound;
  }

  @override
  Future<String> get homePath async {
    if (homePathOverride != null) return homePathOverride!;

    try {
      if (Platform.isAndroid) {
        const primaryStorage = '/storage/emulated/0';
        if (Directory(primaryStorage).existsSync()) {
          return primaryStorage;
        }
        final externalDir = await getExternalStorageDirectory();
        if (externalDir != null && externalDir.existsSync()) {
          return externalDir.path;
        }
      }
      if (Platform.isMacOS) {
        final envHome = Platform.environment['HOME'];
        if (envHome != null && envHome.isNotEmpty) return envHome;
      }
      final home = await getApplicationDocumentsDirectory();
      return home.path;
    } catch (_) {
      // Fallback to environment variable
      final env = Platform.environment;
      if (Platform.isWindows) {
        return env['USERPROFILE'] ?? env['HOMEPATH'] ?? 'C:\\';
      }
      return env['HOME'] ?? '/';
    }
  }

  @override
  Future<DiskSpaceInfo?> getDiskSpaceInfo(String path) =>
      _diskSpaceInfoAdapter.getDiskSpaceInfo(path);

  @override
  String normalizePath(String path) => p.normalize(path);

  @override
  String joinPath(String parent, String child) => p.join(parent, child);

  @override
  String basename(String path) => p.basename(path);

  @override
  String dirname(String path) => p.dirname(path);

  @override
  bool supports(ProviderCapability capability) {
    switch (capability) {
      case ProviderCapability.read:
      case ProviderCapability.write:
      case ProviderCapability.delete:
      case ProviderCapability.move:
      case ProviderCapability.mkdir:
      case ProviderCapability.list:
      case ProviderCapability.freeSpace:
      case ProviderCapability.symlinks:
      case ProviderCapability.streaming:
      case ProviderCapability.search:
        return true;
      case ProviderCapability.permissions:
        return !Platform.isWindows;
    }
  }

  Future<FileEntry> _entityToFileEntry(FileSystemEntity entity) async {
    return _pathToFileEntry(entity.path);
  }

  Future<FileEntry> _pathToFileEntry(String path) async {
    // Async lookups, so listing a folder on a slow disk does not hold the UI
    // thread once per entry.
    final type = await FileSystemEntity.type(path, followLinks: false);
    final name = p.basename(path);
    final isSymlink = type == FileSystemEntityType.link;
    // Only this type lookup follows a link, and only to decide how it is
    // displayed. Every mutation below remains no-follow.
    final isDir =
        type == FileSystemEntityType.directory ||
        (isSymlink &&
            await FileSystemEntity.type(path) ==
                FileSystemEntityType.directory);
    FileStat? stat;
    try {
      stat = await FileStat.stat(path);
    } on FileSystemException {
      // Broken links still have a valid logical entry and can be copied as a
      // link; their target must never be dereferenced for metadata.
      if (!isSymlink) rethrow;
    }
    String? symlinkTarget;
    if (isSymlink) {
      try {
        symlinkTarget = await Link(path).target();
      } on FileSystemException {
        // A race may remove the link between type and target lookups.
      }
    }

    return FileEntry(
      name: name,
      path: path,
      isDirectory: isDir,
      size: isDir || isSymlink ? 0 : stat?.size ?? 0,
      modified: stat?.modified,
      permissions: stat == null ? null : _permissionsToString(stat.mode),
      mimeType: isDir ? null : lookupMimeType(path),
      hidden: HiddenEntryPolicy.isDotHidden(name),
      symlink: isSymlink,
      symlinkTarget: symlinkTarget,
    );
  }

  @override
  Future<List<FileEntry>> search(
    String path,
    String query, {
    bool recursive = false,
  }) async {
    final dir = Directory(path);
    if (!dir.existsSync()) {
      throw StorageException(
        'Directory not found',
        code: StorageException.notFound,
        path: path,
      );
    }

    // Replace Turkish characters to make it truly case-insensitive for Turkish users
    String trToLower(String s) {
      return s.replaceAll('I', 'ı').replaceAll('İ', 'i').toLowerCase();
    }

    final queryLower = trToLower(query);
    final results = <FileEntry>[];

    try {
      final stream = dir
          .list(recursive: recursive, followLinks: false)
          .handleError((e) {
            // Ignore file system exceptions like permission denied during recursive search
          });

      await for (final entity in stream) {
        final name = p.basename(entity.path);
        if (trToLower(name).contains(queryLower)) {
          try {
            final entry = await _entityToFileEntry(entity);
            results.add(entry);
          } catch (_) {
            // Ignore if file was deleted or we lack stat permissions
          }
        }
      }
    } catch (e) {
      throw StorageException(
        'Arama hatası: $e',
        code: StorageException
            .accessDenied, // Yerel dosya işlemi — networkError değil
        path: path,
        cause: e,
      );
    }
    return results;
  }

  String _permissionsToString(int mode) {
    // Convert Unix mode bits to rwx string
    // Using decimal values (octal 0o400 = 256, etc.)
    final perms = StringBuffer();
    perms.write((mode & 256) != 0 ? 'r' : '-');
    perms.write((mode & 128) != 0 ? 'w' : '-');
    perms.write((mode & 64) != 0 ? 'x' : '-');
    perms.write((mode & 32) != 0 ? 'r' : '-');
    perms.write((mode & 16) != 0 ? 'w' : '-');
    perms.write((mode & 8) != 0 ? 'x' : '-');
    perms.write((mode & 4) != 0 ? 'r' : '-');
    perms.write((mode & 2) != 0 ? 'w' : '-');
    perms.write((mode & 1) != 0 ? 'x' : '-');
    return perms.toString();
  }
}
