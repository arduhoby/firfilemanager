import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'ai_exception.dart';
import 'ai_models.dart';

/// Sends a conversation to llama-server's OpenAI-compatible endpoint.
class LocalModelClient {
  LocalModelClient({
    required this.baseUri,
    required String authorization,
    this.timeout = const Duration(minutes: 3),
    this.maxTokens = 1024,
  }) : _authorization = authorization;

  final Uri baseUri;
  final String _authorization;
  final Duration timeout;

  /// The longest answer: tool calls and short replies fit easily; a model
  /// that rambles is cut off instead of writing for minutes.
  final int maxTokens;
  final HttpClient _http = HttpClient();
  final Set<HttpClientRequest> _open = {};

  /// Drops every request still waiting for an answer; each throws
  /// [AiErrorCode.cancelled]. Closing the connection also makes llama-server
  /// stop generating.
  void cancel() {
    for (final request in _open.toList()) {
      request.abort(
        const AiException(AiErrorCode.cancelled, 'stopped by the user'),
      );
    }
    _open.clear();
  }

  /// One reply to [messages]. With [tools] the model may answer with tool
  /// calls instead of text; nothing runs here, the caller decides.
  ///
  /// Thinking is off by default: on the tool tests it made answers four
  /// times slower without making them better.
  Future<AiReply> chat(
    List<AiMessage> messages, {
    List<AiToolSpec> tools = const [],
    bool thinking = false,
    double temperature = 0,
  }) async {
    final body = jsonEncode({
      'messages': [for (final message in messages) message.toJson()],
      if (tools.isNotEmpty) 'tools': [for (final tool in tools) tool.toJson()],
      'temperature': temperature,
      'max_tokens': maxTokens,
      // Reuse the cached prompt prefix: the tool definitions are the same
      // on every request and are most of the prompt.
      'cache_prompt': true,
      'chat_template_kwargs': {'enable_thinking': thinking},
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
        'llama-server unreachable: ${error.message}',
      );
    } on HttpException catch (error) {
      throw AiException(
        AiErrorCode.serverError,
        'llama-server connection failed: ${error.message}',
      );
    }
    return _parseReply(json);
  }

  Future<Map<String, Object?>> _post(String body) async {
    final request = await _http.postUrl(
      baseUri.resolve('/v1/chat/completions'),
    );
    _open.add(request);
    final String text;
    final HttpClientResponse response;
    try {
      request.headers
        ..contentType = ContentType.json
        ..set(HttpHeaders.authorizationHeader, _authorization);
      request.add(utf8.encode(body));
      response = await request.close();
      text = await response.transform(utf8.decoder).join();
    } finally {
      _open.remove(request);
    }
    if (response.statusCode != 200) {
      throw AiException(
        AiErrorCode.serverError,
        'llama-server answered HTTP ${response.statusCode}: '
        '${text.length > 300 ? text.substring(0, 300) : text}',
      );
    }
    try {
      return (jsonDecode(text) as Map).cast<String, Object?>();
    } on FormatException {
      throw const AiException(
        AiErrorCode.serverError,
        'llama-server answer is not JSON',
      );
    }
  }

  static AiReply _parseReply(Map<String, Object?> json) {
    final choices = json['choices'];
    if (choices is! List || choices.isEmpty) {
      throw const AiException(
        AiErrorCode.serverError,
        'llama-server answer has no choices',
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
