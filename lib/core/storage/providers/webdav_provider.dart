import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io' as io;

import 'package:dio/dio.dart' as dio;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';
import 'package:webdav_client/webdav_client.dart';

import '../models/connection_profile.dart';
import '../models/file_entry.dart';
import '../models/transfer_progress.dart';
import '../hidden_entry_policy.dart';
import '../parallel_transfer_capable.dart';
import '../storage_provider.dart';
import '../multipart_merge_readme.dart';
import 'webdav_diagnostic.dart';

/// A [StorageProvider] that connects to WebDAV servers using `webdav_client`.
class WebdavProvider implements StorageProvider, ParallelTransferCapable {
  /// WebDAV requests are independent HTTP calls; a fan-out of four keeps
  /// bandwidth utilized without tripping common server connection limits.
  @override
  // Each file costs several HTTP round trips (PUT, HEAD, MOVE, HEAD); eight
  // at once keep a LAN busy without flooding a small server.
  int get maxConcurrentLeafTransfers => 8;

  static const Duration _connectTimeout = Duration(seconds: 30);
  // WebDAV's client applies send/receive timeout to the whole request, so it
  // must allow large files on slower connections while remaining finite.
  static const Duration _transferTimeout = Duration(minutes: 10);

  /// Set once this server rejected publishing a staged upload with MOVE
  /// (Cloudflare-backed servers accept PUT but reject MOVE). From then on a
  /// NEW file is uploaded straight to its final name instead of staging it,
  /// failing the MOVE and uploading it a second time. An existing target is
  /// still replaced through the staged transaction, never overwritten in
  /// place. Lives as long as this (pooled) provider instance.
  bool _publishMoveRejected = false;

  WebdavProvider({
    required this.profile,
    required this.password,
    int Function()? chunkSizeBytes,
    bool Function()? splittingEnabled,
    this.lockedRetryDelays = defaultLockedRetryDelays,
  }) : directUploads = true,
       _chunkSizeBytes = chunkSizeBytes ?? (() => uploadPartSize),
       _splittingEnabled = splittingEnabled ?? (() => false);

  /// Creates an already-connected provider for tests.
  WebdavProvider.withClient({
    required this.profile,
    required this.password,
    required Client client,
    int chunkSize = uploadPartSize,
    bool splittingEnabled = true,
    this.lockedRetryDelays = defaultLockedRetryDelays,
    this.directUploads = true,
  }) : assert(chunkSize > 0),
       _chunkSizeBytes = (() => chunkSize),
       _splittingEnabled = (() => splittingEnabled),
       _client = client,
       _isConnected = true;

  /// Cloudflare's free plan rejects requests larger than 100 MB. Leave a
  /// small margin so a part can always be uploaded in one WebDAV request.
  static const int uploadPartSize = 95 * 1024 * 1024;

  // WebDAV cannot execute these helpers. They are uploaded next to a completed
  // multipart family so the server owner can run the appropriate one manually.
  static const String _unixMergeScript = r'''#!/bin/sh
# Fir File Manager - WebDAV multipart merge helper (macOS / Linux)
# Usage: ./birlestir.sh "dosya-adi"
set -eu
base="${1-}"
if [ -z "$base" ] || [ "$(basename "$base")" != "$base" ]; then
  echo "Kullanim: ./birlestir.sh \"dosya-adi\"" >&2
  exit 64
fi
directory=$(CDPATH= cd "$(dirname "$0")" && pwd)
output="$directory/$base"
temporary="$directory/.$base.fir-merging.$$"
cleanup() { rm -f "$temporary"; }
trap cleanup 0 HUP INT TERM
[ ! -e "$output" ] || { echo "Hata: hedef dosya zaten var: $output" >&2; exit 17; }
: > "$temporary"
index=1
count=0
while :; do
  suffix=$(printf '%04d' "$index")
  part="$directory/$base.part$suffix"
  [ -f "$part" ] || break
  if ! cat "$part" >> "$temporary"; then
    echo "Hata: sunucu tek dosyayi yazmayi desteklemedi veya disk alani yetersiz." >&2
    exit 74
  fi
  count=$index
  index=$((index + 1))
done
[ "$count" -gt 0 ] || { echo "Hata: $base.part0001 bulunamadi." >&2; exit 2; }
actual=0
for candidate in "$directory/$base".part????; do
  [ -f "$candidate" ] || continue
  actual=$((actual + 1))
done
[ "$actual" -eq "$count" ] || { echo "Hata: eksik veya gecersiz parca dizisi var." >&2; exit 3; }
mv "$temporary" "$output"
trap - 0
echo "Tamamlandi: $output"
echo "Birlestirilen parca sayisi: $count"
echo "Parcalar silinmedi; sonucu kontrol ettikten sonra elle silebilirsiniz."

''';

  static const String _windowsMergeScript =
      r'''# Fir File Manager - WebDAV multipart merge helper (Windows PowerShell)
# Usage: .\birlestir.ps1 -DosyaAdi "dosya-adi"
param([Parameter(Mandatory = $true)][string]$DosyaAdi)
$ErrorActionPreference = 'Stop'
if ([System.IO.Path]::GetFileName($DosyaAdi) -ne $DosyaAdi) { throw 'DosyaAdi yalnizca dosya adi olmali.' }
$directory = $PSScriptRoot
$output = Join-Path $directory $DosyaAdi
$temporary = Join-Path $directory ('.{0}.fir-merging-{1}' -f $DosyaAdi, $PID)
if (Test-Path -LiteralPath $output) { throw "Hedef dosya zaten var: $output" }
$parts = Get-ChildItem -LiteralPath $directory -File | Where-Object { $_.Name -match ('^{0}\.part\d{{4}}$' -f [regex]::Escape($DosyaAdi)) } | Sort-Object Name
if ($parts.Count -eq 0) { throw "$DosyaAdi.part0001 bulunamadi." }
for ($index = 0; $index -lt $parts.Count; $index++) {
  $expectedNumber = '{0:D4}' -f ($index + 1)
  if ($parts[$index].Name -ne "$DosyaAdi.part$expectedNumber") { throw 'Eksik veya gecersiz parca dizisi var.' }
}
try {
  $out = [System.IO.File]::Open($temporary, [System.IO.FileMode]::CreateNew)
  try { foreach ($part in $parts) { $input = [System.IO.File]::OpenRead($part.FullName); try { $input.CopyTo($out) } finally { $input.Dispose() } } } finally { $out.Dispose() }
  Move-Item -LiteralPath $temporary -Destination $output
  Write-Host "Tamamlandi: $output"
  Write-Host ("Birlestirilen parca sayisi: {0}" -f $parts.Count)
  Write-Host 'Parcalar silinmedi; sonucu kontrol ettikten sonra elle silebilirsiniz.'
} catch {
  throw ("Birlestirme sunucuda tamamlanamadi: " + $_.Exception.Message)
} finally { if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary -Force } }

''';

