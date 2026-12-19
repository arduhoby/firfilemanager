import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../platform/child_process_guard.dart';
import 'ai_exception.dart';

/// What llama-server needs to run the model.
class LlamaServerConfig {
  const LlamaServerConfig({
    required this.serverPath,
    required this.modelPath,
    this.contextSize = 8192,
    this.gpuLayers = 99,
    this.startupTimeout = const Duration(seconds: 120),
  });

  final String serverPath;
  final String modelPath;
  final int contextSize;

  /// Layers on the GPU (Metal, Vulkan, CUDA); 99 means all of them.
  final int gpuLayers;
  final Duration startupTimeout;
}

typedef ProcessStarter =
    Future<Process> Function(
      String executable,
      List<String> arguments, {
      Map<String, String>? environment,
    });

Future<Process> _startProcess(
  String executable,
  List<String> arguments, {
  Map<String, String>? environment,
}) async {
  final process = await Process.start(
    executable,
    arguments,
    environment: environment,
  );
  if (Platform.isWindows && !endWithThisProcess(process.pid)) {
    debugPrint('AI SERVER NOT TIED TO THE APP: pid=${process.pid}');
  }
  return process;
}

/// A llama-server process that serves the local model to this app only.
///
/// It listens on 127.0.0.1 at a free port and asks for a key made for this
/// run, so no other program on the computer can use it. The key never leaves
/// memory: it is not logged and is cut out of the server's own output.
class LlamaServer {
  LlamaServer._(this._process, this.port, this._apiKey) {
    _process.stdout.listen(_keepOutput, onError: _ignoreStreamError);
    _process.stderr.listen(_keepOutput, onError: _ignoreStreamError);
    unawaited(
      _process.exitCode.then((code) {
        _exitCode = code;
        if (!_stopping) {
          debugPrint('AI SERVER EXITED: code=$code port=$port');
        }
      }),
    );
  }

  final Process _process;
  final int port;
  final String _apiKey;
  final List<String> _outputTail = [];
  String _partialLine = '';
  int? _exitCode;
  bool _stopping = false;

  static const int _tailLines = 40;

  int get pid => _process.pid;
  bool get isRunning => _exitCode == null;
  Uri get baseUri => Uri.parse('http://127.0.0.1:$port');

  /// The header value that lets this app use the server.
  String get authorization => 'Bearer $_apiKey';

  /// The last lines the server printed, for an error report.
  String get outputTail => _outputTail.join('\n');

  /// Starts the server and waits until the model is loaded.
  static Future<LlamaServer> start(
    LlamaServerConfig config, {
    ProcessStarter starter = _startProcess,
    Future<int> Function()? pickPort,
    Duration pollInterval = const Duration(milliseconds: 250),
  }) async {
    if (!File(config.modelPath).existsSync()) {
      throw AiException(
        AiErrorCode.modelMissing,
        'model file not found: ${config.modelPath}',
      );
    }
    final port = await (pickPort ?? _freeLoopbackPort)();
    final apiKey = _newApiKey();
    final arguments = [
      '--model',
      config.modelPath,
      '--host',
      '127.0.0.1',
      '--port',
      '$port',
      '--ctx-size',
      '${config.contextSize}',
      '--n-gpu-layers',
      '${config.gpuLayers}',
      // The model's own chat template, which carries its tool-call format.
      '--jinja',
      // One conversation at a time keeps the whole context for it.
      '--parallel',
      '1',
      '--no-webui',
    ];
    debugPrint(
      'AI SERVER STARTING: port=$port model=${config.modelPath} '
      'ctx=${config.contextSize} gpuLayers=${config.gpuLayers}',
    );
    final Process process;
    try {
      // The key goes in the environment: arguments are visible to every
      // process on the computer (`ps`), the environment is not.
      process = await starter(
        config.serverPath,
        arguments,
        environment: {'LLAMA_API_KEY': apiKey},
      );
    } on ProcessException catch (error) {
      throw AiException(
        AiErrorCode.serverMissing,
        'llama-server could not be started: ${error.message}',
      );
    }
    final server = LlamaServer._(process, port, apiKey);
    await server._waitUntilReady(config.startupTimeout, pollInterval);
    debugPrint('AI SERVER READY: port=$port pid=${process.pid}');
    return server;
  }

  Future<void> _waitUntilReady(Duration timeout, Duration pollInterval) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
    final deadline = DateTime.now().add(timeout);
    try {
      while (true) {
        if (!isRunning) {
          throw AiException(
            AiErrorCode.startFailed,
            'llama-server stopped while loading (code $_exitCode):\n'
            '$outputTail',
          );
        }
        if (await _healthy(client)) return;
        if (DateTime.now().isAfter(deadline)) {
          await stop();
          throw AiException(
            AiErrorCode.timeout,
            'llama-server was not ready after ${timeout.inSeconds}s:\n'
            '$outputTail',
          );
        }
        await Future<void>.delayed(pollInterval);
      }
    } finally {
      client.close(force: true);
    }
  }

  /// True once /health answers 200; 503 means the model is still loading.
  Future<bool> _healthy(HttpClient client) async {
    try {
      final request = await client.getUrl(baseUri.resolve('/health'));
      final response = await request.close();
      await response.drain<void>();
      return response.statusCode == 200;
    } on SocketException {
      return false;
    } on HttpException {
      return false;
    }
  }

  /// Stops the server: politely first, then by force.
  Future<void> stop() async {
    if (!isRunning) return;
    _stopping = true;
    _process.kill();
    final stopped = await _process.exitCode
        .then((_) => true)
        .timeout(const Duration(seconds: 5), onTimeout: () => false);
    if (!stopped) {
      _process.kill(ProcessSignal.sigkill);
      await _process.exitCode;
    }
    debugPrint('AI SERVER STOPPED: port=$port');
  }

  void _keepOutput(List<int> bytes) {
    final text = _partialLine + utf8.decode(bytes, allowMalformed: true);
    final lines = text.split('\n');
    _partialLine = lines.removeLast();
    for (final line in lines) {
      _outputTail.add(line.replaceAll(_apiKey, '<key>'));
      if (_outputTail.length > _tailLines) _outputTail.removeAt(0);
    }
  }

  // The output is only kept for error reports; losing it loses nothing else.
  static void _ignoreStreamError(Object error) {
    debugPrint('AI SERVER OUTPUT ERROR: ${error.runtimeType}');
  }

  static Future<int> _freeLoopbackPort() async {
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = socket.port;
    await socket.close();
    return port;
  }

  static String _newApiKey() {
    final random = Random.secure();
    return [
      for (var i = 0; i < 32; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
  }
}
