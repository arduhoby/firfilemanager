import 'package:flutter/foundation.dart';

/// The programs on this computer whose models can answer.
enum AiService {
  ollama('Ollama'),
  lmStudio('LM Studio');

  const AiService(this.label);

  /// The program's own name; it is the same in every language.
  final String label;
}

/// A model the user chose, and the program that runs it.
@immutable
class AiModelChoice {
  const AiModelChoice(this.service, this.model);

  final AiService service;
  final String model;

  /// For the settings; [parse] reads it back.
  String encode() => '${service.name}:$model';

  static AiModelChoice? parse(String? text) {
    final end = text?.indexOf(':') ?? -1;
    if (end < 0) return null;
    final service = AiService.values.asNameMap()[text!.substring(0, end)];
    final model = text.substring(end + 1);
    return service == null || model.isEmpty
        ? null
        : AiModelChoice(service, model);
  }

  @override
  bool operator ==(Object other) =>
      other is AiModelChoice &&
      other.service == service &&
      other.model == model;

  @override
  int get hashCode => Object.hash(service, model);
}

/// A model a program on this computer has.
class ServiceModel {
  const ServiceModel({
    required this.name,
    String? label,
    this.canUseTools = true,
    this.runsInCloud = false,
  }) : label = label ?? name;

  /// What the program calls it in requests.
  final String name;

  /// What the user sees.
  final String label;

  /// The assistant works through tools; a model without them cannot help.
  final bool canUseTools;

  /// The program only passes the question on to a service on the internet.
  final bool runsInCloud;
}

enum ServiceState {
  ready,

  /// Nothing answers: the program is closed or not installed.
  closed,

  /// The program only answers with a key.
  needsKey,

  /// The program answers, but not in a way this app knows.
  unsupported,
}

/// What a program said about its models.
class ServiceModels {
  const ServiceModels(this.models) : state = ServiceState.ready;
  const ServiceModels.none(this.state) : models = const [];

  final ServiceState state;
  final List<ServiceModel> models;
}