  static const String _mergeReadme = multipartMergeReadme;

  @override
  final ConnectionProfile profile;

  final String? password;

  final int Function() _chunkSizeBytes;
  final bool Function() _splittingEnabled;
  int get _uploadPartSize => _chunkSizeBytes();

  Client? _client;
  bool _isConnected = false;
  final StreamController<bool> _connectionController =
      StreamController<bool>.broadcast();

  @override
  String get displayName => 'WebDAV: ${profile.name}';

  @override
  bool get isConnected => _isConnected;

  @override
  Stream<bool> get connectionStateChanges => _connectionController.stream;

  @override
  Future<void> connect() async {
    try {
      final protocol = profile.effectivePort == 443 ? 'https' : 'http';
      final baseUrl = '$protocol://${profile.host}:${profile.effectivePort}';

      _client = newClient(
        baseUrl,
        user: profile.username ?? '',
        password: password ?? '',
      );
      _configureClientTimeouts(_client!);

      // Test connection by listing defaultPath or root
      final testPath = (profile.defaultPath.isNotEmpty && profile.defaultPath != '/')
          ? profile.defaultPath
          : '/';
      try {
        await _client!.readDir(testPath);
      } catch (pathError) {
        if (testPath != '/') {
          await _client!.readDir('/');
        } else {
          rethrow;
        }
      }
      _isConnected = true;
      _connectionController.add(true);
    } catch (e) {
      _isConnected = false;
      throw StorageException(
        'WebDAV connection failed: $e',
        code: StorageException.networkError,
        cause: e,
      );
    }
  }

