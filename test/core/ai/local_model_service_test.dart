import 'dart:async';
import 'dart:io';

import 'package:fir_file_manager/core/ai/ai_models.dart';
import 'package:fir_file_manager/core/ai/llama_server.dart';
import 'package:fir_file_manager/core/ai/local_model_service.dart';
import 'package:fir_file_manager/core/platform/llama_server_locator.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_llama_server.dart';

void main() {
  late Directory temporary;
  late FakeLlamaServer fake;
  late File pidFile;
  late List<int> leftoverStops;
  late LocalModelService service;

  setUp(() {
    temporary = Directory.systemTemp.createTempSync('fir-ai-service-');
    final model = File('${temporary.path}/model.gguf')
      ..writeAsStringSync('GGUF');
    pidFile = File('${temporary.path}/ai/llama-server.pid');
    fake = FakeLlamaServer(loadingPolls: 0);
    leftoverStops = [];
    service = LocalModelService(
      config: () async => LlamaServerConfig(
        serverPath: '/bin/llama-server',
        modelPath: model.path,
      ),
      startServer: (config) => LlamaServer.start(
        config,
        starter: fake.start,
        pollInterval: const Duration(milliseconds: 10),
      ),
      pidFile: () async => pidFile,
      stopLeftover: (pid) async {
        leftoverStops.add(pid);
        return true;
      },
    );
  });

  tearDown(() async {
    await service.stop();
    await fake.close();
    temporary.deleteSync(recursive: true);
  });

  test('the server starts on the first question, once', () async {
    expect(service.isRunning, isFalse);

    await Future.wait([
      service.chat(const [AiMessage.user('bir')]),
      service.chat(const [AiMessage.user('iki')]),
    ]);

    expect(fake.starts, hasLength(1));
    expect(fake.chatBodies, hasLength(2));
    // The tool definitions come from the cache, and the model does not think.
    expect(fake.chatBodies.first['cache_prompt'], isTrue);
    expect(fake.chatBodies.first['chat_template_kwargs'], {
      'enable_thinking': false,
    });
    expect(pidFile.readAsStringSync(), '${fake.process!.pid}');
  });

  test('stopping frees the model and forgets the run file', () async {
    await service.chat(const [AiMessage.user('bir')]);

    await service.stop();

    expect(service.isRunning, isFalse);
    expect(fake.process!.signals, [ProcessSignal.sigterm]);
    expect(pidFile.existsSync(), isFalse);
  });

  test('a server an earlier run left behind is stopped first', () async {
    pidFile
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('777');

    await service.chat(const [AiMessage.user('bir')]);

    expect(leftoverStops, [777]);
  });

  test('a server that stopped is started again', () async {
    await service.chat(const [AiMessage.user('bir')]);
    fake.process!.exit(1);
    await fake.process!.exitCode;
    await Future<void>.delayed(Duration.zero);

    await service.chat(const [AiMessage.user('iki')]);

    expect(fake.starts, hasLength(2));
  });

  test('a GPU that cannot hold the model falls back to the CPU', () async {
    // A 4 GB card loses the device while loading the whole model
    // ("vk::Queue::submit: ErrorDeviceLost"); without GPU layers it loads.
    final model = File('${temporary.path}/model.gguf');
    final cpuFallback = LocalModelService(
      config: () async => LlamaServerConfig(
        serverPath: '/bin/llama-server',
        modelPath: model.path,
      ),
      startServer: (config) {
        fake.crashWhileLoading = config.gpuLayers > 0;
        return LlamaServer.start(
          config,
          starter: fake.start,
          pollInterval: const Duration(milliseconds: 10),
        );
      },
      pidFile: () async => pidFile,
      stopLeftover: (_) async => true,
    );
    addTearDown(cpuFallback.stop);

    await cpuFallback.chat(const [AiMessage.user('bir')]);

    expect(fake.starts, hasLength(2));
    expect(fake.argument('--n-gpu-layers'), '0');

    // The next start goes straight to the CPU, without crashing the GPU
    // again.
    await cpuFallback.stop();
    await cpuFallback.chat(const [AiMessage.user('iki')]);

    expect(fake.starts, hasLength(3));
    expect(fake.argument('--n-gpu-layers'), '0');
  });

  group('a model the GPU could not load', () {
    late File cpuOnlyFile;
    late String modelPath;

    setUp(() {
      cpuOnlyFile = File('${temporary.path}/ai/cpu-only-model.txt');
      modelPath = '${temporary.path}/model.gguf';
    });

    /// A service as a new run of the app makes it, on a 4 GB card.
    LocalModelService newRun() {
      final run = LocalModelService(
        config: () async => LlamaServerConfig(
          serverPath: '/bin/llama-server',
          modelPath: modelPath,
        ),
        startServer: (config) {
          fake.crashWhileLoading = config.gpuLayers > 0;
          return LlamaServer.start(
            config,
            starter: fake.start,
            pollInterval: const Duration(milliseconds: 10),
          );
        },
        cpuOnlyFile: () async => cpuOnlyFile,
      );
      addTearDown(run.stop);
      return run;
    }

    Future<int> startsOfNewRun() async {
      final before = fake.starts.length;
      final run = newRun();
      await run.chat(const [AiMessage.user('bir')]);
      await run.stop();
      return fake.starts.length - before;
    }

    test('goes straight to the CPU after the app is reopened', () async {
      expect(await startsOfNewRun(), 2);

      expect(await startsOfNewRun(), 1);
      expect(fake.argument('--n-gpu-layers'), '0');
    });

    test('does not keep another model off the GPU', () async {
      await startsOfNewRun();
      modelPath = '${temporary.path}/other.gguf';
      File(modelPath).writeAsStringSync('GGUF');

      expect(await startsOfNewRun(), 2);
    });

    test('gets another try on the GPU after a month', () async {
      await startsOfNewRun();
      cpuOnlyFile.setLastModifiedSync(
        DateTime.now().subtract(const Duration(days: 31)),
      );

      expect(await startsOfNewRun(), 2);
    });
  });

  group('locator', () {
    test('a configured program wins', () {
      final locator = LlamaServerLocator(
        executablePath: '/Applications/Fir.app/Contents/MacOS/fir',
        pathVariable: '/opt/homebrew/bin',
        isWindows: false,
        isMacOS: true,
        exists: (_) => true,
      );

      expect(
        locator.locate(configuredPath: '/x/llama-server'),
        '/x/llama-server',
      );
    });

    test('the copy inside the macOS app comes before the PATH', () {
      final locator = LlamaServerLocator(
        executablePath: '/Applications/Fir.app/Contents/MacOS/fir',
        pathVariable: '/opt/homebrew/bin',
        isWindows: false,
        isMacOS: true,
        exists: (_) => true,
      );

      expect(
        locator.locate(),
        '/Applications/Fir.app/Contents/Resources/llama/llama-server',
      );
    });

    test('without a bundled copy the PATH is searched', () {
      final locator = LlamaServerLocator(
        executablePath: '/Applications/Fir.app/Contents/MacOS/fir',
        pathVariable: '/usr/bin:/opt/homebrew/bin',
        isWindows: false,
        isMacOS: true,
        exists: (path) => path == '/opt/homebrew/bin/llama-server',
      );

      expect(locator.locate(), '/opt/homebrew/bin/llama-server');
    });

    test('an Intel Mac skips the bundled Apple Silicon server', () {
      final locator = LlamaServerLocator(
        executablePath: '/Applications/Fir.app/Contents/MacOS/fir',
        pathVariable: '/usr/local/bin',
        isWindows: false,
        isMacOS: true,
        isArm64: false,
        exists: (_) => true,
      );

      expect(locator.locate(), '/usr/local/bin/llama-server');
    });

    test('Windows looks for llama-server.exe next to the program', () {
      final locator = LlamaServerLocator(
        executablePath: r'C:\Fir\fir.exe',
        pathVariable: '',
        isWindows: true,
        isMacOS: false,
        exists: (path) => path.endsWith('llama-server.exe'),
      );

      expect(locator.locate(), endsWith('llama-server.exe'));
      expect(locator.locate(), contains('llama'));
    });

    test('nothing found is null', () {
      final locator = LlamaServerLocator(
        executablePath: '/usr/bin/fir',
        pathVariable: '/usr/bin',
        isWindows: false,
        isMacOS: false,
        exists: (_) => false,
      );

      expect(locator.locate(), isNull);
    });
  });

  test('a quit signal stops the server, then ends the app', () async {
    final signals = StreamController<ProcessSignal>();
    addTearDown(signals.close);
    final events = <String>[];
    final subscription = stopOnSignals(
      () async => events.add('stop'),
      signals.stream,
      exitApp: (code) => events.add('exit $code'),
    );
    addTearDown(subscription.cancel);

    signals.add(ProcessSignal.sigterm);
    await Future<void>.delayed(Duration.zero);

    expect(events, ['stop', 'exit 143']);
  });

  test('a server that will not stop does not keep the app open', () async {
    final signals = StreamController<ProcessSignal>();
    addTearDown(signals.close);
    final exits = <int>[];
    final subscription = stopOnSignals(
      () => Completer<void>().future,
      signals.stream,
      exitApp: exits.add,
      timeout: const Duration(milliseconds: 20),
    );
    addTearDown(subscription.cancel);

    signals.add(ProcessSignal.sighup);
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(exits, [129]);
  });
}
