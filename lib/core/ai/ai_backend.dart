import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ai_models.dart';
import 'local_model_service.dart';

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

/// The backend the assistant asks.
final aiBackendProvider = Provider<AiBackend>(
  (ref) => ref.watch(localModelServiceProvider),
);
