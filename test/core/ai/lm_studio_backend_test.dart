import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fir_file_manager/core/ai/ai_exception.dart';
import 'package:fir_file_manager/core/ai/ai_models.dart';
import 'package:fir_file_manager/core/ai/ai_service.dart';
import 'package:fir_file_manager/core/ai/lm_studio_backend.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers the way LM Studio's documentation describes; it was not recorded
/// from a real LM Studio.
class _LmStudio {
  late HttpServer _http;
  final requests = <(String, Map<String, Object?>?)>[];
  List<Map<String, Object?>> models = [];

  /// Answers that replace the usual ones, by path.
  final answers = <String, (int, Object?)>{};

  /// Holds the answer about the models until it completes.
  Completer<void>? gate;

  Uri get uri => Uri.parse('http://127.0.0.1:${_http.port}');
  List<String> get paths => [for (final (path, _) in requests) path];
  Map<String, Object?> body(String path) =>
      requests.lastWhere((r) => r.$1 == path).$2!;

  Future<void> open() async {
    _http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _http.listen((request) async {
      final path = request.uri.path;
      final text = await utf8.decoder.bind(request).join();
      final body = text.isEmpty
          ? null
          : (jsonDecode(text) as Map).cast<String, Object?>();
      requests.add((path, body));
      if (path == '/api/v1/models') await gate?.future;
      final (status, answer) = answers[path] ?? (200, _answer(path, body));
      request.response
        ..statusCode = status
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(answer));
      await request.response.close();
    });
  }

  Object? _answer(String path, Map<String, Object?>? body) {
    switch (path) {
      case '/api/v1/models':
        return {'models': models};
      case '/api/v1/models/load':
        final model = models.firstWhere((m) => m['key'] == body!['model']);
        model['loaded_instances'] = [
          instance('${body!['model']}', body['context_length']! as int),
        ];
        return {'instance_id': body['model'], 'status': 'loaded'};
      case '/api/v1/models/unload':
        return {'instance_id': body!['instance_id']};
      case '/v1/chat/completions':
        return {
          'choices': [
            {
              'message': {'role': 'assistant', 'content': 'Merhaba'},
            },
          ],
        };
    }
    return {'error': 'Unexpected endpoint'};
  }

  Future<void> close() => _http.close(force: true);
}

Map<String, Object?> instance(String id, int context) => {
  'id': id,
  'config': {'context_length': context},
};

Map<String, Object?> llm(
  String key, {
  bool tools = true,
  int largest = 262144,
  List<Map<String, Object?>> loaded = const [],
}) => {
  'type': 'llm',
  'key': key,
  'display_name': key.toUpperCase(),
  'loaded_instances': loaded,
  'max_context_length': largest,
  'capabilities': {'vision': false, 'trained_for_tool_use': tools},
};

void main() {
  late _LmStudio studio;

  setUp(() async {
    studio = _LmStudio();
    await studio.open();
  });
  tearDown(() => studio.close());

  LmStudioBackend backend() {
    final backend = LmStudioBackend(
      model: 'qwen',
      baseUri: studio.uri,
      timeout: const Duration(seconds: 5),
    );
    addTearDown(backend.close);
    return backend;
  }

  const question = [AiMessage.user('merhaba')];
  Matcher fails(AiErrorCode code) =>
      throwsA(isA<AiException>().having((e) => e.code, 'code', code));

  group('asking', () {
    test('loads the model with enough context, once', () async {
      studio.models = [llm('qwen')];
      final asked = backend();

      expect((await asked.chat(question)).text, 'Merhaba');
      await asked.chat(question);

      expect(studio.body('/api/v1/models/load'), {
        'model': 'qwen',
        'context_length': 8192,
      });
      expect(studio.paths.where((p) => p.endsWith('/load')), hasLength(1));
      expect(studio.body('/v1/chat/completions')['model'], 'qwen');
    });

    test('a model with a smaller limit is loaded with all it has', () async {
      studio.models = [llm('qwen', largest: 4096)];

      await backend().chat(question);

      expect(studio.body('/api/v1/models/load')['context_length'], 4096);
    });

    test('the copy the user loaded large enough is asked and stays', () async {
      studio.models = [
        llm(
          'qwen',
          loaded: [instance('qwen', 4096), instance('qwen:2', 16384)],
        ),
      ];
      final asked = backend();

      await asked.chat(question);
      await asked.close();

      expect(studio.body('/v1/chat/completions')['model'], 'qwen:2');
      expect(studio.paths, isNot(contains('/api/v1/models/load')));
      expect(studio.paths, isNot(contains('/api/v1/models/unload')));
    });

    test('a copy the user loaded too small is left alone and told', () async {
      studio.models = [
        llm('qwen', loaded: [instance('qwen', 4096)]),
      ];

      await expectLater(
        backend().chat(question),
        fails(AiErrorCode.contextTooSmall),
      );
      expect(studio.paths, ['/api/v1/models']);
    });

    test('the model this app loaded is unloaded at the end, once', () async {
      studio.models = [llm('qwen')];
      final asked = backend();
      await asked.chat(question);

      await asked.close();
      await asked.close();

      expect(studio.body('/api/v1/models/unload'), {'instance_id': 'qwen'});
      expect(studio.paths.where((p) => p.endsWith('/unload')), hasLength(1));
    });

    test('a question stopped while the model loads is not asked', () async {
      studio
        ..models = [llm('qwen')]
        ..gate = Completer<void>();
      final asked = backend();

      final asking = asked.chat(question);
      final stopped = expectLater(asking, fails(AiErrorCode.cancelled));
      while (studio.requests.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      asked.cancel();
      await stopped;
      studio.gate!.complete();

      expect(studio.paths, ['/api/v1/models']);
    });

    test('a removed model, a failed load and an overflow are told', () async {
      await expectLater(
        backend().chat(question),
        fails(AiErrorCode.modelRemoved),
      );

      studio.models = [llm('qwen')];
      studio.answers['/api/v1/models/load'] = (
        500,
        {'error': 'insufficient system resources'},
      );
      await expectLater(
        backend().chat(question),
        fails(AiErrorCode.startFailed),
      );

      studio.answers
        ..clear()
        ..['/v1/chat/completions'] = (
          400,
          {'error': 'the model is loaded with context length of only 8192'},
        );
      await expectLater(backend().chat(question), fails(AiErrorCode.tooLong));
    });
  });

  group('finding', () {
    test('lists chat models with the name LM Studio shows', () async {
      studio.models = [
        llm('qwen'),
        llm('gemma', tools: false),
        {'type': 'embedding', 'key': 'nomic', 'display_name': 'Nomic'},
      ];

      final found = await findLmStudioModels(baseUri: studio.uri);

      expect(found.state, ServiceState.ready);
      expect(
        [for (final m in found.models) (m.name, m.label, m.canUseTools)],
        [('gemma', 'GEMMA', false), ('qwen', 'QWEN', true)],
      );
    });

    test('a key, an old version and a closed server are told apart', () async {
      Future<ServiceState> state([Uri? uri]) async =>
          (await findLmStudioModels(baseUri: uri ?? studio.uri)).state;

      studio.answers['/api/v1/models'] = (401, {'error': 'token required'});
      expect(await state(), ServiceState.needsKey);

      // Old versions answer 200 to a path they do not know.
      studio.answers['/api/v1/models'] = (200, {'error': 'Unexpected'});
      expect(await state(), ServiceState.unsupported);

      final uri = studio.uri;
      await studio.close();
      expect(await state(uri), ServiceState.closed);
    });
  });
}
