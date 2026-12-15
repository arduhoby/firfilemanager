import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:googleapis_auth/auth_io.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../env.dart';
import 'paged_fetch.dart';
import '../../storage_provider.dart';
import '../../models/connection_profile.dart';
import '../../models/file_entry.dart';
import '../../models/transfer_progress.dart';

class GoogleDriveProvider implements StorageProvider {

  @override
  final ConnectionProfile profile;
  final String? clientId;
  final String? clientSecret;
  drive.DriveApi? _api;

  GoogleDriveProvider({
    required this.profile,
    this.clientId,
    this.clientSecret,
  });

  @override
  String get displayName => profile.name;

  @override
  bool get isConnected => _api != null;

  @override
  Stream<bool> get connectionStateChanges => const Stream.empty();

  @override
  Future<void> connect() async {
    final effectiveClientId = resolveCredential(
      override: clientId,
      fallback: Env.googleDriveClientId,
    );
    if (!_isConfiguredValue(effectiveClientId) ||
        !effectiveClientId.endsWith('.apps.googleusercontent.com')) {
      throw StorageException(
        'Google Drive OAuth yapılandırılmamış. Ayarlar > Bulut Servisleri '
        'API Anahtarları bölümüne Google Cloud Console\'da "Desktop app" '
        'türünde oluşturulan Client ID\'yi girin.',
      );
    }

    final rawClientSecret = resolveCredential(
      override: clientSecret,
      fallback: Env.googleDriveClientSecret,
    );
    final effectiveClientSecret = _isConfiguredValue(rawClientSecret)
        ? rawClientSecret
        : null;

    try {
      final id = ClientId(effectiveClientId, effectiveClientSecret);
      final scopes = [drive.DriveApi.driveScope];

      final authClient = await clientViaUserConsent(id, scopes, (url) async {
        final uri = Uri.parse(url);
        try {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        } catch (e) {
          throw Exception('Could not launch Google Sign In URL: $e');
        }
      });
      _api = drive.DriveApi(authClient);
    } catch (e) {
      throw StorageException('Failed to connect to Google Drive: $e');
    }
  }

  static bool _isConfiguredValue(String value) {
    if (value.isEmpty) return false;
    final normalized = value.toUpperCase();
    return !normalized.startsWith('YOUR_') &&
        !normalized.contains('PLACEHOLDER') &&
        !normalized.contains('TODO');
  }

  /// Uses an explicitly supplied value when it is non-blank; otherwise keeps
  /// the application's configured OAuth value. This prevents an empty value
  /// saved by the settings screen from disabling Google Drive.
  ///
  /// Placeholder values intentionally remain explicit: a placeholder client
  /// ID must still show the configuration error instead of silently masking a
  /// user setup mistake with the fallback value.
  static String resolveCredential({
    required String? override,
    required String fallback,
  }) {
    final trimmedOverride = override?.trim();
    return trimmedOverride == null || trimmedOverride.isEmpty
        ? fallback.trim()
        : trimmedOverride;
  }

  @override
  Future<void> disconnect() async {
    _api = null;
  }

  String _resolveId(String path) {
    if (path == '/' || path.isEmpty) return 'root';
    if (path.contains('/')) return path.split('/').last;
    return path;
  }

