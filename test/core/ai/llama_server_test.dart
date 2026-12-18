import 'dart:io';

import 'package:fir_file_manager/core/ai/ai_exception.dart';
import 'package:fir_file_manager/core/ai/ai_models.dart';
import 'package:fir_file_manager/core/ai/llama_server.dart';
import 'package:fir_file_manager/core/ai/local_model_client.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_llama_server.dart';

void main() {
  late Directory temporary;
  late String modelPath;
  late FakeLlamaServer fake;

  setUp(() {
    temporary = Directory.systemTemp.createTempSync('fir-ai-');
    modelPath = '${temporary.path}/model.gguf';
    File(modelPath).writeAsStringSync('GGUF');
    fake = FakeLlamaServer();
  });

  tearDown(() async {
    await fake.close();
    temporary.deleteSync(recursive: true);
  });

  Future<int> freePort() async {
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = socket.port;
    await socket.close();
    return port;
  }

  Future<LlamaServer> start({Duration timeout = const Duration(seconds: 5)}) =>
      LlamaServer.start(
        LlamaServerConfig(
          serverPath: '/bin/llama-server',
          modelPath: modelPath,
          startupTimeout: timeout,
        ),
        starter: fake.start,
        pickPort: freePort,
        pollInterval: const Duration(milliseconds: 10),
      );

  test(
    'starts on 127.0.0.1 with a key of its own and waits for the model',
    () async {
      final server = await start();
      addTearDown(server.stop);

      expect(fake.argument('--host'), '127.0.0.1');
      expect(fake.argument('--model'), modelPath);
      expect(fake.starts.last, contains('--jinja'));
      expect(fake.apiKey, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(server.isRunning, isTrue);
    },
  );

  test(
    'the key is not on the command line, where any process could read it',
    () async {
      final server = await start();
      addTearDown(server.stop);

      expect(fake.starts.last, isNot(contains('--api-key')));
      expect(fake.starts.last.join(' '), isNot(contains(fake.apiKey)));
    },
  );

  test('each start has a new key', () async {
    final first = await start();
    final firstKey = fake.apiKey;
    await first.stop();
    await fake.close();
    final second = await start();
    addTearDown(second.stop);

    expect(fake.apiKey, isNot(firstKey));
  });

  test('the client sends the key and reads tool calls', () async {
    final server = await start();
    addTearDown(server.stop);
    final client = LocalModelClient(
      baseUri: server.baseUri,
      authorization: server.authorization,
    );
    addTearDown(client.close);

    final reply = await client.chat(
      const [AiMessage.system('asistan'), AiMessage.user('VLC kur')],
      tools: const [
        AiToolSpec(
          name: 'install_program',
          description: 'kurar',
          parameters: {'type': 'object'},
        ),
      ],
    );

    expect(reply.toolCalls.single.name, 'install_program');
    expect(reply.toolCalls.single.arguments, {'name': 'VLC'});
    expect(reply.cachedPromptTokens, 1350);
    final body = fake.chatBodies.single;
    expect(body['cache_prompt'], isTrue);
    expect(body['max_tokens'], 1024);
    expect(body['chat_template_kwargs'], {'enable_thinking': false});
    expect((body['tools']! as List).single, isA<Map<String, Object?>>());
  });

  test('a question that is stopped ends at once', () async {
    // A server that reads the request and never answers.
    final silent = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => silent.close(force: true));
    silent.listen((request) => request.drain<void>());
    final client = LocalModelClient(
      baseUri: Uri.parse('http://127.0.0.1:${silent.port}'),
      authorization: 'Bearer x',
    );
    addTearDown(client.close);

    final asking = client.chat(const [AiMessage.user('zip le')]);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    client.cancel();

    await expectLater(
      asking.timeout(const Duration(seconds: 2)),
      throwsA(
        isA<AiException>().having((e) => e.code, 'code', AiErrorCode.cancelled),
      ),
    );
  });

  test('a request without the key is refused', () async {
    final server = await start();
    addTearDown(server.stop);
    final client = LocalModelClient(
      baseUri: server.baseUri,
      authorization: 'Bearer wrong',
    );
    addTearDown(client.close);

    await expectLater(
      client.chat(const [AiMessage.user('merhaba')]),
      throwsA(
        isA<AiException>().having(
          (e) => e.code,
          'code',
          AiErrorCode.serverError,
        ),
      ),
    );
  });

  test(
    'a server that dies while loading reports its output without the key',
    () async {
      fake.crashWhileLoading = true;

      final error = await start().then<AiException?>(
        (_) => null,
        onError: (Object e) => e as AiException,
      );

      expect(error!.code, AiErrorCode.startFailed);
      expect(error.message, contains('unknown architecture'));
      expect(error.message, contains('<key>'));
      expect(error.message, isNot(contains(fake.apiKey)));
    },
  );

  test('a server that never gets ready is stopped and times out', () async {
    fake
      ..neverReady = true
      ..loadingPolls = 0;

    final error = await start(
      timeout: const Duration(milliseconds: 100),
    ).then<AiException?>((_) => null, onError: (Object e) => e as AiException);

    expect(error!.code, AiErrorCode.timeout);
    expect(fake.process!.signals, [ProcessSignal.sigterm]);
  });

  test(
    'a server that ignores the polite stop is killed',
    () async {
      final server = await start();
      fake.process!.ignoreTerm = true;

      await server.stop();

      expect(fake.process!.signals, [
        ProcessSignal.sigterm,
        ProcessSignal.sigkill,
      ]);
      expect(server.isRunning, isFalse);
    },
    timeout: const Timeout(Duration(seconds: 15)),
  );

  test('a missing model file fails before starting anything', () async {
    File(modelPath).deleteSync();

    final error = await start().then<AiException?>(
      (_) => null,
      onError: (Object e) => e as AiException,
    );

    expect(error!.code, AiErrorCode.modelMissing);
    expect(fake.starts, isEmpty);
  });
}
