import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../ai/ai_service.dart';

/// Finds Ollama and LM Studio where their installers put them, to tell a
/// closed program from a missing one, and opens them when the user asks.
/// Linux has no fixed place for either, so nothing is found there.
class AiProgramLocator {
  AiProgramLocator({
    Map<String, String>? environment,
    String? system,
    bool Function(String path)? exists,
  }) : _environment = environment ?? Platform.environment,
       _system = system ?? Platform.operatingSystem,
       _exists =
           exists ??
           ((path) =>
               FileSystemEntity.typeSync(path) !=
               FileSystemEntityType.notFound);

  final Map<String, String> _environment;
  final String _system;
  final bool Function(String path) _exists;

  /// The program's path, or null when it is not where it is expected.
  String? locate(AiService service) =>
      _places(service).where(_exists).firstOrNull;

  List<String> _places(AiService service) {
    final app = switch (service) {
      AiService.ollama => 'Ollama',
      AiService.lmStudio => 'LM Studio',
      AiService.ollamaCloud || AiService.internet => null,
    };
    if (app == null) return const [];
    switch (_system) {
      case 'macos':
        return [
          '/Applications/$app.app',
          if (_environment['HOME'] case final home?)
            '$home/Applications/$app.app',
        ];
      case 'windows':
        final path = service == AiService.ollama
            ? [app, 'ollama app.exe']
            : [app, '$app.exe'];
        return [
          if (_environment['LOCALAPPDATA'] case final local?)
            p.windows.joinAll([local, 'Programs', ...path]),
          if (_environment['ProgramFiles'] case final programs?)
            p.windows.joinAll([programs, ...path]),
        ];
      default:
        return const [];
    }
  }

  /// Opens the program at [path], which [locate] found. False when the
  /// system could not start it.
  Future<bool> open(String path) async {
    try {
      if (_system == 'macos') {
        // In the background: the user stays in this app.
        final result = await Process.run('/usr/bin/open', ['-g', '-a', path]);
        return result.exitCode == 0;
      }
      await Process.start(path, const [], mode: ProcessStartMode.detached);
      return true;
    } on ProcessException catch (error) {
      debugPrint('AI PROGRAM NOT OPENED: ${error.message}');
      return false;
    }
  }
}

/// Tests replace it.
final aiProgramLocatorProvider = Provider<AiProgramLocator>(
  (ref) => AiProgramLocator(),
);

/// Whether this platform has the assistant: desktops only.
bool get localAssistantSupported =>
    Platform.isMacOS || Platform.isWindows || Platform.isLinux;
