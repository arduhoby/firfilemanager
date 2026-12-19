import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/ai_backend.dart';
import '../../core/ai/ai_service.dart';
import '../../core/settings/settings_provider.dart';
import '../../l10n/generated/app_localizations.dart';

/// Which model answers: the app's own, or one a program on this computer
/// has.
class AssistantSourceRow extends ConsumerWidget {
  const AssistantSourceRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final chosen = ref.watch(settingsProvider.select((s) => s.aiModel));
    final found = {
      for (final service in AiService.values)
        service: ref.watch(serviceModelsProvider(service)),
    };
    final models = {
      for (final MapEntry(key: service, value: answer) in found.entries)
        for (final model in answer.value?.models ?? const <ServiceModel>[])
          AiModelChoice(service, model.name): model,
    };
    final looking = found.values.any((answer) => answer.isLoading);
    return ListTile(
      key: const ValueKey('assistant-source'),
      dense: true,
      visualDensity: VisualDensity.compact,
      contentPadding: EdgeInsets.zero,
      title: Text(l10n.assistantSourceModel),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButton<AiModelChoice?>(
            key: const ValueKey('assistant-source-model'),
            isExpanded: true,
            value: chosen,
            items: [
              DropdownMenuItem(child: Text(l10n.assistantSourceOwn)),
              for (final MapEntry(key: choice, value: model) in models.entries)
                DropdownMenuItem(
                  value: choice,
                  // A model on the internet needs a permission of its own.
                  enabled: model.canUseTools && !model.runsInCloud,
                  child: _ModelName(choice.service, model),
                ),
              // The chosen model stays visible while its program is closed.
              if (chosen != null && !models.containsKey(chosen))
                DropdownMenuItem(
                  value: chosen,
                  child: Text('${chosen.model} · ${chosen.service.label}'),
                ),
            ],
            onChanged: (choice) => unawaited(
              ref.read(settingsProvider.notifier).setAiModel(choice),
            ),
          ),
          for (final MapEntry(key: service, value: answer) in found.entries)
            Text(
              answer.isLoading
                  ? l10n.assistantSourceLooking(service.label)
                  : _status(l10n, service, answer.value),
              style: Theme.of(context).textTheme.labelSmall,
            ),
        ],
      ),
      trailing: IconButton(
        tooltip: l10n.assistantSourceRefresh,
        icon: const Icon(Icons.refresh, size: 18),
        onPressed: looking ? null : () => ref.invalidate(serviceModelsProvider),
      ),
    );
  }
}

String _status(AppLocalizations l10n, AiService service, ServiceModels? found) {
  final name = service.label;
  return switch (found?.state) {
    ServiceState.ready => l10n.assistantSourceFound(name, found!.models.length),
    ServiceState.needsKey => l10n.assistantSourceNeedsKey(name),
    ServiceState.unsupported => l10n.assistantSourceUnsupported(name),
    ServiceState.closed || null =>
      service == AiService.lmStudio
          ? l10n.assistantSourceLmStudioClosed
          : l10n.assistantSourceClosed(name),
  };
}

class _ModelName extends StatelessWidget {
  const _ModelName(this.service, this.model);

  final AiService service;
  final ServiceModel model;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final reason = model.runsInCloud
        ? l10n.assistantSourceCloud
        : model.canUseTools
        ? null
        : l10n.assistantSourceNoTools;
    final name = '${model.label} · ${service.label}';
    return Text(
      reason == null ? name : '$name ($reason)',
      overflow: TextOverflow.ellipsis,
      style: reason == null
          ? null
          : TextStyle(color: Theme.of(context).disabledColor),
    );
  }
}