  _GoogleDriveDestination _destinationFor(String path) {
    final normalized = normalizePath(path);
    final parts = normalized
        .split('/')
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.length >= 2) {
      return _GoogleDriveDestination(
        parentId: parts.sublist(0, parts.length - 1).join('/'),
        name: parts.last,
      );
    }
    return _GoogleDriveDestination(parentId: 'root', name: normalized);
  }

  String _escapeQueryValue(String value) => value.replaceAll("'", r"\'");

  Future<drive.File?> _findChildByName(String parentId, String name) async {
    final fileList = await _guardApiCall(
      () => _api!.files.list(
        q:
            "'${_escapeQueryValue(parentId)}' in parents and "
            "name = '${_escapeQueryValue(name)}' and trashed = false",
        $fields: 'files(id, name, mimeType, size, modifiedTime)',
        pageSize: 1,
      ),
    );
    final files = fileList.files ?? <drive.File>[];
    return files.isEmpty ? null : files.first;
  }

  @override
  Future<List<FileEntry>> list(String path, [ListOptions? options]) async {
    _checkConnection();
    final parentId = _resolveId(path);

    // Drive returns at most 100 children per page; without following
    // nextPageToken large folders were silently truncated.
    final allFiles = await listAllChildren(parentId);

    final items = <FileEntry>[];
    for (final f in allFiles) {
      final isDir = f.mimeType == 'application/vnd.google-apps.folder';
      items.add(
        FileEntry(
          name: f.name ?? 'unknown',
          path: f.id ?? '',
          isDirectory: isDir,
          size: f.size != null ? int.tryParse(f.size!) ?? 0 : 0,
          modified: f.modifiedTime ?? DateTime.now(),
          permissions: '',
        ),
      );
    }
    return items;
  }

  /// Pages through every child of [parentId] following Drive's
  /// `nextPageToken`; a single `files.list` call only returns the first
  /// page (~100 items) and would lose entries in large folders.
  @visibleForTesting
  Future<List<drive.File>> listAllChildren(String parentId) async {
    String? pageToken;
    return collectAllPages<drive.File>((_) async {
      final fileList = await _guardApiCall(
        () => _api!.files.list(
          q: "'$parentId' in parents and trashed = false",
          $fields: 'nextPageToken, files(id, name, mimeType, size, modifiedTime)',
          pageSize: 1000,
          pageToken: pageToken,
        ),
      );
      pageToken = fileList.nextPageToken;
      return PagedResult(
        items: fileList.files ?? <drive.File>[],
        hasMore: (pageToken?.isNotEmpty) ?? false,
      );
    });
  }

  /// Wraps raw Google API/transport failures in the standard
  /// [StorageException] model so callers never see [drive.DetailedApiRequestError].
  @visibleForTesting
  static Future<T> guardApiCall<T>(Future<T> Function() call) async {
    try {
      return await call();
    } catch (e) {
      throw guardApiCallError(e);
    }
  }

  Future<T> _guardApiCall<T>(Future<T> Function() call) => guardApiCall(call);

  /// Maps any raw Google error to the standard [StorageException]; never
  /// returns the raw error. Also used by stream catches for the UI message.
  @visibleForTesting
  static StorageException guardApiCallError(Object error) {
    if (error is StorageException) return error;
    if (error is drive.DetailedApiRequestError) {
      return StorageException(
        error.message ?? 'Google Drive API error',
        code: switch (error.status) {
          404 => StorageException.notFound,
          403 => StorageException.accessDenied,
          401 => StorageException.authenticationFailed,
          _ => StorageException.networkError,
        },
        cause: error,
      );
    }
    if (error is TimeoutException) {
      return StorageException(
        'Google Drive request timed out',
        code: StorageException.timeout,
        cause: error,
      );
    }
    return StorageException(
      'Google Drive request failed: $error',
      code: StorageException.networkError,
      cause: error,
    );
  }

  /// User-facing failure text for progress streams: the raw API/transport
  /// error stays in [StorageException.cause] and never reaches the UI.
  static String _safeFailureMessage(Object error) =>
      guardApiCallError(error).message;

  @override
  Future<FileEntry> stat(String path) async {
    _checkConnection();
    if (path.contains('/')) {
      final destination = _destinationFor(path);
      final found = await _findChildByName(
        destination.parentId,
        destination.name,
      );
      if (found == null) {
        throw StorageException(
          'Not found',
          code: StorageException.notFound,
          path: path,
        );
      }
      final isDir = found.mimeType == 'application/vnd.google-apps.folder';
      return FileEntry(
        name: found.name ?? destination.name,
        path: path,
        isDirectory: isDir,
        size: found.size != null ? int.tryParse(found.size!) ?? 0 : 0,
        modified: found.modifiedTime ?? DateTime.now(),
        permissions: '',
      );
    }
    final id = _resolveId(path);
    if (id == 'root') {
      return FileEntry(
        name: 'root',
        path: 'root',
        isDirectory: true,
        size: 0,
        modified: DateTime.now(),
        permissions: '',
      );
    }
    final f = await _guardApiCall(
      () => _api!.files.get(id, $fields: 'id, name, mimeType, size, modifiedTime'),
    ) as drive.File;
    final isDir = f.mimeType == 'application/vnd.google-apps.folder';
    return FileEntry(
      name: f.name ?? 'unknown',
      path: f.id ?? '',
      isDirectory: isDir,
      size: f.size != null ? int.tryParse(f.size!) ?? 0 : 0,
      modified: f.modifiedTime ?? DateTime.now(),
      permissions: '',
    );
  }

  @override
  Stream<TransferProgress> read(
    String path, {
    CancelToken? cancelToken,
  }) async* {
    _checkConnection();
    final id = _resolveId(path);

    yield TransferProgress(
      operation: TransferOperation.read,
      state: TransferState.inProgress,
    );

    try {
      final media =
          await _api!.files.get(
                id,
                downloadOptions: drive.DownloadOptions.fullMedia,
              )
              as drive.Media;
      final totalBytes = media.length ?? 0;
      var bytesTransferred = 0;

      await for (final chunk in media.stream) {
        if (cancelToken?.isCancelled ?? false) {
          yield TransferProgress(
            operation: TransferOperation.read,
            state: TransferState.cancelled,
          );
          return;
        }
        bytesTransferred += chunk.length;
        yield TransferProgress(
          operation: TransferOperation.read,
          state: TransferState.inProgress,
          bytesTransferred: bytesTransferred,
          totalBytes: totalBytes,
        );
      }

      yield TransferProgress(
        operation: TransferOperation.read,
        state: TransferState.completed,
        bytesTransferred: bytesTransferred,
        totalBytes: totalBytes,
      );
    } catch (e) {
      yield TransferProgress(
        operation: TransferOperation.read,
        state: TransferState.failed,
        error: _safeFailureMessage(e),
      );
    }
  }

  @override
  Stream<TransferProgress> write(
    String path,
    Stream<List<int>> data, {
    CancelToken? cancelToken,
  }) async* {
    _checkConnection();
    final bytes = <int>[];
    try {
      await for (final chunk in data) {
        if (cancelToken?.isCancelled ?? false) {
          yield TransferProgress(
            operation: TransferOperation.write,
            state: TransferState.cancelled,
            bytesTransferred: bytes.length,
          );
          return;
        }
        bytes.addAll(chunk);
        yield TransferProgress(
          operation: TransferOperation.write,
          state: TransferState.inProgress,
          bytesTransferred: bytes.length,
        );
      }

      final destination = _destinationFor(path);
      final metadata = drive.File()
        ..name = destination.name
        ..parents = [destination.parentId];
      final media = drive.Media(Stream<List<int>>.value(bytes), bytes.length);
      final existing = await _findChildByName(
        destination.parentId,
        destination.name,
      );
      if (existing?.id == null) {
        await _guardApiCall(
          () => _api!.files.create(
            metadata,
            uploadMedia: media,
            // Resumable protocol: single-shot multipart uploads fail beyond
            // ~5 MB, which surfaced as "arada hata" on bigger files.
            uploadOptions: drive.UploadOptions.resumable,
            $fields: 'id, name, size, modifiedTime',
          ),
        );
      } else {
        await _guardApiCall(
          () => _api!.files.update(
            drive.File()..name = destination.name,
            existing!.id!,
            uploadMedia: media,
            uploadOptions: drive.UploadOptions.resumable,
            $fields: 'id, name, size, modifiedTime',
          ),
        );
      }
      yield TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.completed,
        bytesTransferred: bytes.length,
        totalBytes: bytes.length,
      );
    } catch (e) {
      yield TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.failed,
        error: _safeFailureMessage(e),
        totalBytes: bytes.length,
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
    _checkConnection();

    try {
      final sourceEntry = await stat(sourcePath);
      final totalBytes = sourceEntry.size;
      var bytesTransferred = 0;

      if (sourceEntry.isDirectory) {
        yield* _copyDirectory(
          sourcePath,
          destProvider,
          destPath,
          options,
          cancelToken,
        );
      } else {
        // If same provider, use native Google Drive copy
        if (destProvider is GoogleDriveProvider &&
            destProvider.profile.id == profile.id) {
          yield TransferProgress(
            operation: TransferOperation.copy,
            state: TransferState.inProgress,
            bytesTransferred: 0,
            totalBytes: totalBytes,
          );

          final file = drive.File();
          final parentId = destProvider._resolveId(
            destProvider.dirname(destPath),
          );
          file.parents = [parentId];
          file.name = destProvider.basename(destPath);

          await _api!.files.copy(file, sourcePath);

          yield TransferProgress(
            operation: TransferOperation.copy,
            state: TransferState.completed,
            bytesTransferred: totalBytes,
            totalBytes: totalBytes,
          );
          return;
        }

        // Cross-provider copy:
        final id = _resolveId(sourcePath);
        final media =
            await _api!.files.get(
                  id,
                  downloadOptions: drive.DownloadOptions.fullMedia,
                )
                as drive.Media;

        final controller = StreamController<List<int>>();

        media.stream.listen(
          (chunk) {
            bytesTransferred += chunk.length;
            controller.add(chunk);
          },
          onDone: () => controller.close(),
          onError: (Object e) => controller.addError(e),
          cancelOnError: true,
        );

        await for (final progress in destProvider.write(
          destPath,
          controller.stream,
          cancelToken: cancelToken,
        )) {
          if (progress.state == TransferState.inProgress) {
            yield progress.copyWith(
              operation: TransferOperation.copy,
              bytesTransferred: bytesTransferred,
              totalBytes: totalBytes,
            );
          } else {
            yield progress.copyWith(operation: TransferOperation.copy);
          }
        }
      }
    } catch (e) {
      yield TransferProgress(
        operation: TransferOperation.copy,
        state: TransferState.failed,
        error: _safeFailureMessage(e),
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
    var filesTransferred = 0;
    final totalFiles = entries.length;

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

      final srcEntry = entry.path;
      final destEntry = destProvider.joinPath(destPath, entry.name);

      if (entry.isDirectory) {
        yield* _copyDirectory(
          srcEntry,
          destProvider,
          destEntry,
          options,
          cancelToken,
        );
      } else {
        yield* copy(
          srcEntry,
          destProvider,
          destEntry,
          options: options,
          cancelToken: cancelToken,
        );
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
  Future<void> delete(String path) async {
    _checkConnection();
    final id = _resolveId(path);
    await _guardApiCall(() => _api!.files.delete(id));
  }

  @override
  Future<void> rename(String oldPath, String newName) async {
    _checkConnection();
    final id = _resolveId(oldPath);
    final file = drive.File()..name = newName;
    await _guardApiCall(() => _api!.files.update(file, id));
  }

  @override
  Future<void> move(String sourcePath, String destPath) async {
    _checkConnection();
    final destination = _destinationFor(destPath);
    final sourceId = _resolveId(sourcePath);
    final source = await _guardApiCall(
      () => _api!.files.get(sourceId, $fields: 'parents'),
    ) as drive.File;
    final previousParents = source.parents?.join(',');
    await _guardApiCall(
      () => _api!.files.update(
        drive.File()..name = destination.name,
        sourceId,
        addParents: destination.parentId,
        removeParents: previousParents,
        $fields: 'id, parents',
      ),
    );
  }

  @override
  Future<void> mkdir(String path) async {
    _checkConnection();
    final destination = _destinationFor(path);
    final folder = drive.File()
      ..name = destination.name
      ..parents = [destination.parentId]
      ..mimeType = 'application/vnd.google-apps.folder';
    await _guardApiCall(() => _api!.files.create(folder, $fields: 'id, name'));
  }

  @override
  Future<bool> exists(String path) async {
    try {
      await stat(path);
      return true;
    } catch (e) {
      return false;
    }
  }

  @override
  Future<DiskSpaceInfo?> getDiskSpaceInfo(String path) async => null;

  @override
  Future<String> get homePath async => 'root';

  @override
  String normalizePath(String path) => path;

  @override
  String joinPath(String parent, String child) {
    final cleanParent = normalizePath(parent);
    final cleanChild = child.replaceAll('\\', '/');
    if (cleanParent.isEmpty || cleanParent == '/') return cleanChild;
    return '$cleanParent/$cleanChild';
  }

  @override
  String basename(String path) {
    final parts = normalizePath(path).split('/');
    return parts.isEmpty ? path : parts.last;
  }

  @override
  String dirname(String path) {
    final parts = normalizePath(
      path,
    ).split('/').where((part) => part.isNotEmpty).toList();
    if (parts.length <= 1) return 'root';
    return parts.sublist(0, parts.length - 1).join('/');
  }

  @override
  Future<List<FileEntry>> search(
    String path,
    String query, {
    bool recursive = false,
  }) async {
    _checkConnection();
    final gQuery = "name contains '$query' and trashed = false";

    // Same pagination rule as listAllChildren: search results can span
    // multiple pages and the first page alone is incomplete.
    String? searchPageToken;
    final allResults = await collectAllPages<drive.File>((_) async {
      final page = await _guardApiCall(
        () => _api!.files.list(
          q: gQuery,
          $fields: 'nextPageToken, files(id, name, mimeType, size, modifiedTime)',
          pageSize: 1000,
          pageToken: searchPageToken,
        ),
      );
      searchPageToken = page.nextPageToken;
      return PagedResult(
        items: page.files ?? <drive.File>[],
        hasMore: (searchPageToken?.isNotEmpty) ?? false,
      );
    });

    final items = <FileEntry>[];
    for (final f in allResults) {
      final isDir = f.mimeType == 'application/vnd.google-apps.folder';
      items.add(
        FileEntry(
          name: f.name ?? 'unknown',
          path: f.id ?? '',
          isDirectory: isDir,
          size: f.size != null ? int.tryParse(f.size!) ?? 0 : 0,
          modified: f.modifiedTime ?? DateTime.now(),
          permissions: '',
        ),
      );
    }
    return items;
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
      case ProviderCapability.search:
        return true;
      case ProviderCapability.streaming:
      case ProviderCapability.symlinks:
      case ProviderCapability.permissions:
      case ProviderCapability.freeSpace:
        return false;
    }
  }

  void _checkConnection() {
    if (!isConnected) {
      throw StorageException('Not connected to Google Drive');
    }
  }
}

class _GoogleDriveDestination {
  const _GoogleDriveDestination({required this.parentId, required this.name});

  final String parentId;
  final String name;
}
