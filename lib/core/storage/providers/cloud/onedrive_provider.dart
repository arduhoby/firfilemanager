import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:oauth2/oauth2.dart' as oauth2;
import 'package:path/path.dart' as p;
import '../../../../env.dart';
import 'paged_fetch.dart';
import '../../oauth_browser_flow.dart';

import '../../models/connection_profile.dart';
import '../../models/file_entry.dart';
import '../../models/transfer_progress.dart';
import '../../storage_provider.dart';

class OneDriveProvider implements StorageProvider {

  @override
  final ConnectionProfile profile;
  final String? clientId;
  final OneDriveAuthorizer _authorize;

  oauth2.Client? _client;

  OneDriveProvider(
    this.profile, {
    this.clientId,
    OneDriveAuthorizer? authorize,
  }) : _authorize = authorize ?? _defaultAuthorize;

  @override
  Future<void> connect() async {
    if (_client != null) return;

    final normalizedClientId = resolveClientId(
      override: clientId,
      fallback: Env.oneDriveClientId,
    );
    if (!_isValidEntraApplicationId(normalizedClientId)) {
      throw StorageException(
        'OneDrive uygulama yapılandırması eksik veya geçersiz. Lütfen uygulamayı güncelleyip tekrar deneyin.',
        code: StorageException.authenticationFailed,
      );
    }
    final authorizationEndpoint = Uri.parse(
      'https://login.microsoftonline.com/common/oauth2/v2.0/authorize',
    );
    final tokenEndpoint = Uri.parse(
      'https://login.microsoftonline.com/common/oauth2/v2.0/token',
    );

    try {
      final grant = createAuthorizationGrant(
        clientId: normalizedClientId,
        authorizationEndpoint: authorizationEndpoint,
        tokenEndpoint: tokenEndpoint,
      );

      _client = await _authorize(
        grant: grant,
        scopes: const ['Files.ReadWrite.All', 'offline_access'],
      );
    } on StorageException {
      rethrow;
    } on oauth2.AuthorizationException catch (error) {
      throw StorageException(
        _authorizationFailureMessage(error),
        code: StorageException.authenticationFailed,
      );
    } catch (_) {
      // OAuth/token exceptions can include provider response details. Keep them
      // out of the user-facing error so neither client secrets nor token data
      // is exposed.
      throw StorageException(
        'OneDrive bağlantısı kurulamadı. Tarayıcıdaki Microsoft onayını ve Azure uygulama ayarlarınızı kontrol edip tekrar deneyin.',
        code: StorageException.authenticationFailed,
      );
    }
  }

  /// Creates the Microsoft Entra authorization-code grant.
  ///
  /// OneDrive desktop applications are public OAuth clients: they must not
  /// possess or send a client secret. PKCE remains enabled by oauth2.
  static oauth2.AuthorizationCodeGrant createAuthorizationGrant({
    required String clientId,
    required Uri authorizationEndpoint,
    required Uri tokenEndpoint,
    http.Client? httpClient,
  }) => oauth2.AuthorizationCodeGrant(
    clientId,
    authorizationEndpoint,
    tokenEndpoint,
    secret: null,
    basicAuth: false,
    httpClient: httpClient,
  );

  static Future<oauth2.Client> _defaultAuthorize({
    required oauth2.AuthorizationCodeGrant grant,
    required List<String> scopes,
  }) => OAuthBrowserFlow.authorize(grant: grant, scopes: scopes);

  static String _authorizationFailureMessage(oauth2.AuthorizationException e) {
    final identifier = _safeOAuthText(e.error);
    final description = _safeOAuthText(e.description);
    final detail = description.isEmpty
        ? identifier
        : '$identifier: $description';
    return 'OneDrive yetkilendirmesi başarısız oldu ($detail). Azure uygulama izinlerini ve hesabınızı kontrol edip tekrar deneyin.';
  }

  static String _safeOAuthText(String? value) {
    if (value == null || value.trim().isEmpty) return 'bilinmeyen_hata';
    var result = value.replaceAll(RegExp(r'[\r\n\t]+'), ' ').trim();
    // OAuth provider errors must never turn into a route for credentials,
    // authorization codes, or tokens to reach the UI.
    result = result.replaceAll(
      RegExp(
        r'\b(?:client_secret|secret|access_token|refresh_token|id_token|authorization_code|code|token)\b\s*[:=]\s*[^\s,;&]+',
        caseSensitive: false,
      ),
      '[gizlendi]',
    );
    return result.length > 240 ? '${result.substring(0, 240)}…' : result;
  }

