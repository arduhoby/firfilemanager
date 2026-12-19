import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../platform/llama_server_locator.dart';
import '../settings/settings_provider.dart';
import 'ai_backend.dart';
import 'ai_exception.dart';
import 'ai_models.dart';
import 'llama_server.dart';
import 'openai_backend.dart';

part 'local_model_service.g.dart';

/// The model file the app uses unless the settings name another.
const defaultModelFileName = 'Qwen3.5-4B-Q4_K_M.gguf';

/// Runs the local model while the app needs it.
///
/// The server starts on the first [chat] and stops with [stop] or when the
/// app's provider container is disposed, so the model only takes memory
/// while the app is open. One that an earlier run left behind is stopped
/// before a new one starts.
class LocalModelService implements AiBackend {
  LocalModelService({
    required Future<LlamaServerConfig> Function() config,
    Future<LlamaServer> Function(LlamaServerConfig config)? startServer,
    Future<File?> Function()? pidFile,
    Future<File?> Function()? cpuOnlyFile,
    Future<bool> Function(int pid)? stopLeftover,
  }) : _config = config,
       _startServer = startServer ?? LlamaServer.start,
       _pidFile = pidFile ?? (() async => null),
       _cpuOnlyFile = cpuOnlyFile ?? (() async => null),
       _stopLeftover = stopLeftover ?? stopLeftoverLlamaServer;

  final Future<LlamaServerConfig> Function() _config;
  final Future<LlamaServer> Function(LlamaServerConfig config) _startServer;
  final Future<File?> Function() _pidFile;
  final Future<File?> Function() _cpuOnlyFile;
  final Future<bool> Function(int pid) _stopLeftover;

  LlamaServer? _server;
  OpenAiBackend? _client;
  Future<OpenAiBackend>? _starting;

  /// The model that failed to load on the GPU; later starts of it use the
  /// CPU only, so the graphics driver is not reset again. [_cpuOnlyFile]
  /// keeps it for the next run of the app.
  String? _cpuOnlyModel;

  /// How long a model is kept off the GPU; a new card or driver may hold it.
  static const _cpuOnlyPeriod = Duration(days: 30);

  bool get isRunning => _server?.isRunning ?? false;

  /// Thinking is off by default: on the tool tests it made answers four
  /// times slower without making them better.
  @override
  Future<AiReply> chat(
    List<AiMessage> messages, {
    List<AiToolSpec> tools = const [],
    bool thinking = false,
  }) async {
    final client = await _ensureStarted();
    return client.chat(
      messages,
      tools: tools,
      extra: {
        // Reuse the cached prompt prefix: the tool definitions are the same
        // on every request and are most of the prompt.
        'cache_prompt': true,
        'chat_template_kwargs': {'enable_thinking': thinking},
      },
    );
  }

  /// Starts the server once, however many requests ask for it meanwhile;
  /// starts it again when it has stopped.
  Future<OpenAiBackend> _ensureStarted() {
    final client = _client;
    if (client != null && isRunning) return Future.value(client);
    return _starting ??= _start().whenComplete(() => _starting = null);
  }

  Future<OpenAiBackend> _start() async {
    _client?.close();
    _client = null;
    _server = null;
    await _stopLeftoverServer();
    final server = await _startOnGpuOrCpu(await _config());
    _server = server;
    await _writePid(server.pid);
    return _client = OpenAiBackend(
      baseUri: server.baseUri.resolve('/v1'),
      authorization: server.authorization,
    );
  }

  /// A model that does not fit the graphics card makes the driver drop the
  /// device while loading (seen on a 4 GB card); it then runs on the CPU,
  /// which still uses the card for the prompt.
  Future<LlamaServer> _startOnGpuOrCpu(LlamaServerConfig config) async {
    _cpuOnlyModel ??= await _readCpuOnlyModel();
    if (_cpuOnlyModel == config.modelPath || config.gpuLayers == 0) {
      return _startServer(_withoutGpuLayers(config));
    }
    try {
      return await _startServer(config);
    } on AiException catch (error) {
      if (error.code != AiErrorCode.startFailed) rethrow;
      debugPrint('AI SERVER GPU LOAD FAILED, retrying on the CPU');
      final server = await _startServer(_withoutGpuLayers(config));
      _cpuOnlyModel = config.modelPath;
      await _writeCpuOnlyModel(config.modelPath);
      return server;
    }
  }

  // Without the file the GPU is only tried once more, so trouble with it
  // must not keep the assistant from starting.
  Future<String?> _readCpuOnlyModel() async {
    try {
      final file = await _cpuOnlyFile();
      if (file == null || !file.existsSync()) return null;
      final age = DateTime.now().difference(file.lastModifiedSync());
      return age > _cpuOnlyPeriod ? null : file.readAsStringSync();
    } on FileSystemException catch (error) {
      debugPrint('AI CPU-ONLY MODEL NOT READ: ${error.osError}');
      return null;
    }
  }

  Future<void> _writeCpuOnlyModel(String modelPath) async {
    try {
      final file = await _cpuOnlyFile();
      if (file == null) return;
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(modelPath);
    } on FileSystemException catch (error) {
      debugPrint('AI CPU-ONLY MODEL NOT SAVED: ${error.osError}');
    }
  }

  static LlamaServerConfig _withoutGpuLayers(LlamaServerConfig config) =>
      LlamaServerConfig(
        serverPath: config.serverPath,
        modelPath: config.modelPath,
        contextSize: config.contextSize,
        gpuLayers: 0,
        startupTimeout: config.startupTimeout,
      );

