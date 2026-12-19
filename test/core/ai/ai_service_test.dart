import 'package:fir_file_manager/core/ai/ai_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a choice survives the settings, whatever the name contains', () {
    for (final choice in const [
      AiModelChoice(AiService.ollama, 'qwen3.5:4b'),
      AiModelChoice(AiService.lmStudio, 'google/gemma-4-26b-a4b'),
    ]) {
      expect(AiModelChoice.parse(choice.encode()), choice);
    }
  });

  test('what is not a choice is no choice', () {
    for (final text in [null, '', 'qwen', 'other:qwen', 'ollama:']) {
      expect(AiModelChoice.parse(text), isNull, reason: '$text');
    }
  });
}