  static bool _isValidEntraApplicationId(String value) => RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  ).hasMatch(value);

  /// Uses an internal, non-blank override when one is supplied; end users
  /// otherwise always use Fir File Manager's shared public-client ID.
  ///
  /// An explicit placeholder is kept so a build/configuration mistake is not
  /// silently hidden by the bundled identifier.
  @visibleForTesting
  static String resolveClientId({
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
    _client?.close();
    _client = null;
  }

  @override
  bool get isConnected => _client != null;

  /// Builds a Microsoft Graph URI for a drive item or one of its relations.
  ///
  /// Graph's path addressing is subtly different for an item and an item
  /// relation: an item is `/drive/root:/folder`, whereas its children are
  /// `/drive/root:/folder:/children`.  Keeping that syntax in one place
  /// prevents nested operations from accidentally omitting the closing colon.
  @visibleForTesting
  static Uri graphUriForPath(String path, {String? relationship}) {
    final segments = path
        .replaceAll(r'\', '/')
        .split('/')
        .where((segment) => segment.isNotEmpty && segment != '.')
        .map(Uri.encodeComponent)
        .toList(growable: false);

    final itemPath = segments.isEmpty
        ? '/drive/root'
        : '/drive/root:/${segments.join('/')}';
    final graphPath = relationship == null
        ? itemPath
        : segments.isEmpty
        ? '$itemPath/$relationship'
        : '$itemPath:/$relationship';
    return Uri.parse('https://graph.microsoft.com/v1.0/me$graphPath');
  }

  static String _graphReferencePath(String path) {
    final uri = graphUriForPath(path);
    return uri.path.replaceFirst('/v1.0/me', '');
  }

  /// Maps a Microsoft Graph HTTP failure to the standard [StorageException]
  /// model. The raw response body is kept only as [StorageException.cause]
  /// so users never see raw Graph JSON, while diagnostics keep the detail.
  @visibleForTesting
  static StorageException graphError(
    int statusCode,
    String body,
    String action,
  ) {
    return StorageException(
      'OneDrive $action failed ($statusCode).',
      code: switch (statusCode) {
        401 => StorageException.authenticationFailed,
        403 => StorageException.accessDenied,
        404 => StorageException.notFound,
        _ => StorageException.networkError,
      },
      cause: body,
    );
  }

  /// Fetches one Graph collection page after another following
  /// `@odata.nextLink`; a single GET returns only the first page (~200
  /// children) and large folders would be silently truncated.
  Future<List<dynamic>> _fetchGraphCollectionPages(
    Uri firstUri,
    String action,
  ) async {
    Uri? nextUri = firstUri;
    return collectAllPages<dynamic>((_) async {
      final response = await _client!.get(nextUri!);
      if (response.statusCode != 200) {
        debugPrint(
          'OneDrive $action status=${response.statusCode} body=${response.body}',
        );
        throw graphError(response.statusCode, response.body, action);
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final nextLink = data['@odata.nextLink'];
      nextUri = nextLink is String && nextLink.isNotEmpty
          ? Uri.parse(nextLink)
          : null;
      return PagedResult(
        items: data['value'] as List<dynamic>,
        hasMore: nextUri != null,
      );
    });
  }

  @override
  Future<List<FileEntry>> list(String path, [ListOptions? options]) async {
    if (!isConnected) throw Exception('Not connected to OneDrive');

    final uri = graphUriForPath(path, relationship: 'children');
    debugPrint('OneDrive list URI: $uri');
    final items = await _fetchGraphCollectionPages(uri, 'list');

    return items.map((e) {
      final item = e as Map<String, dynamic>;
      final isDir = item.containsKey('folder');
      return FileEntry(
        name: item['name'] as String,
        path: p.join(path, item['name'] as String).replaceAll(r'\', '/'),
        isDirectory: isDir,
        size: item['size'] as int? ?? 0,
        modified: DateTime.parse(item['lastModifiedDateTime'] as String),
        permissions: '',
      );
    }).toList();
  }

  @override
  Future<void> delete(String path) async {
    if (!isConnected) throw Exception('Not connected to OneDrive');

    final response = await _client!.delete(graphUriForPath(path));

    if (response.statusCode != 204) {
      throw graphError(response.statusCode, response.body, 'delete');
    }
  }

  @override
  Future<void> rename(String oldPath, String newName) async {
    if (!isConnected) throw Exception('Not connected to OneDrive');

    final response = await _client!.patch(
      graphUriForPath(oldPath),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'name': newName}),
    );

    if (response.statusCode != 200) {
      throw graphError(response.statusCode, response.body, 'rename');
    }
  }

  Future<void> makeDirectory(String path) async {
    if (!isConnected) throw Exception('Not connected to OneDrive');

    final parent = p.dirname(path);
    final name = p.basename(path);
    final response = await _client!.post(
      graphUriForPath(parent, relationship: 'children'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'name': name,
        'folder': {},
        '@microsoft.graph.conflictBehavior': 'rename',
      }),
    );

    if (response.statusCode != 201) {
      throw graphError(response.statusCode, response.body, 'create folder');
    }
  }

  @override
  Future<FileEntry> stat(String path) async {
    if (!isConnected) throw Exception('Not connected to OneDrive');

    final response = await _client!.get(graphUriForPath(path));

    if (response.statusCode != 200) {
      throw graphError(response.statusCode, response.body, 'stat');
    }

    final e = jsonDecode(response.body);
    final isDir = (e as Map).containsKey('folder');
    return FileEntry(
      name: e['name'] as String,
      path: path,
      isDirectory: isDir,
      size: e['size'] as int? ?? 0,
      modified: DateTime.parse(e['lastModifiedDateTime'] as String),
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
    if (!isConnected) throw Exception('Not connected to OneDrive');
    try {
      final response = await _client!.get(
        graphUriForPath(path, relationship: 'content'),
      );
      if (response.statusCode != 200) {
        debugPrint(
          'OneDrive download failed: status=${response.statusCode}, '
          'path=$path, body=${response.body}',
        );
        throw graphError(response.statusCode, response.body, 'download');
      }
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
        bytesTransferred: response.bodyBytes.length,
        totalBytes: response.bodyBytes.length,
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
    if (!isConnected) throw Exception('Not connected to OneDrive');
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
      final response = await _client!.put(
        graphUriForPath(path, relationship: 'content'),
        headers: {'Content-Type': 'application/octet-stream'},
        body: bytes,
      );
      if (response.statusCode != 200 && response.statusCode != 201) {
        debugPrint(
          'OneDrive upload failed: status=${response.statusCode}, '
          'path=$path, bytes=${bytes.length}, body=${response.body}',
        );
        throw graphError(response.statusCode, response.body, 'upload');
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
    if (!isConnected) throw Exception('Not connected to OneDrive');
    try {
      if (destProvider is OneDriveProvider &&
          destProvider.profile.id == profile.id) {
        final source = await stat(sourcePath);
        final parentPath = p.dirname(destPath);
        final response = await _client!.post(
          graphUriForPath(sourcePath, relationship: 'copy'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'parentReference': {
              'path': _graphReferencePath(parentPath == '.' ? '/' : parentPath),
            },
            'name': p.basename(destPath),
          }),
        );
        if (response.statusCode != 202) {
          debugPrint(
            'OneDrive copy failed: status=${response.statusCode}, '
            'source=$sourcePath, destination=$destPath, body=${response.body}',
          );
          throw graphError(response.statusCode, response.body, 'copy');
        }
        yield TransferProgress(
          operation: TransferOperation.copy,
          state: TransferState.completed,
          bytesTransferred: source.size,
          totalBytes: source.size,
        );
        return;
      }

      final response = await _client!.get(
        graphUriForPath(sourcePath, relationship: 'content'),
      );
      if (response.statusCode != 200) {
        throw graphError(response.statusCode, response.body, 'download');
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

  /// UI-safe failure text for progress streams; Graph detail stays in
  /// [StorageException.cause] and debug logs only.
  static String _safeErrorMessage(Object error) =>
      error is StorageException ? error.message : 'OneDrive request failed.';

  @override
  Future<List<FileEntry>> search(
    String path,
    String query, {
    bool recursive = false,
  }) async {
    if (!isConnected) throw Exception('Not connected to OneDrive');

    // Microsoft Graph search API (paged like any collection)
    final searchUri = Uri.parse(
      'https://graph.microsoft.com/v1.0/me/drive/root/search(q=\'$query\')',
    );
    final items = await _fetchGraphCollectionPages(searchUri, 'search');

    return items.map((e) {
      final item = e as Map<String, dynamic>;
      final isDir = item.containsKey('folder');
      // Constructing full path is tricky in search results without parsing parentReference
      // We will use name for now, and try to extract path if available.
      final parentReference = item['parentReference'] as Map<String, dynamic>?;
      final parentPath = parentReference?['path']?.toString() ?? '';
      final decodedPath = Uri.decodeFull(
        parentPath.replaceFirst('/drive/root:', ''),
      );
      return FileEntry(
        name: item['name'] as String,
        path: p.join(decodedPath, item['name'] as String).replaceAll(r'\', '/'),
        isDirectory: isDir,
        size: item['size'] as int? ?? 0,
        modified: DateTime.parse(item['lastModifiedDateTime'] as String),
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
    if (!isConnected) throw Exception('Not connected to OneDrive');
    final parentPath = p.dirname(destPath);
    final response = await _client!.patch(
      graphUriForPath(sourcePath),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'parentReference': {
          'path': _graphReferencePath(parentPath == '.' ? '/' : parentPath),
        },
        'name': p.basename(destPath),
      }),
    );
    if (response.statusCode != 200) {
      throw graphError(response.statusCode, response.body, 'move');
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

typedef OneDriveAuthorizer =
    Future<oauth2.Client> Function({
      required oauth2.AuthorizationCodeGrant grant,
    required List<String> scopes,
  });