  /// Stops the question being answered; the server keeps running.
  @override
  void cancel() => _client?.cancel();

  Future<void> stop() async {
    final starting = _starting;
    if (starting != null) {
      // A stop during the start waits for it, so no server is left running.
      await starting.then<void>((_) {}, onError: (Object _) {});
    }
    _client?.close();
    _client = null;
    final server = _server;
    _server = null;
    if (server != null) await server.stop();
    final file = await _pidFile();
    if (file != null && file.existsSync()) file.deleteSync();
  }

  Future<void> _stopLeftoverServer() async {
    final file = await _pidFile();
    if (file == null || !file.existsSync()) return;
    final pid = int.tryParse(file.readAsStringSync().trim());
    file.deleteSync();
    if (pid == null) return;
    final stopped = await _stopLeftover(pid);
    if (stopped) debugPrint('AI SERVER LEFTOVER STOPPED: pid=$pid');
  }

  Future<void> _writePid(int pid) async {
    final file = await _pidFile();
    if (file == null) return;
    file.parent.createSync(recursive: true);
    file.writeAsStringSync('$pid');
  }
}

/// Where the model and the server's run file live.
Future<Directory> aiSupportDirectory() async =>
    Directory(p.join((await getApplicationSupportDirectory()).path, 'ai'));

/// The model and program the settings name; FIR_AI_MODEL and FIR_AI_SERVER
/// stand in for unset settings during development.
Future<LlamaServerConfig> defaultLocalModelConfig({
  String? modelPath,
  String? modelFolder,
  String? serverPath,
}) async {
  final environment = Platform.environment;
  final model = await resolveModelPath(modelPath, folder: modelFolder);
  final server = LlamaServerLocator().locate(
    configuredPath: _nonEmpty(serverPath) ?? environment['FIR_AI_SERVER'],
  );
  if (server == null) {
    throw const AiException(
      AiErrorCode.serverMissing,
      'no llama-server bundled or on the PATH',
    );
  }
  return LlamaServerConfig(serverPath: server, modelPath: model);
}

/// Where a downloaded model goes: the folder the settings name, or the
/// app's own folder.
Future<Directory> modelsDirectory(String? folder) async {
  final chosen = _nonEmpty(folder);
  return chosen != null
      ? Directory(chosen)
      : Directory(p.join((await aiSupportDirectory()).path, 'models'));
}

/// The model file in use: the one the settings name, FIR_AI_MODEL during
/// development, or the downloaded one.
Future<String> resolveModelPath(String? configured, {String? folder}) async =>
    _nonEmpty(configured) ??
    _nonEmpty(Platform.environment['FIR_AI_MODEL']) ??
    p.join((await modelsDirectory(folder)).path, defaultModelFileName);

String? _nonEmpty(String? value) =>
    value == null || value.trim().isEmpty ? null : value.trim();

@Riverpod(keepAlive: true)
LocalModelService localModelService(Ref ref) {
  final service = LocalModelService(
    config: () {
      final settings = ref.read(settingsProvider);
      return defaultLocalModelConfig(
        modelPath: settings.aiModelPath,
        modelFolder: settings.aiModelFolder,
        serverPath: settings.aiServerPath,
      );
    },
    pidFile: () async =>
        File(p.join((await aiSupportDirectory()).path, 'llama-server.pid')),
    cpuOnlyFile: () async =>
        File(p.join((await aiSupportDirectory()).path, 'cpu-only-model.txt')),
  );
  // A new model or program takes effect on the next question; switching the
  // assistant off or to another source frees the memory now.
  ref.listen(
    settingsProvider.select(
      (s) => (
        s.aiModelPath,
        s.aiModelFolder,
        s.aiServerPath,
        s.assistantEnabled,
        s.aiOllamaModel,
      ),
    ),
    (_, _) => unawaited(service.stop()),
  );
  // Quitting the app stops the server; a server a crash leaves behind is
  // stopped on the next start through the run file.
  final lifecycle = AppLifecycleListener(
    onExitRequested: () async {
      await service.stop();
      return AppExitResponse.exit;
    },
  );
  // `kill` and a logout end the app with a signal, which skips the exit
  // request above; the server is stopped on those too.
  final signals = Platform.isWindows
      ? const <StreamSubscription<ProcessSignal>>[]
      : [
          for (final signal in [ProcessSignal.sigterm, ProcessSignal.sighup])
            stopOnSignals(service.stop, signal.watch()),
        ];
  ref.onDispose(() {
    lifecycle.dispose();
    for (final subscription in signals) {
      unawaited(subscription.cancel());
    }
    unawaited(service.stop());
  });
  return service;
}

/// Stops the server when one of [signals] arrives, then ends the app as
/// the signal would have.
StreamSubscription<ProcessSignal> stopOnSignals(
  Future<void> Function() stop,
  Stream<ProcessSignal> signals, {
  void Function(int code) exitApp = exit,
  Duration timeout = const Duration(seconds: 5),
}) => signals.listen((signal) async {
  try {
    await stop().timeout(timeout);
  } on TimeoutException {
    debugPrint('AI SERVER STOP TIMED OUT on ${signal.name}');
  } finally {
    // 128 + the signal number, as a shell reports a killed program.
    exitApp(128 + (signal == ProcessSignal.sighup ? 1 : 15));
  }
});
