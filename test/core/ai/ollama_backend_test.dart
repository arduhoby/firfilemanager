import 'dart:convert';
import 'dart:io';

import 'package:fir_file_manager/core/ai/ai_backend.dart';
import 'package:fir_file_manager/core/ai/ai_exception.dart';
import 'package:fir_file_manager/core/ai/ai_models.dart';
import 'package:fir_file_manager/core/ai/local_model_service.dart';
import 'package:fir_file_manager/core/ai/ollama_backend.dart';
import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers like Ollama 0.33.0 did in the trials.
class _Ollama {
  late HttpServer _http;
  final bodies = <String, List<Map<String, Object?>>>{};
  final answers = <String, (int, Object?)>{};

  /// Answers given once, before the one in [answers].
  final first = <String, List<(int, Object?)>>{};

  Uri get uri => Uri.parse('http://127.0.0.1:${_http.port}');

  Future<void> open() async {
    _http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _http.listen((request) async {
      final text = await utf8.decoder.bind(request).join();
      if (text.isNotEmpty) {
        bodies
            .putIfAbsent(request.uri.path, () => [])
            .add((jsonDecode(text) as Map).cast<String, Object?>());
      }
      final once = first[request.uri.path] ?? [];
      final (status, body) = once.isNotEmpty
          ? once.removeAt(0)
          : answers[request.uri.path] ?? (404, null);
      request.response
        ..statusCode = status
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(body));
      await request.response.close();
    });
  }

  Future<void> close() => _http.close(force: true);
}

class _Settings extends Settings {
  _Settings(this._model);
  final String? _model;

  @override
  SettingsState build() => SettingsState(loaded: true, aiOllamaModel: _model);
}

