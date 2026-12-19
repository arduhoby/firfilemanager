import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/settings_provider.dart';
import 'ai_backend.dart';
import 'ai_exception.dart';
import 'ai_http.dart';
import 'ai_models.dart';
import 'ai_permissions.dart';
import 'ai_service.dart';
import 'claude_backend.dart';
import 'custom_service.dart';
import 'custom_service_client.dart';
import 'custom_service_store.dart';
import 'ollama_backend.dart';
import 'openai_backend.dart';

/// The chosen model, when it runs on the internet.
@immutable
class InternetSource {
  const InternetSource({
    required this.scope,
    required this.name,
    required this.model,
    this.address,
    this.canUseTools = true,
  });

  InternetSource.service(CustomService service)
    : this(
        scope: permissionScope(service),
        name: service.name,
        model: service.model,
        address: service.address,
        canUseTools: service.canUseTools ?? true,
      );

  const InternetSource.ollamaCloud(String model)
    : this(scope: 'ollama-cloud', name: 'Ollama', model: model);

  /// What the permissions are tied to.
  final String scope;

  /// The service's name.
  final String name;
  final String model;

  /// Null for Ollama's own cloud.
  final Uri? address;
  final bool canUseTools;

  String get host => address?.host ?? 'ollama.com';
}

/// A permission is for a service at its address; another address needs a new
/// one.
String permissionScope(CustomService service) =>
    'service:${service.id} ${service.address}';

/// Null for a model on this computer, and for a service that was deleted.
final internetSourceProvider = FutureProvider<InternetSource?>((ref) async {
  final choice = ref.watch(settingsProvider.select((s) => s.aiModel));
  switch (choice?.service) {
    case null || AiService.ollama || AiService.lmStudio:
      return null;
    case AiService.ollamaCloud:
      return InternetSource.ollamaCloud(choice!.model);
    case AiService.internet:
      final services = await ref.watch(customServicesProvider.future);
      final service = services.where((s) => s.id == choice!.model).firstOrNull;
      return service == null ? null : InternetSource.service(service);
  }
});

/// Asks a model on the internet. Nothing leaves this computer without the
/// user's permission to send data to exactly this service.
class InternetBackend implements AiBackend {
  InternetBackend(this._ref, this._choice);

  final Ref _ref;
  final AiModelChoice _choice;
  AiBackend? _asking;

  /// Counts cancels, so one before the request starts is noticed.
  var _cancels = 0;

  @override
  void cancel() {
    _cancels++;
    _asking?.cancel();
  }

  @override
  Future<AiReply> chat(
    List<AiMessage> messages, {
    List<AiToolSpec> tools = const [],
  }) async {
    final cancels = _cancels;
    final permissions = _ref.read(aiPermissionsProvider.notifier);
    await _ref.read(aiPermissionsProvider.future);
    final CustomService? service;
    final String? key;
    final InternetSource source;
    if (_choice.service == AiService.ollamaCloud) {
      (service, key) = (null, null);
      source = InternetSource.ollamaCloud(_choice.model);
    } else {
      final services = await _ref.read(customServicesProvider.future);
      service = services.where((s) => s.id == _choice.model).firstOrNull;
      if (service == null) {
        throw const AiException(
          AiErrorCode.modelRemoved,
          'the service was deleted',
        );
      }
      source = InternetSource.service(service);
      key = await _ref.read(customServicesProvider.notifier).keyFor(service);
    }
    if (cancels != _cancels) {
      throw const AiException(AiErrorCode.cancelled, 'stopped by the user');
    }
    // Last, so that nothing can change between this and the request.
    if (!permissions.allowsData(source.scope)) {
      throw const AiException(
        AiErrorCode.dataNotAllowed,
        'sending data to this service is not allowed',
      );
    }
    final (backend, close) = _open(service, key);
    _asking = backend;
    try {
      return await backend.chat(
        messages,
        tools: source.canUseTools ? tools : const [],
      );
    } on AiHttpException catch (error) {
      throw explainServiceError(error);
    } finally {
      close();
      if (identical(_asking, backend)) _asking = null;
    }
  }

  (AiBackend, void Function()) _open(CustomService? service, String? key) {
    if (service == null) {
      final backend = OllamaBackend(model: _choice.model);
      return (backend, backend.close);
    }
    if (speaksClaude(service.address)) {
      final backend = ClaudeBackend(
        baseUri: service.address,
        model: service.model,
        apiKey: key,
      );
      return (backend, backend.close);
    }
    final backend = OpenAiBackend(
      baseUri: service.address,
      model: service.model,
      authorization: key == null ? null : 'Bearer $key',
      // Many models think first, which counts too.
      maxTokens: 3072,
      refusedFields: service.refusedFields,
    );
    return (backend, backend.close);
  }
}
