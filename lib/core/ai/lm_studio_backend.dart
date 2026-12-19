import 'dart:math';

import 'package:flutter/foundation.dart';

import 'ai_backend.dart';
import 'ai_exception.dart';
import 'ai_http.dart';
import 'ai_models.dart';
import 'ai_service.dart';
import 'openai_backend.dart';

/// Where LM Studio's server listens unless its user moved it.
final defaultLmStudioUri = Uri.parse('http://127.0.0.1:1234');

/// Asks a model of the LM Studio on this computer.
///
/// LM Studio sets the context when it loads a model, not with a question,
/// and its default is too small for the tool definitions. So the model is
/// loaded here first, unless the user already loaded it large enough.
class LmStudioBackend implements AiBackend {
  LmStudioBackend({
    required this.model,
    Uri? baseUri,
    this.timeout = const Duration(minutes: 3),
    this.contextTokens = 8192,
    this.maxTokens = 3072,
  }) : _baseUri = baseUri ?? defaultLmStudioUri;

  final String model;
  final Uri _baseUri;
  final Duration timeout;

  /// All tools, the history and the answer together.
  final int contextTokens;

  /// The longest answer. Many models think first here, which counts too.
  final int maxTokens;
  final AiHttp _http = AiHttp();
  OpenAiBackend? _asking;

  /// The copy of the model this app loaded, to be unloaded again.
  String? _loaded;

  /// Counts cancels, so one between two requests is noticed.
  var _cancels = 0;

  @override
  void cancel() {
    _cancels++;
    _http.cancel();
    _asking?.cancel();
  }

  @override
  Future<AiReply> chat(
    List<AiMessage> messages, {
    List<AiToolSpec> tools = const [],
  }) async {
    final cancels = _cancels;
    final instance = await _readyInstance();
    if (cancels != _cancels) {
      throw const AiException(AiErrorCode.cancelled, 'stopped by the user');
    }
    final asking = _asking = OpenAiBackend(
      baseUri: _baseUri.resolve('/v1'),
      model: instance,
      timeout: timeout,
      maxTokens: maxTokens,
    );
    try {
      return await asking.chat(messages, tools: tools);
    } on AiHttpException catch (error) {
      if (!error.body.contains('context length')) rethrow;
      throw AiException(AiErrorCode.tooLong, error.message);
    } finally {
      asking.close();
      if (identical(_asking, asking)) _asking = null;
    }
  }

  /// The loaded copy of [model] to ask, after loading one when there is none.
  Future<String> _readyInstance() async {
    final json = await _http.json(
      _baseUri.resolve('/api/v1/models'),
      timeout: timeout,
    );
    final known = _models(json)?.where((m) => m['key'] == model).firstOrNull;
    if (known == null) {
      throw AiException(
        AiErrorCode.modelRemoved,
        'LM Studio does not list $model',
      );
    }
    final largest = known['max_context_length'];
    final needed = largest is num
        ? min(contextTokens, largest.toInt())
        : contextTokens;
    final instances = known['loaded_instances'];
    if (instances is List && instances.isNotEmpty) {
      for (final instance in instances) {
        if (instance case {
          'id': final String id,
          'config': {'context_length': final num context},
        } when context >= needed) {
          return id;
        }
      }
      // Someone else's copy: loading a second one could fill the memory, and
      // asking this one could lose part of the conversation.
      throw AiException(
        AiErrorCode.contextTooSmall,
        '$model is loaded with less than $needed tokens of context',
      );
    }
    final Map<String, Object?> answer;
    try {
      answer = await _http.json(
        _baseUri.resolve('/api/v1/models/load'),
        timeout: timeout,
        body: {'model': model, 'context_length': needed},
      );
    } on AiHttpException catch (error) {
      throw AiException(AiErrorCode.startFailed, error.message);
    }
    return _loaded = answer['instance_id'] as String? ?? model;
  }

  /// Gives back the memory of the model this app loaded; one the user loaded
  /// stays.
  Future<void> unload() async {
    final instance = _loaded;
    if (instance == null) return;
    _loaded = null;
    try {
      await _http.json(
        _baseUri.resolve('/api/v1/models/unload'),
        timeout: const Duration(seconds: 5),
        body: {'instance_id': instance},
      );
    } on AiException catch (error) {
      // Already unloaded, or LM Studio is closed.
      debugPrint('AI LM STUDIO MODEL NOT UNLOADED: ${error.message}');
    }
  }

  /// Stops everything and unloads the model.
  Future<void> close() async {
    cancel();
    await unload();
    _http.close();
  }
}

/// The chat models of the LM Studio at [baseUri].
Future<ServiceModels> findLmStudioModels({
  Uri? baseUri,
  Duration timeout = const Duration(seconds: 3),
}) async {
  final http = AiHttp();
  try {
    final models = _models(
      await http.json(
        (baseUri ?? defaultLmStudioUri).resolve('/api/v1/models'),
        timeout: timeout,
      ),
    );
    // Versions before 0.4.0 answer 200 with an error text.
    if (models == null) {
      return const ServiceModels.none(ServiceState.unsupported);
    }
    return ServiceModels(
      [
        for (final raw in models)
          if (raw case {'type': 'llm', 'key': final String key})
            ServiceModel(
              name: key,
              label: raw['display_name'] as String?,
              canUseTools: switch (raw['capabilities']) {
                {'trained_for_tool_use': true} => true,
                _ => false,
              },
            ),
      ]..sort((a, b) => a.label.compareTo(b.label)),
    );
  } on AiHttpException catch (error) {
    return ServiceModels.none(
      error.status == 401 || error.status == 403
          ? ServiceState.needsKey
          : ServiceState.unsupported,
    );
  } on AiException {
    return const ServiceModels.none(ServiceState.closed);
  } finally {
    http.close();
  }
}

List<Map<Object?, Object?>>? _models(Map<String, Object?> json) =>
    switch (json['models']) {
      final List<Object?> list => [
        for (final item in list)
          if (item is Map) item,
      ],
      _ => null,
    };
