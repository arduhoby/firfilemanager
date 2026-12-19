import 'package:fir_file_manager/core/ai/ai_service.dart';
import 'package:fir_file_manager/core/platform/ai_program_locator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  AiProgramLocator on(String system, Set<String> files) => AiProgramLocator(
    system: system,
    environment: const {
      'HOME': '/Users/u',
      'LOCALAPPDATA': r'C:\Users\u\AppData\Local',
      'ProgramFiles': r'C:\Program Files',
    },
    exists: files.contains,
  );

  test('finds the programs where their installers put them', () {
    expect(
      on('macos', {'/Applications/Ollama.app'}).locate(AiService.ollama),
      '/Applications/Ollama.app',
    );
    expect(
      on('macos', {
        '/Users/u/Applications/LM Studio.app',
      }).locate(AiService.lmStudio),
      '/Users/u/Applications/LM Studio.app',
    );
    const ollama = r'C:\Users\u\AppData\Local\Programs\Ollama\ollama app.exe';
    expect(on('windows', {ollama}).locate(AiService.ollama), ollama);
    const studio = r'C:\Program Files\LM Studio\LM Studio.exe';
    expect(on('windows', {studio}).locate(AiService.lmStudio), studio);
  });

  test('a missing program, a service and Linux have no place', () {
    expect(on('macos', {}).locate(AiService.ollama), isNull);
    final anything = AiProgramLocator(
      system: 'macos',
      environment: const {},
      exists: (_) => true,
    );
    expect(anything.locate(AiService.internet), isNull);
    expect(anything.locate(AiService.ollamaCloud), isNull);
    final linux = AiProgramLocator(
      system: 'linux',
      environment: const {},
      exists: (_) => true,
    );
    expect(linux.locate(AiService.ollama), isNull);
  });
}
