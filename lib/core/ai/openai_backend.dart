import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'ai_backend.dart';
import 'ai_exception.dart';
import 'ai_models.dart';

/// Asks any service that speaks the OpenAI chat-completions format.
class OpenAiBackend implements AiBackend {
  OpenAiBackend({
    required this.baseUri,
    this.model,
    String? authorization,
    this.timeout = const Duration(minutes: 3),
    this.maxTokens = 1024,
  }) : _authorization = authorization;

  /// The address the service's documentation gives, such as
  /// `https://api.openai.com/v1`.
  final Uri baseUri;

  /// The model to ask; null for a server that runs only one.
  final String? model;

  /// The Authorization header; null for a service without a key.
  final String? _authorization;
  final Duration timeout;

  /// The longest answer: tool calls and short replies fit easily; a model
  /// that rambles is cut off instead of writing for minutes.
  final int maxTokens;
  final HttpClient _http = HttpClient();
  final Set<HttpClientRequest> _open = {};

  /// Drops every request still waiting for an answer; each throws
  /// [AiErrorCode.cancelled]. Closing the connection also makes a local
  /// server stop generating.
  @override
  void cancel() {
    for (final request in _open.toList()) {
      request.abort(
        const AiException(AiErrorCode.cancelled, 'stopped by the user'),
      );
    }
    _open.clear();
  }

  /// [extra] adds fields that only this service knows.
  @override
  Future<AiReply> chat(
    List<AiMessage> messages, {
    List<AiToolSpec> tools = const [],
    double temperature = 0,
    Map<String, Object?> extra = const {},
  }) async {
    final body = jsonEncode({
      if (model != null) 'model': model,
      'messages': [for (final message in messages) message.toJson()],
      if (tools.isNotEmpty) 'tools': [for (final tool in tools) tool.toJson()],
      'temperature': temperature,
      'max_tokens': maxTokens,
      ...extra,
    });
    final Map<String, Object?> json;
    try {
      json = await _post(body).timeout(timeout);
    } on TimeoutException {
      throw AiException(
        AiErrorCode.timeout,
        'no answer within ${timeout.inSeconds}s',
      );
    } on SocketException catch (error) {
      throw AiException(
        AiErrorCode.serverError,
        'model service unreachable: ${error.message}',
      );
    } on HttpException catch (error) {
      throw AiException(
        AiErrorCode.serverError,
        'model service connection failed: ${error.message}',
      );
    }
    return _parseReply(json);
  }

  Uri get _endpoint => baseUri.replace(
    pathSegments: [
      ...baseUri.pathSegments.where((segment) => segment.isNotEmpty),
      'chat',
      'completions',
    ],
  );

  Future<Map<String, Object?>> _post(String body) async {
    final request = await _http.postUrl(_endpoint);
    _open.add(request);
    final String text;
    final HttpClientResponse response;
    try {
      request.headers.contentType = ContentType.json;
      if (_authorization case final authorization?) {
        request.headers.set(HttpHeaders.authorizationHeader, authorization);
      }
      request.add(utf8.encode(body));
      response = await request.close();
      text = await response.transform(utf8.decoder).join();
    } finally {
      _open.remove(request);
    }
    if (response.statusCode != 200) {
      // The message goes to the log; some services repeat the key they got.
      final key = _authorization?.split(' ').last ?? '';
      final shown = key.isEmpty ? text : text.replaceAll(key, '<key>');
      throw AiException(
        AiErrorCode.serverError,
        'model service answered HTTP ${response.statusCode}: '
        '${shown.length > 300 ? shown.substring(0, 300) : shown}',
      );
    }
    try {
      return (jsonDecode(text) as Map).cast<String, Object?>();
    } on FormatException {
      throw const AiException(
        AiErrorCode.serverError,
        'model service answer is not JSON',
      );
    }
  }

  static AiReply _parseReply(Map<String, Object?> json) {
    final choices = json['choices'];
    if (choices is! List || choices.isEmpty) {
      throw const AiException(
        AiErrorCode.serverError,
        'model service answer has no choices',
      );
    }
    final message = ((choices.first as Map)['message'] as Map?) ?? const {};
    final calls = <AiToolCall>[];
    final rawCalls = message['tool_calls'];
    if (rawCalls is List) {
      for (final (index, raw) in rawCalls.indexed) {
        final function = (raw as Map)['function'] as Map? ?? const {};
        calls.add(
          AiToolCall(
            id: raw['id'] as String? ?? 'call_$index',
            name: function['name'] as String? ?? '',
            arguments: _arguments(function['arguments']),
          ),
        );
      }
    }
    final usage = json['usage'] as Map?;
    final details = usage?['prompt_tokens_details'] as Map?;
    return AiReply(
      text: message['content'] as String? ?? '',
      toolCalls: calls,
      promptTokens: usage?['prompt_tokens'] as int?,
      cachedPromptTokens: details?['cached_tokens'] as int?,
    );
  }

  /// Tool arguments arrive as a JSON string; a model that writes broken JSON
  /// yields no arguments, which the tool's own check then rejects.
  static Map<String, Object?> _arguments(Object? raw) {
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

  void close() => _http.close(force: true);
}