  void _configureClientTimeouts(Client client) {
    client
      ..setConnectTimeout(_connectTimeout.inMilliseconds)
      ..setSendTimeout(_transferTimeout.inMilliseconds)
      ..setReceiveTimeout(_transferTimeout.inMilliseconds);
    client.c.interceptors.add(
      dio.InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.method == 'PUT') {
            final watch = Stopwatch()..start();
            var sent = 0;
            final previous = options.onSendProgress;
            options.onSendProgress = (count, total) {
              sent = count;
              previous?.call(count, total);
            };
            options.extra['firUploadMetrics'] = () =>
                'elapsedMs=${watch.elapsedMilliseconds} bodyBytesSent=$sent '
                'contentLength=${options.headers['content-length']}';
          }
          handler.next(options);
        },
      ),
    );
  }

  dio.CancelToken _requestCancelToken(CancelToken? cancelToken) {
    final requestToken = dio.CancelToken();
    cancelToken?.onCancel(requestToken.cancel);
    if (cancelToken?.isCancelled ?? false) requestToken.cancel();
    return requestToken;
  }

  Future<List<File>> _readDirWithCancellation(
    String path,
    CancelToken? cancelToken,
  ) {
    final effectivePath = normalizePath(path);
    if (cancelToken == null) return _client!.readDir(effectivePath);
    return _client!.readDir(effectivePath, _requestCancelToken(cancelToken));
  }

  @override
  Future<void> disconnect() async {
    _isConnected = false;
    _client = null;
    if (!_connectionController.isClosed) {
      _connectionController.add(false);
      await _connectionController.close();
    }
  }

  @override
  Future<List<FileEntry>> list(String path, [ListOptions? options]) async {
    if (!_isConnected || _client == null) {
      throw StorageException(
        'Not connected',
        code: StorageException.networkError,
      );
    }

    try {
      final effectivePath = normalizePath(path);
      final items = await _client!.readDir(effectivePath);
      final showHidden = options?.showHidden ?? false;

      return items
          .where((item) {
            final name = p.posix.basename(item.path ?? '');
            if (name == '.' || name == '..') return false;
            if (!showHidden && HiddenEntryPolicy.isDotHidden(name)) {
              return false;
            }
            return true;
          })
          .map((item) {
            final rawPath = item.path ?? '';
            final normalized = normalizePath(rawPath);
            final name = p.posix.basename(normalized.isEmpty ? rawPath : normalized);
            return FileEntry(
              name: name,
              path: normalized,
              isDirectory: item.isDir ?? false,
              size: item.size ?? 0,
              modified: item.mTime,
              hidden: HiddenEntryPolicy.isDotHidden(name),
            );
          })
          .toList();
    } catch (e) {
      throw StorageException(
        'WebDAV list failed: $e',
        code: StorageException.networkError,
        path: path,
        cause: e,
      );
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
      final logicalPath = normalizePath(path);
      if (logicalPath.isEmpty || logicalPath == '/') {
        return FileEntry(
          name: '',
          path: '/',
          isDirectory: true,
          size: 0,
        );
      }
      final parent = p.posix.dirname(logicalPath);
      final name = p.posix.basename(logicalPath);
      // Metadata lookup is a provider operation, so it must not inherit the
      // panel's hidden-entry visibility default. The canonical inventory
      // intentionally includes hidden entries and calls stat() for every
      // directory it finds.
      final entries = await list(parent, const ListOptions(showHidden: true));
      final entry = entries.where((e) => e.name == name).firstOrNull;
      if (entry != null) return entry;

      // Large uploads are stored as ordered .partNNNN siblings when a server
      // rejects a single PUT. They still represent one logical file to every
      // StorageProvider caller as one logical file.
      final parts = await _downloadParts(logicalPath);
      if (parts.isNotEmpty && parts.first.number > 0) {
        return FileEntry(
          name: name,
          path: logicalPath,
          isDirectory: false,
          size: parts.fold<int>(0, (total, part) => total + part.size),
        );
      }
      throw StorageException(
        'Not found',
        code: StorageException.notFound,
        path: logicalPath,
      );
    } on StorageException {
      rethrow;
    } catch (e) {
      // A transport failure must never masquerade as "not found": that
      // turned transient network errors into false "file missing" inventory
      // and verification failures (AGENTS.md §4 — errors must be honest).
      throw StorageException(
        'WebDAV stat failed: $e',
        code: _classifyWebdavError(e),
        path: path,
        cause: e,
      );
    }
  }

  /// Maps a raw WebDAV transport failure to the closest standard error code.
  static String _classifyWebdavError(Object error) {
    if (error is dio.DioException) {
      if (error.type == dio.DioExceptionType.connectionTimeout ||
          error.type == dio.DioExceptionType.sendTimeout ||
          error.type == dio.DioExceptionType.receiveTimeout) {
        return StorageException.timeout;
      }
      if (error.response?.statusCode == 404) {
        return StorageException.notFound;
      }
      if (error.response?.statusCode == 401 ||
          error.response?.statusCode == 403) {
        return StorageException.accessDenied;
      }
      return StorageException.networkError;
    }
    if (error is io.SocketException) {
      return StorageException.networkError;
    }
    return StorageException.networkError;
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

    io.Directory? tempDir;
    try {
      tempDir = await io.Directory.systemTemp.createTemp('webdav_download_');
      final tempFile = io.File('${tempDir.path}/combined_output');
      final parts = await _downloadParts(path, cancelToken: cancelToken);
      final totalBytes = parts.fold<int>(0, (total, part) => total + part.size);
      final entry = FileEntry(
        name: p.posix.basename(path),
        path: path,
        isDirectory: false,
        size: totalBytes,
      );
      var bytesRead = 0;

      yield TransferProgress(
        operation: TransferOperation.read,
        state: TransferState.inProgress,
        currentFile: entry,
        totalBytes: totalBytes,
      );

      final output = tempFile.openWrite();
      try {
        for (var partIndex = 0; partIndex < parts.length; partIndex++) {
          final part = parts[partIndex];
          if (cancelToken?.isCancelled ?? false) {
            yield TransferProgress(
              operation: TransferOperation.read,
              state: TransferState.cancelled,
              currentFile: entry,
              bytesTransferred: bytesRead,
              totalBytes: totalBytes,
            );
            return;
          }
          final partFile = io.File(
            '${tempDir.path}/downloaded_part_$partIndex',
          );
          await _readRemoteFile(part.path, partFile.path, cancelToken);
          await _verifyDownloadedPart(part, partFile);
          await for (final bytes in partFile.openRead()) {
            if (cancelToken?.isCancelled ?? false) {
              yield TransferProgress(
                operation: TransferOperation.read,
                state: TransferState.cancelled,
                currentFile: entry,
                bytesTransferred: bytesRead,
                totalBytes: totalBytes,
              );
              return;
            }
            output.add(bytes);
            bytesRead += bytes.length;
            yield TransferProgress(
              operation: TransferOperation.read,
              state: TransferState.inProgress,
              currentFile: entry,
              bytesTransferred: bytesRead,
              totalBytes: totalBytes,
            );
          }
          await partFile.delete();
        }
        await output.flush();
      } finally {
        await output.close();
      }

      yield TransferProgress(
        operation: TransferOperation.read,
        state: TransferState.completed,
        currentFile: entry,
        bytesTransferred: bytesRead,
        totalBytes: totalBytes,
      );
    } catch (e) {
      if (cancelToken?.isCancelled ?? false) {
        yield TransferProgress(
          operation: TransferOperation.read,
          state: TransferState.cancelled,
        );
        return;
      }
      yield TransferProgress(
        operation: TransferOperation.read,
        state: TransferState.failed,
        error: e.toString(),
      );
    } finally {
      if (tempDir != null) {
        await _deleteTempDirectory(tempDir);
      }
    }
  }

  /// Waits before each retry of an upload the server answered 423 Locked
  /// (webdav_client sends a MKCOL for the folder before every PUT, and a
  /// server may hold the folder locked while another upload writes in it).
  static const defaultLockedRetryDelays = [
    Duration(milliseconds: 500),
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 4),
  ];

  final List<Duration> lockedRetryDelays;

  Future<void> _writeRemoteFile(
    String localPath,
    String remotePath, {
    void Function(int count, int total)? onProgress,
    dio.CancelToken? cancelToken,
  }) async {
    for (var attempt = 0; ; attempt++) {
      try {
        return await _writeRemoteFileOnce(
          localPath,
          remotePath,
          onProgress: onProgress,
          cancelToken: cancelToken,
        );
      } on dio.DioException catch (error) {
        final locked = error.response?.statusCode == 423;
        if (!locked ||
            attempt >= lockedRetryDelays.length ||
            (cancelToken?.isCancelled ?? false)) {
          rethrow;
        }
        await Future<void>.delayed(lockedRetryDelays[attempt]);
      }
    }
  }

  /// Whether a file is uploaded with a single PUT ([_putDirectly]) before
  /// webdav_client's own write is tried. Off only for tests whose mocked
  /// client implements the client's write alone.
  final bool directUploads;

  /// Set once the server has answered one OPTIONS request, which settles the
  /// authentication scheme before a streamed PUT (whose body cannot be sent
  /// twice) needs it.
  bool _authenticationSettled = false;

  Future<void> _writeRemoteFileOnce(
    String localPath,
    String remotePath, {
    void Function(int count, int total)? onProgress,
    dio.CancelToken? cancelToken,
  }) async {
    if (directUploads &&
        await _putDirectly(
      localPath,
      remotePath,
      onProgress: onProgress,
      cancelToken: cancelToken,
    )) {
      return;
    }
    await _writeThroughClient(
      localPath,
      remotePath,
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
  }

  /// Uploads with a single PUT. webdav_client sends an OPTIONS and a MKCOL
  /// for the parent before every PUT: seven requests per file made a folder
  /// of many small files slow. The engine already creates the folders, so a
  /// file normally needs the PUT alone. Returns false when the server wants
  /// what the client's own write does (a missing parent folder, a new login),
  /// and the caller then uses it.
  Future<bool> _putDirectly(
    String localPath,
    String remotePath, {
    void Function(int count, int total)? onProgress,
    dio.CancelToken? cancelToken,
  }) async {
    final client = _client!;
    if (!_authenticationSettled) {
      final options = await client.c.wdOptions(
        client,
        '/',
        cancelToken: cancelToken,
      );
      if (options.statusCode != 200) return false;
      _authenticationSettled = true;
    }
    final file = io.File(localPath);
    final length = file.lengthSync();
    final response = await client.c.req<dynamic>(
      client,
      'PUT',
      remotePath,
      data: file.openRead(),
      optionsHandler: (options) =>
          options.headers?['content-length'] = length,
      onSendProgress: onProgress,
      cancelToken: cancelToken,
    );
    final status = response.statusCode ?? 0;
    if (status == 200 || status == 201 || status == 204) return true;
    if (status == 401 || status == 409) return false;
    throw dio.DioException(
      requestOptions: response.requestOptions,
      response: response,
      type: dio.DioExceptionType.badResponse,
    );
  }

  Future<void> _writeThroughClient(
    String localPath,
    String remotePath, {
    void Function(int count, int total)? onProgress,
    dio.CancelToken? cancelToken,
  }) async {
    if (onProgress != null) {
      try {
        await _client!.writeFromFile(
          localPath,
          remotePath,
          onProgress: onProgress,
          cancelToken: cancelToken,
        );
        return;
      } catch (e) {
        if (e is TypeError && e.toString().contains('Null')) {
          await _client!.writeFromFile(
            localPath,
            remotePath,
            cancelToken: cancelToken,
          );
          return;
        }
        rethrow;
      }
    }
    await _client!.writeFromFile(
      localPath,
      remotePath,
      cancelToken: cancelToken,
    );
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

    io.Directory? tempDir;
    io.IOSink? activeSink;
    dio.CancelToken? activeRequest;
    final nonce = const Uuid().v4();
    final stagedFiles = <_WebdavTransactionFile>[];
    var bytesWritten = 0;
    var remoteBytesWritten = 0;
    var commitStarted = false;
    var helperScriptWarning = '';
    var stage = WebdavTransferStage.preparation;
    var splittingEnabled = false;
    var directMultipartUpload = false;
    var partNumber = 1;
    cancelToken?.onCancel(() => activeRequest?.cancel());

    WebdavDiagnostic diagnostic({WebdavTransferStage? currentStage}) =>
        WebdavDiagnostic(
          operationId: cancelToken?.operationId,
          remoteHost: profile.host ?? 'bilinmiyor',
          remotePort: profile.effectivePort,
          splittingEnabled: splittingEnabled,
          partSize: _uploadPartSize,
          partNumber: partNumber,
          preparedBytes: bytesWritten,
          sentBytes: remoteBytesWritten,
          stage: currentStage ?? stage,
        );
    try {
      tempDir = await io.Directory.systemTemp.createTemp('webdav_upload_');
      var partBytes = 0;
      var chunked = false;
      splittingEnabled = _splittingEnabled();
      var partFile = io.File('${tempDir.path}/part_$partNumber');
      var sink = partFile.openWrite();
      activeSink = sink;

      Future<void> closePart() async {
        await sink.flush();
        await sink.close();
        activeSink = null;
      }

      TransferProgress uploadStage(String label) => TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.inProgress,
        currentFile: _progressMarker(label, path),
        bytesTransferred: remoteBytesWritten,
        totalBytes: bytesWritten,
      );

      // Every byte is on the server; what follows is server-side work the
      // user would otherwise watch as a frozen 100 %.
      TransferProgress serverStage(String label) =>
          uploadStage(
            label,
          ).copyWith(stage: label, phase: TransferPhase.finishing);

      Stream<TransferProgress> stagePart() async* {
        stage = WebdavTransferStage.put;
        if (cancelToken?.isCancelled ?? false) {
          throw const _WebdavWriteCancelled();
        }
        final finalPath = chunked ? _partPath(path, partNumber) : path;
        final stagingPath = _transactionPath(finalPath, 'upload', nonce);
        final requestToken = dio.CancelToken();
        activeRequest = requestToken;
        if (cancelToken?.isCancelled ?? false) requestToken.cancel();

        final isPreparedMultipartPart = RegExp(
          r'\.part\d{4}$',
        ).hasMatch(p.posix.basename(path));
        final uploadDirectly =
            chunked ||
            isPreparedMultipartPart ||
            (_publishMoveRejected &&
                (await _existingFamily(
                  path,
                  cancelToken: cancelToken,
                )).isEmpty);
        final uploadDestination = uploadDirectly ? finalPath : stagingPath;

        final directFile = _WebdavTransactionFile(
          originalPath: finalPath,
          transactionPath: stagingPath,
          localPath: partFile.path,
          size: await partFile.length(),
          publishedDirectly: uploadDirectly,
        );
        if (uploadDirectly) {
          directMultipartUpload = true;
        }
        stagedFiles.add(directFile);

        final progressController = StreamController<TransferProgress>();
        _writeRemoteFile(
          partFile.path,
          uploadDestination,
          onProgress: (count, total) {
            if (cancelToken?.isCancelled ?? false) return;
            progressController.add(TransferProgress(
              operation: TransferOperation.write,
              state: TransferState.inProgress,
              currentFile: FileEntry(
                name: p.posix.basename(finalPath),
                path: finalPath,
                isDirectory: false,
              ),
              bytesTransferred: remoteBytesWritten + count,
              totalBytes: bytesWritten > 0 ? bytesWritten : total,
            ));
          },
          cancelToken: requestToken,
        ).then(
          (_) {
            if (!progressController.isClosed) progressController.close();
          },
          onError: (Object e, StackTrace st) {
            if (!progressController.isClosed) progressController.addError(e, st);
          },
        ).whenComplete(() {
          if (identical(activeRequest, requestToken)) activeRequest = null;
        });

        await for (final progress in progressController.stream) {
          yield progress;
        }
      }

      await for (final chunk in data) {
        if (cancelToken?.isCancelled ?? false) {
          yield TransferProgress(
            operation: TransferOperation.write,
            state: TransferState.cancelled,
            bytesTransferred: bytesWritten,
          );
          return;
        }
        var offset = 0;
        while (offset < chunk.length) {
          if (cancelToken?.isCancelled ?? false) {
            yield TransferProgress(
              operation: TransferOperation.write,
              state: TransferState.cancelled,
              bytesTransferred: bytesWritten,
            );
            return;
          }
          if (splittingEnabled && partBytes == _uploadPartSize) {
            chunked = true;
            await closePart();
            yield uploadStage('WebDAV parçası yükleniyor');
            await for (final progress in stagePart()) {
              yield progress;
            }
            remoteBytesWritten += stagedFiles.last.size;
            yield uploadStage('WebDAV parçası yüklendi');
            partNumber++;
            if (partNumber > 9999) {
              throw StorageException(
                'WebDAV multipart upload exceeds the 9999-part limit',
                code: StorageException.notSupported,
                path: path,
              );
            }
            partBytes = 0;
            partFile = io.File('${tempDir.path}/part_$partNumber');
            sink = partFile.openWrite();
            activeSink = sink;
          }

          final remaining = splittingEnabled
              ? _uploadPartSize - partBytes
              : chunk.length - offset;
          final count = (chunk.length - offset).clamp(0, remaining).toInt();
          sink.add(chunk.sublist(offset, offset + count));
          offset += count;
          partBytes += count;
          bytesWritten += count;
          yield TransferProgress(
            operation: TransferOperation.write,
            state: TransferState.inProgress,
            currentFile: _progressMarker('WebDAV yüklemeye hazırlanıyor', path),
            bytesTransferred: remoteBytesWritten,
            totalBytes: bytesWritten,
          );
        }
      }

      await closePart();
      yield uploadStage('WebDAV parçası yükleniyor');
      await for (final progress in stagePart()) {
        yield progress;
      }
      remoteBytesWritten += stagedFiles.last.size;
      yield uploadStage('WebDAV parçası yüklendi');
      if (cancelToken?.isCancelled ?? false) {
        yield TransferProgress(
          operation: TransferOperation.write,
          state: TransferState.cancelled,
          bytesTransferred: bytesWritten,
        );
        return;
      }

      final oldFiles = await _existingFamily(path, cancelToken: cancelToken);
      if (cancelToken?.isCancelled ?? false) {
        yield TransferProgress(
          operation: TransferOperation.write,
          state: TransferState.cancelled,
          bytesTransferred: bytesWritten,
        );
        return;
      }

      stage = WebdavTransferStage.publishing;
      yield serverStage('WebDAV değişiklikleri yayınlanıyor');
      if (cancelToken?.isCancelled ?? false) {
        yield TransferProgress(
          operation: TransferOperation.write,
          state: TransferState.cancelled,
          bytesTransferred: bytesWritten,
        );
        return;
      }
      commitStarted = true;
      if (directMultipartUpload) {
        final publishedPaths = stagedFiles
            .map((file) => file.originalPath)
            .toSet();
        for (final oldPath in oldFiles) {
          if (!publishedPaths.contains(oldPath)) {
            await _client!.remove(oldPath);
          }
        }
      } else {
        await _commitStagedUpload(path, stagedFiles, oldFiles, nonce);
      }
      stage = WebdavTransferStage.verification;
      yield serverStage('WebDAV yüklemesi kontrol ediliyor');
      await _verifyPublishedUpload(stagedFiles);
      if (chunked) {
        yield serverStage('WebDAV birleştirme yardımcıları yükleniyor');
        helperScriptWarning = await _publishManualMergeScripts(path, tempDir);
      }
      final verifiedFiles = stagedFiles.length;
      stagedFiles.clear();
      yield TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.completed,
        bytesTransferred: remoteBytesWritten,
        totalBytes: bytesWritten,
        verification: helperScriptWarning.isEmpty
            ? null
            : TransferVerificationResult(
                status: TransferVerificationStatus.verified,
                expectedFiles: verifiedFiles,
                verifiedFiles: verifiedFiles,
                detail: helperScriptWarning,
              ),
      );
    } catch (e) {
      if (!commitStarted && (cancelToken?.isCancelled ?? false)) {
        yield TransferProgress(
          operation: TransferOperation.write,
          state: TransferState.cancelled,
          bytesTransferred: bytesWritten,
        );
        return;
      }
      final failure = diagnostic().classify(e);
      developer.log(failure.developerMessage, name: 'fir_file_manager.webdav');
      debugPrint(
        'WEBDAV WRITE FAILED: ${failure.developerMessage} '
        '${_safeRequestFailureDetails(e)}',
      );
      yield TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.failed,
        error: failure.userMessage,
        transient: failure.failureClass == WebdavFailureClass.disconnected ||
            failure.failureClass == WebdavFailureClass.timeout,
      );
    } finally {
      try {
        await activeSink?.close();
      } catch (_) {}
      await _removeRemoteBestEffort(
        stagedFiles.expand(
          (file) => file.publishedDirectly
              ? [file.transactionPath, file.originalPath]
              : [file.transactionPath],
        ),
        diagnostic: diagnostic(currentStage: WebdavTransferStage.cleanup),
      );
      if (tempDir != null) {
        await _deleteTempDirectory(
          tempDir,
          diagnostic: diagnostic(currentStage: WebdavTransferStage.cleanup),
        );
      }
    }
  }

  /// Resolves a logical path to either the ordinary file or its ordered
  /// multipart siblings. A missing or non-contiguous part is treated as an
  /// incomplete upload instead of silently producing a corrupt file.
  Future<List<_WebdavPart>> _downloadParts(
    String path, {
    CancelToken? cancelToken,
  }) async {
    final parent = p.posix.dirname(path);
    final requestedName = p.posix.basename(path);
    final selectedPart = RegExp(
      r'^(.*)\.part(\d{4})$',
    ).firstMatch(requestedName);
    final name = selectedPart?.group(1) ?? requestedName;
    final partPattern = RegExp(
      '^${RegExp.escape(name)}\\.part(\\d{4})'
      r'$',
    );
    final entries = await _readDirWithCancellation(parent, cancelToken);
    final parts = <_WebdavPart>[];

    for (final entry in entries) {
      final entryName = p.posix.basename(entry.path ?? '');
      final match = partPattern.firstMatch(entryName);
      if (match == null || entry.isDir == true) continue;
      parts.add(
        _WebdavPart(
          path: entry.path ?? p.posix.join(parent, entryName),
          number: int.parse(match.group(1)!),
          size: entry.size ?? 0,
        ),
      );
    }

    final ordinaryFile = entries.where(
      (entry) =>
          p.posix.basename(entry.path ?? '') == name && entry.isDir != true,
    );
    if (ordinaryFile.isNotEmpty) {
      return [
        _WebdavPart(
          path: ordinaryFile.first.path ?? path,
          number: 0,
          size: ordinaryFile.first.size ?? 0,
        ),
      ];
    }
    if (parts.isEmpty) {
      return [_WebdavPart(path: path, number: 0, size: 0)];
    }
    if (parts.length < 2) {
      throw StorageException(
        'WebDAV multipart upload is incomplete for $path',
        code: StorageException.notFound,
        path: path,
      );
    }
    parts.sort((a, b) => a.number.compareTo(b.number));
    for (var index = 0; index < parts.length; index++) {
      if (parts[index].number != index + 1 ||
          (index < parts.length - 1 && parts[index].size != _uploadPartSize) ||
          (index == parts.length - 1 &&
              (parts[index].size <= 0 ||
                  parts[index].size > _uploadPartSize))) {
        throw StorageException(
          'WebDAV multipart upload is incomplete for $path',
          code: StorageException.notFound,
          path: path,
        );
      }
    }
    return parts;
  }

  String _partPath(String path, int partNumber) =>
      '$path.part${partNumber.toString().padLeft(4, '0')}';

  String _safeRequestFailureDetails(Object error) {
    if (error is dio.DioException) {
      final underlying = error.error;
      final metrics = error.requestOptions.extra['firUploadMetrics'];
      return 'request=${error.requestOptions.method} '
          'dioType=${error.type.name} '
          'httpStatus=${error.response?.statusCode ?? 'none'} '
          'underlyingType=${underlying?.runtimeType ?? 'none'} '
          '${underlying is io.SocketException ? 'osErrorCode=${underlying.osError?.errorCode ?? 'none'} osError=${underlying.osError?.message ?? 'none'}' : ''} '
          '${metrics is String Function() ? metrics() : ''}';
    }
    return 'errorType=${error.runtimeType}';
  }

  String _transactionPath(String path, String kind, String nonce) {
    final parent = p.posix.dirname(path);
    final name = p.posix.basename(path);
    return p.posix.join(parent, '.$name.webdav-$kind-$nonce');
  }

  Future<void> _commitStagedUpload(
    String path,
    List<_WebdavTransactionFile> stagedFiles,
    List<String> oldFiles,
    String nonce,
  ) async {
    final backups =
        oldFiles
            .map(
              (oldPath) => _WebdavTransactionFile(
                originalPath: oldPath,
                transactionPath: _transactionPath(oldPath, 'backup', nonce),
                localPath: '',
                size: 0,
              ),
            )
            .toList()
          ..sort((a, b) {
            final aPart = _partNumber(a.originalPath);
            final bPart = _partNumber(b.originalPath);
            if (aPart == 0 && bPart != 0) return 1;
            if (aPart != 0 && bPart == 0) return -1;
            return aPart.compareTo(bPart);
          });
    final movedBackups = <_WebdavTransactionFile>[];
    final published = <_WebdavTransactionFile>[];

    try {
      for (final backup in backups) {
        // Record before MOVE because the server may complete it even if the
        // response times out. Rollback then attempts restoration.
        movedBackups.add(backup);
        await _client!.rename(
          backup.originalPath,
          backup.transactionPath,
          false,
        );
      }
      final publishOrder = stagedFiles.toList()
        ..sort(
          (a, b) => _partNumber(
            b.originalPath,
          ).compareTo(_partNumber(a.originalPath)),
        );
      for (final staged in publishOrder) {
        // DELETE is idempotent if this MOVE never reached the server.
        published.add(staged);
        try {
          await _client!.rename(
            staged.transactionPath,
            staged.originalPath,
            false,
          );
        } catch (moveError) {
          // Some Cloudflare-backed WebDAV servers accept PUT but reject MOVE.
          // Upload the already-buffered part directly to its final name, and
          // remember it so later new files skip the staged upload.
          if (!_publishMoveRejected) {
            developer.log(
              'WebDAV server rejected MOVE '
              '(${moveError.runtimeType}); new files are uploaded directly '
              'to their final name from now on.',
              name: 'fir_file_manager.webdav',
            );
          }
          _publishMoveRejected = true;
          await _writeRemoteFile(
            staged.localPath,
            staged.originalPath,
            cancelToken: dio.CancelToken(),
          );
          await _removeRemoteBestEffort([staged.transactionPath]);
        }
      }
    } catch (error) {
      var rollbackComplete = true;
      for (final publishedFile in published) {
        try {
          await _client!.remove(publishedFile.originalPath);
        } catch (_) {
          rollbackComplete = false;
        }
      }
      final restoreOrder = movedBackups.toList()
        ..sort((a, b) {
          final aPart = _partNumber(a.originalPath);
          final bPart = _partNumber(b.originalPath);
          if (aPart == 0 && bPart != 0) return -1;
          if (aPart != 0 && bPart == 0) return 1;
          return bPart.compareTo(aPart);
        });
      for (final backup in restoreOrder) {
        try {
          await _client!.rename(
            backup.transactionPath,
            backup.originalPath,
            false,
          );
        } catch (_) {
          rollbackComplete = false;
        }
      }
      if (!rollbackComplete) {
        throw StorageException(
          'WebDAV upload commit failed and rollback is incomplete: $error',
          code: StorageException.networkError,
          path: path,
          cause: error,
        );
      }
      throw StorageException(
        'WebDAV upload commit failed; previous file was restored: $error',
        code: StorageException.networkError,
        path: path,
        cause: error,
      );
    }

    await _removeRemoteBestEffort(
      backups.map((backup) => backup.transactionPath),
    );
  }

  /// Asks the server about one file with a HEAD request instead of listing
  /// its whole folder: listing the parent for every uploaded file made a copy
  /// into a crowded folder grow with the square of its size (hours instead of
  /// minutes). Returns null when the server gives no usable answer, so the
  /// caller can fall back to a listing.
  Future<_RemoteProbe?> _probeRemoteFile(
    String path,
    CancelToken? cancelToken,
  ) async {
    final int status;
    final String? length;
    try {
      final response = await _client!.c.req<dynamic>(
        _client!,
        'HEAD',
        path,
        cancelToken: _requestCancelToken(cancelToken),
      );
      status = response.statusCode ?? 0;
      length = response.headers.value('content-length');
    } catch (error) {
      // The folder listing below is the slower but proven way; it reports
      // its own failure if the server is really unreachable.
      debugPrint('WEBDAV HEAD FAILED: ${error.runtimeType}; listing instead');
      return null;
    }
    if (status == 404) return const _RemoteProbe(exists: false);
    if (status < 200 || status >= 300) return null;
    return _RemoteProbe(
      exists: true,
      size: int.tryParse(length ?? ''),
    );
  }

  Future<void> _verifyPublishedUpload(
    List<_WebdavTransactionFile> files, {
    CancelToken? cancelToken,
  }) async {
    if (files.isEmpty) return;
    var probed = true;
    for (final file in files) {
      final probe = await _probeRemoteFile(file.originalPath, cancelToken);
      if (probe == null) {
        probed = false;
        break;
      }
      final size = probe.size;
      if (!probe.exists || (size != null && size != file.size)) {
        throw StorageException(
          'WebDAV part upload could not be verified: '
          '${p.posix.basename(file.originalPath)}',
          code: StorageException.networkError,
          path: file.originalPath,
        );
      }
    }
    if (probed) return;
    final parent = p.posix.dirname(files.first.originalPath);
    final entries = await _readDirWithCancellation(parent, cancelToken);
    for (final file in files) {
      final name = p.posix.basename(file.originalPath);
      final matches = entries.where(
        (entry) =>
            entry.isDir != true && p.posix.basename(entry.path ?? '') == name,
      );
      if (matches.isEmpty ||
          (matches.first.size != null && matches.first.size != file.size)) {
        throw StorageException(
          'WebDAV part upload could not be verified: $name',
          code: StorageException.networkError,
          path: file.originalPath,
        );
      }
    }
  }

  /// Writes manual merge helpers only after every part has been published and
  /// size-verified. These files are data: WebDAV never executes them.
  Future<String> _publishManualMergeScripts(
    String logicalPath,
    io.Directory tempDir,
  ) async {
    final parent = p.posix.dirname(logicalPath);
    final failures = <String>[];
    for (final helper in const [
      ('birlestir.sh', _unixMergeScript),
      ('birlestir.ps1', _windowsMergeScript),
      ('birlestir_README.txt', _mergeReadme),
    ]) {
      try {
        await _publishTextFile(
          tempDir: tempDir,
          remotePath: p.posix.join(parent, helper.$1),
          localName: helper.$1,
          content: helper.$2,
        );
      } catch (error) {
        developer.log(
          'provider=webdav stage=verification helper=${helper.$1} '
          'errorClass=${error.runtimeType}',
          name: 'fir_file_manager.webdav',
        );
        failures.add(helper.$1);
      }
    }
    if (failures.isEmpty) return '';
    return 'Ana dosya parçaları yüklendi, ancak yardımcı dosyalar tamamen '
        'yüklenemedi: ${failures.join(', ')}';
  }

  Future<void> _publishTextFile({
    required io.Directory tempDir,
    required String remotePath,
    required String localName,
    required String content,
  }) async {
    final localFile = io.File(p.join(tempDir.path, localName));
    await localFile.writeAsString(content, flush: true);
    try {
      await _writeRemoteFile(
        localFile.path,
        remotePath,
        cancelToken: dio.CancelToken(),
      );
    } catch (_) {
      await _client!.remove(remotePath);
      await _writeRemoteFile(
        localFile.path,
        remotePath,
        cancelToken: dio.CancelToken(),
      );
    }
  }

  FileEntry _progressMarker(String label, String path) =>
      FileEntry(name: label, path: path, isDirectory: false);

  Future<List<String>> _existingFamily(
    String path, {
    CancelToken? cancelToken,
  }) async {
    // One HEAD for the file and one for a first split part answer the common
    // case without listing the folder; only an earlier split upload, or a
    // server that does not answer HEAD, needs the listing.
    final whole = await _probeRemoteFile(path, cancelToken);
    // Split parts exist only where splitting is switched on.
    final firstPart = _splittingEnabled()
        ? await _probeRemoteFile('$path.part0001', cancelToken)
        : const _RemoteProbe(exists: false);
    if (whole != null && firstPart != null && !firstPart.exists) {
      return [if (whole.exists) path];
    }
    final parent = p.posix.dirname(path);
    final name = p.posix.basename(path);
    final pattern = RegExp(
      '^${RegExp.escape(name)}(?:\\.part\\d{4})?'
      r'$',
    );
    final entries = await _readDirWithCancellation(parent, cancelToken);
    return entries
        .where(
          (entry) =>
              entry.isDir != true &&
              pattern.hasMatch(p.posix.basename(entry.path ?? '')),
        )
        .map(
          (entry) =>
              entry.path ??
              p.posix.join(parent, p.posix.basename(entry.path ?? '')),
        )
        .toList();
  }

  int _partNumber(String path) {
    final match = RegExp(r'\.part(\d{4})$').firstMatch(p.posix.basename(path));
    return match == null ? 0 : int.parse(match.group(1)!);
  }

  Future<void> _removeRemoteBestEffort(
    Iterable<String> paths, {
    WebdavDiagnostic? diagnostic,
  }) async {
    for (final path in paths) {
      try {
        await _client?.remove(path);
      } catch (error) {
        developer.log(
          (diagnostic?.classify(error).developerMessage ??
              'provider=webdav stage=cleanup errorClass=${error.runtimeType}'),
          name: 'fir_file_manager.webdav',
        );
      }
    }
  }

  Future<void> _readRemoteFile(
    String remotePath,
    String localPath,
    CancelToken? cancelToken, {
    void Function(int count, int total)? onProgress,
  }) async {
    final requestCancelToken = dio.CancelToken();
    cancelToken?.onCancel(requestCancelToken.cancel);
    if (cancelToken?.isCancelled ?? false) requestCancelToken.cancel();
    if (onProgress != null) {
      try {
        await _client!.read2File(
          remotePath,
          localPath,
          onProgress: onProgress,
          cancelToken: requestCancelToken,
        );
        return;
      } catch (e) {
        if (e is TypeError && e.toString().contains('Null')) {
          await _client!.read2File(
            remotePath,
            localPath,
            cancelToken: requestCancelToken,
          );
          return;
        }
        rethrow;
      }
    }
    await _client!.read2File(
      remotePath,
      localPath,
      cancelToken: requestCancelToken,
    );
  }

  Future<void> _verifyDownloadedPart(
    _WebdavPart part,
    io.File localFile,
  ) async {
    if (part.size <= 0) return;
    final actualSize = await localFile.length();
    if (actualSize != part.size) {
      throw StorageException(
        'WebDAV part size changed while downloading ${part.path}',
        code: StorageException.networkError,
        path: part.path,
      );
    }
  }

  Future<void> _deleteTempDirectory(
    io.Directory directory, {
    WebdavDiagnostic? diagnostic,
  }) async {
    try {
      if (await directory.exists()) await directory.delete(recursive: true);
    } catch (error) {
      developer.log(
        (diagnostic?.classify(error).developerMessage ??
            'provider=webdav stage=cleanup errorClass=${error.runtimeType}'),
        name: 'fir_file_manager.webdav',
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
    final controller = StreamController<TransferProgress>();
    unawaited(_performCopy(
      sourcePath,
      destProvider,
      destPath,
      options,
      cancelToken,
      controller,
    ));
    yield* controller.stream;
  }

  Future<void> _performCopy(
    String sourcePath,
    StorageProvider destProvider,
    String destPath,
    CopyOptions options,
    CancelToken? cancelToken,
    StreamController<TransferProgress> controller,
  ) async {
    io.Directory? tempDir;
    try {
      if (!_isConnected || _client == null) {
        throw StorageException(
          'Not connected',
          code: StorageException.networkError,
        );
      }
      tempDir = await io.Directory.systemTemp.createTemp('webdav_copy_');
      final tempFile = io.File('${tempDir.path}/combined_output');
      final parts = await _downloadParts(sourcePath, cancelToken: cancelToken);
      final totalRemoteBytes = parts.fold<int>(0, (sum, part) => sum + part.size);
      var downloadedBytes = 0;
      final output = tempFile.openWrite();
      try {
        for (var partIndex = 0; partIndex < parts.length; partIndex++) {
          final part = parts[partIndex];
          if (cancelToken?.isCancelled ?? false) {
            controller.add(
              TransferProgress(
                operation: TransferOperation.copy,
                state: TransferState.cancelled,
                bytesTransferred: downloadedBytes,
              ),
            );
            return;
          }
          final partFile = io.File(
            '${tempDir.path}/downloaded_part_$partIndex',
          );
          await _readRemoteFile(
            part.path,
            partFile.path,
            cancelToken,
            onProgress: (count, total) {
              if (cancelToken?.isCancelled ?? false) return;
              controller.add(
                TransferProgress(
                  operation: TransferOperation.copy,
                  state: TransferState.inProgress,
                  currentFile: FileEntry(
                    name: p.posix.basename(sourcePath),
                    path: sourcePath,
                    isDirectory: false,
                  ),
                  bytesTransferred: downloadedBytes + count,
                  totalBytes: totalRemoteBytes > 0 ? totalRemoteBytes : total,
                ),
              );
            },
          );
          await _verifyDownloadedPart(part, partFile);
          await for (final bytes in partFile.openRead()) {
            if (cancelToken?.isCancelled ?? false) {
              controller.add(
                TransferProgress(
                  operation: TransferOperation.copy,
                  state: TransferState.cancelled,
                  bytesTransferred: downloadedBytes,
                ),
              );
              return;
            }
            output.add(bytes);
            downloadedBytes += bytes.length;
          }
          await partFile.delete();
        }
        await output.flush();
      } finally {
        await output.close();
      }

      await for (final progress in destProvider.write(
        destPath,
        tempFile.openRead(),
        cancelToken: cancelToken,
      )) {
        controller.add(
          progress.copyWith(
            operation: TransferOperation.copy,
            totalBytes: downloadedBytes,
          ),
        );
      }
    } catch (e) {
      if (cancelToken?.isCancelled ?? false) {
        controller.add(
          TransferProgress(
            operation: TransferOperation.copy,
            state: TransferState.cancelled,
          ),
        );
      } else {
        controller.add(
          TransferProgress(
            operation: TransferOperation.copy,
            state: TransferState.failed,
            error: e.toString(),
          ),
        );
      }
    } finally {
      if (tempDir != null) {
        await _deleteTempDirectory(tempDir);
      }
      await controller.close();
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

    try {
      await _client!.rename(sourcePath, destPath, false);
    } catch (e) {
      throw StorageException(
        'WebDAV move failed: $e',
        code: StorageException.networkError,
        path: sourcePath,
        cause: e,
      );
    }
  }

  @override
  Future<void> rename(String path, String newName) async {
    final parent = p.posix.dirname(path);
    final newPath = p.posix.join(parent, newName);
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

    try {
      await _client!.remove(path);
    } catch (e) {
      throw StorageException(
        'WebDAV delete failed: $e',
        code: StorageException.networkError,
        path: path,
        cause: e,
      );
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

    try {
      await _client!.mkdir(path);
    } catch (e) {
      throw _mkdirFailure(e, path);
    }
  }

  /// What a failed MKCOL means, in the user's words. The raw transport text
  /// stays in [StorageException.cause]; it never reaches the message.
  static StorageException _mkdirFailure(Object error, String path) {
    final status = error is dio.DioException
        ? error.response?.statusCode
        : null;
    final (code, message) = switch (status) {
      409 => (StorageException.notFound, 'Üst klasör sunucuda yok'),
      401 || 403 => (
        StorageException.accessDenied,
        'Sunucu klasör oluşturmaya izin vermedi (HTTP $status)',
      ),
      final int status => (
        StorageException.networkError,
        'Sunucu klasörü oluşturamadı (HTTP $status)',
      ),
      null => switch (_classifyWebdavError(error)) {
        StorageException.timeout => (
          StorageException.timeout,
          'Sunucu zamanında yanıt vermedi',
        ),
        final other => (other, 'Sunucuya ulaşılamadı'),
      },
    };
    return StorageException(message, code: code, path: path, cause: error);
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
  Future<String> get homePath async => profile.defaultPath;

  @override
  Future<DiskSpaceInfo?> getDiskSpaceInfo(String path) async => null;

  @override
  String normalizePath(String path) =>
      p.posix.normalize(path.replaceAll('\\', '/'));

  @override
  String joinPath(String parent, String child) =>
      p.posix.join(normalizePath(parent), child.replaceAll('\\', '/'));

  @override
  String basename(String path) => p.posix.basename(normalizePath(path));

  @override
  String dirname(String path) => p.posix.dirname(normalizePath(path));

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
      case ProviderCapability.search:
        return true;
      case ProviderCapability.streaming:
      case ProviderCapability.freeSpace:
      case ProviderCapability.symlinks:
      case ProviderCapability.permissions:
        return false;
    }
  }
}

class _WebdavPart {
  const _WebdavPart({
    required this.path,
    required this.number,
    required this.size,
  });

  final String path;
  final int number;
  final int size;
}

class _WebdavWriteCancelled implements Exception {
  const _WebdavWriteCancelled();
}

class _WebdavTransactionFile {
  const _WebdavTransactionFile({
    required this.originalPath,
    required this.transactionPath,
    required this.localPath,
    required this.size,
    this.publishedDirectly = false,
  });

  final String originalPath;
  final String transactionPath;
  final String localPath;
  final int size;
  final bool publishedDirectly;
}

/// What one HEAD request said about a remote file.
class _RemoteProbe {
  const _RemoteProbe({required this.exists, this.size});

  final bool exists;
  final int? size;
}