void main() {
  late _Ollama ollama;

  setUp(() async {
    ollama = _Ollama();
    await ollama.open();
  });
  tearDown(() => ollama.close());

  OllamaBackend backend({Duration timeout = const Duration(seconds: 5)}) {
    final backend = OllamaBackend(
      model: 'qwen3.5:4b',
      baseUri: ollama.uri,
      timeout: timeout,
    );
    addTearDown(backend.close);
    return backend;
  }

  Matcher fails(AiErrorCode code) =>
      throwsA(isA<AiException>().having((e) => e.code, 'code', code));

  group('asking', () {
    test('sets the context, and forbids thinking and silent cuts', () async {
      ollama.answers['/api/chat'] = (
        200,
        {
          'message': {
            'role': 'assistant',
            'content': '',
            'tool_calls': [
              {
                'id': 'call_1',
                'function': {
                  'name': 'install_program',
                  'arguments': {'name': 'VLC'},
                },
              },
            ],
          },
          'prompt_eval_count': 1601,
        },
      );

      final reply = await backend().chat(
        const [AiMessage.system('asistan'), AiMessage.user('VLC kur')],
        tools: const [
          AiToolSpec(
            name: 'install_program',
            description: 'kurar',
            parameters: {'type': 'object'},
          ),
        ],
      );

      expect(reply.toolCalls.single.id, 'call_1');
      expect(reply.toolCalls.single.name, 'install_program');
      expect(reply.toolCalls.single.arguments, {'name': 'VLC'});
      expect(reply.promptTokens, 1601);
      final body = ollama.bodies['/api/chat']!.single;
      expect(body['model'], 'qwen3.5:4b');
      expect(body['stream'], isFalse);
      expect(body['think'], isFalse);
      expect(body['truncate'], isFalse);
      expect(body['options'], {
        'num_ctx': 8192,
        'num_predict': 1024,
        'temperature': 0,
      });
      expect(body['tools'], hasLength(1));
    });

    test('tool arguments go back as an object, with the result', () async {
      ollama.answers['/api/chat'] = (
        200,
        {
          'message': {'role': 'assistant', 'content': 'Bir iş var.'},
        },
      );

      final reply = await backend().chat(const [
        AiMessage.user('işlerim neler'),
        AiMessage(
          role: AiRole.assistant,
          toolCalls: [
            AiToolCall(id: 'c1', name: 'list_sync_jobs', arguments: {'a': 1}),
          ],
        ),
        AiMessage.toolResult('c1', 'Gece yedeği'),
      ]);

      expect(reply.text, 'Bir iş var.');
      expect(reply.toolCalls, isEmpty);
      final messages = ollama.bodies['/api/chat']!.single['messages']! as List;
      expect((messages[1] as Map)['tool_calls'], [
        {
          'id': 'c1',
          'function': {
            'name': 'list_sync_jobs',
            'arguments': {'a': 1},
          },
        },
      ]);
      expect(messages[2], {
        'role': 'tool',
        'content': 'Gece yedeği',
        'tool_call_id': 'c1',
      });
    });

    test('a long conversation, a removed model and others are told', () async {
      ollama.answers['/api/chat'] = (
        400,
        {
          'error': {'type': 'exceed_context_size_error', 'n_prompt': 8923},
        },
      );
      await expectLater(
        backend().chat(const [AiMessage.user('a')]),
        fails(AiErrorCode.tooLong),
      );

      ollama.answers['/api/chat'] = (404, {'error': 'model not found'});
      await expectLater(
        backend().chat(const [AiMessage.user('a')]),
        fails(AiErrorCode.modelRemoved),
      );

      ollama.answers['/api/chat'] = (500, {'error': 'out of memory'});
      await expectLater(
        backend().chat(const [AiMessage.user('a')]),
        fails(AiErrorCode.serverError),
      );

      ollama.answers['/api/chat'] = (200, {'done': true});
      await expectLater(
        backend().chat(const [AiMessage.user('a')]),
        fails(AiErrorCode.serverError),
      );
    });

    test('a model that gets stuck without thinking may think once', () async {
      // gemma4:12b wrote nothing until the limit on some questions.
      const stuck = (
        200,
        {
          'message': {'role': 'assistant', 'content': ''},
          'done_reason': 'length',
        },
      );
      ollama.first['/api/chat'] = [stuck];
      ollama.answers['/api/chat'] = (
        200,
        {
          'message': {'role': 'assistant', 'content': 'Merhaba'},
          'done_reason': 'stop',
        },
      );

      final reply = await backend().chat(const [AiMessage.user('a')]);

      expect(reply.text, 'Merhaba');
      final bodies = ollama.bodies['/api/chat']!;
      expect(bodies, hasLength(2));
      expect(bodies.first['think'], isFalse);
      expect(bodies.last.containsKey('think'), isFalse);

      // It is not asked forever.
      ollama.answers['/api/chat'] = stuck;
      final empty = await backend().chat(const [AiMessage.user('a')]);
      expect(empty.text, isEmpty);
      expect(bodies, hasLength(4));
    });

    test('a closed Ollama is told as such', () async {
      final asked = backend();
      await ollama.close();

      await expectLater(
        asked.chat(const [AiMessage.user('a')]),
        fails(AiErrorCode.unreachable),
      );
    });
  });

  group('finding', () {
    test('lists chat models by name, with what they can do', () async {
      ollama.answers['/api/tags'] = (
        200,
        {
          'models': [
            {
              'name': 'qwen3.5:4b',
              'capabilities': ['completion', 'tools', 'thinking'],
            },
            {
              'name': 'nomic-embed-text:latest',
              'capabilities': ['embedding'],
            },
            {
              'name': 'gemma:2b',
              'capabilities': ['completion'],
            },
            {
              'name': 'big:cloud',
              'capabilities': ['completion', 'tools'],
              'remote_host': 'https://ollama.com:443',
            },
          ],
        },
      );

      final models = await findOllamaModels(baseUri: ollama.uri);

      expect(
        [for (final m in models!) (m.name, m.canUseTools, m.runsInCloud)],
        [
          ('big:cloud', true, true),
          ('gemma:2b', false, false),
          ('qwen3.5:4b', true, false),
        ],
      );
    });

    test('an older Ollama is asked for each model', () async {
      ollama.answers['/api/tags'] = (
        200,
        {
          'models': [
            {'name': 'qwen3.5:4b'},
          ],
        },
      );
      ollama.answers['/api/show'] = (
        200,
        {
          'capabilities': ['completion', 'tools'],
        },
      );

      final models = await findOllamaModels(baseUri: ollama.uri);

      expect(models!.single.canUseTools, isTrue);
      expect(ollama.bodies['/api/show']!.single, {'model': 'qwen3.5:4b'});
    });

    test('no Ollama is not the same as no models', () async {
      ollama.answers['/api/tags'] = (200, {'models': <Object?>[]});
      expect(await findOllamaModels(baseUri: ollama.uri), isEmpty);

      final uri = ollama.uri;
      await ollama.close();
      expect(await findOllamaModels(baseUri: uri), isNull);
    });
  });

  group('the assistant asks', () {
    test("the app's model, until an Ollama model is chosen", () {
      AiBackend chosen(String? model) {
        final container = ProviderContainer(
          overrides: [
            settingsProvider.overrideWith(() => _Settings(model)),
            localModelServiceProvider.overrideWithValue(
              LocalModelService(config: () => throw UnimplementedError()),
            ),
          ],
        );
        addTearDown(container.dispose);
        return container.read(aiBackendProvider);
      }

      expect(chosen(null), isA<LocalModelService>());
      expect(
        chosen('gemma4:12b'),
        isA<OllamaBackend>().having((b) => b.model, 'model', 'gemma4:12b'),
      );
    });
  });
}
