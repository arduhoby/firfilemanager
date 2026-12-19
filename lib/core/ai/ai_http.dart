import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'ai_exception.dart';

/// A model service that answered with an HTTP error.
class AiHttpException extends AiException {
  const AiHttpException(
    this.status,
    this.body,
    String message, {
    super.retryAfter,
  }) : super(AiErrorCode.serverError, message);

  final int status;

  /// What the service wrote, without the key.
  final String body;
}

/// The JSON requests every backend sends. Network errors leave here only as
/// an [AiException], and the key never appears in one.
class AiHttp {
  AiHttp({String? authorization, String? apiKey, this.headers = const {}})
    : _authorization = authorization,
      _apiKey = apiKey;

  /// The Authorization header; null for a service without a key.
  final String? _authorization;

  /// The key of a service that wants it in a header of its own.
  final String? _apiKey;

  /// What every request carries besides; nothing secret.
  final Map<String, String> headers;
  final HttpClient _http = HttpClient();
  final Set<HttpClientRequest> _open = {};

  /// Posts [body] to [uri]; without a [body] it only reads.
  Future<Map<String, Object?>> json(
    Uri uri, {
    Map<String, Object?>? body,
    required Duration timeout,
  }) async {
    try {
      return await _send(uri, body).timeout(timeout);
    } on TimeoutException {
      throw AiException(
        AiErrorCode.timeout,
        'no answer within ${timeout.inSeconds}s',
      );
    } on SocketException catch (error) {
      throw AiException(
        AiErrorCode.unreachable,
        'model service unreachable: ${error.message}',
      );
    } on TlsException catch (error) {
      throw AiException(
        AiErrorCode.unreachable,
        'no secure connection to the model service: ${error.message}',
      );
    } on HttpException catch (error) {
      throw AiException(
        AiErrorCode.serverError,
        'model service connection failed: ${error.message}',
      );
    }
  }

  Future<Map<String, Object?>> _send(
    Uri uri,
    Map<String, Object?>? body,
  ) async {
    final request = body == null
        ? await _http.getUrl(uri)
        : await _http.postUrl(uri);
    _open.add(request);
    final String text;
    final HttpClientResponse response;
    try {
      // The question and the key go to no address but this one.
      request.followRedirects = false;
      headers.forEach(request.headers.set);
      if (_apiKey case final key?) request.headers.set('x-api-key', key);
      if (_authorization case final authorization?) {
        request.headers.set(HttpHeaders.authorizationHeader, authorization);
      }
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.add(utf8.encode(jsonEncode(body)));
      }
      response = await request.close();
      text = await response
          .transform(const Utf8Decoder(allowMalformed: true))
          .join();
    } finally {
      _open.remove(request);
    }
    if (response.statusCode != 200) {
      final wait = int.tryParse(
        response.headers.value(HttpHeaders.retryAfterHeader) ?? '',
      );
      // The message goes to the log; some services repeat the key they got.
      final key = _apiKey ?? _authorization?.split(' ').last ?? '';
      final shown = key.isEmpty ? text : text.replaceAll(key, '<key>');
      throw AiHttpException(
        response.statusCode,
        shown,
        'model service answered HTTP ${response.statusCode}: '
        '${shown.length > 300 ? shown.substring(0, 300) : shown}',
        retryAfter: wait == null ? null : Duration(seconds: wait),
      );
    }
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map) return decoded.cast<String, Object?>();
      // Some services list their models without anything around the list.
      if (decoded is List) return {'data': decoded};
    } on FormatException {
      // Told below.
    }
    throw const AiException(
      AiErrorCode.serverError,
      'model service answer is not JSON',
    );
  }

  /// Drops every request still waiting for an answer; each throws
  /// [AiErrorCode.cancelled]. Closing the connection also makes a local
  /// server stop generating.
  void cancel() {
    for (final request in _open.toList()) {
      request.abort(
        const AiException(AiErrorCode.cancelled, 'stopped by the user'),
      );
    }
    _open.clear();
  }

  void close() => _http.close(force: true);
}

/// The arguments of a tool call, as an object or as JSON text. A model that
/// writes broken JSON yields no arguments, which the tool's own check then
/// rejects.
Map<String, Object?> parseToolArguments(Object? raw) {
  if (raw is Map) return raw.cast<String, Object?>();
  if (raw is String && raw.isNotEmpty) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return decoded.cast<String, Object?>();
    } on FormatException {
      return const {};
    }
  }
  return const {};
}
