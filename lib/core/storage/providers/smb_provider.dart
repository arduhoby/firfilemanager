import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:smb_connect/smb_connect.dart';

import '../models/connection_profile.dart';
import '../models/file_entry.dart';
import '../models/transfer_progress.dart';
import '../hidden_entry_policy.dart';
import '../storage_provider.dart';
import '../continuous_progress_reporting.dart';

/// A [StorageProvider] that connects to SMB shares using `smb_connect`.
class SmbProvider implements StorageProvider, ContinuousProgressReporting {
  static const _writeBatchSize = 4 * 64936;

  SmbProvider({required this.profile, required this.password})
    : _isConnected = false;

  SmbProvider.withClient({
    required this.profile,
    required this.password,
    required SmbConnect client,
  }) : _client = client,
       _isConnected = true;

  @override
  final ConnectionProfile profile;

  final String? password;

  SmbConnect? _client;
  bool _isConnected;
  Future<void> _operationTail = Future<void>.value();
  final StreamController<bool> _connectionController =
      StreamController<bool>.broadcast();

  StorageException _storageError(String operation, String path, Object error) {
    final detail = _smbErrorMessage(error);
    final normalized = detail.toUpperCase();
    final code = switch (normalized) {
      final value
          when value.contains('ACCESS_DENIED') ||
              value.contains('SHARING_VIOLATION') =>
        StorageException.accessDenied,
      final value when value.contains('OBJECT_NAME_COLLISION') =>
        StorageException.alreadyExists,
      final value
          when value.contains('NO_SUCH_FILE') ||
              value.contains('OBJECT_NAME_NOT_FOUND') ||
              value.contains('OBJECT_PATH_NOT_FOUND') ||
              value.contains('NT_STATUS_NOT_FOUND') =>
        StorageException.notFound,
      final value
          when value.contains('LOGON_FAILURE') ||
              value.contains('WRONG_PASSWORD') =>
        StorageException.authenticationFailed,
      final value when value.contains('TIMEOUT') => StorageException.timeout,
      _ => StorageException.networkError,
    };
    return StorageException(
      'SMB $operation failed: $detail',
      code: code,
      path: path,
      cause: error,
    );
  }

  String _smbErrorMessage(Object error) {
    if (error is String) return error;

    // smb_connect's SmbException does not override toString(), so interpolating
    // it only produces "Instance of 'SmbException'". The type is not exported
    // by the package, but its public message member contains the NT status.
    try {
      final dynamic smbError = error;
      final Object? message = smbError.message as Object?;
      if (message != null && message.toString().trim().isNotEmpty) {
        return message.toString();
      }
    } catch (_) {
      // Fall back to the normal representation for unrelated error types.
    }
    return error.toString();
  }

  bool _isClosedSocketError(Object error) =>
      error.toString().contains('StreamSink is closed');

  Future<void> _reconnectAfterClosedSocket() async {
    debugPrint('SMB connection closed by server; reconnecting.');
    final previous = _client;
    _client = null;
    _isConnected = false;
    try {
      await previous?.close();
    } catch (_) {
      // The socket is already closed; a new connection is still safe.
    }
    await connect();
  }

