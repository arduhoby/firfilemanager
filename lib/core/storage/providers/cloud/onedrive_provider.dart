import 'dart:async';
import 'dart:convert';
import 'dart:io';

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

  /// Client for the pre-authenticated upload-session URL. Graph rejects the
  /// OAuth header there, so this is a plain client, one per upload so that
  /// closing it aborts the socket on cancel.
  final http.Client Function() _uploadClientFactory;

  OneDriveProvider(
    this.profile, {
    this.clientId,
    OneDriveAuthorizer? authorize,
    @visibleForTesting http.Client Function()? uploadClientFactory,
  }) : _authorize = authorize ?? _defaultAuthorize,
       _uploadClientFactory = uploadClientFactory ?? http.Client.new;

  /// Files up to this size use one simple PUT; larger ones an upload session.
  @visibleForTesting
  static int simpleUploadLimit = 4 * 1024 * 1024;

  /// Upload-session chunk size; Graph requires a multiple of 320 KiB.
  @visibleForTesting
  static int uploadChunkSize = 32 * 320 * 1024; // 10 MiB

  static const _uploadSliceSize = 64 * 1024;

  /// Named stages of the upload's silent phases, so the UI shows what is
  /// happening instead of a frozen percentage and a stale ETA.
  static const preparingStageLabel = 'OneDrive yüklemesi hazırlanıyor';
  static const finishingStageLabel = 'OneDrive yüklemeyi tamamlıyor';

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
    TransferProgress cancelled(int sent) => TransferProgress(
      operation: TransferOperation.write,
      state: TransferState.cancelled,
      bytesTransferred: sent,
    );
    // Progress counts only bytes handed to the network. Spooling the source
    // to a temporary file (Graph needs the total size up front) is a named
    // stage with no byte progress, so it cannot inflate speed or ETA.
    yield TransferProgress(
      operation: TransferOperation.write,
      state: TransferState.inProgress,
      stage: preparingStageLabel,
      phase: TransferPhase.preparing,
    );
    Directory? spoolDirectory;
    var size = 0;
    try {
      spoolDirectory = await Directory.systemTemp.createTemp('fir-onedrive-');
      final spool = File(p.join(spoolDirectory.path, 'upload'));
      final sink = spool.openWrite();
      try {
        await for (final chunk in data) {
          if (cancelToken?.isCancelled ?? false) break;
          sink.add(chunk);
          size += chunk.length;
        }
      } finally {
        await sink.close();
      }
      if (cancelToken?.isCancelled ?? false) {
        yield cancelled(0);
        return;
      }

      if (size <= simpleUploadLimit) {
        final response = await _client!.put(
          graphUriForPath(path, relationship: 'content'),
          headers: {'Content-Type': 'application/octet-stream'},
          body: await spool.readAsBytes(),
        );
        if (response.statusCode != 200 && response.statusCode != 201) {
          debugPrint(
            'OneDrive upload failed: status=${response.statusCode}, '
            'path=$path, bytes=$size, body=${response.body}',
          );
          throw graphError(response.statusCode, response.body, 'upload');
        }
      } else {
        await for (final progress in _uploadInSession(
          path,
          spool,
          size,
          cancelToken,
        )) {
          yield progress;
          if (progress.state == TransferState.cancelled) return;
        }
      }
      yield TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.completed,
        bytesTransferred: size,
        totalBytes: size,
      );
    } catch (e) {
      yield TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.failed,
        error: _safeErrorMessage(e),
        totalBytes: size,
      );
    } finally {
      if (spoolDirectory != null && await spoolDirectory.exists()) {
        await spoolDirectory.delete(recursive: true);
      }
    }
  }

  /// Sends [spool] through a Graph upload session, [uploadChunkSize] bytes per
  /// request. Yields in-progress and, on cancel, cancelled events; throws a
  /// [StorageException] on failure. The session is deleted unless it
  /// completed, so a failed upload leaves nothing behind on OneDrive.
  Stream<TransferProgress> _uploadInSession(
    String path,
    File spool,
    int size,
    CancelToken? cancelToken,
  ) async* {
    final sessionResponse = await _client!.post(
      graphUriForPath(path, relationship: 'createUploadSession'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'item': {'@microsoft.graph.conflictBehavior': 'replace'},
      }),
    );
    if (sessionResponse.statusCode != 200) {
      throw graphError(
        sessionResponse.statusCode,
        sessionResponse.body,
        'upload session',
      );
    }
    final uploadUrl = Uri.parse(
      (jsonDecode(sessionResponse.body) as Map<String, dynamic>)['uploadUrl']
          as String,
    );

    final client = _uploadClientFactory();
    void abort() => client.close();
    cancelToken?.onCancel(abort);
    final file = await spool.open();
    var completed = false;
    try {
      var offset = 0;
      while (offset < size) {
        if (cancelToken?.isCancelled ?? false) {
          yield TransferProgress(
            operation: TransferOperation.write,
            state: TransferState.cancelled,
            bytesTransferred: offset,
          );
          return;
        }
        final end = offset + uploadChunkSize < size
            ? offset + uploadChunkSize
            : size;
        final sent = StreamController<int>();
        final request =
            _UploadChunkRequest(uploadUrl, _readSlices(file, offset, end, sent))
              ..contentLength = end - offset
              ..headers['Content-Range'] = 'bytes $offset-${end - 1}/$size';
        final responseFuture = client.send(request);
        // Close the progress feed when the request ends without reading the
        // whole body (network error, early server answer), or the loop below
        // would wait for slices that never come.
        void closeSent() {
          if (!sent.isClosed) unawaited(sent.close());
        }

        unawaited(
          responseFuture.then<void>(
            (_) => closeSent(),
            onError: (Object _) => closeSent(),
          ),
        );
        await for (final bytesSent in sent.stream) {
          final isLast = bytesSent == size;
          yield TransferProgress(
            operation: TransferOperation.write,
            state: TransferState.inProgress,
            bytesTransferred: bytesSent,
            totalBytes: size,
            stage: isLast ? finishingStageLabel : null,
            phase: isLast ? TransferPhase.finishing : null,
          );
        }
        final http.Response response;
        try {
          response = await http.Response.fromStream(await responseFuture);
        } on Object {
          if (cancelToken?.isCancelled ?? false) {
            yield TransferProgress(
              operation: TransferOperation.write,
              state: TransferState.cancelled,
              bytesTransferred: offset,
            );
            return;
          }
          throw StorageException(
            'OneDrive yüklemesi sırasında bağlantı kesildi.',
            code: StorageException.networkError,
            path: path,
          );
        }
        final status = response.statusCode;
        final isFinal = end == size;
        final accepted = isFinal
            ? status == 200 || status == 201
            : status == 202;
        if (!accepted) {
          throw graphError(status, response.body, 'upload');
        }
        offset = end;
      }
      completed = true;
    } finally {
      cancelToken?.removeOnCancel(abort);
      await file.close();
      client.close();
      if (!completed) await _deleteUploadSession(uploadUrl);
    }
  }

  /// Reads `[start, end)` of [file] in slices for one chunk request and
  /// reports each slice to [sent] once the HTTP client asked for the next
  /// one, i.e. once the previous slice went to the socket.
  static Stream<List<int>> _readSlices(
    RandomAccessFile file,
    int start,
    int end,
    StreamController<int> sent,
  ) async* {
    try {
      var position = start;
      await file.setPosition(position);
      while (position < end) {
        final remaining = end - position;
        final slice = await file.read(
          remaining < _uploadSliceSize ? remaining : _uploadSliceSize,
        );
        if (slice.isEmpty) {
          throw StateError('OneDrive upload source ended early.');
        }
        yield slice;
        position += slice.length;
        if (!sent.isClosed) sent.add(position);
      }
    } finally {
      if (!sent.isClosed) unawaited(sent.close());
    }
  }

  /// Best effort: an abandoned session expires on its own, so a failed
  /// delete is only logged (status only, never the URL, which is a secret).
  Future<void> _deleteUploadSession(Uri uploadUrl) async {
    final client = _uploadClientFactory();
    try {
      final response = await client.delete(uploadUrl);
      if (response.statusCode != 204 && response.statusCode != 404) {
        debugPrint(
          'OneDrive upload session delete failed: '
          'status=${response.statusCode}',
        );
      }
    } on Object catch (error) {
      debugPrint('OneDrive upload session delete failed: ${error.runtimeType}');
    } finally {
      client.close();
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

/// One upload-session chunk whose body is pulled from [_body] as the socket
/// accepts it, so progress follows the network instead of memory.
class _UploadChunkRequest extends http.BaseRequest {
  _UploadChunkRequest(Uri url, this._body) : super('PUT', url);

  final Stream<List<int>> _body;

  @override
  http.ByteStream finalize() {
    super.finalize();
    return http.ByteStream(_body);
  }
}

typedef OneDriveAuthorizer =
    Future<oauth2.Client> Function({
      required oauth2.AuthorizationCodeGrant grant,
      required List<String> scopes,
    });
