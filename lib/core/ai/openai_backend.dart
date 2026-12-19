import 'ai_backend.dart';
import 'ai_exception.dart';
import 'ai_http.dart';
import 'ai_models.dart';

/// Asks any service that speaks the OpenAI chat-completions format.
class OpenAiBackend implements AiBackend {
  OpenAiBackend({
    required this.baseUri,
    this.model,
    String? authorization,
    this.timeout = const Duration(minutes: 3),
    this.maxTokens = 1024,
    this.refusedFields = const {},
  }) : _http = AiHttp(authorization: authorization);

  /// The address the service's documentation gives, such as
  /// `https://api.openai.com/v1`.
  final Uri baseUri;

  /// The model to ask; null for a server that runs only one.
  final String? model;

  final Duration timeout;

  /// The longest answer: tool calls and short replies fit easily; a model
  /// that rambles is cut off instead of writing for minutes.
  final int maxTokens;
  final AiHttp _http;

  /// Fields a service may refuse; the answer comes without them too.
  static const optionalFields = {'temperature', 'max_tokens'};

  /// Those of the [optionalFields] this service refuses.
  final Set<String> refusedFields;

  @override
  void cancel() => _http.cancel();

  /// [extra] adds fields that only this service knows.
  @override
  Future<AiReply> chat(
    List<AiMessage> messages, {
    List<AiToolSpec> tools = const [],
    double temperature = 0,
    Map<String, Object?> extra = const {},
  }) async {
    final json = await _http.json(
      _endpoint,
      timeout: timeout,
      body: {
        if (model != null) 'model': model,
        'messages': [for (final message in messages) message.toJson()],
        if (tools.isNotEmpty)
          'tools': [for (final tool in tools) tool.toJson()],
        if (!refusedFields.contains('temperature')) 'temperature': temperature,
        if (!refusedFields.contains('max_tokens')) 'max_tokens': maxTokens,
        ...extra,
      },
    );
    return _parseReply(json);
  }

  Uri get _endpoint => baseUri.replace(
    pathSegments: [
      ...baseUri.pathSegments.where((segment) => segment.isNotEmpty),
      'chat',
      'completions',
    ],
  );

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
            arguments: parseToolArguments(function['arguments']),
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

  void close() => _http.close();
}
