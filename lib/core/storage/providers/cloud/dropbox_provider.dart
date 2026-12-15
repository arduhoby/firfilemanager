import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:oauth2/oauth2.dart' as oauth2;
import 'package:path/path.dart' as p;
import 'paged_fetch.dart';
import '../../oauth_browser_flow.dart';

import '../../models/connection_profile.dart';
import '../../models/file_entry.dart';
import '../../models/transfer_progress.dart';
import '../../storage_provider.dart';

class DropboxProvider implements StorageProvider {

  @override
  final ConnectionProfile profile;
  final String? clientId;
  final String? clientSecret;

  oauth2.Client? _client;
  bool _isConnected = false;

  DropboxProvider(this.profile, {this.clientId, this.clientSecret});

  @override
  Future<void> connect() async {
    if (_isConnected) return;

    if (clientId == null || clientId!.isEmpty) {
      throw Exception(
        'Missing Client ID. Please configure API Keys in Settings.',
      );
    }

    // 1. Generate auth URL
    final authorizationEndpoint = Uri.parse(
      'https://www.dropbox.com/oauth2/authorize',
    );
    final tokenEndpoint = Uri.parse('https://api.dropboxapi.com/oauth2/token');

    final grant = oauth2.AuthorizationCodeGrant(
      clientId!,
      authorizationEndpoint,
      tokenEndpoint,
      secret: clientSecret,
    );

    _client = await OAuthBrowserFlow.authorize(grant: grant);
    _isConnected = true;
  }

  @override
  Future<void> disconnect() async {
    _client?.close();
    _client = null;
  }

  @override
  bool get isConnected => _client != null;

  /// Maps a Dropbox HTTP failure to the standard [StorageException] model.
  /// The raw body stays in [StorageException.cause]; users get a short code.
  @visibleForTesting
  static StorageException dropboxError(
    int statusCode,
    String body,
    String action,
  ) {
    final code = switch (statusCode) {
      401 => StorageException.authenticationFailed,
      403 => StorageException.accessDenied,
      409 => body.contains('notFound') || body.contains('not_found')
          ? StorageException.notFound
          : StorageException.alreadyExists,
      _ => StorageException.networkError,
    };
    return StorageException(
      'Dropbox $action failed ($statusCode).',
      code: code,
      cause: body,
    );
  }

  /// UI-safe failure text for progress streams.
  static String _safeErrorMessage(Object error) =>
      error is StorageException ? error.message : 'Dropbox request failed.';

  @override
  Future<List<FileEntry>> list(String path, [ListOptions? options]) async {
    if (!isConnected) throw Exception('Not connected to Dropbox');

    // Ensure path format: "" for root, "/folder" for others
    final dPath = (path == '/' || path == '')
        ? ''
        : (path.startsWith('/') ? path : '/$path');

    // list_folder returns max 1000 entries per page; without following the
    // cursor, big folders were silently truncated (missing copies).
    String? cursor;
    final allEntries = await collectAllPages<dynamic>((_) async {
      final response = await _client!.post(
        cursor == null
            ? Uri.parse('https://api.dropboxapi.com/2/files/list_folder')
            : Uri.parse(
                'https://api.dropboxapi.com/2/files/list_folder/continue',
              ),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(
          cursor == null
              ? {
                  'path': dPath,
                  'recursive': false,
                  'include_media_info': false,
                  'include_deleted': false,
                }
              : {'cursor': cursor},
        ),
      );
      if (response.statusCode != 200) {
        throw dropboxError(response.statusCode, response.body, 'list');
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final hasMore = data['has_more'] == true;
      cursor = data['cursor'] as String?;
      return PagedResult(
        items: data['entries'] as List<dynamic>,
        hasMore: hasMore && (cursor?.isNotEmpty ?? false),
      );
    });

    return allEntries.map((e) {
      final item = e as Map<String, dynamic>;
      final isDir = item['.tag'] == 'folder';
      return FileEntry(
        name: item['name'] as String,
        path: item['path_display'] as String,
        isDirectory: isDir,
        size: isDir ? 0 : (item['size'] as int? ?? 0),
        modified: isDir
            ? DateTime.now()
            : DateTime.parse(item['client_modified'] as String),
        permissions: '',
      );
    }).toList();
  }

  @override
  Future<void> delete(String path) async {
    if (!isConnected) throw Exception('Not connected to Dropbox');

    final response = await _client!.post(
      Uri.parse('https://api.dropboxapi.com/2/files/delete_v2'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'path': path}),
    );

    if (response.statusCode != 200) {
      throw dropboxError(response.statusCode, response.body, 'delete');
    }
  }

