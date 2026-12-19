import 'ai_backend.dart';
import 'ai_exception.dart';
import 'ai_http.dart';
import 'ai_models.dart';

/// Asks a Claude model through Anthropic's own Messages API. There is no
/// official SDK for Dart, so this speaks plain HTTP.
class ClaudeBackend implements AiBackend {
  ClaudeBackend({
    required this.baseUri,
    required this.model,
    String? apiKey,
    this.timeout = const Duration(minutes: 3),
    this.maxTokens = 16000,
  }) : _http = AiHttp(
         apiKey: apiKey,
         headers: {
           ...versionHeader,
           if (_canFallBack(model)) 'anthropic-beta': _fallbackBeta,
         },
       );

  /// Every request names the version of the API it was written for.
  static const versionHeader = {'anthropic-version': '2026-10-21'};

  static const _fallbackBeta = 'server-side-fallback-2026-07-01';

  /// The models that may decline a harmless question and can then hand it to
  /// another Claude model within the same request.
  static bool _canFallBack(String model) => const {
    'claude-fable-5-2',
    'claude-fable-5-1',
    'claude-opus-5-5',
    'claude-opus-5',
    'claude-sonnet-5-5',
  }.contains(model);

  /// `https://api.anthropic.com/v1`.
  final Uri baseUri;
  final String model;
  final Duration timeout;

  /// The longest answer, the model's thinking included.
  final int maxTokens;
  final AiHttp _http;

  @override
  void cancel() => _http.cancel();

  @override
  Future<AiReply> chat(
    List<AiMessage> messages, {
    List<AiToolSpec> tools = const [],
  }) async {
    final system = [
      for (final message in messages)
        if (message.role == AiRole.system) message.content,
    ].join('\n\n');
    final json = await _http.json(
      baseUri.replace(pathSegments: [...baseUri.pathSegments, 'messages']),
      timeout: timeout,
      body: {
        'model': model,
        'max_tokens': maxTokens,
        if (_canFallBack(model)) 'fallbacks': 'default',
        if (system.isNotEmpty) 'system': system,
        if (tools.isNotEmpty)
          'tools': [
            for (final tool in tools)
              {
                'name': tool.name,
                'description': tool.description,
                'input_schema': tool.parameters,
                // The tools are long and always the same; what is read from
                // the cache costs a fraction.
                if (identical(tool, tools.last))
                  'cache_control': {'type': 'ephemeral'},
              },
          ],
        'messages': _conversation(messages),
      },
    );
    return _parseReply(json);
  }

  static List<Map<String, Object?>> _conversation(List<AiMessage> messages) {
    final turns = <Map<String, Object?>>[];
    for (final message in messages) {
      switch (message.role) {
        case AiRole.system:
          break;
        case AiRole.user:
          turns.add({'role': 'user', 'content': message.content});
        case AiRole.assistant:
          // A conversation starts with the user.
          if (turns.isEmpty) break;
          turns.add({
            'role': 'assistant',
            // Thinking must go back exactly as it came.
            'content':
                message.native ??
                [
                  if (message.content.isNotEmpty)
                    {'type': 'text', 'text': message.content},
                  for (final call in message.toolCalls)
                    {
                      'type': 'tool_use',
                      'id': call.id,
                      'name': call.name,
                      'input': call.arguments,
                    },
                ],
          });
        case AiRole.tool:
          final result = {
            'type': 'tool_result',
            'tool_use_id': message.toolCallId,
            'content': message.content,
          };
          // All results of one turn belong into one message.
          if (turns.lastOrNull?['content'] case final List<Object?> results
              when turns.last['role'] == 'user') {
            results.add(result);
          } else {
            turns.add({
              'role': 'user',
              'content': <Object?>[result],
            });
          }
      }
    }
    return turns;
  }

  static AiReply _parseReply(Map<String, Object?> json) {
    final content = json['content'];
    final stop = json['stop_reason'];
    if (stop == 'refusal') {
      throw AiException(
        AiErrorCode.refused,
        'the model declined: ${json['stop_details']}',
      );
    }
    if (stop == 'model_context_window_exceeded') {
      throw const AiException(AiErrorCode.tooLong, 'context window is full');
    }
    if (content is! List) {
      throw const AiException(
        AiErrorCode.serverError,
        'Claude answer has no content',
      );
    }
    final usage = json['usage'] as Map? ?? const {};
    int tokens(String name) => usage[name] as int? ?? 0;
    final cached = tokens('cache_read_input_tokens');
    return AiReply(
      text: [
        for (final block in content)
          if (block case {'type': 'text', 'text': final String text}) text,
      ].join(),
      toolCalls: [
        // A call cut off by the limit may miss half of its arguments.
        if (stop != 'max_tokens')
          for (final block in content)
            if (block case {
              'type': 'tool_use',
              'id': final String id,
              'name': final String name,
            })
              AiToolCall(
                id: id,
                name: name,
                arguments: parseToolArguments(block['input']),
              ),
      ],
      native: content,
      promptTokens:
          tokens('input_tokens') +
          tokens('cache_creation_input_tokens') +
          cached,
      cachedPromptTokens: cached,
    );
  }

  void close() => _http.close();
}
