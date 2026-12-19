import 'ai_backend.dart';
import 'ai_exception.dart';
import 'ai_http.dart';
import 'ai_models.dart';

/// Where Ollama listens unless its user moved it.
final defaultOllamaUri = Uri.parse('http://127.0.0.1:11434');

/// A model Ollama has.
class OllamaModel {
  const OllamaModel({
    required this.name,
    this.canUseTools = true,
    this.runsInCloud = false,
  });

  final String name;

  /// The assistant works through tools; a model without them cannot help.
  final bool canUseTools;

  /// Ollama only passes the question on to a service on the internet.
  final bool runsInCloud;
}

/// Asks a model of the Ollama on this computer, through Ollama's own API:
/// its OpenAI-compatible one cannot set the context, and the default is too
/// small for the tool definitions.
class OllamaBackend implements AiBackend {
  OllamaBackend({
    required this.model,
    Uri? baseUri,
    this.timeout = const Duration(minutes: 3),
    this.contextTokens = 8192,
    this.maxTokens = 1024,
  }) : _baseUri = baseUri ?? defaultOllamaUri;

  final String model;
  final Uri _baseUri;
  final Duration timeout;

  /// All tools, the history and the answer together.
  final int contextTokens;

  /// The longest answer; a model that rambles is cut off.
  final int maxTokens;
  final AiHttp _http = AiHttp();

  @override
  void cancel() => _http.cancel();

  @override
  Future<AiReply> chat(
    List<AiMessage> messages, {
    List<AiToolSpec> tools = const [],
  }) async {
    final json = await _ask(messages, tools, thinking: false);
    final reply = _parseReply(json);
    // Some models write nothing until the limit when they may not think.
    final stuck =
        json['done_reason'] == 'length' &&
        reply.text.trim().isEmpty &&
        reply.toolCalls.isEmpty;
    if (!stuck) return reply;
    return _parseReply(await _ask(messages, tools, thinking: true));
  }

  Future<Map<String, Object?>> _ask(
    List<AiMessage> messages,
    List<AiToolSpec> tools, {
    required bool thinking,
  }) async {
    try {
      return await _http.json(
        _baseUri.resolve('/api/chat'),
        timeout: timeout,
        body: {
          'model': model,
          'messages': [for (final message in messages) _message(message)],
          if (tools.isNotEmpty)
            'tools': [for (final tool in tools) tool.toJson()],
          'stream': false,
          // Thinking made answers four times slower without making them
          // better.
          if (!thinking) 'think': false,
          // Otherwise Ollama drops the start of a long conversation without
          // saying so, and answers as if it had read it.
          'truncate': false,
          'options': {
            'num_ctx': contextTokens,
            'num_predict': maxTokens,
            'temperature': 0,
          },
        },
      );
    } on AiHttpException catch (error) {
      throw switch (error) {
        AiHttpException(status: 404) => AiException(
          AiErrorCode.modelRemoved,
          error.message,
        ),
        _ when error.body.contains('exceed_context_size') => AiException(
          AiErrorCode.tooLong,
          error.message,
        ),
        _ => error,
      };
    }
  }

  /// Ollama takes tool arguments as an object, not as JSON text.
  static Map<String, Object?> _message(AiMessage message) => {
    'role': message.role.name,
    'content': message.content,
    if (message.toolCalls.isNotEmpty)
      'tool_calls': [
        for (final call in message.toolCalls)
          {
            'id': call.id,
            'function': {'name': call.name, 'arguments': call.arguments},
          },
      ],
    if (message.toolCallId != null) 'tool_call_id': message.toolCallId,
  };

  static AiReply _parseReply(Map<String, Object?> json) {
    final message = json['message'];
    if (message is! Map) {
      throw const AiException(
        AiErrorCode.serverError,
        'Ollama answer has no message',
      );
    }
    final rawCalls = message['tool_calls'];
    return AiReply(
      text: message['content'] as String? ?? '',
      toolCalls: [
        if (rawCalls is List)
          for (final (index, raw) in rawCalls.indexed)
            if (raw case {'function': final Map<Object?, Object?> function})
              AiToolCall(
                id: raw['id'] as String? ?? 'call_$index',
                name: function['name'] as String? ?? '',
                arguments: parseToolArguments(function['arguments']),
              ),
      ],
      promptTokens: json['prompt_eval_count'] as int?,
    );
  }

  void close() => _http.close();
}

/// The chat models of the Ollama at [baseUri]; null when it does not answer,
/// because it is closed or not installed.
Future<List<OllamaModel>?> findOllamaModels({
  Uri? baseUri,
  Duration timeout = const Duration(seconds: 3),
}) async {
  final base = baseUri ?? defaultOllamaUri;
  final http = AiHttp();
  try {
    final json = await http.json(base.resolve('/api/tags'), timeout: timeout);
    final found = <OllamaModel>[];
    for (final raw in json['models'] as List? ?? const <Object?>[]) {
      if (raw case {'name': final String name}) {
        // Older versions list the abilities only with the model's details.
        final abilities =
            raw['capabilities'] ??
            (await http.json(
              base.resolve('/api/show'),
              body: {'model': name},
              timeout: timeout,
            ))['capabilities'];
        if (abilities is List && !abilities.contains('completion')) continue;
        found.add(
          OllamaModel(
            name: name,
            canUseTools: abilities is List && abilities.contains('tools'),
            runsInCloud: (raw['remote_host'] as String? ?? '').isNotEmpty,
          ),
        );
      }
    }
    return found..sort((a, b) => a.name.compareTo(b.name));
  } on AiException {
    return null;
  } finally {
    http.close();
  }
}