  @override
  Future<void> rename(String oldPath, String newName) async {
    if (!isConnected) throw Exception('Not connected to Dropbox');

    final newPath = p.join(p.dirname(oldPath), newName).replaceAll(r'\', '/');

    final response = await _client!.post(
      Uri.parse('https://api.dropboxapi.com/2/files/move_v2'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'from_path': oldPath, 'to_path': newPath}),
    );

    if (response.statusCode != 200) {
      throw dropboxError(response.statusCode, response.body, 'rename');
    }
  }

  Future<void> makeDirectory(String path) async {
    if (!isConnected) throw Exception('Not connected to Dropbox');

    final response = await _client!.post(
      Uri.parse('https://api.dropboxapi.com/2/files/create_folder_v2'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'path': path}),
    );

    if (response.statusCode != 200) {
      throw dropboxError(response.statusCode, response.body, 'create folder');
    }
  }

  @override
  Future<FileEntry> stat(String path) async {
    if (!isConnected) throw Exception('Not connected to Dropbox');

    final response = await _client!.post(
      Uri.parse('https://api.dropboxapi.com/2/files/get_metadata'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'path': path}),
    );

    if (response.statusCode != 200) {
      throw dropboxError(response.statusCode, response.body, 'stat');
    }

    final e = jsonDecode(response.body) as Map<String, dynamic>;
    final isDir = e['.tag'] == 'folder';
    return FileEntry(
      name: e['name'] as String,
      path: e['path_display'] as String,
      isDirectory: isDir,
      size: isDir ? 0 : (e['size'] as int? ?? 0),
      modified: isDir
          ? DateTime.now()
          : DateTime.parse(e['client_modified'] as String),
      permissions: '',
    );
  }

  @override
  Future<void> mkdir(String path) async {
    await makeDirectory(path);
  }

  @override
  Future<bool> exists(String path) async {
    try {
      await stat(path);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  String basename(String path) => p.basename(path);

  @override
  String dirname(String path) => p.dirname(path);

  @override
  Stream<TransferProgress> read(
    String path, {
    CancelToken? cancelToken,
  }) async* {
    if (!isConnected) throw Exception('Not connected to Dropbox');
    try {
      final response = await _client!.post(
        Uri.parse('https://content.dropboxapi.com/2/files/download'),
        headers: {
          'Dropbox-API-Arg': jsonEncode({'path': path}),
        },
      );
      if (response.statusCode != 200) {
        throw dropboxError(response.statusCode, response.body, 'download');
      }
      final bytes = response.bodyBytes;
      if (cancelToken?.isCancelled ?? false) {
        yield TransferProgress(
          operation: TransferOperation.read,
          state: TransferState.cancelled,
        );
        return;
      }
      yield TransferProgress(
        operation: TransferOperation.read,
        state: TransferState.completed,
        bytesTransferred: bytes.length,
        totalBytes: bytes.length,
      );
    } catch (e) {
      yield TransferProgress(
        operation: TransferOperation.read,
        state: TransferState.failed,
        error: _safeErrorMessage(e),
      );
    }
  }

  @override
  Stream<TransferProgress> write(
    String path,
    Stream<List<int>> data, {
    CancelToken? cancelToken,
  }) async* {
    if (!isConnected) throw Exception('Not connected to Dropbox');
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

      final response = await _client!.post(
        Uri.parse('https://content.dropboxapi.com/2/files/upload'),
        headers: {
          'Content-Type': 'application/octet-stream',
          'Dropbox-API-Arg': jsonEncode({
            'path': path.startsWith('/') ? path : '/$path',
            'mode': 'overwrite',
            'autorename': false,
            'mute': false,
            'strict_conflict': false,
          }),
        },
        body: bytes,
      );
      if (response.statusCode != 200) {
        throw dropboxError(response.statusCode, response.body, 'upload');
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
        error: _safeErrorMessage(e),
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
    if (!isConnected) throw Exception('Not connected to Dropbox');
    try {
      if (destProvider is DropboxProvider &&
          destProvider.profile.id == profile.id) {
        final response = await _client!.post(
          Uri.parse('https://api.dropboxapi.com/2/files/copy_v2'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'from_path': sourcePath,
            'to_path': destPath.startsWith('/') ? destPath : '/$destPath',
            'allow_shared_folder': true,
            'autorename': false,
            'allow_ownership_transfer': false,
          }),
        );
        if (response.statusCode != 200) {
          throw dropboxError(response.statusCode, response.body, 'copy');
        }
        final entry = await stat(sourcePath);
        yield TransferProgress(
          operation: TransferOperation.copy,
          state: TransferState.completed,
          bytesTransferred: entry.size,
          totalBytes: entry.size,
        );
        return;
      }

      final response = await _client!.post(
        Uri.parse('https://content.dropboxapi.com/2/files/download'),
        headers: {
          'Dropbox-API-Arg': jsonEncode({'path': sourcePath}),
        },
      );
      if (response.statusCode != 200) {
        throw dropboxError(response.statusCode, response.body, 'download');
      }
      await for (final progress in destProvider.write(
        destPath,
        Stream<List<int>>.value(response.bodyBytes),
        cancelToken: cancelToken,
      )) {
        yield progress.copyWith(operation: TransferOperation.copy);
      }
    } catch (e) {
      yield TransferProgress(
        operation: TransferOperation.copy,
        state: TransferState.failed,
        error: _safeErrorMessage(e),
      );
    }
  }

  @override
  Future<List<FileEntry>> search(
    String path,
    String query, {
    bool recursive = false,
  }) async {
    if (!isConnected) throw Exception('Not connected to Dropbox');

    final response = await _client!.post(
      Uri.parse('https://api.dropboxapi.com/2/files/search_v2'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'query': query,
        'options': {'path': (path == '/' || path == '') ? '' : path},
      }),
    );

    if (response.statusCode != 200) {
      throw dropboxError(response.statusCode, response.body, 'search');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final matches = data['matches'] as List<dynamic>;

    return matches.map((m) {
      final match = m as Map<String, dynamic>;
      final metadata = match['metadata'] as Map<String, dynamic>;
      final e = metadata['metadata'] as Map<String, dynamic>;
      final isDir = e['.tag'] == 'folder';
      return FileEntry(
        name: e['name'] as String,
        path: e['path_display'] as String,
        isDirectory: isDir,
        size: isDir ? 0 : (e['size'] as int? ?? 0),
        modified: isDir
            ? DateTime.now()
            : DateTime.parse(e['client_modified'] as String),
        permissions: '',
      );
    }).toList();
  }

  @override
  String get displayName => profile.name;

  @override
  Stream<bool> get connectionStateChanges => const Stream.empty();

  @override
  Future<void> move(String sourcePath, String destPath) async {
    if (!isConnected) throw Exception('Not connected to Dropbox');
    final response = await _client!.post(
      Uri.parse('https://api.dropboxapi.com/2/files/move_v2'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'from_path': sourcePath,
        'to_path': destPath.startsWith('/') ? destPath : '/$destPath',
        'autorename': false,
      }),
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to move Dropbox file: ${response.body}');
    }
  }

  @override
  Future<DiskSpaceInfo?> getDiskSpaceInfo(String path) async => null;

  @override
  Future<String> get homePath async => '/';

  @override
  String normalizePath(String path) => path;

  @override
  String joinPath(String parent, String child) =>
      '$parent/$child'.replaceAll('//', '/');

  @override
  bool supports(ProviderCapability capability) {
    return [
      ProviderCapability.list,
      ProviderCapability.read,
      ProviderCapability.write,
      ProviderCapability.delete,
      ProviderCapability.mkdir,
    ].contains(capability);
  }
}
