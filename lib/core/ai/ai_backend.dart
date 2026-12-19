import 'dart:async';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/settings_provider.dart';
import 'ai_exception.dart';
import 'ai_models.dart';
import 'ai_permissions.dart';
import 'ai_service.dart';
import 'internet_backend.dart';
import 'lm_studio_backend.dart';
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

/// Answers while no model is chosen: with what to do about it.
class _NoModel implements AiBackend {
  const _NoModel();

  @override
  Future<AiReply> chat(
    List<AiMessage> messages, {
    List<AiToolSpec> tools = const [],
  }) async =>
      throw const AiException(AiErrorCode.modelMissing, 'no model is chosen');

  @override
  void cancel() {}
}

/// The backend the assistant asks: the model the settings name. Choosing
/// another one, or switching the assistant off, frees what the old one holds.
final aiBackendProvider = Provider<AiBackend>((ref) {
  final (choice, _) = ref.watch(
    settingsProvider.select((s) => (s.aiModel, s.assistantEnabled)),
  );
  switch (choice?.service) {
    case null:
      return const _NoModel();
    case AiService.ollama:
      final backend = OllamaBackend(model: choice!.model);
      ref.onDispose(() {
        backend
          ..cancel()
          ..close();
      });
      return backend;
    case AiService.lmStudio:
      final backend = LmStudioBackend(model: choice!.model);
      final lifecycle = AppLifecycleListener(
        onExitRequested: () async {
          await backend.unload();
          return AppExitResponse.exit;
        },
      );
      ref.onDispose(() {
        lifecycle.dispose();
        unawaited(backend.close());
      });
      return backend;
    case AiService.ollamaCloud || AiService.internet:
      final backend = InternetBackend(ref, choice!);
      // Taking a permission back also stops the question on its way.
      ref.listen(aiPermissionsProvider, (before, after) {
        if ((after.value?.length ?? 0) < (before?.value?.length ?? 0)) {
          backend.cancel();
        }
      });
      ref.onDispose(backend.cancel);
      return backend;
  }
});

/// The models of a program on this computer, read again each time the
/// settings show them.
final serviceModelsProvider = FutureProvider.autoDispose
    .family<ServiceModels, AiService>(
      (ref, service) => switch (service) {
        AiService.ollama => findOllamaModels(),
        AiService.lmStudio => findLmStudioModels(),
        // These are not asked; their models are the services themselves.
        AiService.ollamaCloud || AiService.internet => const ServiceModels([]),
      },
    );
