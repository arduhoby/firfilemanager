import 'package:fir_file_manager/core/ai/ai_backend.dart';
import 'package:fir_file_manager/core/ai/ai_exception.dart';
import 'package:fir_file_manager/core/ai/ai_service.dart';
import 'package:fir_file_manager/core/ai/lm_studio_backend.dart';
import 'package:fir_file_manager/core/ai/ollama_backend.dart';
import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Settings extends Settings {
  _Settings(this._model);
  final AiModelChoice? _model;

  @override
  SettingsState build() => SettingsState(loaded: true, aiModel: _model);
}

void main() {
  // LM Studio's model is unloaded when the app closes.
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'the assistant asks the chosen model, and says when there is none',
    () async {
      AiBackend chosen(AiModelChoice? model) {
        final container = ProviderContainer(
          overrides: [settingsProvider.overrideWith(() => _Settings(model))],
        );
        addTearDown(container.dispose);
        return container.read(aiBackendProvider);
      }

      await expectLater(
        chosen(null).chat(const []),
        throwsA(
          isA<AiException>().having(
            (e) => e.code,
            'code',
            AiErrorCode.modelMissing,
          ),
        ),
      );
      expect(
        chosen(const AiModelChoice(AiService.ollama, 'gemma4:12b')),
        isA<OllamaBackend>().having((b) => b.model, 'model', 'gemma4:12b'),
      );
      expect(
        chosen(const AiModelChoice(AiService.lmStudio, 'qwen')),
        isA<LmStudioBackend>().having((b) => b.model, 'model', 'qwen'),
      );
    },
  );
}
