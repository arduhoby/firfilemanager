import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/settings_provider.dart';
import 'ai_models.dart';
import 'local_model_service.dart';
import 'ollama_backend.dart';

/// Where the assistant's answers come from: a model on this computer or a
/// service on the internet. The assistant only knows this.
abstract interface class AiBackend {
  /// One reply to [messages]. With [tools] the model may answer with tool
  /// calls instead of text; nothing runs here, the caller decides. Throws
  /// an `AiException` when there is no answer.
  Future<AiReply> chat(
    List<AiMessage> messages, {
    List<AiToolSpec> tools = const [],
  });

  /// Drops the question being answered.
  void cancel();
}

/// The backend the assistant asks: the Ollama model the settings name, or
/// the app's own model.
final aiBackendProvider = Provider<AiBackend>((ref) {
  final model = ref.watch(settingsProvider.select((s) => s.aiOllamaModel));
  if (model == null) return ref.watch(localModelServiceProvider);
  final backend = OllamaBackend(model: model);
  ref.onDispose(() {
    backend
      ..cancel()
      ..close();
  });
  return backend;
});

/// The models of the Ollama on this computer, read again each time the
/// settings show them.
final ollamaModelsProvider = FutureProvider.autoDispose<List<OllamaModel>?>(
  (ref) => findOllamaModels(),
);