  Future<T> _runSerialized<T>(Future<T> Function() operation) {
    final completer = Completer<T>();
    _operationTail = _operationTail.then((_) async {
      try {
        completer.complete(await operation());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  Stream<List<int>> _readFileInTransferChunks(
    SmbFile file,
    int totalBytes,
  ) async* {
    final source = await _client!.openRead(file);
    var bytesRead = 0;
    await for (final chunk in source) {
      final remaining = totalBytes - bytesRead;
      if (chunk.isEmpty) {
        throw StateError(
          'SMB source ended at $bytesRead bytes; expected $totalBytes bytes.',
        );
      }
      if (chunk.length > remaining) {
        throw StateError(
          'SMB source returned ${chunk.length} bytes; only $remaining bytes remain.',
        );
      }
      bytesRead += chunk.length;
      yield chunk;
    }
    if (bytesRead != totalBytes) {
      throw StateError(
        'SMB source ended at $bytesRead bytes; expected $totalBytes bytes.',
      );
    }
  }

  @override
  String get displayName => 'SMB: ${profile.name}';

  @override
  bool get isConnected => _isConnected;

  @override
  Stream<bool> get connectionStateChanges => _connectionController.stream;

  @override
  Future<void> connect() async {
    try {
      final host = profile.host ?? 'localhost';
      final username = profile.username ?? '';
      final pass = password ?? '';

      _client = await _connectPreferredProtocol(host, username, pass);

      _isConnected = true;
      _connectionController.add(true);
    } catch (e) {
      _isConnected = false;
      _client = null;
      throw StorageException(
        'SMB connection failed: $e',
        code: StorageException.networkError,
        cause: e,
      );
    }
  }

  Future<SmbConnect> _connectPreferredProtocol(
    String host,
    String username,
    String password,
  ) async {
    try {
      final client = await SmbConnect.connectAuth(
        host: host,
        username: username,
        password: password,
        domain: '',
        smb2Only: true,
      );
      debugPrint('SMB CONNECTED: protocol=SMB2');
      return client;
    } catch (error) {
      debugPrint(
        'SMB2 unavailable (${_smbErrorMessage(error)}); '
        'retrying with legacy SMB1 compatibility.',
      );
      final client = await SmbConnect.connectAuth(
        host: host,
        username: username,
        password: password,
        domain: '',
      );
      debugPrint('SMB CONNECTED: protocol=SMB1');
      return client;
    }
  }

  @override
  Future<void> disconnect() => _runSerialized(_disconnect);

  Future<void> _disconnect() async {
    _isConnected = false;
    try {
      await _client?.close();
    } catch (error) {
      // Disconnecting is best effort: the connection is dropped either way,
      // but a failing close must leave a trace.
      debugPrint('SMB DISCONNECT FAILED: ${_smbErrorMessage(error)}');
    }
    _client = null;

    if (!_connectionController.isClosed) {
      _connectionController.add(false);
      await _connectionController.close();
    }
  }

  @override
  Future<List<FileEntry>> list(String path, [ListOptions? options]) =>
      _runSerialized(() => _list(path, options));

  Future<List<FileEntry>> _list(String path, [ListOptions? options]) async {
    if (!_isConnected || _client == null) {
      throw StorageException(
        'Not connected',
        code: StorageException.networkError,
      );
    }

    try {
      // smb_connect expects POSIX-style paths even when the Flutter app runs
      // on Windows. Keep the share/folder path stable across platforms.
      path = normalizePath(path);
      final showHidden = options?.showHidden ?? false;

      // SMB paths normally start with share names.
      // If path is root '/', we show available shares.
      if (path == '/' || path == '') {
        final shares = await _client!.listShares();
        return shares
            .map(
              (share) => FileEntry(
                name: share.name,
                path: '/${share.name}',
                isDirectory: true,
                size: 0,
                hidden: false,
              ),
            )
            .toList();
      }

      final folder = await _client!.file(path);
      final list = await _client!.listFiles(folder);

      return list
          .where((item) {
            if (item.name == '.' || item.name == '..') return false;
            if (!showHidden &&
                HiddenEntryPolicy.isHidden(
                  item.name,
                  hasPlatformHiddenAttribute: item.isHidden(),
                )) {
              return false;
            }
            return true;
          })
          .map(
            (item) => FileEntry(
              name: item.name,
              path: joinPath(path, item.name),
              isDirectory: item.isDirectory(),
              size: item.isDirectory() ? 0 : item.size,
              modified: DateTime.fromMillisecondsSinceEpoch(item.lastModified),
              hidden: item.isHidden(),
            ),
          )
          .toList();
    } catch (e) {
      throw _storageError('listing', path, e);
    }
  }

  @override
  Future<FileEntry> stat(String path) async {
    if (!_isConnected || _client == null) {
      throw StorageException(
        'Not connected',
        code: StorageException.networkError,
      );
    }

    try {
      if (path == '/' || path == '') {
        return FileEntry(name: 'Root', path: '/', isDirectory: true);
      }

      path = normalizePath(path);
      final file = await _client!.file(path);
      if (!file.isExists) {
        throw StorageException(
          'SMB stat failed: path was not found',
          code: StorageException.notFound,
          path: path,
        );
      }
      return FileEntry(
        name: file.name,
        path: path,
        isDirectory: file.isDirectory(),
        size: file.isDirectory() ? 0 : file.size,
        modified: DateTime.fromMillisecondsSinceEpoch(file.lastModified),
        hidden: file.isHidden(),
      );
    } on StorageException {
      rethrow;
    } catch (e) {
      throw _storageError('stat', path, e);
    }
  }

  @override
  Stream<TransferProgress> read(
    String path, {
    CancelToken? cancelToken,
  }) async* {
    if (!_isConnected || _client == null) {
      yield TransferProgress(
        operation: TransferOperation.read,
        state: TransferState.failed,
        error: 'Not connected',
      );
      return;
    }

    try {
      final file = await _client!.file(path);
      final totalBytes = file.size;
      final entry = await stat(path);
      var bytesRead = 0;

      yield TransferProgress(
        operation: TransferOperation.read,
        state: TransferState.inProgress,
        currentFile: entry,
        bytesTransferred: 0,
        totalBytes: totalBytes,
      );

      await for (final chunk in _readFileInTransferChunks(file, totalBytes)) {
        if (cancelToken?.isCancelled ?? false) {
          yield TransferProgress(
            operation: TransferOperation.read,
            state: TransferState.cancelled,
          );
          return;
        }
        bytesRead += chunk.length;
        yield TransferProgress(
          operation: TransferOperation.read,
          state: TransferState.inProgress,
          currentFile: entry,
          bytesTransferred: bytesRead,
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
    } catch (e) {
      yield TransferProgress(
        operation: TransferOperation.read,
        state: TransferState.failed,
        error: e.toString(),
      );
    }
  }

  @override
  Stream<TransferProgress> write(
    String path,
    Stream<List<int>> data, {
    CancelToken? cancelToken,
  }) async* {
    if (!_isConnected || _client == null) {
      yield TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.failed,
        error: 'Not connected',
      );
      return;
    }

    final parent = dirname(path);
    final name = basename(path);
    final destinationExists = await exists(path);
    final token = DateTime.now().microsecondsSinceEpoch;
    final stagingPath = destinationExists
        ? joinPath(parent, '.$name.fir-part-$token')
        : path;
    final backupPath = joinPath(parent, '.$name.fir-backup-$token');
    var originalMoved = false;
    var stagingMoved = false;
    try {
      final stagingFile = await _client!.createFile(stagingPath);
      final sink = await _client!.openWrite(stagingFile);
      var bytesWritten = 0;
      final batch = BytesBuilder(copy: false);

      yield TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.inProgress,
        bytesTransferred: 0,
      );

      await for (final chunk in data) {
        if (cancelToken?.isCancelled ?? false) {
          await sink.close();
          if (await exists(stagingPath)) await delete(stagingPath);
          yield TransferProgress(
            operation: TransferOperation.write,
            state: TransferState.cancelled,
            bytesTransferred: bytesWritten,
          );
          return;
        }
        batch.add(chunk);
        if (batch.length >= _writeBatchSize) {
          final written = batch.takeBytes();
          await sink.addStream(Stream.value(written));
          bytesWritten += written.length;
          yield TransferProgress(
            operation: TransferOperation.write,
            state: TransferState.inProgress,
            bytesTransferred: bytesWritten,
          );
        }
      }
      if (batch.length > 0) {
        final written = batch.takeBytes();
        await sink.addStream(Stream.value(written));
        bytesWritten += written.length;
        yield TransferProgress(
          operation: TransferOperation.write,
          state: TransferState.inProgress,
          bytesTransferred: bytesWritten,
        );
      }

      debugPrint(
        'SMB INPUT FINISHED: target=$path, bytes=$bytesWritten, '
        'replacing=$destinationExists',
      );
      final flushWatch = Stopwatch()..start();
      await sink.flush();
      flushWatch.stop();
      debugPrint(
        'SMB FLUSH FINISHED: target=$path, '
        'elapsedMs=${flushWatch.elapsedMilliseconds}',
      );
      final closeWatch = Stopwatch()..start();
      await sink.close();
      closeWatch.stop();
      debugPrint(
        'SMB CLOSE FINISHED: target=$path, '
        'elapsedMs=${closeWatch.elapsedMilliseconds}',
      );

      if (!destinationExists) {
        debugPrint('SMB COMMIT FINISHED: target=$path, elapsedMs=0');
        yield TransferProgress(
          operation: TransferOperation.write,
          state: TransferState.completed,
          bytesTransferred: bytesWritten,
        );
        return;
      }

      final commitWatch = Stopwatch()..start();
      await move(path, backupPath);
      originalMoved = true;
      try {
        await move(stagingPath, path);
        stagingMoved = true;
      } catch (_) {
        if (originalMoved && await exists(backupPath)) {
          await move(backupPath, path);
          originalMoved = false;
        }
        rethrow;
      }

      if (originalMoved) {
        await delete(backupPath);
        originalMoved = false;
      }
      commitWatch.stop();
      debugPrint(
        'SMB COMMIT FINISHED: target=$path, '
        'elapsedMs=${commitWatch.elapsedMilliseconds}',
      );

      yield TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.completed,
        bytesTransferred: bytesWritten,
      );
    } catch (error) {
      try {
        if (!stagingMoved && await exists(stagingPath)) {
          await delete(stagingPath);
        }
        if (originalMoved && !await exists(path) && await exists(backupPath)) {
          await move(backupPath, path);
        }
      } catch (_) {
        // Preserve the original transfer error; recovery is best effort.
      }
      yield TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.failed,
        error: error.toString(),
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
    if (!_isConnected || _client == null) {
      yield TransferProgress(
        operation: TransferOperation.copy,
        state: TransferState.failed,
        error: 'Not connected',
      );
      return;
    }

    try {
      final sourceEntry = await stat(sourcePath);
      if (sourceEntry.isDirectory) {
        yield* _copyDirectory(
          sourcePath,
          destProvider,
          destPath,
          options,
          cancelToken,
        );
      } else {
        final totalBytes = sourceEntry.size;

        final file = await _client!.file(sourcePath);

        await for (final progress in destProvider.write(
          destPath,
          _readFileInTransferChunks(file, totalBytes),
          cancelToken: cancelToken,
        )) {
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
              totalBytes: totalBytes,
            );
          }
        }
      }
    } catch (e) {
      yield TransferProgress(
        operation: TransferOperation.copy,
        state: TransferState.failed,
        error: e.toString(),
      );
    }
  }

  Stream<TransferProgress> _copyDirectory(
    String sourcePath,
    StorageProvider destProvider,
    String destPath,
    CopyOptions options,
    CancelToken? cancelToken,
  ) async* {
    final entries = await list(sourcePath, const ListOptions(showHidden: true));
    await destProvider.mkdir(destPath);

    for (final entry in entries) {
      if (cancelToken?.isCancelled ?? false) {
        yield TransferProgress(
          operation: TransferOperation.copy,
          state: TransferState.cancelled,
        );
        return;
      }

      final nextDestPath = destProvider.joinPath(destPath, entry.name);
      yield* copy(
        entry.path,
        destProvider,
        nextDestPath,
        options: options,
        cancelToken: cancelToken,
      );
    }
  }

  @override
  Future<void> move(String sourcePath, String destPath) async {
    if (!_isConnected || _client == null) {
      throw StorageException(
        'Not connected',
        code: StorageException.networkError,
      );
    }

    sourcePath = normalizePath(sourcePath);
    destPath = normalizePath(destPath);
    try {
      final file = await _client!.file(sourcePath);
      await _client!.rename(file, destPath);
    } catch (e) {
      throw _storageError('move', sourcePath, e);
    }
  }

  @override
  Future<void> rename(String path, String newName) async {
    final parent = dirname(path);
    final newPath = joinPath(parent, newName);
    await move(path, newPath);
  }

  @override
  Future<void> delete(String path) async {
    if (!_isConnected || _client == null) {
      throw StorageException(
        'Not connected',
        code: StorageException.networkError,
      );
    }

    path = normalizePath(path);
    try {
      final file = await _client!.file(path);
      await _client!.delete(file);
    } catch (e) {
      throw _storageError('delete', path, e);
    }
  }

  @override
  Future<void> mkdir(String path) async {
    if (!_isConnected || _client == null) {
      throw StorageException(
        'Not connected',
        code: StorageException.networkError,
      );
    }

    path = normalizePath(path);
    try {
      final current = await _client!.file(path);
      if (current.isExists) {
        if (current.isDirectory()) return;
        throw StorageException(
          'SMB mkdir failed: destination exists and is not a directory',
          code: StorageException.alreadyExists,
          path: path,
        );
      }
      await _client!.createFolder(path);
    } on StorageException {
      rethrow;
    } catch (e) {
      throw _storageError('mkdir', path, e);
    }
  }

  @override
  Future<bool> exists(String path) => _exists(path, retryClosedSocket: true);

  Future<bool> _exists(
    String path, {
    required bool retryClosedSocket,
  }) async {
    if (!_isConnected || _client == null) {
      throw StorageException(
        'Not connected',
        code: StorageException.networkError,
        path: path,
      );
    }
    path = normalizePath(path);
    try {
      final file = await _client!.file(path);
      return file.isExists;
    } catch (e) {
      if (retryClosedSocket && _isClosedSocketError(e)) {
        await _reconnectAfterClosedSocket();
        return _exists(path, retryClosedSocket: false);
      }
      final translated = _storageError('exists', path, e);
      if (translated.code == StorageException.notFound) return false;
      throw translated;
    }
  }

  @override
  Future<String> get homePath async => profile.defaultPath;

  @override
  Future<DiskSpaceInfo?> getDiskSpaceInfo(String path) async => null;

  @override
  String normalizePath(String path) {
    var cleaned = path.replaceAll('\\', '/');
    if (!cleaned.startsWith('/')) {
      cleaned = '/$cleaned';
    }
    return cleaned;
  }

  @override
  String joinPath(String parent, String child) {
    if (parent == '/') return '/$child';
    return p.join(parent, child).replaceAll('\\', '/');
  }

  @override
  String basename(String path) => p.basename(path);

  @override
  String dirname(String path) => p.dirname(path).replaceAll('\\', '/');

  @override
  Future<List<FileEntry>> search(
    String path,
    String query, {
    bool recursive = false,
  }) async {
    final results = <FileEntry>[];
    final queryLower = query.toLowerCase();

    Future<void> doSearch(String currentPath) async {
      final entries = await list(currentPath);
      for (final entry in entries) {
        if (entry.name.toLowerCase().contains(queryLower)) {
          results.add(entry);
        }
        if (recursive && entry.isDirectory) {
          try {
            await doSearch(entry.path);
          } catch (_) {
            // Ignore directory list errors
          }
        }
      }
    }

    await doSearch(path);
    return results;
  }

  @override
  bool supports(ProviderCapability capability) {
    switch (capability) {
      case ProviderCapability.read:
      case ProviderCapability.write:
      case ProviderCapability.delete:
      case ProviderCapability.move:
      case ProviderCapability.mkdir:
      case ProviderCapability.list:
      case ProviderCapability.streaming:
      case ProviderCapability.search:
        return true;
      case ProviderCapability.freeSpace:
      case ProviderCapability.symlinks:
      case ProviderCapability.permissions:
        return false;
    }
  }
}
