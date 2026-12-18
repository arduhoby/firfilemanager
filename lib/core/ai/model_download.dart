import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../storage/models/transfer_progress.dart';

/// A model file the app can download, with what it must be once it is.
@immutable
class ModelSource {
  const ModelSource({
    required this.url,
    required this.fileName,
    required this.size,
    required this.sha256,
  });

  final Uri url;
  final String fileName;
  final int size;

  /// Lower-case hex digest of the whole file.
  final String sha256;
}

/// The assistant's model: Qwen3.5 4B, Q4_K_M quantization.
final defaultModelSource = ModelSource(
  url: Uri.parse(
    'https://huggingface.co/unsloth/Qwen3.5-4B-GGUF/resolve/main/'
    'Qwen3.5-4B-Q4_K_M.gguf',
  ),
  fileName: 'Qwen3.5-4B-Q4_K_M.gguf',
  size: 2740937888,
  sha256: '00fe7986ff5f6b463e62455821146049db6f9313603938a70800d1fb69ef11a4',
);

enum ModelDownloadFailure {
  /// The connection failed or the server refused.
  network,

  /// The file arrived but is not the expected one; it was deleted.
  integrity,

  /// The file could not be written (no space, no permission).
  storage,

  cancelled,
}

class ModelDownloadException implements Exception {
  const ModelDownloadException(this.failure, this.message);

  final ModelDownloadFailure failure;
  final String message;

  @override
  String toString() => 'ModelDownloadException(${failure.name}): $message';
}

/// Downloads a model into a folder. The bytes go to `<name>.part` first, so
/// a stopped download continues where it stopped, and the file gets its
/// real name only after its size and digest match.
class ModelDownloader {
  ModelDownloader({http.Client Function()? client})
    : _newClient = client ?? http.Client.new;

  final http.Client Function() _newClient;

  Future<File> download(
    ModelSource source,
    Directory folder, {
    void Function(int received, int total)? onProgress,
    CancelToken? cancel,
  }) async {
    final target = File(p.join(folder.path, source.fileName));
    if (target.existsSync() && target.lengthSync() == source.size) {
      return target;
    }
    final part = File('${target.path}.part');
    final client = _newClient();
    void closeClient() => client.close();
    cancel?.onCancel(closeClient);
    try {
      folder.createSync(recursive: true);
      var offset = part.existsSync() ? part.lengthSync() : 0;
      if (offset > source.size) {
        part.deleteSync();
        offset = 0;
      }
      if (offset < source.size) {
        await _fetch(source, part, offset, client, onProgress, cancel);
      }
      _checkCancelled(cancel);
      await _verify(source, part);
      return part.renameSync(target.path);
    } on ModelDownloadException {
      rethrow;
    } on FileSystemException catch (error) {
      throw ModelDownloadException(
        ModelDownloadFailure.storage,
        error.osError?.message ?? error.message,
      );
    } on Object catch (error) {
      if (cancel?.isCancelled ?? false) {
        throw const ModelDownloadException(
          ModelDownloadFailure.cancelled,
          'cancelled',
        );
      }
      if (error is IOException || error is http.ClientException) {
        throw ModelDownloadException(
          ModelDownloadFailure.network,
          error.toString(),
        );
      }
      rethrow;
    } finally {
      cancel?.removeOnCancel(closeClient);
      client.close();
    }
  }

  Future<void> _fetch(
    ModelSource source,
    File part,
    int offset,
    http.Client client,
    void Function(int received, int total)? onProgress,
    CancelToken? cancel,
  ) async {
    final request = http.Request('GET', source.url);
    if (offset > 0) request.headers['range'] = 'bytes=$offset-';
    final response = await client.send(request);
    _checkCancelled(cancel);
    var received = offset;
    final FileMode mode;
    if (response.statusCode == HttpStatus.partialContent && offset > 0) {
      mode = FileMode.append;
    } else if (response.statusCode == HttpStatus.ok) {
      // The server sent the whole file; start over.
      received = 0;
      mode = FileMode.write;
    } else {
      throw ModelDownloadException(
        ModelDownloadFailure.network,
        'HTTP ${response.statusCode}',
      );
    }
    final sink = part.openWrite(mode: mode);
    try {
      var reported = DateTime.fromMillisecondsSinceEpoch(0);
      await for (final chunk in response.stream) {
        _checkCancelled(cancel);
        sink.add(chunk);
        received += chunk.length;
        final now = DateTime.now();
        if (now.difference(reported).inMilliseconds >= 200) {
          reported = now;
          onProgress?.call(received, source.size);
        }
      }
      onProgress?.call(received, source.size);
    } finally {
      await sink.close();
    }
  }

  Future<void> _verify(ModelSource source, File part) async {
    final length = part.lengthSync();
    if (length != source.size) {
      // Too short: the connection ended early; the next try continues.
      if (length < source.size) {
        throw ModelDownloadException(
          ModelDownloadFailure.network,
          'incomplete: $length of ${source.size} bytes',
        );
      }
      part.deleteSync();
      throw const ModelDownloadException(
        ModelDownloadFailure.integrity,
        'larger than expected',
      );
    }
    final digest = await sha256.bind(part.openRead()).first;
    if (digest.toString() != source.sha256) {
      part.deleteSync();
      throw const ModelDownloadException(
        ModelDownloadFailure.integrity,
        'digest mismatch',
      );
    }
  }

  static void _checkCancelled(CancelToken? cancel) {
    if (cancel?.isCancelled ?? false) {
      throw const ModelDownloadException(
        ModelDownloadFailure.cancelled,
        'cancelled',
      );
    }
  }
}
