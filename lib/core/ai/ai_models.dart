/// The messages, tools and replies exchanged with a model.
///
/// Their JSON is the OpenAI chat-completions format.
library;

import 'dart:convert';

enum AiRole { system, user, assistant, tool }

/// One message of a conversation with the model.
class AiMessage {
  const AiMessage({
    required this.role,
    this.content = '',
    this.toolCalls = const [],
    this.toolCallId,
    this.native,
  });

  const AiMessage.system(String text)
    : this(role: AiRole.system, content: text);

  const AiMessage.user(String text) : this(role: AiRole.user, content: text);

  /// The result of [AiToolCall] [callId], sent back to the model.
  const AiMessage.toolResult(String callId, String result)
    : this(role: AiRole.tool, content: result, toolCallId: callId);

  final AiRole role;
  final String content;

  /// The tools the model asked for, on an assistant message.
  final List<AiToolCall> toolCalls;

  /// The call this message answers, on a tool message.
  final String? toolCallId;

  /// The [AiReply.native] this assistant message came from.
  final Object? native;

  Map<String, Object?> toJson() => {
    'role': role.name,
    'content': content,
    if (toolCalls.isNotEmpty)
      'tool_calls': [for (final call in toolCalls) call.toJson()],
    if (toolCallId != null) 'tool_call_id': toolCallId,
  };
}

/// A tool the model may call: its name, what it does, and a JSON schema for
/// its arguments.
class AiToolSpec {
  const AiToolSpec({
    required this.name,
    required this.description,
    required this.parameters,
  });

  final String name;
  final String description;

  /// A JSON schema object (`{"type": "object", "properties": …}`).
  final Map<String, Object?> parameters;

  Map<String, Object?> toJson() => {
    'type': 'function',
    'function': {
      'name': name,
      'description': description,
      'parameters': parameters,
    },
  };
}

/// A tool call the model proposed. The app decides whether it runs.
class AiToolCall {
  const AiToolCall({
    required this.id,
    required this.name,
    required this.arguments,
  });

  final String id;
  final String name;
  final Map<String, Object?> arguments;

  Map<String, Object?> toJson() => {
    'id': id,
    'type': 'function',
    // The format wants the arguments as JSON text, not as an object.
    'function': {'name': name, 'arguments': jsonEncode(arguments)},
  };
}

/// What the model answered: text, tool calls, or both.
class AiReply {
  const AiReply({
    required this.text,
    required this.toolCalls,
    this.promptTokens,
    this.cachedPromptTokens,
    this.native,
  });

  final String text;
  final List<AiToolCall> toolCalls;
  final int? promptTokens;

  /// Prompt tokens served from the server's cache. The fixed tool
  /// definitions should come from here after the first request.
  final int? cachedPromptTokens;

  /// The answer as the service wrote it, for one that wants it back unchanged
  /// with the tool results. Only its own backend reads it.
  final Object? native;
}
