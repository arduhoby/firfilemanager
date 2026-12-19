import 'dart:convert';
import 'dart:io';

import 'package:fir_file_manager/core/ai/ai_exception.dart';
import 'package:fir_file_manager/core/ai/ai_http.dart';
import 'package:fir_file_manager/core/ai/ai_models.dart';
import 'package:fir_file_manager/core/ai/claude_backend.dart';
import 'package:fir_file_manager/core/ai/custom_service_client.dart';
import 'package:flutter_test/flutter_test.dart';

const _key = 'sk-ant-very-secret';

/// Answers the way Anthropic's documentation describes; it was not recorded
/// from the real service.
class _Claude {
  late HttpServer _http;
  final paths = <String>[];
  final headers = <Map<String, String?>>[];
  final bodies = <Map<String, Object?>>[];
  int status = 200;
  Map<String, Object?> answer = _message([
    {'type': 'text', 'text': 'Merhaba'},
  ]);

  Uri get uri => Uri.parse('http://127.0.0.1:${_http.port}/v1');

  Future<void> open() async {
    _http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _http.listen((request) async {
      paths.add(request.uri.path);
      headers.add({
        for (final name in [
          'x-api-key',
          'authorization',
          'anthropic-version',
          'anthropic-beta',
        ])
          name: request.headers.value(name),
      });
      final body = await utf8.decoder.bind(request).join();
      bodies.add((jsonDecode(body) as Map).cast<String, Object?>());
      request.response
        ..statusCode = status
        ..write(jsonEncode(answer));
      await request.response.close();
    });
  }

  Future<void> close() => _http.close(force: true);
}

Map<String, Object?> _message(
  List<Object?> content, {
  String stop = 'end_turn',
}) => {
  'content': content,
  'stop_reason': stop,
  'usage': {
    'input_tokens': 10,
    'cache_read_input_tokens': 200,
    'cache_creation_input_tokens': 5,
  },
};

const _tools = [
  AiToolSpec(name: 'a', description: 'A', parameters: {'type': 'object'}),
  AiToolSpec(name: 'b', description: 'B', parameters: {'type': 'object'}),
];

void main() {
  late _Claude claude;
  setUp(() async {
    claude = _Claude();
    await claude.open();
  });
  tearDown(() => claude.close());

  ClaudeBackend backend({String model = 'claude-opus-5-5'}) {
    final backend = ClaudeBackend(
      baseUri: claude.uri,
      model: model,
      apiKey: _key,
      timeout: const Duration(seconds: 5),
    );
    addTearDown(backend.close);
    return backend;
  }

  const question = [AiMessage.system('Kurallar'), AiMessage.user('selam')];
  Matcher fails(AiErrorCode code) =>
      throwsA(isA<AiException>().having((e) => e.code, 'code', code));

  test('asks in the form of the Messages API', () async {
    final reply = await backend().chat(question, tools: _tools);

    expect(reply.text, 'Merhaba');
    expect((reply.promptTokens, reply.cachedPromptTokens), (215, 200));
    expect(claude.paths, ['/v1/messages']);
    expect(claude.headers.single, {
      'x-api-key': _key,
      'authorization': null,
      'anthropic-version': '2026-10-21',
      'anthropic-beta': 'server-side-fallback-2026-07-01',
    });
    expect(claude.bodies.single, {
      'model': 'claude-opus-5-5',
      'max_tokens': 16000,
      'fallbacks': 'default',
      'system': 'Kurallar',
      'tools': [
        {
          'name': 'a',
          'description': 'A',
          'input_schema': {'type': 'object'},
        },
        {
          'name': 'b',
          'description': 'B',
          'input_schema': {'type': 'object'},
          'cache_control': {'type': 'ephemeral'},
        },
      ],
      'messages': [
        {'role': 'user', 'content': 'selam'},
      ],
    });
  });

  test('a model without a fallback is not asked for one', () async {
    await backend(model: 'claude-haiku-5-5').chat(question);

    expect(claude.headers.single['anthropic-beta'], isNull);
    expect(claude.bodies.single, isNot(contains('fallbacks')));
  });

  test('thinking goes back unchanged with all tool results', () async {
    final content = [
      {'type': 'thinking', 'thinking': '', 'signature': 'abc=='},
      {'type': 'tool_use', 'id': '1', 'name': 'a', 'input': <String, int>{}},
      {
        'type': 'tool_use',
        'id': '2',
        'name': 'b',
        'input': {'x': 'ş'},
      },
    ];
    claude.answer = _message(content, stop: 'tool_use');
    final asked = backend();
    final reply = await asked.chat(question, tools: _tools);
    expect(
      [for (final c in reply.toolCalls) (c.id, c.name, c.arguments['x'])],
      [('1', 'a', null), ('2', 'b', 'ş')],
    );

    await asked.chat([
      ...question,
      AiMessage(
        role: AiRole.assistant,
        toolCalls: reply.toolCalls,
        native: reply.native,
      ),
      const AiMessage.toolResult('1', 'bir'),
      const AiMessage.toolResult('2', 'iki'),
    ], tools: _tools);

    expect(claude.bodies.last['messages'], [
      {'role': 'user', 'content': 'selam'},
      {'role': 'assistant', 'content': content},
      {
        'role': 'user',
        'content': [
          {'type': 'tool_result', 'tool_use_id': '1', 'content': 'bir'},
          {'type': 'tool_result', 'tool_use_id': '2', 'content': 'iki'},
        ],
      },
    ]);
  });

  test('a history that starts with an answer starts with the user', () async {
    await backend().chat(const [
      AiMessage(role: AiRole.assistant, content: 'eski'),
      AiMessage.user('bir'),
      AiMessage(role: AiRole.assistant, content: 'iki'),
      AiMessage.user('üç'),
    ]);

    expect(claude.bodies.single['messages'], [
      {'role': 'user', 'content': 'bir'},
      {
        'role': 'assistant',
        'content': [
          {'type': 'text', 'text': 'iki'},
        ],
      },
      {'role': 'user', 'content': 'üç'},
    ]);
  });

  test('a refusal and a full context are told', () async {
    claude.answer = _message([], stop: 'refusal');
    await expectLater(backend().chat(question), fails(AiErrorCode.refused));

    claude.answer = _message([], stop: 'model_context_window_exceeded');
    await expectLater(backend().chat(question), fails(AiErrorCode.tooLong));
  });

  test('a tool call cut off by the limit is not proposed', () async {
    claude.answer = _message([
      {'type': 'tool_use', 'id': '1', 'name': 'a', 'input': <String, int>{}},
    ], stop: 'max_tokens');

    expect((await backend().chat(question, tools: _tools)).toolCalls, isEmpty);
  });

  test('errors are told apart, without the key', () async {
    for (final (status, text, code) in [
      (400, 'Your credit balance is too low', AiErrorCode.outOfCredit),
      (400, 'prompt is too long: 1200000 tokens', AiErrorCode.tooLong),
      (401, 'invalid x-api-key', AiErrorCode.keyRejected),
      (404, 'model: x', AiErrorCode.modelRemoved),
      (529, 'Overloaded', AiErrorCode.serverError),
    ]) {
      claude
        ..status = status
        ..answer = {
          'type': 'error',
          'error': {'message': '$text $_key'},
        };
      try {
        await backend().chat(question);
        fail('HTTP $status was not told');
      } on AiHttpException catch (error) {
        expect('$error${error.body}', isNot(contains(_key)));
        expect(explainServiceError(error).code, code, reason: text);
      }
    }
  });
}
