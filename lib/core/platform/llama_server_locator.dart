import 'dart:io';

import 'package:path/path.dart' as p;

/// Finds the llama-server program that runs the local model.
///
/// The release ships it next to the app; during development a llama.cpp
/// installed on the PATH (Homebrew, winget, apt) is used instead.
class LlamaServerLocator {
  LlamaServerLocator({
    String? executablePath,
    String? pathVariable,
    bool? isWindows,
    bool? isMacOS,
    bool? isArm64,
    bool Function(String path)? exists,
  }) : _executablePath = executablePath ?? Platform.resolvedExecutable,
       _pathVariable = pathVariable ?? Platform.environment['PATH'] ?? '',
       _isWindows = isWindows ?? Platform.isWindows,
       _isMacOS = isMacOS ?? Platform.isMacOS,
       _isArm64 = isArm64 ?? Platform.version.contains('arm64'),
       _exists = exists ?? ((path) => File(path).existsSync());

  final String _executablePath;
  final String _pathVariable;
  final bool _isWindows;
  final bool _isMacOS;
  final bool _isArm64;
  final bool Function(String path) _exists;

  String get _name => _isWindows ? 'llama-server.exe' : 'llama-server';

  /// Where the release bundles the program for this platform.
  String get bundledPath {
    final appDir = p.dirname(_executablePath);
    if (_isMacOS) {
      // fir_file_manager.app/Contents/MacOS/<exe> → Contents/Resources/llama
      return p.join(p.dirname(appDir), 'Resources', 'llama', _name);
    }
    return p.join(appDir, 'llama', _name);
  }

  /// The program to start: [configuredPath] when it is set, then the bundled
  /// copy, then the first one on the PATH. Null when there is none.
  String? locate({String? configuredPath}) {
    if (configuredPath != null && configuredPath.isNotEmpty) {
      return _exists(configuredPath) ? configuredPath : null;
    }
    // llama.cpp builds macOS only for Apple Silicon; an Intel Mac uses one
    // installed on the computer.
    final bundledRuns = !_isMacOS || _isArm64;
    if (bundledRuns && _exists(bundledPath)) return bundledPath;
    final separator = _isWindows ? ';' : ':';
    for (final dir in _pathVariable.split(separator)) {
      if (dir.isEmpty) continue;
      final candidate = p.join(dir, _name);
      if (_exists(candidate)) return candidate;
    }
    return null;
  }
}

/// Stops a llama-server left behind by an earlier run that ended without
/// stopping it (a crash, a forced quit). It holds the whole model in memory
/// until then. [pid] is only stopped when it still is a llama-server: the
/// number may belong to another program by now.
Future<bool> stopLeftoverLlamaServer(int pid) async {
  final ProcessResult result;
  if (Platform.isWindows) {
    result = await Process.run('tasklist', [
      '/FI',
      'PID eq $pid',
      '/FO',
      'CSV',
      '/NH',
    ]);
  } else {
    result = await Process.run('ps', ['-p', '$pid', '-o', 'comm=']);
  }
  final name = '${result.stdout}'.toLowerCase();
  if (!name.contains('llama-server')) return false;
  return Process.killPid(pid);
}

/// Whether this platform can run the local model: desktops only.
bool get localAssistantSupported =>
    Platform.isMacOS || Platform.isWindows || Platform.isLinux;
