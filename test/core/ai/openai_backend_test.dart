import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fir_file_manager/core/ai/ai_backend.dart';
import 'package:fir_file_manager/core/ai/ai_exception.dart';
import 'package:fir_file_manager/core/ai/ai_models.dart';
import 'package:fir_file_manager/core/ai/openai_backend.dart';
import 'package:flutter_test/flutter_test.dart';

/// A service that speaks the OpenAI format and remembers what it was asked.
class _Service {
  late HttpServer _http;
  final paths = <String>[];
  final bodies = <Map<String, Object?>>[];
  final authorizations = <String?>[];
  int status = 200;
  Object? answer = _message({'content': 'Merhaba'});

  static Map<String, Object?> _message(Map<String, Object?> message) => {
    'choices': [
      {'message': message},
    ],
  };

  Future<void> open() async {
    _http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _http.listen((request) async {
      paths.add(request.uri.path);
      authorizations.add(
        request.headers.value(HttpHeaders.authorizationHeader),
      );
      final body = await utf8.decoder.bind(request).join();
      bodies.add((jsonDecode(body) as Map).cast<String, Object?>());
      final text = answer is String ? answer! as String : jsonEncode(answer);
      request.response
        ..statusCode = status
        ..headers.contentType = ContentType.json
        ..write(text);
      await request.response.close();
    });
  }

  Uri uri(String path) => Uri.parse('http://127.0.0.1:${_http.port}$path');
  Future<void> close() => _http.close(force: true);
}

void main() {
  late _Service service;

  setUp(() async {
    service = _Service();
    await service.open();
  });
  tearDown(() => service.close());

  OpenAiBackend backend(
    String path, {
    String model = 'm',
    String? authorization,
    Duration timeout = const Duration(seconds: 5),
  }) {
    final backend = OpenAiBackend(
      baseUri: service.uri(path),
      model: model,
      authorization: authorization,
      timeout: timeout,
    );
    addTearDown(backend.close);
    return backend;
  }

  Matcher fails(AiErrorCode code) =>
      throwsA(isA<AiException>().having((e) => e.code, 'code', code));

  test('asks below the address, whatever path it has', () async {
    for (final base in ['/v1', '/v1/', '/openai/v1', '/v1beta/openai/']) {
      await backend(base).chat(const [AiMessage.user('selam')]);
    }

    expect(service.paths, [
      '/v1/chat/completions',
      '/v1/chat/completions',
      '/openai/v1/chat/completions',
      '/v1beta/openai/chat/completions',
    ]);
  });

  test('sends the model and key, and nothing only llama.cpp knows', () async {
    final AiBackend asked = backend(
      '/v1',
      model: 'glm-5.3',
      authorization: 'Bearer k',
    );
    final reply = await asked.chat(const [AiMessage.user('selam')]);

    expect(reply.text, 'Merhaba');
    expect(service.authorizations, ['Bearer k']);
    expect(service.bodies.single.keys, {
      'model',
      'messages',
      'temperature',
      'max_tokens',
    });
    expect(service.bodies.single['model'], 'glm-5.3');
  });

  test('a service without a key gets no authorization header', () async {
    await backend('/v1').chat(const [AiMessage.user('selam')]);

    expect(service.authorizations, [null]);
  });

  test('tool arguments go back as JSON text, as the format asks', () async {
    await backend('/v1').chat(const [
      AiMessage.user('işlerim neler'),
      AiMessage(
        role: AiRole.assistant,
        toolCalls: [
          AiToolCall(id: 'c1', name: 'show_sync_report', arguments: {'a': 'ş'}),
        ],
      ),
      AiMessage.toolResult('c1', 'Kayıtlı iş yok.'),
    ]);

    final messages = service.bodies.single['messages']! as List;
    final call = ((messages[1] as Map)['tool_calls'] as List).single as Map;
    expect((call['function'] as Map)['arguments'], '{"a":"ş"}');
    expect((messages[2] as Map)['tool_call_id'], 'c1');
  });

  test('broken tool arguments become no arguments', () async {
    service.answer = _Service._message({
      'content': null,
      'tool_calls': [
        {
          'id': 'c1',
          'function': {'name': 'copy_items', 'arguments': '{"sources": ['},
        },
      ],
    });

    final reply = await backend('/v1').chat(const [AiMessage.user('kopyala')]);

    expect(reply.text, isEmpty);
    expect(reply.toolCalls.single.name, 'copy_items');
    expect(reply.toolCalls.single.arguments, isEmpty);
  });

  test('an error, a page that is not JSON and no answer are told', () async {
    service.status = 500;
    await expectLater(
      backend('/v1').chat(const [AiMessage.user('a')]),
      fails(AiErrorCode.serverError),
    );

    service
      ..status = 200
      ..answer = '<html>giriş</html>';
    await expectLater(
      backend('/v1').chat(const [AiMessage.user('a')]),
      fails(AiErrorCode.serverError),
    );

    service.answer = {'choices': <Object?>[]};
    await expectLater(
      backend('/v1').chat(const [AiMessage.user('a')]),
      fails(AiErrorCode.serverError),
    );
  });

  test('an error that repeats the key is told without it', () async {
    service
      ..status = 401
      ..answer = {'error': 'Bearer sk-secret-1 / sk-secret-1 is not valid'};

    final error = await backend('/v1', authorization: 'Bearer sk-secret-1')
        .chat(const [AiMessage.user('a')])
        .then<AiException?>(
          (_) => null,
          onError: (Object e) => e as AiException,
        );

    expect(error!.message, contains('HTTP 401'));
    expect(error.message, isNot(contains('sk-secret')));
  });

  test('a key cut off by the length limit does not leak its start', () async {
    service
      ..status = 401
      ..answer = '${'x' * 290}sk-secret-1234567890';

    final error =
        await backend('/v1', authorization: 'Bearer sk-secret-1234567890')
            .chat(const [AiMessage.user('a')])
            .then<AiException?>(
              (_) => null,
              onError: (Object e) => e as AiException,
            );

    expect(error!.message, isNot(contains('sk-')));
  });

  test('a service that never answers times out', () async {
    final silent = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => silent.close(force: true));
    silent.listen((request) => request.drain<void>());
    final waiting = OpenAiBackend(
      baseUri: Uri.parse('http://127.0.0.1:${silent.port}/v1'),
      model: 'm',
      timeout: const Duration(milliseconds: 100),
    );
    addTearDown(waiting.close);

    await expectLater(
      waiting.chat(const [AiMessage.user('a')]),
      fails(AiErrorCode.timeout),
    );
  });

  test('a question that is stopped ends at once', () async {
    // A server that reads the request and never answers.
    final silent = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => silent.close(force: true));
    final asked = Completer<void>();
    silent.listen((request) async {
      await request.drain<void>();
      asked.complete();
    });
    final waiting = OpenAiBackend(
      baseUri: Uri.parse('http://127.0.0.1:${silent.port}/v1'),
      model: 'm',
    );
    addTearDown(waiting.close);

    final asking = expectLater(
      waiting
          .chat(const [AiMessage.user('zip le')])
          .timeout(const Duration(seconds: 2)),
      fails(AiErrorCode.cancelled),
    );
    await asked.future;
    waiting.cancel();
    await asking;
  });
}
