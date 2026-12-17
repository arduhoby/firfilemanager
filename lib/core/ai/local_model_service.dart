import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../platform/llama_server_locator.dart';
import 'ai_exception.dart';
import 'ai_models.dart';
import 'llama_server.dart';
import 'local_model_client.dart';

part 'local_model_service.g.dart';

/// The model file the app uses unless the settings name another.
const defaultModelFileName = 'Qwen3.5-4B-Q4_K_M.gguf';

/// Runs the local model while the app needs it.
///
/// The server starts on the first [chat] and stops with [stop] or when the
/// app's provider container is disposed, so the model only takes memory
/// while the app is open. One that an earlier run left behind is stopped
/// before a new one starts.
class LocalModelService {
  LocalModelService({
    required Future<LlamaServerConfig> Function() config,
    Future<LlamaServer> Function(LlamaServerConfig config)? startServer,
    Future<File?> Function()? pidFile,
    Future<bool> Function(int pid)? stopLeftover,
  }) : _config = config,
       _startServer = startServer ?? LlamaServer.start,
       _pidFile = pidFile ?? (() async => null),
       _stopLeftover = stopLeftover ?? stopLeftoverLlamaServer;

  final Future<LlamaServerConfig> Function() _config;
  final Future<LlamaServer> Function(LlamaServerConfig config) _startServer;
  final Future<File?> Function() _pidFile;
  final Future<bool> Function(int pid) _stopLeftover;

  LlamaServer? _server;
  LocalModelClient? _client;
  Future<LocalModelClient>? _starting;

  bool get isRunning => _server?.isRunning ?? false;

  Future<AiReply> chat(
    List<AiMessage> messages, {
    List<AiToolSpec> tools = const [],
    bool thinking = false,
  }) async {
    final client = await _ensureStarted();
    return client.chat(messages, tools: tools, thinking: thinking);
  }

  /// Starts the server once, however many requests ask for it meanwhile;
  /// starts it again when it has stopped.
  Future<LocalModelClient> _ensureStarted() {
    final client = _client;
    if (client != null && isRunning) return Future.value(client);
    return _starting ??= _start().whenComplete(() => _starting = null);
  }

  Future<LocalModelClient> _start() async {
    _client?.close();
    _client = null;
    _server = null;
    await _stopLeftoverServer();
    final server = await _startServer(await _config());
    _server = server;
    await _writePid(server.pid);
    return _client = LocalModelClient(
      baseUri: server.baseUri,
      authorization: server.authorization,
    );
  }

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

/// Development settings until the AI settings page exists: FIR_AI_MODEL and
/// FIR_AI_SERVER override the model file and the llama-server program.
Future<LlamaServerConfig> defaultLocalModelConfig() async {
  final environment = Platform.environment;
  final modelPath =
      environment['FIR_AI_MODEL'] ??
      p.join((await aiSupportDirectory()).path, 'models', defaultModelFileName);
  final serverPath = LlamaServerLocator().locate(
    configuredPath: environment['FIR_AI_SERVER'],
  );
  if (serverPath == null) {
    throw const AiException(
      AiErrorCode.serverMissing,
      'no llama-server bundled or on the PATH',
    );
  }
  return LlamaServerConfig(serverPath: serverPath, modelPath: modelPath);
}

@Riverpod(keepAlive: true)
LocalModelService localModelService(Ref ref) {
  final service = LocalModelService(
    config: defaultLocalModelConfig,
    pidFile: () async =>
        File(p.join((await aiSupportDirectory()).path, 'llama-server.pid')),
  );
  ref.onDispose(() => unawaited(service.stop()));
  return service;
}
